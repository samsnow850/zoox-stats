import SwiftUI

struct RideDetailView: View {
    let id: String
    @Environment(RideStore.self) private var store
    @State private var naming: NamingTarget?

    struct NamingTarget: Identifiable {
        var key: String
        var address: String
        var id: String { key }
    }

    var body: some View {
        if let ride = store.rides.first(where: { $0.id == id }) {
            detail(ride)
        } else {
            EmptyStateView(symbol: "questionmark.circle", title: "Ride not found", message: "It may have been removed by a newer sync.")
                .screenBackground()
                .zooxPage("Ride")
        }
    }

    private func detail(_ ride: Ride) -> some View {
        let miles = Stats.rideMiles(ride)
        let pk = Stats.placeKey(ride.pickup)
        let dk = Stats.placeKey(ride.dropoff)
        let start = Fmt.time(ride.pickupTime, in: Stats.rideCalendar(ride).timeZone)
        let end = Fmt.time(ride.displayDropoffTime, in: Stats.rideCalendar(ride).timeZone)
        let minutes = Stats.rideMinutes(ride)
        return ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                TripReceiptHeader(ride: ride)
                ZooxStops {
                    stop(ride.pickup, fallback: "Unknown pickup", time: start, key: pk)
                } dropoff: {
                    stop(ride.dropoff, fallback: "Unknown drop-off", time: end, key: dk)
                }
                ZooxRule()
                VStack(alignment: .leading, spacing: 14) {
                    Text("Cost details").font(.zooxHeading).accessibilityAddTraits(.isHeader)
                    HStack {
                        let free = ZooxFare.isFree(ride)
                        Text(ride.amountCents == nil && !free ? "Estimated total" : "Trip total")
                            .font(.zooxBody).foregroundStyle(Palette.zooxDim)
                        Spacer(minLength: 8)
                        FareLabel(ride: ride, font: .zooxHeading, freeLabel: Fmt.money(0))
                    }
                }
                ZooxRule()
                facts(ride, miles: miles?.miles, minutes: minutes?.minutes)
                ZooxRule()
                TripNoteRow(id: ride.id)
                Text("Trip ID \(ride.id)")
                    .font(AppFont.zoox(12.5, relativeTo: .caption))
                    .foregroundStyle(Palette.zooxDim)
                    .textSelection(.enabled)
            }
            .padding(.horizontal, 20).padding(.top, 16).padding(.bottom, 40)
            .frame(maxWidth: 640)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .zooxPage("Trip details")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) { TripReceiptMenu(ride: ride) }
        }
        .sheet(item: $naming) { t in NicknameSheet(key: t.key, address: t.address).brandSheetStyle([.medium]) }
    }

    private func facts(_ ride: Ride, miles: Double?, minutes: Double?) -> some View {
        ZooxSection(title: "More about this trip") {
            if let wait = Stats.waitMinutes(ride) {
                ZooxLine(label: "Wait time", note: "Request to pickup", value: Fmt.wait(wait))
            }
            if let miles, let minutes, minutes > 0, miles > 0, Stats.rideMinutes(ride)?.estimated == false {
                ZooxLine(label: "Average speed", value: "\(Fmt.fixed(miles / minutes * 60, 1)) mph")
            }
            if let day = Stats.localDay(ride) {
                ZooxLine(label: "Day", value: Fmt.weekdays[Stats.calendar.component(.weekday, from: day) - 1])
            }
            if let key = RouteKey(ride) {
                let times = store.rides.filter { RouteKey($0) == key }.count
                if times > 1 {
                    StatLink("This route", value: Fmt.rides(times), route: .repeated(key, period: .allTime))
                }
            }
            if let key = ride.vehicleKey {
                NavigationLink(value: Route.vehicle(key)) {
                    HStack(spacing: 10) {
                        ZooxLine(label: "Vehicle", value: ride.vehicleDisplayName)
                        ZooxChevron()
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// A stop's name and time. Tapping it opens the place; holding it names the place.
    @ViewBuilder
    private func stop(_ place: Place, fallback: String, time: String, key: String?) -> some View {
        let nick = key.flatMap { store.nicknames[$0] }
        let row = ZooxStopRow(name: key == nil ? fallback : Stats.placeLabel(place),
                              note: nick == nil ? nil : place.name, time: time)
        if let key {
            NavigationLink(value: Route.place(key)) { row }
                .buttonStyle(.plain)
                .contextMenu {
                    if !store.isDemo {
                        Button { naming = NamingTarget(key: key, address: place.name ?? fallback) } label: {
                            Label(nick == nil ? "Name this place" : "Rename place", systemImage: "star")
                        }
                    }
                }
        } else {
            row
        }
    }
}

struct PlaceDetailView: View {
    let key: String
    @Environment(RideStore.self) private var store
    @State private var naming = false

    var body: some View {
        if let place = Selectors.aggregatePlaces(store.rides).first(where: { $0.key == key }) {
            let list = Selectors.rides(forPlace: key, in: store.rides)
            ScreenScroll {
                if let c = place.coordinate { PlaceMap(point: c) }
                if !store.isDemo {
                    Button { naming = true } label: {
                        HStack(spacing: 14) {
                            IconChip(symbol: store.nicknames[key].map { PlaceNicknames.symbol(for: $0) } ?? "star", tint: Palette.time)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(store.nicknames[key] == nil ? "Name this place" : "Rename \"\(place.label)\"").font(AppFont.zoox(17, strong: true, relativeTo: .body))
                                Text("Like Home or Work. Rides will show this name.").font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                            }
                            Spacer()
                            RowChevron()
                        }
                        .padding(16)
                        .cardSurface()
                        .contentShape(.rect)
                    }
                    .buttonStyle(PressScaleStyle())
                    .accessibilityIdentifier("name-place")
                }
                TileGrid {
                    StatTile(symbol: "car.fill", tint: Palette.accent, label: "Rides", value: Fmt.int(place.rideIds.count))
                    StatTile(symbol: "arrow.up.circle.fill", tint: Palette.distance, label: "Pickups", value: Fmt.int(place.pickups))
                    StatTile(symbol: "arrow.down.circle.fill", tint: Palette.place, label: "Drop-offs", value: Fmt.int(place.dropoffs))
                }
                .environment(\.countSection, "Place")
                Panel(title: "Rides", footer: place.fullName) {
                    ForEach(list) { RideLinkRow(ride: $0) }
                }
            }
            .zooxPage(place.label)
            .sheet(isPresented: $naming) {
                NicknameSheet(key: key, address: place.fullName ?? place.label).brandSheetStyle([.medium])
            }
        } else {
            EmptyStateView(symbol: "mappin.slash", title: "Place not found", message: "It may have been removed by a newer sync.")
                .screenBackground()
                .zooxPage("Place")
        }
    }
}

struct VehicleDetailView: View {
    let key: String
    @Environment(RideStore.self) private var store

    var body: some View {
        let now = Date()
        let fleet = Fleet.summary(store.rides, now: now)
        if let v = fleet.vehicles.first(where: { $0.key == key }) {
            let list = Selectors.rides(forVehicle: key, in: store.rides)
            let events = Fleet.timeline(list)
            let area = list.lazy.compactMap { HomeData.city(of: $0) }.first
            ScreenScroll {
                VehicleHero(vehicle: v, area: area, now: now)
                    .padding(.top, -8)

                HStack(spacing: 0) {
                    StripCell(title: "Rides", value: Fmt.int(v.rides), caption: "#\(v.rank) of \(fleet.vehicles.count)")
                    Rectangle().fill(Palette.hairline).frame(width: 1)
                    StripCell(title: "Days active", value: Fmt.int(v.daysActive), caption: "days you rode it")
                    Rectangle().fill(Palette.hairline).frame(width: 1)
                    StripCell(title: "Last ride", value: v.lastSeen.map { HomeFormat.ago($0, now: now) } ?? "–", caption: v.lastDay.map { Fmt.dateShort($0) } ?? "")
                }
                .cardSurface(radius: 22)

                if !events.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        HomeSectionHeader(title: "Timeline", subtitle: v.firstDay.map { "First ridden \(Fmt.dateMedium($0))" })
                            .padding(.bottom, 12)
                        VehicleTimeline(events: events)
                    }
                }

                VStack(alignment: .leading, spacing: 12) {
                    HomeSectionHeader(title: "Details").padding(.bottom, 12)
                    GroupCard {
                        detailRow("Plate", v.plate?.uppercased() ?? "Unknown", mono: true)
                        detailRow("Distance together", Fmt.miles(v.miles))
                        detailRow("Time on board", v.minutes > 0 ? Fmt.duration(v.minutes) : "–")
                        if let area { detailRow("City", area.title) }
                    }
                }

                Panel(title: "Trip log") {
                    ForEach(list) { RideLinkRow(ride: $0) }
                }
            }
            .zooxPage(v.name)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: shareText(v, area: area)) { Image(systemName: "square.and.arrow.up") }
                }
            }
        } else {
            EmptyStateView(symbol: "car.side", title: "Vehicle not found", message: "It may have been removed by a newer sync.")
                .screenBackground()
                .zooxPage("Vehicle")
        }
    }

    private func detailRow(_ title: String, _ value: String, mono: Bool = false) -> some View {
        HStack {
            Text(title).foregroundStyle(Palette.zooxDim)
            Spacer()
            Text(value)
                .font(mono ? Font.system(.body, design: .monospaced).weight(.medium) : Font.body.weight(.medium))
                .foregroundStyle(.primary)
        }
    }

    private func shareText(_ v: VehicleProfile, area: ServiceArea?) -> String {
        var s = "I've ridden Zoox \(v.name) \(v.rides) \(v.rides == 1 ? "time" : "times")"
        if let area { s += " in \(area.city)" }
        return s + "."
    }
}

