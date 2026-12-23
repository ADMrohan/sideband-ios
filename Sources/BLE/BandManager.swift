import Foundation
import CoreBluetooth

// Connects to the WHOOP band over BLE and streams the standard Heart Rate
// broadcast (0x2A37) plus battery (0x2A19), writing every sample to the local DB.
final class BandManager: NSObject, ObservableObject {
    @Published var hr: Int = 0
    @Published var battery: Int = -1
    @Published var connected: Bool = false
    @Published var statusText: String = "Starting…"
    @Published var activeWorkoutId: Int?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?

    private let hrService = CBUUID(string: "180D")
    private let hrChar = CBUUID(string: "2A37")
    private let batService = CBUUID(string: "180F")
    private let batChar = CBUUID(string: "2A19")

    override init() {
        super.init()
        central = CBCentralManager(
            delegate: self, queue: nil,
            options: [CBCentralManagerOptionRestoreIdentifierKey: "sideband.central"])
    }

    func startScan() {
        guard central.state == .poweredOn else { return }
        statusText = "Scanning…"
        central.scanForPeripherals(withServices: [hrService], options: nil)
    }

    func startWorkout(label: String) {
        activeWorkoutId = Database.shared.startWorkout(label: label)
    }

    func stopWorkout() {
        if let id = activeWorkoutId { Database.shared.stopWorkout(id: id) }
        activeWorkoutId = nil
    }
}

extension BandManager: CBCentralManagerDelegate, CBPeripheralDelegate {
    func centralManagerDidUpdateState(_ c: CBCentralManager) {
        switch c.state {
        case .poweredOn:
            if let p = peripheral { c.connect(p, options: nil) } else { startScan() }
        case .poweredOff:
            setStatus("Bluetooth off", connected: false)
        default:
            setStatus("Bluetooth unavailable", connected: false)
        }
    }

    func centralManager(_ c: CBCentralManager, willRestoreState dict: [String: Any]) {
        if let ps = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral],
           let p = ps.first {
            peripheral = p
            p.delegate = self
        }
    }

    func centralManager(_ c: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let name = p.name
            ?? (advertisementData[CBAdvertisementDataLocalNameKey] as? String)
            ?? ""
        if name.uppercased().contains("WHOOP") {
            peripheral = p
            p.delegate = self
            c.stopScan()
            c.connect(p, options: nil)
            setStatus("Connecting to \(name)…", connected: false)
        }
    }

    func centralManager(_ c: CBCentralManager, didConnect p: CBPeripheral) {
        setStatus("Connected", connected: true)
        p.discoverServices([hrService, batService])
    }

    func centralManager(_ c: CBCentralManager, didFailToConnect p: CBPeripheral, error: Error?) {
        setStatus("Retrying…", connected: false)
        c.connect(p, options: nil)
    }

    func centralManager(_ c: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        setStatus("Reconnecting…", connected: false)
        c.connect(p, options: nil)   // persistent auto-reconnect
    }

    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for s in p.services ?? [] {
            if s.uuid == hrService { p.discoverCharacteristics([hrChar], for: s) }
            if s.uuid == batService { p.discoverCharacteristics([batChar], for: s) }
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor service: CBService, error: Error?) {
        for ch in service.characteristics ?? [] {
            if ch.uuid == hrChar { p.setNotifyValue(true, for: ch) }
            if ch.uuid == batChar {
                p.setNotifyValue(true, for: ch)
                p.readValue(for: ch)
            }
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor ch: CBCharacteristic, error: Error?) {
        guard let data = ch.value else { return }
        if ch.uuid == hrChar {
            let r = HRParser.parse(data)
            Database.shared.addSample(ts: Date().timeIntervalSince1970,
                                      hr: r.hr, rr: r.rr, workoutId: activeWorkoutId)
            DispatchQueue.main.async { self.hr = r.hr }
        } else if ch.uuid == batChar, let b = data.first {
            DispatchQueue.main.async { self.battery = Int(b) }
        }
    }

    private func setStatus(_ text: String, connected: Bool) {
        DispatchQueue.main.async {
            self.statusText = text
            self.connected = connected
        }
    }
}
