import SwiftUI

struct RidesView: View {
    @Environment(RideStore.self) private var store
    @State private var query = ""
    @State private var year: Int?
    @State private var sortKey: Selectors.SortKey = .date
    @State private var descending = true

    private struct RideSection: Identifiable {
        var id: String
        var title: String
        var rides: [Ride]
        var miles: Double
        var spendCents: Int?
        var stacked = false
    }

    var body: some View {
        let years = Stats.availableYears(store.rides)
        let filtered = Selectors.search(year == nil ? store.rides : store.rides.filter { Stats.year(of: $0) == year }, query)
        let sections = makeSections(filtered)

        List {
            if years.count > 1 {
                Section {
                    YearPills(selection: $year, years: years)
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }
            ForEach(sections) { section in
                Section {
                    ForEach(section.rides) { RideRow(ride: $0) }
                } header: {
                    header(section)
                }
            }
            if !filtered.isEmpty {
                Section {
                    Text("\(Fmt.int(filtered.count)) \(filtered.count == 1 ? "ride" : "rides")")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)
            }
        }
        .overlay {
            if filtered.isEmpty {
                if query.isEmpty {
                    EmptyStateView(symbol: "car.side", title: "No rides yet", message: "Connect your Zoox account on the Overview tab.")
                } else {
                    EmptyStateView(symbol: "magnifyingglass", title: "No matching rides", message: "Try a different street, month or vehicle.")
                }
            }
        }
        .scrollDismissesKeyboard(.immediately)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Search addresses, vehicles, months")
        .textInputAutocapitalization(.never)
        .navigationTitle("Rides")
        .toolbar {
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
            return ordered.map { RideSection(id: $0.id, title: $0.title, rides: $0.rides, miles: $0.miles, spendCents: $0.spendCents) }
        }
        // Any other sort is one flat, ranked list.
        let sorted = Selectors.sort(rides, by: sortKey, descending: descending)
        guard !sorted.isEmpty else { return [] }
        let order = (descending ? sortKey.descLabel : sortKey.ascLabel).lowercased()
        return [RideSection(
            id: "sorted",
            title: "By \(sortKey.label.lowercased()), \(order)",
            rides: sorted,
            miles: sorted.reduce(0) { $0 + (Stats.rideMiles($1)?.miles ?? 0) },
            spendCents: sorted.contains { $0.amountCents != nil } ? sorted.reduce(0) { $0 + ($1.amountCents ?? 0) } : nil,
            stacked: true
        )]
    }

    @ViewBuilder private func header(_ s: RideSection) -> some View {
        let n = s.rides.count
        let meta = "\(n) \(n == 1 ? "ride" : "rides")"
            + (s.miles > 0 ? " · \(Fmt.miles(s.miles))" : "")
            + (s.spendCents.map { " · \(Fmt.money($0))" } ?? "")
        if s.stacked {
            VStack(alignment: .leading, spacing: 2) {
                Text(s.title)
                Text(meta).textCase(nil)
            }
        } else {
            HStack(alignment: .firstTextBaseline) {
                Text(s.title).lineLimit(1)
                Spacer()
                Text(meta).textCase(nil).lineLimit(1)
            }
        }
    }

    private var sortMenu: some View {
        Menu {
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
