import Foundation

// Parses the standard BLE Heart Rate Measurement characteristic (0x2A37).
enum HRParser {
    struct Reading {
        let hr: Int
        let rr: [Double]   // RR intervals in milliseconds
    }

    static func parse(_ data: Data) -> Reading? {
        guard data.count >= 2 else { return nil }
        let bytes = [UInt8](data)
        let flags = bytes[0]
        let hr16 = (flags & 0x01) != 0
        let rrPresent = (flags & 0x10) != 0
        var idx = 1
        let hr: Int
        if hr16 {
            guard bytes.count >= idx + 2 else { return nil }
            hr = Int(bytes[idx]) | (Int(bytes[idx + 1]) << 8)
            idx += 2
        } else {
            hr = Int(bytes[idx])
            idx += 1
        }
        var rr: [Double] = []
        if rrPresent {
            while idx + 1 < bytes.count {
                let raw = Int(bytes[idx]) | (Int(bytes[idx + 1]) << 8)
                rr.append(Double(raw) / 1024.0 * 1000.0) // 1/1024s -> ms
                idx += 2
            }
        }
        return Reading(hr: hr, rr: rr)
    }
}
