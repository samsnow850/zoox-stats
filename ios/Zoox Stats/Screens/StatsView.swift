import SwiftUI

struct StatsView: View {
    private enum Page: String, CaseIterable {
        case summary = "Summary", patterns = "Patterns", places = "Places", records = "Records"
    }
    private struct Scope: Hashable {
        let version: Int
        let period: RidePeriod
    }

    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router
    @State private var page: Page = .summary
    @State private var data: StatsSnapshot?
    @State private var loaded: Scope?

    var body: some View {
        let scope = Scope(version: store.version, period: router.period)
        VStack(spacing: 0) {
            if store.rides.isEmpty {
                EmptyStateView(symbol: "chart.bar", title: "No stats yet", message: "Once your rides are synced, charts and records show up here.")
            } else {
                RidePeriodPicker().padding(.horizontal, 16).padding(.top, 12)
                PillSegments(selection: $page, options: Page.allCases.map { .init(value: $0, title: $0.rawValue) }, compact: true)
                    .padding(.horizontal, 16).padding(.vertical, 12)
                if let data, loaded == scope, data.rides.isEmpty {
                    EmptyPeriodView()
                } else if let data, loaded == scope {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 24) {
                            switch page {
                            case .summary: StatsSummary(data: data)
                            case .patterns: StatsPatterns(data: data)
                            case .places: StatsPlaces(data: data)
                            case .records: StatsRecords(data: data)
                            }
                        }
                        .padding(.horizontal, 20).padding(.top, 8).padding(.bottom, 36)
                        .frame(maxWidth: 640)
                        .frame(maxWidth: .infinity)
                    }
                    .environment(\.countSection, page.rawValue)
                    .id(page)
                } else {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                }
            }
        }
        .zooxPage("Stats")
        .chartInspector()
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { SyncButton() }
        }
        .accountMenuToolbar()
        .task(id: scope) {
            guard loaded != scope || data == nil else { return }
            data = nil
            let result = await StatsSnapshot.make(store.rides, period: scope.period)
            guard !Task.isCancelled else { return }
            data = result
            loaded = scope
        }
    }
}

private struct StatsSummary: View {
    let data: StatsSnapshot
    @Environment(Router.self) private var router

    var body: some View {
        let s = data.stats
        ZooxSection(title: "Ride summary") {
            StatLink("Trips", value: Fmt.int(s.rideCount), route: .trips(title: s.periodLabel, ids: data.rides.map(\.id)))
            if let miles = s.avgMiles {
                ZooxLine(label: "Distance", note: "\(Fmt.miles(miles)) per ride", value: estimate(s.estimatedMilesRides, Fmt.miles(s.totalMiles)))
            }
            if let minutes = s.avgMinutes {
                ZooxLine(label: "Time riding", note: "\(Fmt.duration(minutes)) per ride", value: estimate(s.estimatedMinutesRides, Fmt.duration(s.totalMinutes)))
            }
            if let wait = s.averageWait {
                ZooxLine(label: "Average wait", note: "Based on \(Fmt.rides(s.waitCount))", value: Fmt.wait(wait))
            }
            if data.period.range != nil {
                ZooxLine(label: "Active days", value: Fmt.int(data.home.activeDays))
            } else if let first = s.firstRide, let last = s.lastRide, s.rideCount > 1 {
                let weeks = max(1, last.timeIntervalSince(first) / (7 * 86_400))
                ZooxLine(label: "Rides per week", value: Fmt.fixed(Double(s.rideCount) / weeks, 1))
            }
            if s.estimatedMinutesRides + s.estimatedMilesRides > 0 {
                Text("≈ includes estimates for missing distances or durations.").font(.zooxSmall).foregroundStyle(Palette.zooxDim)
            }
        }
        ZooxSection(title: "Ride pricing") {
            if let paid = s.totalSpendCents {
                ZooxLine(label: s.spendKnownRides == s.rideCount ? "You paid" : "Recorded payments", value: Fmt.money(paid))
            }
            if s.freeRides > 0 {
                ZooxLine(label: "Estimated savings", note: "\(Fmt.int(s.freeRides)) free \(s.freeRides == 1 ? "ride" : "rides")" + (s.freeEstimates < s.freeRides ? " · \(s.freeEstimates) estimated" : ""),
                         value: s.freeEstimates > 0 ? Fmt.money(s.freeValueCents) : "–")
            }
            if let total = s.totalValueCents, s.estimatedValueCents != nil {
                HStack(spacing: 4) {
                    ZooxLine(label: "Estimated ride value", value: Fmt.money(total))
                    FareInfoButton(topic: .total(s), label: "About this total")
                }
            } else if s.totalSpendCents == nil {
                Text("No recorded fares").font(.zooxSmall)
            }
            DisclosureGroup("Money by month") {
                MonthlyFares(months: data.months)
            }.font(.zooxBody)
        }
        if s.year == nil {
            let table = Selectors.yearTable(data.rides)
            if table.count > 1 {
                ZooxSection(title: "By year") {
                    ForEach(table) { row in
                        StatLink(String(row.year), note: [Fmt.miles(row.miles), Fmt.duration(row.minutes), row.total].compactMap { $0 }.joined(separator: " · "),
                                 value: Fmt.rides(row.rides), route: .trips(title: String(row.year), ids: row.rideList.map(\.id)))
                    }
                }
            }
        }
        DisclosureGroup("Cost and carbon") {
            ImpactPanel(miles: s.totalMiles, rides: s.rideCount, spentCents: s.totalSpendCents, freeRides: s.freeEstimates, freeValueCents: s.freeValueCents)
        }.font(.zooxBody)
        ZooxRule()
        if data.period.range == nil {
            Button { router.wrapped = WrappedRequest(year: s.year) } label: {
                HStack {
                    Text("\(s.periodLabel) Wrapped").font(.zooxBody)
                    Spacer()
                    ZooxChevron()
                }.contentShape(.rect)
            }.buttonStyle(.plain)
        }
        StatLink("Export rides", note: "All time", route: .export)
    }

