import Foundation
import SQLite3

let SQLITE_TRANSIENT_ = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

final class Database {
    static let shared = Database()
    private var db: OpaquePointer?

    private init() {
        let url = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("sideband.sqlite")
        sqlite3_open(url.path, &db)
        exec("PRAGMA journal_mode=WAL;")
        exec("PRAGMA synchronous=NORMAL;")
        exec("PRAGMA busy_timeout=8000;")
        migrate()
    }

    private func exec(_ sql: String) {
        sqlite3_exec(db, sql, nil, nil, nil)
    }

    private func migrate() {
        // Create tables if the database is new.
        exec("""
        CREATE TABLE IF NOT EXISTS devices(
            id TEXT PRIMARY KEY, name TEXT, created_at REAL);
        CREATE TABLE IF NOT EXISTS hr_samples(
            id INTEGER PRIMARY KEY AUTOINCREMENT, ts REAL, hr INTEGER,
            rr REAL, device_id TEXT, workout_id INTEGER);
        CREATE TABLE IF NOT EXISTS battery_log(
            id INTEGER PRIMARY KEY AUTOINCREMENT, ts REAL, level INTEGER, device_id TEXT);
        CREATE TABLE IF NOT EXISTS workouts(
            id INTEGER PRIMARY KEY AUTOINCREMENT, label TEXT, started_at REAL,
            ended_at REAL, device_id TEXT, note TEXT);
        """)

        // Self-healing migration: add any columns an OLDER build's tables are
        // missing. CREATE TABLE IF NOT EXISTS leaves an existing table untouched,
        // so without this an upgraded app would insert into columns that don't
        // exist and every write would silently fail. Errors here are expected and
        // ignored when the column is already present.
        for alter in [
            "ALTER TABLE hr_samples ADD COLUMN rr REAL;",
            "ALTER TABLE hr_samples ADD COLUMN device_id TEXT;",
            "ALTER TABLE hr_samples ADD COLUMN workout_id INTEGER;",
            "ALTER TABLE battery_log ADD COLUMN device_id TEXT;",
            "ALTER TABLE workouts ADD COLUMN ended_at REAL;",
            "ALTER TABLE workouts ADD COLUMN device_id TEXT;",
            "ALTER TABLE workouts ADD COLUMN note TEXT;"
        ] {
            exec(alter)
        }

        // Indexes last, so they reference columns that now exist.
        exec("CREATE INDEX IF NOT EXISTS ix_hr_ts ON hr_samples(device_id, ts);")
        exec("CREATE INDEX IF NOT EXISTS ix_bat_ts ON battery_log(device_id, ts);")
    }

    // MARK: - Devices

    func upsertDevice(id: String, name: String) {
        var st: OpaquePointer?
        let sql = "INSERT INTO devices(id,name,created_at) VALUES(?,?,?) " +
                  "ON CONFLICT(id) DO UPDATE SET name=excluded.name;"
        sqlite3_prepare_v2(db, sql, -1, &st, nil)
        sqlite3_bind_text(st, 1, id, -1, SQLITE_TRANSIENT_)
        sqlite3_bind_text(st, 2, name, -1, SQLITE_TRANSIENT_)
        sqlite3_bind_double(st, 3, Date().timeIntervalSince1970)
        sqlite3_step(st); sqlite3_finalize(st)
    }

