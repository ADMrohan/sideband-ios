import Foundation

struct HRReading {
    let hr: Int
    let rr: [Double]   // milliseconds
}

// Parse the standard BLE Heart Rate Measurement characteristic (0x2A37).
enum HRParser {
    static func parse(_ data: Data) -> HRReading {
        let bytes = [UInt8](data)
        guard let flags = bytes.first else { return HRReading(hr: 0, rr: []) }

        let hr16 = (flags & 0x01) != 0
        let energyPresent = (flags & 0x08) != 0
        let rrPresent = (flags & 0x10) != 0

        var i = 1
        var hr = 0
        if hr16 {
            if bytes.count >= i + 2 {
                hr = Int(bytes[i]) | (Int(bytes[i + 1]) << 8)
                i += 2
            }
        } else if bytes.count > i {
            hr = Int(bytes[i])
            i += 1
        }

        if energyPresent { i += 2 }

        var rr: [Double] = []
        if rrPresent {
            while i + 2 <= bytes.count {
                let raw = Int(bytes[i]) | (Int(bytes[i + 1]) << 8)
                i += 2
                rr.append(Double(raw) / 1024.0 * 1000.0)
            }
        }
        return HRReading(hr: hr, rr: rr)
    }
}