/// The Zoox on a soft glow, its license plate, and where it runs.
struct VehicleHero: View {
    let vehicle: VehicleProfile
    let area: ServiceArea?
    let now: Date

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Ellipse()
                    .fill(RadialGradient(colors: [Palette.accent.opacity(0.28), Palette.accent.opacity(0)], center: .center, startRadius: 0, endRadius: 170))
                    .frame(width: 340, height: 190)
                Ellipse().fill(.black.opacity(0.18)).frame(width: 220, height: 18).blur(radius: 10).offset(y: 82)
                ZooxVehicleImage()
                    .frame(width: 290)
                    .shadow(color: .black.opacity(0.18), radius: 14, y: 10)
            }
            .frame(height: 210)

            LicensePlate(text: vehicle.name, state: area.flatMap { USOutline.stateNames[$0.state] })

            VStack(spacing: 4) {
                HStack(spacing: 6) {
                    Image(systemName: "car.side.fill").font(.system(size: 14)).foregroundStyle(Palette.accent)
                    Text("Zoox").font(AppFont.zoox(22, strong: true, relativeTo: .title2))
                }
                Text(area.map { "Rode with you in \($0.city)" } ?? "\(vehicle.rides) \(vehicle.rides == 1 ? "ride" : "rides") together")
                    .font(AppFont.zoox(17, relativeTo: .body)).foregroundStyle(Palette.zooxDim)
            }

            HStack(spacing: 6) {
                Image(systemName: recent ? "dot.radiowaves.left.and.right" : "clock")
                    .font(.system(size: 11, weight: .semibold))
                Text(statusText).font(AppFont.zoox(15, relativeTo: .subheadline))
            }
            .foregroundStyle(recent ? Palette.accent : .secondary)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .background((recent ? Palette.accent : Color.primary).opacity(0.1), in: .capsule)
        }
        .frame(maxWidth: .infinity)
    }

    private var recent: Bool { vehicle.lastSeen.map { now.timeIntervalSince($0) < 7 * 86_400 } ?? false }

    private var statusText: String {
        if vehicle.isNew(now: now) { return "New to you this week" }
        if recent { return "Ridden this week" }
        return vehicle.lastSeen.map { "Last ridden \(HomeFormat.ago($0, now: now))" } ?? "Not ridden yet"
    }
}

