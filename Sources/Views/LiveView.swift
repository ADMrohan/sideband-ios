import SwiftUI

struct LiveView: View {
    @EnvironmentObject var band: BandManager
    @State private var resting: Int?

    var body: some View {
        NavigationView {
            VStack(spacing: 28) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(band.connected ? Color.green : Color.red)
                        .frame(width: 10, height: 10)
                    Text(band.statusText).foregroundStyle(.secondary)
                }

                VStack(spacing: 0) {
                    Text("\(band.hr)").font(.system(size: 88, weight: .bold))
                    Text("bpm").font(.title3).foregroundStyle(.secondary)
                }

                HStack(spacing: 44) {
                    stat("Battery", band.battery >= 0 ? "\(band.battery)%" : "--")
                    stat("Resting", resting.map { "\($0)" } ?? "--")
                }
                Spacer()
            }
            .padding(.top, 40)
            .padding()
            .navigationTitle("Sideband")
            .onAppear { resting = Database.shared.restingHRToday() }
        }
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(spacing: 4) {
            Text(value).font(.title2).bold()
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
    }
}
