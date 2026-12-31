import SwiftUI

struct RidePeriodPicker: View {
    @Environment(Router.self) private var router
    @Environment(RideStore.self) private var store
    @State private var editor: DateEditorMode?
    @AppStorage("rideDateFavorites") private var saved = Data()

    private var favorites: [FavoritePeriod] {
        (try? JSONDecoder().decode([FavoritePeriod].self, from: saved)) ?? []
    }

    private func toggle(_ item: FavoritePeriod) {
        let next = favorites.contains(item) ? favorites.filter { $0 != item } : favorites + [item]
        if let encoded = try? JSONEncoder().encode(next) { saved = encoded }
    }

    var body: some View {
        let period = router.period
        Menu {
            option(.allTime)
            if let item = FavoritePeriod(period) {
                let starred = favorites.contains(item)
                Button(starred ? "Remove from favorites" : "Save dates to favorites",
                       systemImage: starred ? "star.slash" : "star") { toggle(item) }
            }
            if !favorites.isEmpty {
                Section("Favorites") {
                    ForEach(favorites) { item in
                        if let dates = item.period() { option(dates) }
                    }
                }
            }
            Section {
                Button("Single day", systemImage: "calendar") { editor = .day }
                Button("Date range", systemImage: "calendar.badge.clock") { editor = .range }
            }
            Section {
                ForEach(Stats.availableYears(store.rides), id: \.self) { year in
                    option(.year(year))
                }
            }
        } label: {
            HStack(spacing: 10) {
                Image(systemName: favorites.contains(where: { $0.period() == period }) ? "star.fill" : "calendar")
                    .foregroundStyle(Palette.accent)
                VStack(alignment: .leading, spacing: 2) {
                    Text(period.title).font(.zooxBody)
                }
                Spacer(minLength: 2)
                Image(systemName: "chevron.up.chevron.down").font(.caption.bold()).foregroundStyle(Palette.zooxDim)
            }
            .padding(.horizontal, 14).padding(.vertical, 8)
            .frame(minHeight: 44)
            .background(Palette.card, in: .rect(cornerRadius: 16))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Ride dates")
        .accessibilityValue(period.title)
        .accessibilityIdentifier("ride-period")
        .sheet(item: $editor) { mode in
            RideDateEditor(mode: mode, period: period)
                .brandSheetStyle()
        }
    }

    private func option(_ period: RidePeriod) -> some View {
        Button {
            router.period = period
        } label: {
            if router.period == period {
                Label(period.title, systemImage: "checkmark")
            } else {
                Text(period.title)
            }
        }
    }
}

private enum DateEditorMode: String, Identifiable {
    case day = "Single day", range = "Date range"
    var id: Self { self }
}

private struct RideDateEditor: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(Router.self) private var router
    let mode: DateEditorMode
    @State private var start: Date
    @State private var end: Date

    init(mode: DateEditorMode, period: RidePeriod) {
        self.mode = mode
        let today = Stats.calendar.startOfDay(for: .now)
        _start = State(initialValue: period.range?.lowerBound ?? today)
        _end = State(initialValue: period.range?.upperBound ?? today)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker(mode == .day ? "Date" : "Start date", selection: $start, displayedComponents: .date)
                        .accessibilityIdentifier("period-start")
                        .onChange(of: start) { if end < start { end = start } }
                    if mode == .range {
                        DatePicker("End date", selection: $end, in: start..., displayedComponents: .date)
                            .accessibilityIdentifier("period-end")
                    }
                } footer: {
                    Text(mode == .day ? "Uses the local date of each ride." : "Includes both dates, using each ride’s local time.")
                }
                .listRowBackground(Palette.card)
            }
            .scrollContentBackground(.hidden)
            .background(Palette.canvas)
            .navigationTitle(mode.rawValue)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Apply") {
                        router.period = .dates(from: start, through: mode == .day ? start : max(start, end))
                        dismiss()
                    }
                }
            }
        }
        .tint(Palette.accent)
    }
}

struct EmptyPeriodView: View {
    @Environment(Router.self) private var router

    var body: some View {
        EmptyStateView(symbol: "calendar", title: "No rides for these dates", message: "Choose another date or check your full ride history.") {
            Button("Show all time") { router.period = .allTime }.buttonStyle(.pillQuiet)
        }
    }
}
