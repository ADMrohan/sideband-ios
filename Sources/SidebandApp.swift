import SwiftUI

@main
struct SidebandApp: App {
    @StateObject private var band = BandManager()

    var body: some Scene {
        WindowGroup {
            RootView().environmentObject(band)
        }
    }
}
