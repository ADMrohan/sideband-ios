import SwiftUI
import UserNotifications

@main
struct SidebandApp: App {
    @StateObject private var band = BandManager()

    init() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { _, _ in }
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(band)
                .preferredColorScheme(.dark)
        }
    }
}
