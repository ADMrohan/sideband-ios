import Foundation
import CoreBluetooth
import UserNotifications

final class BandManager: NSObject, ObservableObject {
    @Published var hr: Int = 0
    @Published var battery: Int = -1
    @Published var resting: Int = 0
    @Published var connected: Bool = false
    @Published var scanning: Bool = false
    @Published var discovered: [CBPeripheral] = []
    @Published var activeDeviceId: String?
    @Published var activeDeviceName: String = ""
    @Published var currentWorkoutId: Int64?
    @Published var currentWorkoutLabel: String?

    private var central: CBCentralManager!
    private var peripheral: CBPeripheral?
    private var lowBatteryNotified = false

    private let hrService = CBUUID(string: "180D")
    private let hrChar = CBUUID(string: "2A37")
    private let batteryService = CBUUID(string: "180F")
    private let batteryChar = CBUUID(string: "2A19")

    // Settings
    private var lowBattAlerts: Bool { (UserDefaults.standard.object(forKey: "lowBattAlerts") as? Bool) ?? true }
    private var lowBattThreshold: Int { UserDefaults.standard.object(forKey: "lowBattThreshold") as? Int ?? 15 }

    override init() {
        super.init()
        activeDeviceId = UserDefaults.standard.string(forKey: "activeDeviceId")
        central = CBCentralManager(delegate: self, queue: nil,
            options: [CBCentralManagerOptionRestoreIdentifierKey: "sideband.central"])
        refreshResting()
    }

    // MARK: - Public

    func scan() {
        guard central.state == .poweredOn else { return }
        discovered.removeAll()
        // A band already connected to iOS does NOT advertise, so it never shows up
        // in a scan. Pull those directly first.
        let already = central.retrieveConnectedPeripherals(withServices: [hrService])
        for p in already { discovered.append(p) }
        // If exactly one HR band is already connected and we're not attached, grab it.
        if !connected, already.count == 1 {
            connect(already[0])
            return
        }
        scanning = true
        central.scanForPeripherals(withServices: [hrService], options: nil)
    }

    func stopScan() {
        scanning = false
        central.stopScan()
    }

    func connect(_ p: CBPeripheral) {
        stopScan()
        peripheral = p
        p.delegate = self
        central.connect(p, options: nil)
    }

    func connectSaved(id: String) {
        guard let uuid = UUID(uuidString: id) else { return }
        let known = central.retrievePeripherals(withIdentifiers: [uuid])
        if let p = known.first {
            activeDeviceId = id
            UserDefaults.standard.set(id, forKey: "activeDeviceId")
            connect(p)
        }
    }

    func disconnect() {
        if let p = peripheral { central.cancelPeripheralConnection(p) }
        connected = false
    }

    func startWorkout(label: String) {
        guard let dev = activeDeviceId else { return }
        let id = Database.shared.startWorkout(label: label, deviceId: dev)
        currentWorkoutId = id
        currentWorkoutLabel = label
    }

    func stopWorkout() {
        if let id = currentWorkoutId { Database.shared.stopWorkout(id: id) }
        currentWorkoutId = nil
        currentWorkoutLabel = nil
    }

    func refreshResting() {
        resting = Database.shared.restingHR(deviceId: activeDeviceId)
    }

    // MARK: - Internal

    private func handleReading(_ r: HRParser.Reading) {
        guard let dev = activeDeviceId else { return }
        DispatchQueue.main.async { self.hr = r.hr }
        let ts = Date().timeIntervalSince1970
        if r.rr.isEmpty {
            Database.shared.addSample(ts: ts, hr: r.hr, rr: nil, deviceId: dev, workoutId: currentWorkoutId)
        } else {
            // Store EVERY R-R interval in the packet (not just the first), so the
            // overnight coverage test is trustworthy and multi-RR packets are visible.
            for rr in r.rr {
                Database.shared.addSample(ts: ts, hr: r.hr, rr: rr, deviceId: dev, workoutId: currentWorkoutId)
            }
        }
    }

