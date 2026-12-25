import SwiftUI

struct DeviceProfile: Identifiable, Hashable {
    let id: String        // CBPeripheral.identifier UUID string (NOT a MAC — iOS never exposes MACs)
    var name: String
    var createdAt: Double
}

struct HRSample {
    let ts: Double
    let hr: Int
    let rr: Double?
}

struct HRPoint: Identifiable {
    let id = UUID()
    let date: Date
    let hr: Double
}

struct BatteryPoint: Identifiable {
    let id = UUID()
    let date: Date
    let level: Double
}

struct Workout: Identifiable, Hashable {
    var id: Int64
    var label: String
    var startedAt: Double
    var endedAt: Double?
    var deviceId: String
    var note: String

    var durationText: String {
        let end = endedAt ?? Date().timeIntervalSince1970
        let m = Int((end - startedAt) / 60)
        return "\(m) min"
    }
    var startedDate: Date { Date(timeIntervalSince1970: startedAt) }
}

enum ChartRange: String, CaseIterable, Identifiable {
    case h24 = "24h", d3 = "3d", w1 = "1w", m1 = "1m", m3 = "3m", m6 = "6m", y1 = "1Y", all = "All"
    var id: String { rawValue }

    var seconds: Double? {
        switch self {
        case .h24: return 86_400
        case .d3:  return 3 * 86_400
        case .w1:  return 7 * 86_400
        case .m1:  return 30 * 86_400
        case .m3:  return 90 * 86_400
        case .m6:  return 180 * 86_400
        case .y1:  return 365 * 86_400
        case .all: return nil
        }
    }
    // Aggregation bucket size (seconds) for the chart.
    var bucket: Double {
        switch self {
        case .h24: return 300
        case .d3:  return 1_800
        case .w1:  return 3_600
        case .m1:  return 6 * 3_600
        case .m3:  return 24 * 3_600
        case .m6:  return 24 * 3_600
        case .y1:  return 7 * 24 * 3_600
        case .all: return 7 * 24 * 3_600
        }
    }
}

extension Color {
    static func battery(_ v: Int) -> Color {
        v < 15 ? .red : (v < 50 ? .yellow : .green)
    }
    static func resting(_ v: Int) -> Color {
        (v < 40 || v > 75) ? .red : (v <= 60 ? .green : .yellow)
    }
}