/// A cream license plate with the state across the top.
struct LicensePlate: View {
    let text: String
    var state: String?

    var body: some View {
        VStack(spacing: 2) {
            Text((state ?? "Zoox").uppercased())
                .font(.system(size: 11, weight: .semibold)).tracking(3)
                .foregroundStyle(Luna.ink.opacity(0.6))
            Text(text.uppercased())
                .font(.system(size: 38, weight: .medium, design: .monospaced))
                .tracking(2)
                .foregroundStyle(Luna.ink)
                .lineLimit(1).minimumScaleFactor(0.5)
        }
        .padding(.horizontal, 26).padding(.top, 10).padding(.bottom, 12)
        .background(Luna.fog, in: .rect(cornerRadius: 12, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(Luna.ink.opacity(0.18), lineWidth: 1.5)
                .padding(4)
        }
        .overlay { RoundedRectangle(cornerRadius: 12, style: .continuous).strokeBorder(.black.opacity(0.08), lineWidth: 1) }
        .shadow(color: .black.opacity(0.15), radius: 10, y: 6)
        .frame(maxWidth: 280)
        .accessibilityLabel("License plate \(text)")
    }
}

/// A vertical line of moments with one vehicle.
struct VehicleTimeline: View {
    let events: [Fleet.TimelineEvent]

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(events.enumerated()), id: \.element.id) { i, e in
                HStack(alignment: .top, spacing: 14) {
                    VStack(spacing: 0) {
                        IconChip(symbol: e.symbol, tint: i == 0 ? Palette.accent : Palette.money, size: 30)
                        if i < events.count - 1 {
                            Rectangle().fill(Palette.hairline).frame(width: 2).frame(maxHeight: .infinity)
                        }
                    }
                    VStack(alignment: .leading, spacing: 3) {
                        Text(e.title).font(AppFont.zoox(17, strong: true, relativeTo: .body))
                        Text(e.detail).font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim).lineLimit(2)
                        Text(Fmt.dateMedium(e.date)).font(AppFont.zoox(12.5, relativeTo: .caption)).foregroundStyle(Palette.faint)
                    }
                    .padding(.bottom, 18)
                    Spacer(minLength: 0)
                }
            }
        }
        .padding(16)
        .cardSurface()
    }
}

