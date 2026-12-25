import SwiftUI

struct HistoryView: View {
    @EnvironmentObject var band: BandManager
    @State private var range: ChartRange = .w1
    @State private var points: [HRPoint] = []
    @State private var stats: (avg: Int, max: Int) = (0, 0)

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                Text("History").font(.title3.weight(.semibold)).padding(.top, 10)
                Text("Heart rate over time").font(.footnote).foregroundColor(.gray)

                RangeSelector(range: $range).padding(.top, 14)
                HRLineChart(points: points, height: 220).padding(.top, 8)

                HStack(spacing: 12) {
                    StatTile(value: stats.avg > 0 ? "\(stats.avg)" : "—", label: "Avg bpm", color: Color(white: 0.85))
                    StatTile(value: stats.max > 0 ? "\(stats.max)" : "—", label: "Max", color: Color(white: 0.85))
                }
                .padding(.top, 14)
                Spacer(minLength: 20)
            }
            .padding(.horizontal, 18)
        }
        .onAppear { reload() }
        .onChange(of: range) { _ in reload() }
    }

    private func reload() {
        points = Database.shared.history(deviceId: band.activeDeviceId, range: range)
        stats = Database.shared.avgMax(deviceId: band.activeDeviceId, range: range)
    }
}
