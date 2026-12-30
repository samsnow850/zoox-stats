import SwiftUI

struct RidesView: View {
    @Environment(RideStore.self) private var store
    @State private var query = ""
    @State private var year: Int?
    @State private var filters = RideFilters()
    @State private var sortKey: Selectors.SortKey = .date
    @State private var descending = true
    @State private var collapsed: Set<String> = []
    @State private var summary: RideSection?

    private struct RideSection: Identifiable {
        var id: String
        var title: String
        var rides: [Ride]
        var stacked = false
    }

    var body: some View {
        let years = Stats.availableYears(store.rides)
        let scope = store.rides.filter { (year == nil || Stats.year(of: $0) == year) && filters.matches($0) }
        let filtered = Selectors.search(scope, query, notes: store.notes)
        let sections = makeSections(filtered)

        List {
            if years.count > 1 {
                Section {
                    YearPills(selection: $year, years: years)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            if filters != RideFilters() {
                Button {
                    filters = RideFilters()
                } label: {
                    HStack {
                        Text(filterTitle).font(.zooxSmall)
                        Spacer()
                        Image(systemName: "xmark.circle.fill")
                    }
                }
                .accessibilityLabel("Clear filters, " + filterTitle)
                .listRowBackground(Color.clear)
            }
            ForEach(sections) { section in
                Section {
                    if !isCollapsed(section) {
                        ForEach(section.rides) { RideRow(ride: $0) }
                    }
                } header: {
                    header(section)
                }
            }
            if !filtered.isEmpty {
                Section {
                    RollingNumberText(metric: .rideHistory, text: Fmt.rides(filtered.count))
                        .font(AppFont.zoox(13.5, relativeTo: .footnote))
                        .foregroundStyle(Palette.faint)
                        .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)
            }
        }
        .overlay {
            if filtered.isEmpty {
                if store.rides.isEmpty {
                    EmptyStateView(symbol: "car.side", title: "No rides yet", message: "Connect your Zoox account on the Overview tab.")
                } else {
                    EmptyStateView(symbol: "magnifyingglass", title: "No matching rides", message: "Try another search or clear your filters.") {
                        Button("Reset search and filters") {
                            query = ""
                            filters = RideFilters()
                            year = nil
                        }
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .listSectionSpacing(.compact)
        .contentMargins(.top, 16, for: .scrollContent)
        .scrollDismissesKeyboard(.immediately)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Places, notes, vehicles or months")
        .textInputAutocapitalization(.never)
        .zooxPage("Trip history")
        .accountMenuToolbar()
        .onChange(of: store.selectedId) { year = nil; filters = RideFilters(); collapsed = [] }
        .onChange(of: years) {
            if let year, !years.contains(year) { self.year = nil }
        }
        .onChange(of: store.nicknames) {
            if let key = filters.place, store.nicknames[key] == nil { filters.place = nil }
        }
        .sheet(item: $summary) { section in
            NavigationStack {
                RideSummaryPage(title: section.title, stats: Stats.compute(section.rides, year: nil),
                                filtered: filters != RideFilters() || !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                                month: section.stacked ? nil : section.rides.first.flatMap(Stats.localDay))
                    .toolbar(.hidden, for: .navigationBar)
            }
            .presentationDetents([.large])
        }
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { filterMenu }
            ToolbarItem(placement: .topBarTrailing) { sortMenu }
            ToolbarItem(placement: .topBarTrailing) { SyncButton() }
        }
    }

    private func makeSections(_ rides: [Ride]) -> [RideSection] {
        if sortKey == .date {
            // Dates keep their month sections; oldest-first reverses both levels.
            let months = Selectors.groupByMonth(rides)
            let ordered = descending ? months : months.reversed().map { m in
                var m = m
                m.rides.reverse()
                return m
            }
            return ordered.map { RideSection(id: $0.id, title: $0.title, rides: $0.rides) }
        }
        // Any other sort is one flat, ranked list.
        let sorted = Selectors.sort(rides, by: sortKey, descending: descending)
        guard !sorted.isEmpty else { return [] }
        let order = (descending ? sortKey.descLabel : sortKey.ascLabel).lowercased()
        return [RideSection(
            id: "sorted",
            title: "By \(sortKey.label.lowercased()), \(order)",
            rides: sorted,
            stacked: true
        )]
    }

    /// Searching always shows matches, and a sorted list has no months to fold.
    private func isCollapsed(_ s: RideSection) -> Bool {
        !s.stacked && query.isEmpty && filters == RideFilters() && collapsed.contains(s.id)
    }

    private func toggle(_ s: RideSection) {
        withAnimation(.snappy(duration: 0.3)) {
            if collapsed.contains(s.id) { collapsed.remove(s.id) } else { collapsed.insert(s.id) }
        }
    }

    private func header(_ s: RideSection) -> some View {
        let canCollapse = !s.stacked && query.isEmpty && filters == RideFilters()
        let title = Text(s.title)
            .font(AppFont.zoox(15.5, strong: true, relativeTo: .subheadline))
            .textCase(nil)
            .foregroundStyle(.primary)
        return HStack(spacing: 0) {
            if canCollapse {
                Button { toggle(s) } label: {
                    HStack(spacing: 8) {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 11, weight: .bold))
                            .rotationEffect(.degrees(isCollapsed(s) ? 0 : 90))
                            .frame(width: 14)
                        title
                    }
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(s.title)
                .accessibilityHint(isCollapsed(s) ? "Show rides" : "Hide rides")
                .accessibilityIdentifier("month-header-\(s.id)")
            } else {
                title
            }
            Button {
                Haptic.tick()
                summary = s
            } label: {
                Image(systemName: "info.circle.fill")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.accent)
                    .frame(width: 40, height: 44)
                    .contentShape(.rect)
            }
            .buttonStyle(.borderless)
            .accessibilityLabel("Ride summary for \(s.title)")
            .accessibilityIdentifier("ride-summary-\(s.id)")
        }
    }

    private var filterTitle: String {
        [filters.city, filters.fare == .all ? nil : filters.fare.rawValue, filters.place.flatMap { store.nicknames[$0] }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private var filterMenu: some View {
        Menu {
            Picker("Fare", selection: $filters.fare) {
                ForEach(RideFilters.Fare.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            let cities = Set(store.rides.compactMap(RideFilters.cityName)).sorted()
            if !cities.isEmpty {
                Menu("City") {
                    Picker("City", selection: $filters.city) {
                        Text("All cities").tag(String?.none)
                        ForEach(cities, id: \.self) { Text($0).tag(Optional($0)) }
                    }
                }
            }
            if !store.nicknames.isEmpty {
                let places = Selectors.aggregatePlaces(store.rides).filter { store.nicknames[$0.key] != nil }
                if !places.isEmpty {
                    Menu("Named place") {
                        Picker("Named place", selection: $filters.place) {
                            Text("All places").tag(String?.none)
                            ForEach(places) { Text($0.label).tag(Optional($0.key)) }
                        }
                    }
                }
            }
            if filters != RideFilters() {
                Button("Clear filters") { filters = RideFilters() }
            }
        } label: {
            Image(systemName: filters == RideFilters() ? "line.3.horizontal.decrease.circle" : "line.3.horizontal.decrease.circle.fill")
        }
        .accessibilityLabel("Filter rides")
    }

    private var sortMenu: some View {
        Menu {
            if sortKey == .date {
                Button {
                    withAnimation(.snappy(duration: 0.3)) { collapsed = Set(Selectors.groupByMonth(store.rides).map(\.id)) }
                } label: {
                    Label("Collapse all months", systemImage: "rectangle.compress.vertical")
                }
                Button {
                    withAnimation(.snappy(duration: 0.3)) { collapsed = [] }
                } label: {
                    Label("Expand all months", systemImage: "rectangle.expand.vertical")
                }
            }
            Menu {
                Picker("Sort By", selection: $sortKey) {
                    ForEach(Selectors.SortKey.allCases) { k in
                        Label(k.label, systemImage: k.symbol).tag(k)
                    }
                }
            } label: {
                Label("Sort By", systemImage: "line.3.horizontal.decrease")
            }
            Menu {
                Picker("Order", selection: $descending) {
                    Label(sortKey.descLabel, systemImage: "arrow.down").tag(true)
                    Label(sortKey.ascLabel, systemImage: "arrow.up").tag(false)
                }
            } label: {
                Label("Order", systemImage: "arrow.up.arrow.down.circle")
            }
        } label: {
            Image(systemName: "arrow.up.arrow.down")
        }
        .accessibilityLabel("Sort rides")
    }
}
