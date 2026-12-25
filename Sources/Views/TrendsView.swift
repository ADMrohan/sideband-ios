import SwiftUI
import Charts

struct TrendsView: View {
    @EnvironmentObject var band: BandManager
    @State private var baseline: (today: Int, baseline: Int, anomaly: Bool) = (0, 0, false)
    @State private var battery: [BatteryPoint] = []
    @State private var coverage: [Bool] = []
    @State private var heat: [Int] = []

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Text("Trends").font(.title3.weight(.semibold))

                SectionCard(title: "Resting HR baseline (7-day)") {
                    HStack(alignment: .firstTextBaseline, spacing: 10) {
                        Text(baseline.today > 0 ? "\(baseline.today)" : "—")
                            .font(.system(size: 28, weight: .semibold))
                            .foregroundColor(baseline.today > 0 ? Color.resting(baseline.today) : .gray)
                        if baseline.today > 0 {
                            if baseline.anomaly {
                                Text("▲ +\(baseline.today - baseline.baseline) vs baseline \(baseline.baseline)")
                                    .font(.caption).foregroundColor(.yellow)
                            } else {
                                Text("baseline \(baseline.baseline) — normal")
                                    .font(.caption).foregroundColor(.gray)
                            }
                        }
                    }
                }

                SectionCard(title: "Battery history") {
                    if battery.isEmpty {
                        Text("No data yet").font(.footnote).foregroundColor(.gray)
                    } else {
                        Chart(battery) { p in
                            LineMark(x: .value("t", p.date), y: .value("level", p.level))
                                .foregroundStyle(.green)
                        }
                        .chartYScale(domain: 0...100)
                        .chartXAxis { AxisMarks(values: .automatic(desiredCount: 3)) }
                        .frame(height: 90)
                    }
                }

                SectionCard(title: "Capture gaps (last 24h)") {
                    HStack(spacing: 3) {
                        ForEach(Array(coverage.enumerated()), id: \.offset) { _, on in
                            RoundedRectangle(cornerRadius: 2)
                                .fill(on ? Color.green.opacity(0.45) : Color.red.opacity(0.35))
                                .frame(height: 20)
                        }
                    }
                }

                SectionCard(title: "Activity heatmap (last 5 weeks)") {
                    let maxv = max(heat.max() ?? 1, 1)
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 4), count: 7), spacing: 4) {
                        ForEach(Array(heat.enumerated()), id: \.offset) { _, c in
                            RoundedRectangle(cornerRadius: 3)
                                .fill(Color.blue.opacity(0.12 + 0.8 * Double(c) / Double(maxv)))
                                .aspectRatio(1, contentMode: .fit)
                        }
                    }
                }
                Spacer(minLength: 20)
            }
            .padding(18)
        }
        .onAppear { reload() }
    }

    private func reload() {
        let dev = band.activeDeviceId
        baseline = Database.shared.restingBaseline(deviceId: dev)
        battery = Database.shared.batteryHistory(deviceId: dev, range: .w1)
        coverage = Database.shared.hourlyCoverage(deviceId: dev)
        heat = Database.shared.heatmap(deviceId: dev)
    }
}