    private func handleBattery(_ level: Int) {
        guard let dev = activeDeviceId else { return }
        DispatchQueue.main.async { self.battery = level }
        Database.shared.addBattery(ts: Date().timeIntervalSince1970, level: level, deviceId: dev)
        if level >= 20 { lowBatteryNotified = false }
        if level < lowBattThreshold, lowBattAlerts, !lowBatteryNotified {
            lowBatteryNotified = true
            notifyLowBattery(level)
        }
    }

    private func notifyLowBattery(_ level: Int) {
        let c = UNMutableNotificationContent()
        c.title = "Band battery low"
        c.body = "\(activeDeviceName.isEmpty ? "Your band" : activeDeviceName) is at \(level)%. Charge it soon."
        c.sound = .default
        let req = UNNotificationRequest(identifier: "lowbatt", content: c, trigger: nil)
        UNUserNotificationCenter.current().add(req)
    }

    private func saveProfile(_ p: CBPeripheral) {
        let id = p.identifier.uuidString
        let name = p.name ?? "Heart-rate band"
        Database.shared.upsertDevice(id: id, name: name)
        activeDeviceId = id
        activeDeviceName = name
        UserDefaults.standard.set(id, forKey: "activeDeviceId")
    }
}

// MARK: - CBCentralManagerDelegate

extension BandManager: CBCentralManagerDelegate {
    func centralManagerDidUpdateState(_ cm: CBCentralManager) {
        guard cm.state == .poweredOn else { return }
        // Prefer a band already connected to iOS (a scan can't see those). Match the
        // saved profile if present, otherwise take the only HR band that's connected.
        let already = cm.retrieveConnectedPeripherals(withServices: [hrService])
        if let p = already.first(where: { $0.identifier.uuidString == activeDeviceId }) ?? already.first {
            connect(p)
        } else if let id = activeDeviceId, peripheral == nil {
            connectSaved(id: id)
        }
    }

    func centralManager(_ cm: CBCentralManager, willRestoreState dict: [String: Any]) {
        if let ps = dict[CBCentralManagerRestoredStatePeripheralsKey] as? [CBPeripheral], let p = ps.first {
            peripheral = p
            p.delegate = self
        }
    }

    func centralManager(_ cm: CBCentralManager, didDiscover p: CBPeripheral,
                        advertisementData: [String: Any], rssi: NSNumber) {
        if !discovered.contains(where: { $0.identifier == p.identifier }) {
            DispatchQueue.main.async { self.discovered.append(p) }
        }
    }

    func centralManager(_ cm: CBCentralManager, didConnect p: CBPeripheral) {
        DispatchQueue.main.async { self.connected = true }
        saveProfile(p)
        p.discoverServices([hrService, batteryService])
    }

    func centralManager(_ cm: CBCentralManager, didDisconnectPeripheral p: CBPeripheral, error: Error?) {
        DispatchQueue.main.async { self.connected = false }
        // Try to reconnect to the saved band.
        if let id = activeDeviceId { connectSaved(id: id) }
    }
}

// MARK: - CBPeripheralDelegate

extension BandManager: CBPeripheralDelegate {
    func peripheral(_ p: CBPeripheral, didDiscoverServices error: Error?) {
        for s in p.services ?? [] {
            if s.uuid == hrService { p.discoverCharacteristics([hrChar], for: s) }
            if s.uuid == batteryService { p.discoverCharacteristics([batteryChar], for: s) }
        }
    }

    func peripheral(_ p: CBPeripheral, didDiscoverCharacteristicsFor s: CBService, error: Error?) {
        for c in s.characteristics ?? [] {
            if c.uuid == hrChar { p.setNotifyValue(true, for: c) }
            if c.uuid == batteryChar { p.setNotifyValue(true, for: c); p.readValue(for: c) }
        }
    }

    func peripheral(_ p: CBPeripheral, didUpdateValueFor c: CBCharacteristic, error: Error?) {
        guard let data = c.value else { return }
        if c.uuid == hrChar, let r = HRParser.parse(data) {
            handleReading(r)
        } else if c.uuid == batteryChar, let b = data.first {
            handleBattery(Int(b))
        }
    }
}