    private func estimate(_ count: Int, _ value: String) -> String { count > 0 ? "≈ " + value : value }
}

private struct MonthlyFares: View {
    let months: [Selectors.MonthSection]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Savings estimate what free rides would have cost. Totals exclude unknown fares.")
                .font(.zooxSmall).foregroundStyle(Palette.zooxDim)
            ForEach(months) { month in
                let fares = MonthlyFare(month.rides)
                ZooxRule()
                StatLink(month.title, note: fares.label, value: Fmt.rides(month.rides.count),
                         route: .trips(title: month.title, ids: month.rides.map(\.id)))
            }
        }.padding(.vertical, 12)
    }
}

private struct StatsRecords: View {
    let data: StatsSnapshot

    var body: some View {
        let s = data.stats
        ZooxSection(title: "Personal records") {
            if let first = s.firstRide, let ride = data.rides.first(where: { Stats.rideDate($0) == first }) {
                StatLink("First ride", value: Fmt.dateMedium(Stats.localDay(ride)), route: .ride(ride.id))
            }
            if let longest = s.longestByMiles {
                StatLink("Longest ride", note: "\(longest.from) → \(longest.to)", value: Fmt.miles(longest.miles), route: .ride(longest.id))
            }
            if let longest = s.longestByMinutes {
                StatLink("Longest by time", note: "\(longest.from) → \(longest.to)", value: Fmt.duration(longest.minutes), route: .ride(longest.id))
            }
            if let wait = s.longestWait {
                StatLink("Longest wait", value: Fmt.wait(wait.minutes), route: .ride(wait.id))
            }
            if let day = s.busiestDay {
                StatLink("Busiest day", note: Fmt.day(day.date) + ", " + day.date.prefix(4), value: Fmt.rides(day.count),
                         route: days([day.date], title: Fmt.day(day.date)))
            }
            if s.longestStreakDays > 1 {
                StatLink("Longest streak", value: "\(s.longestStreakDays) days", route: days(s.longestStreakDates, title: "Longest streak"))
            }
        }
        if let p = s.personality {
            ZooxSection(title: p.title) { Text(p.blurb).font(.zooxBody).foregroundStyle(Palette.zooxDim) }
        }
        if data.period == .allTime { MilestonePanel() }
    }

