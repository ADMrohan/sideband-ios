import SwiftUI
import CoreBluetooth

struct ConnectionView: View {
    @EnvironmentObject var band: BandManager
    @State private var profiles: [DeviceProfile] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                Text("Connection").font(.title3.weight(.semibold))

                SectionCard(title: "Current") {
                    HStack {
                        Text(currentName).foregroundColor(.white)
                        Spacer()
                        if band.connected {
                            HStack(spacing: 5) {
                                Circle().fill(.green).frame(width: 8, height: 8)
                                Text("connected").font(.caption).foregroundColor(.green)
                            }
                        } else {
                            Text("disconnected").font(.caption).foregroundColor(.gray)
                        }
                    }
                    if band.connected {
                        Button("Disconnect") { band.disconnect() }
                            .font(.subheadline).foregroundColor(.blue).padding(.top, 4)
                    }
                }

                if !savedOthers.isEmpty {
                    Text("Saved devices").font(.footnote).foregroundColor(.gray)
                    ForEach(savedOthers) { d in
                        row(d.name, action: "switch") { band.connectSaved(id: d.id); reload() }
                    }
                }

                if !newlyDiscovered.isEmpty {
                    Text("Found nearby").font(.footnote).foregroundColor(.gray)
                    ForEach(newlyDiscovered, id: \.identifier) { p in
                        row(p.name ?? "Heart-rate band", action: "connect") { band.connect(p) }
                    }
                }

                Button {
                    band.scanning ? band.stopScan() : band.scan()
                } label: {
                    Label(band.scanning ? "Stop scanning" : "Scan for devices",
                          systemImage: band.scanning ? "stop.circle" : "arrow.clockwise")
                        .frame(maxWidth: .infinity)
                }
                .padding(.vertical, 12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.blue.opacity(0.6)))
                .foregroundColor(.blue)
                .padding(.top, 4)

                Text("Profiles stay saved after you disconnect, so switching back doesn't re-pair. iOS identifies bands by a per-app ID, not a MAC address.")
                    .font(.caption).foregroundColor(.gray).padding(.top, 4)
                Spacer(minLength: 20)
            }
            .padding(18)
        }
        .onAppear { reload() }
    }

    private var currentName: String {
        band.activeDeviceName.isEmpty ? (profiles.first(where: { $0.id == band.activeDeviceId })?.name ?? "No band") : band.activeDeviceName
    }
    private var savedOthers: [DeviceProfile] { profiles.filter { $0.id != band.activeDeviceId } }
    private var newlyDiscovered: [CBPeripheral] {
        band.discovered.filter { p in !profiles.contains(where: { $0.id == p.identifier.uuidString }) }
    }

    private func row(_ name: String, action: String, tap: @escaping () -> Void) -> some View {
        HStack {
            Text(name).foregroundColor(.white)
            Spacer()
            Button(action, action: tap).font(.subheadline).foregroundColor(.blue)
        }
        .padding(12).background(Color(white: 0.07)).cornerRadius(12)
    }

    private func reload() { profiles = Database.shared.listDevices() }
}
