import SwiftUI

struct OverviewView: View {
    @Environment(LiveRide.self) private var live
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        content
            .chartInspector()
            .zooxPage("Overview", showsTitle: false)
            .toolbar {
                ToolbarItem(placement: .principal) { HomeWordmark() }
                ToolbarItem(placement: .topBarTrailing) { SyncButton() }
            }
            .accountMenuToolbar()
            .refreshable {
                guard store.isConnected else { return }
                await live.check()
                await store.sync()
            }
    }

    @ViewBuilder private var content: some View {
        if !store.ready {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).screenBackground()
        } else if store.isDemo && store.rides.isEmpty {
            EmptyStateView(symbol: "car", title: "No demo rides left", message: "Sign in again to restore the sample trips.") {
                Button("Sign out of demo") { router.exitDemo = true }.buttonStyle(.pill)
            }
        } else if store.rides.isEmpty {
            ScreenScroll {
                LiveRideBanner()
                if !store.status.isIdle { SyncBanner() }
                EmptyStateView(
                    symbol: "car.side.fill",
                    title: "Your Zoox rides, all in one place",
                    message: "Connect your Zoox account to pull in your ride history. Everything stays on this phone."
                ) {
                    VStack(spacing: 10) {
                        Button("Connect Zoox account") {
                            router.signInTarget = nil
                            router.showSignIn = true
                        }
                            .buttonStyle(.pill)
                        Button("Import a ride file") { router.showImporter = true }
                            .buttonStyle(.pillQuiet)
                        Button("Demo sign-in") { router.showDemo = true }
                            .font(.headline).frame(minHeight: 44)
                    }
                }
                .frame(minHeight: 460)
            }
        } else {
            OverviewList()
        }
    }
}

/// Sync progress or the last sync error, with the matching way out.
struct SyncBanner: View {
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router
    /// When rides are already on screen, a refresh shows only in the toolbar spinner, so the page never jumps.
    var errorsOnly = false

    var body: some View {
        switch store.status {
        case .syncing where errorsOnly:
            EmptyView()
        case let .syncing(fetched, _):
            HStack(spacing: 12) {
                ProgressView()
                Text(fetched > 0 ? "Loading your trips… \(Fmt.int(fetched)) so far" : "Contacting Zoox…")
                    .font(AppFont.zoox(15, relativeTo: .subheadline))
                Spacer()
            }
            .padding(16)
            .cardSurface(radius: 20)
        case let .error(reason, message):
            VStack(spacing: 12) {
                Notice(tone: reason == .blocked ? .warn : .error, text: message)
                if reason == .login {
                    Button("Reconnect Zoox") {
                        router.signInTarget = store.loginNeededId
                        router.showSignIn = true
                    }
                        .buttonStyle(.pill)
                }
                if reason == .blocked {
                    Button("Import a file instead") { router.showImporter = true }
                        .buttonStyle(.pillQuiet)
                }
            }
        case .idle:
            EmptyView()
        }
    }
}

/// "◎ Zoox Stats" in the middle of the bar.
private struct HomeWordmark: View {
    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "mappin.and.ellipse").font(.system(size: 15, weight: .semibold))
            Text("\(Text("Zoox").foregroundStyle(.primary)) \(Text("Stats").foregroundStyle(Palette.zooxDim))")
                .font(AppFont.zoox(20, strong: true, relativeTo: .title3))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

private struct OverviewList: View {
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router
    @State private var metric: HomeSnapshot.Metric = .rides
    @State private var city: String?
    @State private var snapshot: HomeSnapshot?
    @State private var loadedPeriod: RidePeriod?

    private struct Key: Hashable {
        var version: Int
        var city: String?
        var period: RidePeriod
    }

    var body: some View {
        ScreenScroll {
            LiveRideBanner()
            SyncBanner(errorsOnly: true)
            RidePeriodPicker().padding(.bottom, -12)
            if let s = snapshot, loadedPeriod == router.period {
                sections(s)
            } else {
                ProgressView().frame(maxWidth: .infinity, minHeight: 300)
            }
        }
        .task(id: Key(version: store.version, city: city, period: router.period)) {
            let period = router.period
            let built = await HomeData.build(store.rides, city: city, now: Date(), period: period)
            guard !Task.isCancelled else { return }
            if let city, !built.cities.contains(where: { $0.id == city }) {
                self.city = nil
                return
            }
            withAnimation(.snappy) {
                loadedPeriod = period
                snapshot = built
            }
        }
    }

    @ViewBuilder
    private func sections(_ s: HomeSnapshot) -> some View {
        let cityName = city.flatMap { id in s.cities.first { $0.id == id }?.city }

        HomeMetricBlocks(selection: $metric, snapshot: s)
            .cardReveal(0)
        if s.cities.count > 1 || city != nil {
            CityPills(selection: $city, cities: s.cities, total: s.allRides)
                .padding(.top, -10)
                .cardReveal(0)
        }
        if s.rides == 0 {
            EmptyPeriodView()
        } else {
            HeroCard(metric: metric, snapshot: s, cityName: cityName, period: router.period, onCities: openZones)
                .padding(.top, -10)
                .cardReveal(1)
        }
        if let ride = s.latest {
            if router.period == .allTime && city == nil {
                HomeSectionHeader(title: "Latest ride", action: (title: "See all", run: { router.tab = .rides }))
            } else {
                HomeSectionHeader(title: "Latest ride", link: ("See all", .trips(title: router.period.title, ids: s.rideIDs)))
            }
            NavigationLink(value: Route.ride(ride.id)) {
                ZooxTripRow(ride: ride).padding(.horizontal, 4).contentShape(.rect)
            }
            .buttonStyle(.plain)
        }
        if router.period == .allTime { GoalCard().cardReveal(2) }
        if router.period == .allTime, let week = s.week {
            HomeSectionHeader(title: "This week", action: (title: "Weekly recap", run: { router.showRecap = true }))
            WeekSoFarCard(week: week).cardReveal(3)
        }

        VStack(spacing: 6) {
            if !footer.isEmpty {
                Text(footer).font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.faint)
            }
            Text("Independent project · not affiliated with Zoox").font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.faint)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.top, 8)
    }

    private func openZones() {
        Haptic.soft()
        router.mapLayer = .areas
        router.tab = .map
    }

    private var footer: String {
        if store.isDemo { return "Demo account · Fictional trips" }
        var first = ""
        if let source = store.source { first = source == .zoox ? "Synced from Zoox" : "Imported from a file" }
        if let syncedAt = store.syncedAt { first += " · " + syncedAt.formatted(date: .abbreviated, time: .shortened) }
        if !store.isConnected, store.source == .zoox { first += "\nSigned out of Zoox. Reconnect in Settings to refresh." }
        return first
    }
}
