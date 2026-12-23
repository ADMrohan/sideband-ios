import SwiftUI
import Charts

struct HistoryView: View {
    @State private var points: [HRPoint] = []
    @State private var hours: Double = 24

    private let ranges: [(String, Double)] = [
        ("24h", 24), ("3d", 72), ("1w", 168), ("1m", 720), ("3m", 2160)
    ]

    var body: some View {
        NavigationView {
            VStack {
                Picker("Range", selection: $hours) {
                    ForEach(ranges, id: \.1) { r in
                        Text(r.0).tag(r.1)
                    }
                }
                .pickerStyle(.segmented)
                .padding()

                if points.isEmpty {
                    Spacer()
                    Text("No data yet").foregroundStyle(.secondary)
                    Spacer()
                } else {
                    Chart(points) { p in
                        LineMark(x: .value("Time", p.date), y: .value("HR", p.hr))
                            .foregroundStyle(.cyan)
                    }
                    // cap the number of x-axis labels so they don't crowd on wide ranges
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 5))
                    }
                    .padding()
                }
            }
            .navigationTitle("History")
            .onAppear(perform: reload)
            .onChange(of: hours) { _ in reload() }
        }
    }

    private func reload() {
        points = Database.shared.history(sinceHoursAgo: hours)
    }
}
