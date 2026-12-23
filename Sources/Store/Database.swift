import Foundation
import SQLite3

let SQLITE_TRANSIENT = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

struct HRPoint: Identifiable {
    let id = UUID()
    let date: Date
    let hr: Int
}

struct WorkoutRow: Identifiable {
    let id: Int
    let label: String
    let samples: Int
    let avg: Int
}

// Minimal SQLite store using the system libsqlite3 (no external dependencies).
final class Database {
    static let shared = Database()
    private var db: OpaquePointer?
    private let queue = DispatchQueue(label: "sideband.db")

    private init() {
        let url = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("sideband.sqlite")
        sqlite3_open(url.path, &db)
        run("PRAGMA journal_mode=WAL;")
        run("PRAGMA busy_timeout=5000;")
        run("""
        CREATE TABLE IF NOT EXISTS hr_samples(
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          ts REAL NOT NULL, hr INTEGER NOT NULL, rr TEXT, workout_id INTEGER);
        """)
        run("CREATE INDEX IF NOT EXISTS idx_ts ON hr_samples(ts);")
        run("""
        CREATE TABLE IF NOT EXISTS workouts(
          id INTEGER PRIMARY KEY AUTOINCREMENT, label TEXT, started REAL, ended REAL);
        """)
    }

    private func run(_ sql: String) {
        queue.sync { sqlite3_exec(db, sql, nil, nil, nil) }
    }

    private func text(_ stmt: OpaquePointer?, _ col: Int32) -> String {
        guard let c = sqlite3_column_text(stmt, col) else { return "" }
        return String(cString: c)
    }

    func addSample(ts: Double, hr: Int, rr: [Double], workoutId: Int?) {
        queue.async {
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(self.db,
                "INSERT INTO hr_samples(ts,hr,rr,workout_id) VALUES(?,?,?,?);",
                -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_double(stmt, 1, ts)
                sqlite3_bind_int(stmt, 2, Int32(hr))
                let rrStr = rr.map { String(format: "%.1f", $0) }.joined(separator: ",")
                sqlite3_bind_text(stmt, 3, rrStr, -1, SQLITE_TRANSIENT)
                if let w = workoutId {
                    sqlite3_bind_int(stmt, 4, Int32(w))
                } else {
                    sqlite3_bind_null(stmt, 4)
                }
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)
        }
    }

    func startWorkout(label: String) -> Int {
        queue.sync {
            var stmt: OpaquePointer?
            var id = 0
            if sqlite3_prepare_v2(db,
                "INSERT INTO workouts(label,started) VALUES(?,?);", -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_text(stmt, 1, label, -1, SQLITE_TRANSIENT)
                sqlite3_bind_double(stmt, 2, Date().timeIntervalSince1970)
                sqlite3_step(stmt)
                id = Int(sqlite3_last_insert_rowid(db))
            }
            sqlite3_finalize(stmt)
            return id
        }
    }

    func stopWorkout(id: Int) {
        queue.sync {
            var stmt: OpaquePointer?
            if sqlite3_prepare_v2(db,
                "UPDATE workouts SET ended=? WHERE id=?;", -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_double(stmt, 1, Date().timeIntervalSince1970)
                sqlite3_bind_int(stmt, 2, Int32(id))
                sqlite3_step(stmt)
            }
            sqlite3_finalize(stmt)
        }
    }

    func listWorkouts() -> [WorkoutRow] {
        queue.sync {
            var rows: [WorkoutRow] = []
            var stmt: OpaquePointer?
            let sql = """
            SELECT w.id, w.label, COUNT(s.id), COALESCE(AVG(s.hr),0)
            FROM workouts w LEFT JOIN hr_samples s ON s.workout_id = w.id
            GROUP BY w.id ORDER BY w.id DESC;
            """
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                while sqlite3_step(stmt) == SQLITE_ROW {
                    rows.append(WorkoutRow(
                        id: Int(sqlite3_column_int(stmt, 0)),
                        label: text(stmt, 1),
                        samples: Int(sqlite3_column_int(stmt, 2)),
                        avg: Int(sqlite3_column_double(stmt, 3))))
                }
            }
            sqlite3_finalize(stmt)
            return rows
        }
    }

    func history(sinceHoursAgo hours: Double) -> [HRPoint] {
        queue.sync {
            var pts: [HRPoint] = []
            let since = Date().timeIntervalSince1970 - hours * 3600
            let bucket = max(1.0, (hours * 3600) / 800.0)
            var stmt: OpaquePointer?
            let sql = """
            SELECT AVG(ts), AVG(hr) FROM hr_samples WHERE ts >= ?
            GROUP BY CAST(ts / ? AS INT) ORDER BY ts;
            """
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_double(stmt, 1, since)
                sqlite3_bind_double(stmt, 2, bucket)
                while sqlite3_step(stmt) == SQLITE_ROW {
                    let t = sqlite3_column_double(stmt, 0)
                    let h = sqlite3_column_double(stmt, 1)
                    pts.append(HRPoint(date: Date(timeIntervalSince1970: t), hr: Int(h)))
                }
            }
            sqlite3_finalize(stmt)
            return pts
        }
    }

    // Lowest sustained 5-minute average today (resting HR proxy).
    func restingHRToday() -> Int? {
        queue.sync {
            let startOfDay = Calendar.current.startOfDay(for: Date()).timeIntervalSince1970
            var result: Int?
            var stmt: OpaquePointer?
            let sql = """
            SELECT MIN(a) FROM (
              SELECT AVG(hr) a FROM hr_samples WHERE ts >= ?
              GROUP BY CAST(ts / 300 AS INT));
            """
            if sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK {
                sqlite3_bind_double(stmt, 1, startOfDay)
                if sqlite3_step(stmt) == SQLITE_ROW,
                   sqlite3_column_type(stmt, 0) != SQLITE_NULL {
                    result = Int(sqlite3_column_double(stmt, 0))
                }
            }
            sqlite3_finalize(stmt)
            return result
        }
    }
}