    private func days(_ dates: Set<String>, title: String) -> Route {
        let matches = data.rides.filter { ride in Stats.localDay(ride).map { dates.contains(Stats.dayKey($0)) } ?? false }
        return .trips(title: title, ids: matches.map(\.id))
    }
}

private struct StatsPlaces: View {
    let data: StatsSnapshot
    @Environment(Router.self) private var router

    var body: some View {
        let s = data.stats
        let cities = data.home.cities
        let routes = s.topRoutes.filter { $0.count > 1 }
        let zone = ZooxZone.share(data.rides)
        ZooxSection(title: "Places visited") {
            ZooxLine(label: "Pickup and drop-off spots", value: Fmt.int(s.uniquePlaces))
            if zone.known > 0 {
                ZooxLine(label: "Pickups inside a Zoox service area", value: "\(Int((100 * Double(zone.inside) / Double(zone.known)).rounded()))%")
            }
            if !cities.isEmpty {
                let groups = Dictionary(grouping: data.rides) { HomeData.city(of: $0)?.id }
                let points = cities.map { ChartPoint(title: $0.city, ids: groups[$0.id]?.map(\.id) ?? []) }
                DottedCitiesMap(cities: cities, points: points).padding(.trailing, 36)
                Button("Show service areas") {
                    router.mapLayer = .areas
                    router.tab = .map
                }.font(.zooxBody)
                ForEach(cities) { city in
                    StatLink(city.city, note: Fmt.miles(city.miles), value: Fmt.rides(city.rides),
                             route: .trips(title: city.city, ids: groups[city.id]?.map(\.id) ?? []))
                }
            }
        }
        if !routes.isEmpty {
            ZooxSection(title: "Top routes") {
                ForEach(routes, id: \.key) { item in
                    let sample = data.rides.first { RouteKey($0) == item.key }
                    let city = cities.count > 1 ? sample.flatMap(RideFilters.cityName) : nil
                    StatLink("\(item.from) → \(item.to)", note: city, value: Fmt.rides(item.count), route: .repeated(item.key, period: data.period))
                }
            }
        }
        places("Top pickups", count: \.pickups)
        places("Top destinations", count: \.dropoffs)
        let vehicles = Selectors.aggregateVehicles(data.rides)
        ZooxSection(title: "Vehicles") {
            ForEach(vehicles.prefix(5)) { v in
                let destination: Route = data.period == .allTime ? .vehicle(v.key) :
                    .trips(title: v.label, ids: Selectors.rides(forVehicle: v.key, in: data.rides).map(\.id))
                StatLink(v.label, note: Fmt.miles(v.miles), value: Fmt.rides(v.rides), route: destination)
            }
            StatLink("Your fleet", note: "All time", route: .garage)
        }
        if data.period == .allTime, !data.home.newVehicles.isEmpty {
            DisclosureGroup("New to you") {
                ForEach(data.home.newVehicles, id: \.vehicle.key) { item in
                    StatLink(item.vehicle.name, note: item.city, value: item.vehicle.firstDay.map { Fmt.dateShort($0) } ?? "", route: .vehicle(item.vehicle.key)).padding(.vertical, 10)
                }
            }.font(.zooxBody)
        }
    }

    @ViewBuilder
    private func places(_ title: String, count: KeyPath<Selectors.PlaceAgg, Int>) -> some View {
        let top = data.places.filter { $0[keyPath: count] > 0 }.sorted { $0[keyPath: count] > $1[keyPath: count] }
        if !top.isEmpty {
            ZooxSection(title: title) {
                ForEach(top.prefix(5)) { p in
                    let sample = data.rides.first { $0.id == p.rideIds.first }
                    let city = data.home.cities.count > 1 ? sample.flatMap(RideFilters.cityName) : nil
                    if data.period != .allTime {
                        let list = data.rides.filter { Stats.placeKey(count == \.pickups ? $0.pickup : $0.dropoff) == p.key }
                        StatLink(p.label, note: city, value: Fmt.rides(list.count), route: .trips(title: p.label, ids: list.map(\.id)))
                    } else {
                        StatLink(p.label, note: city, value: Fmt.rides(p[keyPath: count]), route: .place(p.key))
                    }
                }
            }
        }
    }
}
