import SwiftUI

struct StatLink: View {
    let title: String
    var note: String?
    var value: String
    let route: Route

    init(_ title: String, note: String? = nil, value: String = "", route: Route) {
        self.title = title
        self.note = note
        self.value = value
        self.route = route
    }

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: 8) {
                ZooxLine(label: title, note: note, value: value)
                ZooxChevron()
            }
            .multilineTextAlignment(.leading)
            .contentShape(.rect)
        }
        .navigationLinkIndicatorVisibility(.hidden)
        .buttonStyle(.plain)
    }
}

struct TripGroupView: View {
    let title: String
    let ids: Set<String>
    @Environment(RideStore.self) private var store

    var body: some View {
        TripList(rides: store.rides.filter { ids.contains($0.id) }) { EmptyView() }
            .zooxPage(title)
    }
}

struct RepeatRouteView: View {
    let key: RouteKey
    let period: RidePeriod
    @Environment(RideStore.self) private var store

    var body: some View {
        let rides = period.filter(store.rides).filter { RouteKey($0) == key }
        TripList(rides: rides) {
            if let ride = rides.first {
                ZooxSection(title: Selectors.rideTitle(ride)) {
                    if let timing = RouteTiming(rides) {
                        ZooxLine(label: "Usual time", note: "Median of \(Fmt.rides(timing.count))", value: Fmt.duration(timing.median))
                        StatLink("Fastest", value: Fmt.duration(timing.fastest.minutes), route: .ride(timing.fastest.id))
                        StatLink("Slowest", value: Fmt.duration(timing.slowest.minutes), route: .ride(timing.slowest.id))
                    } else {
                        Text("Times appear after two rides with recorded durations.")
                            .font(.zooxSmall).foregroundStyle(Palette.zooxDim)
                    }
                }
            }
        }
        .environment(\.countSection, "Route timing")
        .zooxPage(period == .allTime ? "Route details" : period.title)
    }
}

private struct TripList<Header: View>: View {
    let rides: [Ride]
    @ViewBuilder var header: Header

    var body: some View {
        List {
            Section {
                header.listRowBackground(Color.clear)
            }
            Section {
                ForEach(Selectors.newestFirst(rides)) { RideRow(ride: $0) }
            } header: {
                RollingNumberText(metric: .tripGroup, text: Fmt.rides(rides.count)).font(.zooxHeading).foregroundStyle(.primary).textCase(nil)
            }
        }
        .listSectionSpacing(.compact)
        .scrollContentBackground(.hidden)
    }
}

struct TripNoteRow: View {
    let id: String
    @Environment(RideStore.self) private var store
    @State private var editing = false
    @State private var draft = ""

    var body: some View {
        Button {
            draft = store.notes[id] ?? ""
            editing = true
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Private note").font(.zooxHeading)
                    Text(store.notes[id] ?? "Add a note").font(.zooxBody).foregroundStyle(Palette.zooxDim)
                }
                Spacer()
                Image(systemName: "square.and.pencil").accessibilityHidden(true)
            }
            .multilineTextAlignment(.leading)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .alert("Private note", isPresented: $editing) {
            TextField("Add a note", text: $draft)
            Button("Save") { store.setNote(draft, for: id) }
            if store.notes[id] != nil {
                Button("Delete note", role: .destructive) { store.setNote("", for: id) }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Searchable in trip history. Excluded from exports and shared cards.")
        }
    }
}
