import SwiftUI

struct LiveView: View {
    @EnvironmentObject var band: BandManager
    @State private var range: ChartRange = .h24
    @State private var points: [HRPoint] = []
    private let timer = Timer.publish(every: 15, on: .main, in: .common).autoconnect()

    var body: some View {
        ScrollView {
            VStack(spacing: 0) {
                HStack(spacing: 6) {
                    Circle().fill(band.connected ? Color.green : Color.gray).frame(width: 9, height: 9)
                    Text(band.connected ? "Live" : "Offline")
                        .foregroundColor(band.connected ? .green : .gray)
                }
                .font(.subheadline).padding(.top, 12)

                Text("\(band.hr)")
                    .font(.system(size: 72, weight: .semibold))
                    .foregroundColor(.white)
                Text("bpm").foregroundColor(.gray).padding(.bottom, 16)

                HStack(spacing: 12) {
                    StatTile(value: band.battery >= 0 ? "\(band.battery)%" : "—",
                             label: "Battery",
                             color: band.battery >= 0 ? Color.battery(band.battery) : .gray)
                    StatTile(value: band.resting > 0 ? "\(band.resting)" : "—",
                             label: "Resting",
                             color: band.resting > 0 ? Color.resting(band.resting) : .gray)
                }

                RangeSelector(range: $range).padding(.top, 16)
                HRLineChart(points: points).padding(.top, 8)
                Spacer(minLength: 20)
            }
            .padding(.horizontal, 18)
        }
        .onAppear { reload() }
        .onChange(of: range) { _ in reload() }
        .onReceive(timer) { _ in reload(); band.refreshResting() }
    }

    private func reload() {
        points = Database.shared.history(deviceId: band.activeDeviceId, range: range)
    }
}
