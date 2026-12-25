import SwiftUI

struct RootView: View {
    @EnvironmentObject var band: BandManager
    @State private var tab: Tab = .live
    @State private var menu: MenuScreen? = nil
    @State private var drawerOpen = false

    enum Tab { case live, history, workouts }
    enum MenuScreen: String, CaseIterable, Identifiable {
        case trends = "Trends", connection = "Connection", export = "Export", settings = "Settings"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .trends: return "chart.line.uptrend.xyaxis"
            case .connection: return "antenna.radiowaves.left.and.right"
            case .export: return "square.and.arrow.up"
            case .settings: return "gearshape"
            }
        }
    }

    var body: some View {
        ZStack(alignment: .leading) {
            Color.black.ignoresSafeArea()

            VStack(spacing: 0) {
                header
                Divider().overlay(Color.white.opacity(0.08))
                content
                tabBar
            }

            if drawerOpen {
                Color.black.opacity(0.55).ignoresSafeArea()
                    .onTapGesture { withAnimation(.easeOut(duration: 0.2)) { drawerOpen = false } }
                drawer
                    .transition(.move(edge: .leading))
            }
        }
        .preferredColorScheme(.dark)
    }

    private var header: some View {
        HStack(spacing: 12) {
            Button {
                withAnimation(.easeOut(duration: 0.2)) { drawerOpen = true }
            } label: {
                Image(systemName: "line.3.horizontal").font(.title3).foregroundColor(.white)
            }
            Logo(size: 24)
            Spacer()
        }
        .padding(.horizontal, 18).padding(.vertical, 10)
    }

    @ViewBuilder private var content: some View {
        if let m = menu {
            menuView(m)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            switch tab {
            case .live: LiveView()
            case .history: HistoryView()
            case .workouts: WorkoutsView()
            }
        }
    }

    @ViewBuilder private func menuView(_ m: MenuScreen) -> some View {
        VStack(spacing: 0) {
            HStack {
                Button { menu = nil } label: {
                    HStack(spacing: 4) { Image(systemName: "chevron.left"); Text("Back") }
                        .foregroundColor(.blue)
                }
                Spacer()
            }
            .padding(.horizontal, 18).padding(.vertical, 8)
            switch m {
            case .trends: TrendsView()
            case .connection: ConnectionView()
            case .export: ExportView()
            case .settings: SettingsView()
            }
        }
    }

    private var tabBar: some View {
        HStack {
            tabButton("heart.fill", "Live", .live)
            tabButton("chart.xyaxis.line", "History", .history)
            tabButton("figure.run", "Workouts", .workouts)
        }
        .padding(.top, 8)
        .background(Color(white: 0.04))
        .overlay(Divider().overlay(Color.white.opacity(0.08)), alignment: .top)
    }

    private func tabButton(_ icon: String, _ label: String, _ t: Tab) -> some View {
        let active = (menu == nil && tab == t)
        return Button {
            menu = nil; tab = t
        } label: {
            VStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 20))
                Text(label).font(.caption2)
            }
            .foregroundColor(active ? .blue : Color(white: 0.45))
            .frame(maxWidth: .infinity)
            .padding(.bottom, 12)
        }
    }

    private var drawer: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 10) {
                Logo(size: 24)
                Text("Sideband").font(.title3.weight(.semibold))
            }
            .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 14)
            Divider().overlay(Color.white.opacity(0.1))
            ForEach(MenuScreen.allCases) { item in
                Button {
                    menu = item
                    withAnimation(.easeOut(duration: 0.2)) { drawerOpen = false }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: item.icon).frame(width: 22)
                        Text(item.rawValue)
                        Spacer()
                    }
                    .foregroundColor(menu == item ? .blue : Color(white: 0.9))
                    .padding(.horizontal, 20).padding(.vertical, 14)
                }
            }
            Spacer()
        }
        .frame(width: 260)
        .frame(maxHeight: .infinity, alignment: .top)
        .background(Color(white: 0.08).ignoresSafeArea())
    }
}