    func renameDevice(id: String, name: String) {
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, "UPDATE devices SET name=? WHERE id=?;", -1, &st, nil)
        sqlite3_bind_text(st, 1, name, -1, SQLITE_TRANSIENT_)
        sqlite3_bind_text(st, 2, id, -1, SQLITE_TRANSIENT_)
        sqlite3_step(st); sqlite3_finalize(st)
    }

    func listDevices() -> [DeviceProfile] {
        var st: OpaquePointer?
        var out: [DeviceProfile] = []
        sqlite3_prepare_v2(db, "SELECT id,name,created_at FROM devices ORDER BY created_at;", -1, &st, nil)
        while sqlite3_step(st) == SQLITE_ROW {
            let id = String(cString: sqlite3_column_text(st, 0))
            let nm = sqlite3_column_text(st, 1).map { String(cString: $0) } ?? id
            out.append(DeviceProfile(id: id, name: nm, createdAt: sqlite3_column_double(st, 2)))
        }
        sqlite3_finalize(st)
        return out
    }

    // MARK: - Writes

    func addSample(ts: Double, hr: Int, rr: Double?, deviceId: String, workoutId: Int64?) {
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, "INSERT INTO hr_samples(ts,hr,rr,device_id,workout_id) VALUES(?,?,?,?,?);", -1, &st, nil)
        sqlite3_bind_double(st, 1, ts)
        sqlite3_bind_int(st, 2, Int32(hr))
        if let rr = rr { sqlite3_bind_double(st, 3, rr) } else { sqlite3_bind_null(st, 3) }
        sqlite3_bind_text(st, 4, deviceId, -1, SQLITE_TRANSIENT_)
        if let w = workoutId { sqlite3_bind_int64(st, 5, w) } else { sqlite3_bind_null(st, 5) }
        sqlite3_step(st); sqlite3_finalize(st)
    }

    func addBattery(ts: Double, level: Int, deviceId: String) {
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, "INSERT INTO battery_log(ts,level,device_id) VALUES(?,?,?);", -1, &st, nil)
        sqlite3_bind_double(st, 1, ts)
        sqlite3_bind_int(st, 2, Int32(level))
        sqlite3_bind_text(st, 3, deviceId, -1, SQLITE_TRANSIENT_)
        sqlite3_step(st); sqlite3_finalize(st)
    }

    // MARK: - Helpers

    private func scope(_ deviceId: String?, col: String = "device_id") -> (String, String?) {
        if let d = deviceId { return (" AND \(col)=? ", d) }
        return ("", nil)
    }

    // MARK: - History (bucketed average HR)

    func history(deviceId: String?, range: ChartRange) -> [HRPoint] {
        let bucket = range.bucket
        var sql = "SELECT CAST(ts/\(bucket) AS INT)*\(bucket) AS b, AVG(hr) FROM hr_samples WHERE 1=1"
        var since: Double? = nil
        if let s = range.seconds { since = Date().timeIntervalSince1970 - s }
        if since != nil { sql += " AND ts>=?" }
        let (sc, dev) = scope(deviceId)
        sql += sc + " GROUP BY b ORDER BY b;"
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, sql, -1, &st, nil)
        var i: Int32 = 1
        if let since = since { sqlite3_bind_double(st, i, since); i += 1 }
        if let dev = dev { sqlite3_bind_text(st, i, dev, -1, SQLITE_TRANSIENT_); i += 1 }
        var out: [HRPoint] = []
        while sqlite3_step(st) == SQLITE_ROW {
            let b = sqlite3_column_double(st, 0)
            let v = sqlite3_column_double(st, 1)
            out.append(HRPoint(date: Date(timeIntervalSince1970: b), hr: v))
        }
        sqlite3_finalize(st)
        return out
    }

    func avgMax(deviceId: String?, range: ChartRange) -> (avg: Int, max: Int) {
        var sql = "SELECT AVG(hr), MAX(hr) FROM hr_samples WHERE 1=1"
        var since: Double? = nil
        if let s = range.seconds { since = Date().timeIntervalSince1970 - s }
        if since != nil { sql += " AND ts>=?" }
        let (sc, dev) = scope(deviceId)
        sql += sc + ";"
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, sql, -1, &st, nil)
        var i: Int32 = 1
        if let since = since { sqlite3_bind_double(st, i, since); i += 1 }
        if let dev = dev { sqlite3_bind_text(st, i, dev, -1, SQLITE_TRANSIENT_); i += 1 }
        var a = 0, m = 0
        if sqlite3_step(st) == SQLITE_ROW {
            a = Int(sqlite3_column_double(st, 0).rounded())
            m = Int(sqlite3_column_double(st, 1))
        }
        sqlite3_finalize(st)
        return (a, m)
    }

    // MARK: - Resting HR (5th percentile of HR in window)

    private func hrValues(deviceId: String?, since: Double) -> [Int] {
        var sql = "SELECT hr FROM hr_samples WHERE ts>=?"
        let (sc, dev) = scope(deviceId)
        sql += sc + ";"
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, sql, -1, &st, nil)
        sqlite3_bind_double(st, 1, since)
        if let dev = dev { sqlite3_bind_text(st, 2, dev, -1, SQLITE_TRANSIENT_) }
        var out: [Int] = []
        while sqlite3_step(st) == SQLITE_ROW { out.append(Int(sqlite3_column_int(st, 0))) }
        sqlite3_finalize(st)
        return out
    }

    func restingHR(deviceId: String?, windowSeconds: Double = 86_400) -> Int {
        let vals = hrValues(deviceId: deviceId, since: Date().timeIntervalSince1970 - windowSeconds).sorted()
        guard !vals.isEmpty else { return 0 }
        let idx = max(0, Int(Double(vals.count) * 0.05))
        return vals[idx]
    }

    // resting per day for the last `days` days -> today, 7-day baseline, anomaly
    func restingBaseline(deviceId: String?) -> (today: Int, baseline: Int, anomaly: Bool) {
        let today = restingHR(deviceId: deviceId, windowSeconds: 86_400)
        var samples: [Int] = []
        for d in 1...7 {
            let end = Date().timeIntervalSince1970 - Double(d - 1) * 86_400
            let start = end - 86_400
            let vals = hrValuesBetween(deviceId: deviceId, from: start, to: end).sorted()
            if !vals.isEmpty {
                let idx = max(0, Int(Double(vals.count) * 0.05))
                samples.append(vals[idx])
            }
        }
        let baseline = samples.isEmpty ? today : Int((Double(samples.reduce(0, +)) / Double(samples.count)).rounded())
        return (today, baseline, today > 0 && today >= baseline + 5)
    }

    private func hrValuesBetween(deviceId: String?, from: Double, to: Double) -> [Int] {
        var sql = "SELECT hr FROM hr_samples WHERE ts>=? AND ts<?"
        let (sc, dev) = scope(deviceId)
        sql += sc + ";"
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, sql, -1, &st, nil)
        sqlite3_bind_double(st, 1, from)
        sqlite3_bind_double(st, 2, to)
        if let dev = dev { sqlite3_bind_text(st, 3, dev, -1, SQLITE_TRANSIENT_) }
        var out: [Int] = []
        while sqlite3_step(st) == SQLITE_ROW { out.append(Int(sqlite3_column_int(st, 0))) }
        sqlite3_finalize(st)
        return out
    }

    // MARK: - Battery history

    func batteryHistory(deviceId: String?, range: ChartRange) -> [BatteryPoint] {
        var sql = "SELECT ts, level FROM battery_log WHERE 1=1"
        var since: Double? = nil
        if let s = range.seconds { since = Date().timeIntervalSince1970 - s }
        if since != nil { sql += " AND ts>=?" }
        let (sc, dev) = scope(deviceId)
        sql += sc + " ORDER BY ts;"
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, sql, -1, &st, nil)
        var i: Int32 = 1
        if let since = since { sqlite3_bind_double(st, i, since); i += 1 }
        if let dev = dev { sqlite3_bind_text(st, i, dev, -1, SQLITE_TRANSIENT_); i += 1 }
        var out: [BatteryPoint] = []
        while sqlite3_step(st) == SQLITE_ROW {
            out.append(BatteryPoint(date: Date(timeIntervalSince1970: sqlite3_column_double(st, 0)),
                                    level: sqlite3_column_double(st, 1)))
        }
        sqlite3_finalize(st)
        return out
    }

    // MARK: - Capture gaps (last 24h, per-hour coverage)

    func hourlyCoverage(deviceId: String?) -> [Bool] {
        let now = Date().timeIntervalSince1970
        var cov = [Bool](repeating: false, count: 24)
        var sql = "SELECT DISTINCT CAST((?-ts)/3600 AS INT) FROM hr_samples WHERE ts>=?"
        let (sc, dev) = scope(deviceId)
        sql += sc + ";"
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, sql, -1, &st, nil)
        sqlite3_bind_double(st, 1, now)
        sqlite3_bind_double(st, 2, now - 86_400)
        if let dev = dev { sqlite3_bind_text(st, 3, dev, -1, SQLITE_TRANSIENT_) }
        while sqlite3_step(st) == SQLITE_ROW {
            let h = Int(sqlite3_column_int(st, 0))
            if h >= 0 && h < 24 { cov[23 - h] = true }
        }
        sqlite3_finalize(st)
        return cov
    }

    // MARK: - Activity heatmap (last 35 days, sample counts)

    func heatmap(deviceId: String?) -> [Int] {
        let now = Date().timeIntervalSince1970
        var counts = [Int](repeating: 0, count: 35)
        var sql = "SELECT CAST((?-ts)/86400 AS INT) AS d, COUNT(*) FROM hr_samples WHERE ts>=?"
        let (sc, dev) = scope(deviceId)
        sql += sc + " GROUP BY d;"
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, sql, -1, &st, nil)
        sqlite3_bind_double(st, 1, now)
        sqlite3_bind_double(st, 2, now - 35 * 86_400)
        if let dev = dev { sqlite3_bind_text(st, 3, dev, -1, SQLITE_TRANSIENT_) }
        while sqlite3_step(st) == SQLITE_ROW {
            let d = Int(sqlite3_column_int(st, 0))
            if d >= 0 && d < 35 { counts[34 - d] = Int(sqlite3_column_int(st, 1)) }
        }
        sqlite3_finalize(st)
        return counts
    }

    // MARK: - Workouts

    func startWorkout(label: String, deviceId: String) -> Int64 {
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, "INSERT INTO workouts(label,started_at,device_id,note) VALUES(?,?,?,'');", -1, &st, nil)
        sqlite3_bind_text(st, 1, label, -1, SQLITE_TRANSIENT_)
        sqlite3_bind_double(st, 2, Date().timeIntervalSince1970)
        sqlite3_bind_text(st, 3, deviceId, -1, SQLITE_TRANSIENT_)
        sqlite3_step(st); sqlite3_finalize(st)
        return sqlite3_last_insert_rowid(db)
    }

    func stopWorkout(id: Int64) {
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, "UPDATE workouts SET ended_at=? WHERE id=?;", -1, &st, nil)
        sqlite3_bind_double(st, 1, Date().timeIntervalSince1970)
        sqlite3_bind_int64(st, 2, id)
        sqlite3_step(st); sqlite3_finalize(st)
    }

    func renameWorkout(id: Int64, label: String) {
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, "UPDATE workouts SET label=? WHERE id=?;", -1, &st, nil)
        sqlite3_bind_text(st, 1, label, -1, SQLITE_TRANSIENT_)
        sqlite3_bind_int64(st, 2, id)
        sqlite3_step(st); sqlite3_finalize(st)
    }

    func deleteWorkout(id: Int64) {
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, "DELETE FROM workouts WHERE id=?;", -1, &st, nil)
        sqlite3_bind_int64(st, 1, id)
        sqlite3_step(st); sqlite3_finalize(st)
    }

    func listWorkouts() -> [Workout] {
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, "SELECT id,label,started_at,ended_at,device_id,note FROM workouts ORDER BY started_at DESC;", -1, &st, nil)
        var out: [Workout] = []
        while sqlite3_step(st) == SQLITE_ROW {
            let ended = sqlite3_column_type(st, 3) == SQLITE_NULL ? nil : sqlite3_column_double(st, 3)
            out.append(Workout(
                id: sqlite3_column_int64(st, 0),
                label: sqlite3_column_text(st, 1).map { String(cString: $0) } ?? "Workout",
                startedAt: sqlite3_column_double(st, 2),
                endedAt: ended,
                deviceId: sqlite3_column_text(st, 4).map { String(cString: $0) } ?? "",
                note: sqlite3_column_text(st, 5).map { String(cString: $0) } ?? ""))
        }
        sqlite3_finalize(st)
        return out
    }

    // Returns 5 zone percentages (Z1..Z5) for a workout, based on maxHR.
    func zones(for w: Workout, maxHR: Int) -> [Double] {
        let end = w.endedAt ?? Date().timeIntervalSince1970
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, "SELECT hr FROM hr_samples WHERE ts>=? AND ts<=? AND device_id=?;", -1, &st, nil)
        sqlite3_bind_double(st, 1, w.startedAt)
        sqlite3_bind_double(st, 2, end)
        sqlite3_bind_text(st, 3, w.deviceId, -1, SQLITE_TRANSIENT_)
        var counts = [Int](repeating: 0, count: 5)
        var total = 0
        while sqlite3_step(st) == SQLITE_ROW {
            let hr = Double(sqlite3_column_int(st, 0))
            let pct = hr / Double(maxHR)
            let z = pct < 0.6 ? 0 : pct < 0.7 ? 1 : pct < 0.8 ? 2 : pct < 0.9 ? 3 : 4
            counts[z] += 1; total += 1
        }
        sqlite3_finalize(st)
        guard total > 0 else { return [0, 0, 0, 0, 0] }
        return counts.map { Double($0) / Double(total) * 100 }
    }

    func workoutAvgMax(_ w: Workout) -> (Int, Int) {
        let end = w.endedAt ?? Date().timeIntervalSince1970
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, "SELECT AVG(hr),MAX(hr) FROM hr_samples WHERE ts>=? AND ts<=? AND device_id=?;", -1, &st, nil)
        sqlite3_bind_double(st, 1, w.startedAt)
        sqlite3_bind_double(st, 2, end)
        sqlite3_bind_text(st, 3, w.deviceId, -1, SQLITE_TRANSIENT_)
        var a = 0, m = 0
        if sqlite3_step(st) == SQLITE_ROW {
            a = Int(sqlite3_column_double(st, 0).rounded()); m = Int(sqlite3_column_double(st, 1))
        }
        sqlite3_finalize(st)
        return (a, m)
    }

    // MARK: - Export CSV

    func exportCSV(deviceId: String?, from: Double?, to: Double?) -> URL? {
        var sql = "SELECT ts,hr,rr,device_id FROM hr_samples WHERE 1=1"
        if from != nil { sql += " AND ts>=?" }
        if to != nil { sql += " AND ts<=?" }
        let (sc, dev) = scope(deviceId)
        sql += sc + " ORDER BY ts;"
        var st: OpaquePointer?
        sqlite3_prepare_v2(db, sql, -1, &st, nil)
        var i: Int32 = 1
        if let from = from { sqlite3_bind_double(st, i, from); i += 1 }
        if let to = to { sqlite3_bind_double(st, i, to); i += 1 }
        if let dev = dev { sqlite3_bind_text(st, i, dev, -1, SQLITE_TRANSIENT_); i += 1 }
        let fmt = ISO8601DateFormatter()
        var csv = "timestamp_iso,hr,rr_ms,device_id\n"
        while sqlite3_step(st) == SQLITE_ROW {
            let ts = sqlite3_column_double(st, 0)
            let hr = sqlite3_column_int(st, 1)
            let rr = sqlite3_column_type(st, 2) == SQLITE_NULL ? "" : String(sqlite3_column_double(st, 2))
            let dv = sqlite3_column_text(st, 3).map { String(cString: $0) } ?? ""
            csv += "\(fmt.string(from: Date(timeIntervalSince1970: ts))),\(hr),\(rr),\(dv)\n"
        }
        sqlite3_finalize(st)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("sideband-export.csv")
        try? csv.write(to: url, atomically: true, encoding: .utf8)
        return url
    }
}