struct RecapView: View {
    @Environment(RideStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Group {
            if store.rides.isEmpty {
                EmptyStateView(symbol: "calendar.badge.clock", title: "No recap yet", message: "Sync your rides to see how your week compares.")
                    .screenBackground()
            } else {
                content
            }
        }
        .zooxPage("Weekly recap")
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

        return ScreenScroll {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Last 7 days")
                        .font(.system(size: 12, weight: .semibold))
                        .tracking(1.1)
                        .textCase(.uppercase)
                        .foregroundStyle(Palette.zooxDim)
                    Spacer()
                    DeltaPill(delta: delta)
                }
                RollingNumberText(metric: .weeklyRecap, text: Fmt.rides(current.rides))
                    .font(AppFont.display(64))
                Text("vs \(previous.rides) in the 7 days before")
                    .font(AppFont.zoox(15, relativeTo: .subheadline))
                    .foregroundStyle(Palette.zooxDim)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(radius: 28)

            TileGrid {
                StatTile(symbol: "speedometer", tint: Palette.distance, label: "Distance", value: Fmt.miles(current.miles), caption: "before: \(Fmt.miles(previous.miles))")
                StatTile(
                    symbol: "clock.fill", tint: Palette.time, label: "Time",
                    value: current.minutes > 0 ? Fmt.duration(current.minutes) : "–",
                    caption: previous.minutes > 0 ? "before: \(Fmt.duration(previous.minutes))" : nil
                )
            }
            .environment(\.countSection, "Weekly recap")

            if recent.isEmpty {
                Text("No rides in the last 7 days.")
                    .font(AppFont.zoox(15, relativeTo: .subheadline))
                    .foregroundStyle(Palette.zooxDim)
            } else {
                Panel(title: "Rides this week") {
                    ForEach(recent) { RideLinkRow(ride: $0) }
                }
            }

            NavigationLink(value: Route.shareWeek) {
                Label("Share my week", systemImage: "photo.on.rectangle.angled").frame(maxWidth: .infinity)
            }
            .buttonStyle(.pill)
        }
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
                        .listRowBackground(Palette.card)
                }
            }

            Section("Accounts") {
                ForEach(store.accounts) { account in
                    VStack(alignment: .leading, spacing: 4) {
                        Text(account.name).font(.zooxHeading)
                        Text(account.source == .import ? "Imported" : store.hasTokens(account.id) ? "Connected" : "Signed out")
                        LabeledContent("Saved rides", value: Fmt.int(account.shownRides.count))
                        LabeledContent("Last sync", value: account.syncedAt?.formatted() ?? "Never")
                        LabeledContent("Full scan", value: account.fullScanAt?.formatted() ?? "Never")
                    }
                    .listRowBackground(Palette.card)
                }
            }

            Section {
                if store.requestLog.isEmpty {
                    Text("No sync has run since the app opened.").font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                } else {
                    ForEach(store.requestLog) { e in
                        VStack(alignment: .leading, spacing: 4) {
                            Text([e.accountName, e.at.formatted(), e.total.map { "\($0) reported" }].compactMap { $0 }.joined(separator: " · "))
                                .font(.zooxSmall)
                            Text("\(e.httpStatus.map(String.init) ?? "no response") · \(e.result)\(e.items.map { " · \($0) items" } ?? "") · GET \(e.path)")
                                .font(AppFont.zoox(13.5, strong: true, relativeTo: .footnote))
                            if !e.bodyExcerpt.isEmpty {
                                Text(e.bodyExcerpt)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(Palette.zooxDim)
                                    .textSelection(.enabled)
                            }
                        }
                    }
                }
                if case let .error(_, message) = store.status {
                    Text("Last error: \(message)").font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.danger)
                }
            } header: {
                Text("Requests in the last sync")
            } footer: {
                Text("What Zoox answered. Tokens are never logged. Bodies can contain personal details and stay on this phone.")
            }
            .listRowBackground(Palette.card)

            Section {
                if store.schema.isEmpty {
                    Text("Run a sync to see this.").font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                } else {
                    ForEach(store.schema) { g in
                        VStack(alignment: .leading, spacing: 4) {
                            Text("\(g.status) ×\(g.count)").font(AppFont.zoox(13.5, strong: true, relativeTo: .footnote))
                            Text(g.shape.pretty(indent: 1))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(Palette.zooxDim)
                                .textSelection(.enabled)
                        }
                    }
                }
            } header: {
                Text("Trip structure (values hidden)")
            } footer: {
                Text("Field names and types only: every name, address, coordinate, id, plate and time is replaced by a placeholder. Safe to copy and share.")
            }
            .listRowBackground(Palette.card)
        }
        .themedList()
        .zooxPage("Diagnostics")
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
            ("Reported total", last?.reportedTotal.map(String.init) ?? "–"),
            ("Trips kept", last.map { String($0.kept) } ?? "–"),
            ("Duplicates", last.map { String($0.duplicates) } ?? "–"),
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
