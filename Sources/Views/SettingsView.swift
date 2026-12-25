import SwiftUI

struct SettingsView: View {
    @EnvironmentObject var band: BandManager
    @AppStorage("maxHR") private var maxHR = 190
    @AppStorage("overnightCapture") private var overnight = true
    @AppStorage("lowBattAlerts") private var lowBattAlerts = true
    @AppStorage("lowBattThreshold") private var lowBattThreshold = 15
    @State private var profiles: [DeviceProfile] = []
    @State private var editing: DeviceProfile? = nil
    @State private var newName = ""

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Settings").font(.title3.weight(.semibold)).padding(.bottom, 4)

                SectionCard(title: "Device profiles") {
                    if profiles.isEmpty {
                        Text("No bands saved yet").font(.footnote).foregroundColor(.gray)
                    }
                    ForEach(profiles) { d in
                        HStack {
                            Text(d.name).foregroundColor(.white)
                            Spacer()
                            if d.id == band.activeDeviceId {
                                Text("active").font(.caption).foregroundColor(.green)
                            }
                            Button {
                                editing = d; newName = d.name
                            } label: { Image(systemName: "pencil").foregroundColor(.blue) }
                        }
                        .padding(.vertical, 6)
                    }
                }

                row("Max HR (zones)") {
                    HStack(spacing: 10) {
                        Text("\(maxHR)").foregroundColor(.gray)
                        Stepper("", value: $maxHR, in: 120...220, step: 1)
                            .labelsHidden()
                            .fixedSize()
                    }
                }
                toggleRow("Overnight capture", $overnight)
                toggleRow("Low-battery alert", $lowBattAlerts)
                if lowBattAlerts {
                    row("Alert below") {
                        Stepper("\(lowBattThreshold)%", value: $lowBattThreshold, in: 5...40, step: 5)
                    }
                }

                SectionCard(title: "About") {
                    Text("Sideband 1.1 · captures live HR, battery and resting trends over standard BLE. No login — your data stays on this phone.")
                        .font(.caption).foregroundColor(.gray)
                }
                Spacer(minLength: 20)
            }
            .padding(18)
        }
        .onAppear { profiles = Database.shared.listDevices() }
        .alert("Rename band", isPresented: Binding(get: { editing != nil }, set: { if !$0 { editing = nil } })) {
            TextField("Name", text: $newName)
            Button("Save") {
                if let d = editing { Database.shared.renameDevice(id: d.id, name: newName) }
                profiles = Database.shared.listDevices(); editing = nil
            }
            Button("Cancel", role: .cancel) { editing = nil }
        }
    }

    private func row<Content: View>(_ title: String, @ViewBuilder _ trailing: () -> Content) -> some View {
        HStack {
            Text(title).foregroundColor(.white)
            Spacer()
            trailing()
        }
        .padding(.vertical, 12)
        .overlay(Divider().overlay(Color.white.opacity(0.08)), alignment: .bottom)
    }

    private func toggleRow(_ title: String, _ value: Binding<Bool>) -> some View {
        HStack {
            Text(title).foregroundColor(.white)
            Spacer()
            Toggle("", isOn: value).labelsHidden().tint(.green)
        }
        .padding(.vertical, 8)
        .overlay(Divider().overlay(Color.white.opacity(0.08)), alignment: .bottom)
    }
}
