import SwiftUI

@main
struct ZooxStatsApp: App {
    @State private var store = RideStore()
    @State private var router = Router()
    @Environment(\.scenePhase) private var scenePhase

    init() {
        AppFont.register()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
                .tint(Palette.tint)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { store.syncIfStale() }
        }
    }
}

/// Places a screen can push to.
enum Route: Hashable {
    case ride(String)
    case place(String)
    case vehicle(String)
    case diagnostics
}

/// Sheets and full-screen covers that any screen can open.
@MainActor
@Observable
final class Router {
    enum TabKey: Hashable { case overview, rides, map, stats, settings }
    var tab: TabKey = .overview
    var showSignIn = false
    var showRecap = false
    var showImporter = false
    /// The Wrapped story to play: a year, or nil inside for all time.
    var wrapped: WrappedRequest?
    var alert: AlertMessage?
}

struct WrappedRequest: Identifiable {
    var year: Int?
    var id: String { year.map(String.init) ?? "all" }
}

struct AlertMessage: Identifiable {
    var title: String
    var message: String
    var id: String { title + message }
}
