import SwiftUI

struct StatsView: View {
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router
    @State private var year: Int?

    var body: some View {
        Group {
            if store.rides.isEmpty {
                EmptyStateView(symbol: "chart.bar", title: "No stats yet", message: "Once your rides are synced, charts and records show up here.")
            } else {
                content
            }
        }
        .navigationTitle("Stats")
        .toolbar { ToolbarItem(placement: .topBarTrailing) { SyncButton() } }
    }

    private var content: some View {
        let rides = store.rides
        let years = Stats.availableYears(rides)
        let scoped = year == nil ? rides : rides.filter { Stats.year(of: $0) == year }
        let s = Stats.compute(rides, year: year)
        let places = Selectors.aggregatePlaces(scoped)
        let topPickups = Array(places.filter { $0.pickups > 0 }.sorted { $0.pickups > $1.pickups }.prefix(5))
        let topDropoffs = Array(places.filter { $0.dropoffs > 0 }.sorted { $0.dropoffs > $1.dropoffs }.prefix(5))
        let vehicles = Array(Selectors.aggregateVehicles(scoped).prefix(5))
        let buckets = Selectors.distanceBuckets(scoped)
        let table = Selectors.yearTable(rides)
        let hourLabels = s.byHour.indices.map { $0 % 6 == 0 ? Fmt.hour($0).replacingOccurrences(of: " ", with: "") : "" }
        let repeatRoutes = s.topRoutes.filter { $0.count >= 2 }

        return List {
            if !years.isEmpty {
                Section { YearPills(selection: $year, years: years, allLabel: "All time") }
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
            }

            Section {
                TileGrid {
                    StatTile(symbol: "car.fill", tint: Palette.tint, label: "Rides", value: Fmt.int(s.rideCount), caption: s.avgMiles.map { "\(Fmt.fixed($0, 1)) mi on average" })
                    StatTile(symbol: "speedometer", tint: .blue, label: "Distance", value: s.totalMiles >= 100 ? Fmt.int(s.totalMiles) : Fmt.fixed(s.totalMiles, 1), caption: "miles")
                    StatTile(symbol: "clock.fill", tint: .orange, label: "Time", value: s.totalMinutes > 0 ? Fmt.fixed(s.totalMinutes / 60, s.totalMinutes >= 600 ? 0 : 1) : "–", caption: "hours riding")
                    StatTile(
                        symbol: "creditcard.fill", tint: .green, label: "Spent",
                        value: s.totalSpendCents.map { Fmt.money($0) } ?? "–",
                        caption: s.totalSpendCents.flatMap { c in s.spendKnownRides > 0 ? "\(Fmt.money(Double(c) / Double(s.spendKnownRides))) per ride" : nil }
                    )
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            if s.byMonth.contains(where: { $0 > 0 }) {
                Section {
                    BarChartView(values: s.byMonth, labels: Fmt.monthsShort, color: Palette.tint, highlight: s.peakMonth)
                } header: { Text("Rides by month") } footer: {
                    if let m = s.peakMonth { Text("\(Fmt.months[m]) was the busiest, with \(s.byMonth[m]) rides.") }
                }
            }

            if let h = s.peakHour {
                Section {
                    BarChartView(values: s.byHour, labels: hourLabels, color: .blue, highlight: h)
                } header: { Text("Time of day") } footer: {
                    Text("You ride most around \(Fmt.hour(h)). \(s.nightRides) \(s.nightRides == 1 ? "ride" : "rides") started after 9 pm.")
                }
            }

            if let d = s.peakWeekday {
                Section {
                    BarChartView(values: s.byWeekday, labels: Fmt.weekdaysShort, color: .purple, highlight: d)
                } header: { Text("Day of week") } footer: {
                    Text("\(Fmt.weekdays[d])s are your most popular day. \(s.weekendRides) rides were on a weekend.")
                }
            }

            if buckets.contains(where: { $0.count > 0 }) {
                Section("Ride length") {
                    BarChartView(values: buckets.map(\.count), labels: buckets.map(\.label), color: .orange)
                }
            }

            Section("Records") {
                if let b = s.busiestDay {
                    InfoRow(symbol: "flame.fill", tint: .orange, title: "Busiest day", subtitle: Fmt.day(b.date), value: "\(b.count) rides")
                }
                if let l = s.longestByMiles {
                    InfoRow(symbol: "ruler.fill", tint: .blue, title: "Longest ride", subtitle: "\(l.from) → \(l.to)", value: Fmt.miles(l.miles))
                }
                if let l = s.longestByMinutes {
                    InfoRow(symbol: "hourglass", tint: .indigo, title: "Longest by time", subtitle: l.date.map { Fmt.day($0) }, value: Fmt.duration(l.minutes))
                }
                if s.longestStreakDays >= 2 {
                    InfoRow(symbol: "calendar", tint: .green, title: "Longest streak", value: "\(s.longestStreakDays) days")
                }
                if let p = s.personality {
                    InfoRow(symbol: "person.fill", tint: .purple, title: "Rider type", subtitle: p.blurb, value: p.title.replacingOccurrences(of: "The ", with: ""))
                }
            }

            if !topPickups.isEmpty {
                Section("Top pickups") {
                    ForEach(topPickups) { p in
                        NavigationLink(value: Route.place(p.key)) {
                            InfoRow(symbol: "arrow.up.circle.fill", tint: .green, title: p.label, value: "\(p.pickups)")
                        }
                    }
                }
            }

            if !topDropoffs.isEmpty {
                Section("Top destinations") {
                    ForEach(topDropoffs) { p in
                        NavigationLink(value: Route.place(p.key)) {
                            InfoRow(symbol: "arrow.down.circle.fill", tint: .red, title: p.label, value: "\(p.dropoffs)")
                        }
                    }
                }
            }

            if !repeatRoutes.isEmpty {
                Section("Top routes") {
                    ForEach(repeatRoutes, id: \.self) { r in
                        InfoRow(symbol: "arrow.triangle.swap", tint: .mint, title: "\(r.from) → \(r.to)", value: "×\(r.count)", lines: 2)
                    }
                }
            }

            if !vehicles.isEmpty {
                Section("Vehicles") {
                    ForEach(vehicles) { v in
                        NavigationLink(value: Route.vehicle(v.key)) {
                            InfoRow(symbol: "car.fill", tint: .indigo, title: v.label, subtitle: "\(Fmt.miles(v.miles)) ridden", value: "\(v.rides)")
                        }
                    }
                }
            }

            if table.count > 1 {
                Section("By year") {
                    ForEach(table) { y in
                        Button { withAnimation { year = y.year } } label: {
                            InfoRow(
                                symbol: "calendar", tint: .red, title: String(y.year),
                                subtitle: Fmt.miles(y.miles) + (y.minutes > 0 ? " · \(Fmt.duration(y.minutes))" : "") + (y.spendCents.map { " · \(Fmt.money($0))" } ?? ""),
                                value: "\(Fmt.int(y.rides)) rides"
                            )
                            .foregroundStyle(.primary)
                        }
                        .buttonStyle(ChevronRowStyle())
                    }
                }
            }

            Section {
                Button { router.wrapped = WrappedRequest(year: year) } label: {
                    InfoRow(symbol: "sparkles", tint: Palette.tint, title: "\(s.periodLabel) Wrapped", subtitle: "A swipe-through story of your rides")
                        .foregroundStyle(.primary)
                }
                .buttonStyle(ChevronRowStyle())
            } footer: {
                if s.estimatedMilesRides > 0 {
                    Text("\(s.estimatedMilesRides) rides had no distance on record and were estimated from their pickup and drop-off points.")
                }
            }
        }
        .listSectionSpacing(.compact)
    }
}
