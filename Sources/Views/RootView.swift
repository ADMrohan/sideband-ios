import SwiftUI

struct RootView: View {
    var body: some View {
        TabView {
            LiveView().tabItem { Label("Live", systemImage: "heart.fill") }
            HistoryView().tabItem { Label("History", systemImage: "chart.xyaxis.line") }
            WorkoutsView().tabItem { Label("Workouts", systemImage: "figure.run") }
        }
    }
}
