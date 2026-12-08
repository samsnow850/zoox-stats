import SwiftUI

struct RideDetailView: View {
    let id: String
    @Environment(RideStore.self) private var store

    var body: some View {
        if let ride = store.rides.first(where: { $0.id == id }) {
            detail(ride)
        } else {
            EmptyStateView(symbol: "questionmark.circle", title: "Ride not found", message: "It may have been removed by a newer sync.")
                .navigationTitle("Ride")
        }
    }

    private func detail(_ ride: Ride) -> some View {
        let miles = Stats.rideMiles(ride)
        let points = Selectors.ridePoints(ride)
        let vehicle = ride.vehicleName ?? ride.plate
        let pk = Stats.placeKey(ride.pickup)
        let dk = Stats.placeKey(ride.dropoff)
        let start = Fmt.time(ride.startTime)
        let end = Fmt.time(ride.endTime)
        let hasDuration = (ride.durationMinutes ?? 0) >= 0.5
        let shareText = [
            "Zoox ride, \(Fmt.dateLong(ride.startTime))",
            Selectors.rideTitle(ride),
            [miles.map { Fmt.miles($0.miles) } ?? "", hasDuration ? Fmt.duration(ride.durationMinutes!) : ""].filter { !$0.isEmpty }.joined(separator: " · "),
        ].filter { !$0.isEmpty }.joined(separator: "\n")

        return List {
            Section {
                if !points.isEmpty {
                    RouteMap(points: points, pickup: ride.pickup.coordinate, dropoff: ride.dropoff.coordinate)
                } else {
                    Text("No route data for this ride")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity, minHeight: 120)
                        .background(Palette.card, in: .rect(cornerRadius: 20, style: .continuous))
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            Section("Trip") {
                InfoRow(
                    symbol: "calendar", tint: .red,
                    title: Fmt.dateLong(ride.startTime).isEmpty ? "Unknown date" : Fmt.dateLong(ride.startTime),
                    subtitle: start.isEmpty ? nil : start + (!end.isEmpty && end != start ? " → \(end)" : "")
                )
                InfoRow(symbol: "clock.fill", tint: .orange, title: "Duration", value: hasDuration ? Fmt.duration(ride.durationMinutes!) : "–")
                InfoRow(symbol: "ruler.fill", tint: .blue, title: "Distance", value: miles.map { Fmt.miles($0.miles) + ($0.estimated ? " (est.)" : "") } ?? "–")
                InfoRow(symbol: "creditcard.fill", tint: .green, title: "Fare", value: ride.amountCents.map { Fmt.money($0) } ?? "–")
                if let vehicle {
                    NavigationLink(value: Route.vehicle(vehicle.lowercased())) {
                        InfoRow(symbol: "car.fill", tint: .indigo, title: "Vehicle", value: vehicle)
                    }
                }
                if let plate = ride.plate, ride.vehicleName != nil {
                    InfoRow(symbol: "number", tint: .purple, title: "License plate", value: plate)
                }
            }

            Section("Route") {
                placeRow(ride.pickup.name ?? "Unknown pickup", subtitle: "Pickup", symbol: "arrow.up.circle.fill", tint: .green, key: pk)
                placeRow(ride.dropoff.name ?? "Unknown drop-off", subtitle: "Drop-off", symbol: "arrow.down.circle.fill", tint: .red, key: dk)
            }

            Section {
                ShareLink(item: shareText) {
                    Label("Share ride", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
            } footer: {
                Text("Trip ID \(ride.id)")
                    .font(.caption)
                    .foregroundStyle(.tertiary)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity)
                    .padding(.top, 8)
            }
        }
        .listSectionSpacing(.compact)
        .navigationTitle(Fmt.dateShort(ride.startTime).isEmpty ? "Ride" : Fmt.dateShort(ride.startTime))
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func placeRow(_ title: String, subtitle: String, symbol: String, tint: Color, key: String?) -> some View {
        let row = InfoRow(symbol: symbol, tint: tint, title: title, subtitle: subtitle, lines: 2)
        if let key {
            NavigationLink(value: Route.place(key)) { row }
        } else {
            row
        }
    }
}

struct PlaceDetailView: View {
    let key: String
    @Environment(RideStore.self) private var store

    var body: some View {
        if let place = Selectors.aggregatePlaces(store.rides).first(where: { $0.key == key }) {
            let list = Selectors.rides(forPlace: key, in: store.rides)
            List {
                Section {
                    VStack(spacing: 12) {
                        if let c = place.coordinate { PlaceMap(point: c) }
                        TileGrid {
                            StatTile(symbol: "car.fill", tint: Palette.tint, label: "Rides", value: Fmt.int(place.rideIds.count))
                            StatTile(symbol: "arrow.up.circle.fill", tint: .green, label: "Pickups", value: Fmt.int(place.pickups))
                            StatTile(symbol: "arrow.down.circle.fill", tint: .red, label: "Drop-offs", value: Fmt.int(place.dropoffs))
                        }
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                Section {
                    ForEach(list) { RideRow(ride: $0) }
                } header: {
                    Text("Rides")
                } footer: {
                    if let full = place.fullName { Text(full) }
                }
            }
            .listSectionSpacing(.compact)
            .navigationTitle(place.label)
            .navigationBarTitleDisplayMode(.inline)
        } else {
            EmptyStateView(symbol: "mappin.slash", title: "Place not found", message: "It may have been removed by a newer sync.")
                .navigationTitle("Place")
        }
    }
}

struct VehicleDetailView: View {
    let key: String
    @Environment(RideStore.self) private var store

    var body: some View {
        if let vehicle = Selectors.aggregateVehicles(store.rides).first(where: { $0.key == key }) {
            let list = Selectors.rides(forVehicle: key, in: store.rides)
            List {
                Section {
                    TileGrid {
                        StatTile(symbol: "car.fill", tint: Palette.tint, label: "Rides", value: Fmt.int(vehicle.rides), caption: vehicle.lastRide.map { "Last ridden \(Fmt.dateMedium($0))" })
                        StatTile(symbol: "speedometer", tint: .blue, label: "Distance", value: Fmt.miles(vehicle.miles))
                        StatTile(symbol: "clock.fill", tint: .orange, label: "Time", value: vehicle.minutes > 0 ? Fmt.duration(vehicle.minutes) : "–")
                    }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())

                Section("Rides") {
                    ForEach(list) { RideRow(ride: $0) }
                }
            }
            .listSectionSpacing(.compact)
            .navigationTitle(vehicle.label)
            .navigationBarTitleDisplayMode(.inline)
        } else {
            EmptyStateView(symbol: "car.side", title: "Vehicle not found", message: "It may have been removed by a newer sync.")
                .navigationTitle("Vehicle")
        }
    }
}

struct RecapView: View {
    @Environment(RideStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if store.rides.isEmpty {
                EmptyStateView(symbol: "calendar.badge.clock", title: "No recap yet", message: "Sync your rides to see how your week compares.")
            } else {
                content
            }
        }
        .navigationTitle("Weekly recap")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
        }
    }

    private var content: some View {
        let now = Date()
        let week = Selectors.weekCompare(store.rides, now: now)
        let current = week.current, previous = week.previous
        let from = now.addingTimeInterval(-7 * Selectors.day)
        let recent = Selectors.newestFirst(store.rides).filter { r in
            guard let d = Stats.rideDate(r) else { return false }
            return d >= from && d <= now
        }
        let delta = Fmt.delta(current.rides, previous.rides)
        let color: Color = delta.direction == .up ? .green : delta.direction == .down ? .orange : .secondary
        let shareText = "My week in Zoox: \(current.rides) rides, \(Fmt.miles(current.miles)), \(Fmt.duration(current.minutes)) riding."

        return List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("LAST 7 DAYS").font(.footnote.weight(.semibold)).tracking(0.4).foregroundStyle(.secondary)
                    Text("\(Fmt.int(current.rides)) \(current.rides == 1 ? "ride" : "rides")")
                        .font(.system(size: 40, weight: .heavy))
                    HStack(spacing: 8) {
                        Image(systemName: delta.direction == .down ? "arrow.down.right" : delta.direction == .up ? "arrow.up.right" : "equal")
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(color)
                        Text("\(delta.text) vs the 7 days before (\(previous.rides))")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 6)
            }

            Section {
                TileGrid {
                    StatTile(symbol: "speedometer", tint: .blue, label: "Distance", value: Fmt.miles(current.miles), caption: "before: \(Fmt.miles(previous.miles))")
                    StatTile(
                        symbol: "clock.fill", tint: .orange, label: "Time",
                        value: current.minutes > 0 ? Fmt.duration(current.minutes) : "–",
                        caption: previous.minutes > 0 ? "before: \(Fmt.duration(previous.minutes))" : nil
                    )
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            if recent.isEmpty {
                Section {
                    Text("No rides in the last 7 days.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
                .listRowBackground(Color.clear)
            } else {
                Section("Rides this week") {
                    ForEach(recent) { RideRow(ride: $0) }
                }
            }

            Section {
                ShareLink(item: shareText) {
                    Label("Share my week", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
            }
        }
        .listSectionSpacing(.compact)
    }
}

struct DiagnosticsView: View {
    @Environment(RideStore.self) private var store

    var body: some View {
        let rows = makeRows()
        List {
            Section {
                ForEach(rows, id: \.0) { k, v in
                    LabeledContent(k, value: v)
                }
            }

            Section {
                if store.requestLog.isEmpty {
                    Text("No sync has run since the app opened.").font(.footnote).foregroundStyle(.secondary)
                } else {
                    ForEach(store.requestLog) { e in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(e.httpStatus.map(String.init) ?? "no response") · \(e.result)\(e.items.map { " · \($0) items" } ?? "") · GET \(e.path)")
                                .font(.footnote.weight(.semibold))
                            if e.result != "ok", !e.bodyExcerpt.isEmpty {
                                Text(e.bodyExcerpt)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.secondary)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
                if case let .error(_, message) = store.status {
                    Text("Last error: \(message)").font(.footnote).foregroundStyle(.red)
                }
            } header: {
                Text("Requests in the last sync")
            } footer: {
                Text("What Zoox answered. Tokens are never logged. Bodies can contain personal details and stay on this phone.")
            }

            Section {
                if store.schema.isEmpty {
                    Text("Run a sync to see this.").font(.footnote).foregroundStyle(.secondary)
                } else {
                    ForEach(store.schema) { g in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(g.status) ×\(g.count)").font(.footnote.weight(.semibold))
                            Text(g.shape.pretty(indent: 1))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.secondary)
                                .textSelection(.enabled)
                        }
                    }
                }
            } header: {
                Text("Trip structure (values hidden)")
            } footer: {
                Text("Field names and types only: every name, address, coordinate, id, plate and time is replaced by a placeholder. Safe to copy and share.")
            }
        }
        .navigationTitle("Diagnostics")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func makeRows() -> [(String, String)] {
        let minutesLeft = store.tokens.map { Int(($0.expiresAt.timeIntervalSinceNow / 60).rounded()) }
        let last = store.lastSync
        let statusText: String = {
            switch store.status {
            case .idle: return "idle"
            case .syncing: return "syncing"
            case let .error(reason, _): return "error (\(reason))"
            }
        }()
        return [
            ("Zoox sign-in configured", ZooxConfig.isConfigured ? "yes" : "no"),
            ("Connected", store.tokens != nil ? "yes" : "no"),
            ("Access token", minutesLeft.map { $0 > 0 ? "valid for \($0) min" : "expired (refreshes on next sync)" } ?? "–"),
            ("Saved rides", String(store.rides.count)),
            ("Trips returned by Zoox", last.map { String($0.returned) } ?? "–"),
            ("Pages (trips per page)", last.map { $0.pages.isEmpty ? "–" : $0.pages.map(String.init).joined(separator: " + ") } ?? "–"),
            ("Trip statuses", last.map { $0.statuses.isEmpty ? "–" : $0.statuses.map { "\($0.status) ×\($0.count)" }.joined(separator: ", ") } ?? "–"),
            ("Dropped", last.map { "\($0.dropped[.cancelled] ?? 0) cancelled, \($0.dropped[.incomplete] ?? 0) not completed, \($0.dropped[.unreadable] ?? 0) unreadable" } ?? "–"),
            ("Kept leniently", last.map { $0.lenient ? "yes (no completion times found)" : "no" } ?? "–"),
            ("Source", store.source?.rawValue ?? "–"),
            ("Last saved", store.syncedAt.map { $0.formatted(date: .abbreviated, time: .shortened) } ?? "–"),
            ("Sync status", statusText),
        ]
    }
}
