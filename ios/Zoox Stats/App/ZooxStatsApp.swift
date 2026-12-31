import SwiftUI
import UserNotifications

@main
struct ZooxStatsApp: App {
    @State private var store = RideStore()
    @State private var router = Router()
    @State private var live = LiveRide()
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage(Appearance.key) private var appearance: Appearance = .system

    init() {
        AppFont.register()
        BrandChrome.apply()
        // Clear pending reminders left by earlier builds.
        let center = UNUserNotificationCenter.current()
        center.removeAllPendingNotificationRequests()
        center.removeAllDeliveredNotifications()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(store)
                .environment(router)
                .environment(live)
                .task {
                    live.start(store: store)
                    store.syncIfStale()
                    await store.fillMissingCoordinates()
                }
                .onChange(of: store.connectedAccountIds) { _, ids in
                    live.accountsChanged(ids)
                }
                // Tapping a widget opens the screen its stats come from.
                .onOpenURL { url in
                    guard url.scheme == "zooxstats" else { return }
                    switch url.host().flatMap(WidgetLayout.init) {
                    case .trips: router.tab = .rides
                    case .goal, .dots: router.tab = .overview
                    case .numbers, .chart: router.tab = .stats
                    case nil: break
                    }
                }
                .tint(.primary)
                .preferredColorScheme(appearance.scheme)
        }
        .onChange(of: scenePhase) { _, phase in
            // A permission prompt makes the app inactive for a moment; only leaving it stops the checks.
            if phase == .active { live.setForeground(true) }
            if phase == .background { live.setForeground(false) }
            if phase == .active { store.syncIfStale() }
        }
    }
}

/// Places a screen can push to.
enum Route: Hashable {
    case ride(String)
    case trips(title: String, ids: [String])
    case repeated(RouteKey, period: RidePeriod)
    case place(String)
    case vehicle(String)
    case diagnostics
    case account(String)
    case milestones
    case garage
    case shareWeek
    case export
    case widgets
}

/// Sheets and full-screen covers that any screen can open.
@MainActor
@Observable
final class Router {
    enum TabKey: Hashable { case overview, rides, map, stats, settings }
    var tab: TabKey = .overview
    var period: RidePeriod = .allTime
    /// A map layer another screen wants the Map tab to open on.
    var mapLayer: MapTabView.Mode?
    var showSignIn = false
    var showDemo = false
    var exitDemo = false
    /// The account a sign-in should refresh; nil adds a new account.
    var signInTarget: String?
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
