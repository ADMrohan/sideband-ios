import SwiftUI

struct ExportView: View {
    @EnvironmentObject var band: BandManager
    @State private var profiles: [DeviceProfile] = []
    @State private var deviceId: String? = nil
    @State private var interval: Interval = .all
    @State private var from = Date().addingTimeInterval(-7 * 86_400)
    @State private var to = Date()
    @State private var exportURL: URL? = nil

    enum Interval: String, CaseIterable, Identifiable {
        case all = "All time", d7 = "Last 7d", d30 = "Last 30d", custom = "Custom"
        var id: String { rawValue }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Export").font(.title3.weight(.semibold))
                Text("CSV to the iOS share sheet").font(.footnote).foregroundColor(.gray)

                SectionCard(title: "Device") {
                    Picker("Device", selection: $deviceId) {
                        Text("Active band").tag(String?.none)
                        ForEach(profiles) { d in Text(d.name).tag(String?.some(d.id)) }
                    }
                    .pickerStyle(.menu).tint(.blue)
                }

                SectionCard(title: "Range") {
                    HStack(spacing: 8) {
                        ForEach(Interval.allCases) { iv in
                            Text(iv.rawValue)
                                .font(.footnote)
                                .foregroundColor(interval == iv ? .white : .gray)
                                .padding(.horizontal, 12).padding(.vertical, 6)
                                .background(interval == iv ? Color.blue.opacity(0.25) : Color.clear)
                                .overlay(Capsule().stroke(interval == iv ? Color.blue : Color.gray.opacity(0.4)))
                                .clipShape(Capsule())
                                .onTapGesture { interval = iv }
                        }
                    }
                    if interval == .custom {
                        VStack {
                            DatePicker("From", selection: $from, displayedComponents: .date)
                            DatePicker("To", selection: $to, displayedComponents: .date)
                        }.padding(.top, 8).tint(.blue)
                    }
                }

                Button {
                    exportURL = makeCSV()
                } label: {
                    Label("Generate CSV", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .padding(.vertical, 12)
                .overlay(RoundedRectangle(cornerRadius: 12).stroke(Color.blue.opacity(0.6)))
                .foregroundColor(.blue)

                if let url = exportURL {
                    ShareLink(item: url) {
                        Label("Share \(url.lastPathComponent)", systemImage: "paperplane")
                            .frame(maxWidth: .infinity)
                    }
                    .padding(.vertical, 12)
                    .background(Color.blue).foregroundColor(.white).cornerRadius(12)
                }
                Spacer(minLength: 20)
            }
            .padding(18)
        }
        .onAppear { profiles = Database.shared.listDevices() }
    }

    private func makeCSV() -> URL? {
        let dev = deviceId ?? band.activeDeviceId
        var f: Double? = nil
        var t: Double? = nil
        switch interval {
        case .all: break
        case .d7: f = Date().timeIntervalSince1970 - 7 * 86_400
        case .d30: f = Date().timeIntervalSince1970 - 30 * 86_400
        case .custom: f = from.timeIntervalSince1970; t = to.timeIntervalSince1970
        }
        return Database.shared.exportCSV(deviceId: dev, from: f, to: t)
    }
}
