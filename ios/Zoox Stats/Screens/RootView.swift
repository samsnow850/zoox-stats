import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            NavigationStack { OverviewView().withRoutes() }
                .tabItem { Label("Overview", systemImage: "house.fill") }
                .tag(Router.TabKey.overview)
            NavigationStack { RidesView().withRoutes() }
                .tabItem { Label("Rides", systemImage: "list.bullet.rectangle.fill") }
                .tag(Router.TabKey.rides)
            NavigationStack { MapTabView().withRoutes() }
                .tabItem { Label("Map", systemImage: "map.fill") }
                .tag(Router.TabKey.map)
            NavigationStack { StatsView().withRoutes() }
                .tabItem { Label("Stats", systemImage: "chart.bar.xaxis") }
                .tag(Router.TabKey.stats)
            NavigationStack { SettingsView().withRoutes() }
                .tabItem { Label("Settings", systemImage: "gearshape.fill") }
                .tag(Router.TabKey.settings)
        }
        .sheet(isPresented: $router.showSignIn) {
            SignInView().brandSheetStyle([.large])
        }
        .sheet(isPresented: $router.showRecap) {
            NavigationStack { RecapView().withRoutes() }.brandSheetStyle([.large])
        }
        .fullScreenCover(item: $router.wrapped) { request in
            WrappedView(year: request.year).environment(\.colorScheme, .dark)
        }
        .fileImporter(isPresented: $router.showImporter, allowedContentTypes: [.json, .commaSeparatedText, .plainText, .text]) { result in
            importFile(result)
        }
        .alert(item: $router.alert) { a in
            Alert(title: Text(a.title), message: Text(a.message))
        }
    }

    private func importFile(_ result: Result<URL, Error>) {
        do {
            let url = try result.get()
            let scoped = url.startAccessingSecurityScopedResource()
            defer { if scoped { url.stopAccessingSecurityScopedResource() } }
            let data = try Data(contentsOf: url)
            let text = String(data: data, encoding: .utf8) ?? String(decoding: data, as: UTF8.self)
            let count = try store.importText(text)
            router.alert = AlertMessage(title: "Import complete", message: "\(Fmt.rides(count)) imported.")
        } catch {
            router.alert = AlertMessage(title: "Couldn't import that file", message: error.localizedDescription)
        }
    }
}

extension View {
    /// Adds the shared detail screens to a navigation stack.
    func withRoutes() -> some View {
        navigationDestination(for: Route.self) { route in
            switch route {
            case .live:
                // Only the map and the back button, like Zoox: no title, no bar, no tabs.
                LiveRideView()
                    .navigationTitle("").navigationBarTitleDisplayMode(.inline)
                    .toolbarBackground(.hidden, for: .navigationBar)
                    .hideTopScrollEffect()
                    .toolbar(.hidden, for: .tabBar)
            case let .ride(id): RideDetailView(id: id)
            case let .trips(title, ids): TripGroupView(title: title, ids: Set(ids))
            case let .repeated(key, period): RepeatRouteView(key: key, period: period)
            case let .place(key): PlaceDetailView(key: key)
            case let .vehicle(key): VehicleDetailView(key: key)
            case .diagnostics: DiagnosticsView()
            case let .account(id): AccountDetailView(id: id)
            case .milestones: MilestonesView()
            case .garage: GarageView()
            case .shareWeek: WeekShareView()
            case .export: ExportView()
            case .widgets: WidgetStudioView()
            }
        }
    }
}
