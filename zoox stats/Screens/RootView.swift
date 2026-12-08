import SwiftUI
import UniformTypeIdentifiers

struct RootView: View {
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("Overview", systemImage: "house", value: .overview) {
                NavigationStack { OverviewView().withRoutes() }
            }
            Tab("Rides", systemImage: "list.bullet", value: .rides) {
                NavigationStack { RidesView().withRoutes() }
            }
            Tab("Map", systemImage: "map", value: .map) {
                NavigationStack { MapTabView().withRoutes() }
            }
            Tab("Stats", systemImage: "chart.bar", value: .stats) {
                NavigationStack { StatsView().withRoutes() }
            }
            Tab("Settings", systemImage: "gearshape", value: Router.TabKey.settings) {
                NavigationStack { SettingsView().withRoutes() }
            }
        }
        .sheet(isPresented: $router.showSignIn) { SignInView() }
        .sheet(isPresented: $router.showRecap) {
            NavigationStack { RecapView().withRoutes() }
        }
        .fullScreenCover(item: $router.wrapped) { request in
            WrappedView(year: request.year)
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
            router.alert = AlertMessage(title: "Import complete", message: "\(Fmt.int(count)) rides imported.")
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
            case let .ride(id): RideDetailView(id: id)
            case let .place(key): PlaceDetailView(key: key)
            case let .vehicle(key): VehicleDetailView(key: key)
            case .diagnostics: DiagnosticsView()
            }
        }
    }
}
