import SwiftUI

/// The ride at a glance, like Zoox's Trip details, with every live number one tap further.
struct LiveDetailsView: View {
    @Environment(LiveRide.self) private var live
    @Environment(\.closePanel) private var close
    @State private var showingMore = false

    var body: some View {
        VStack(spacing: 0) {
            summary
                .background {
                    GeometryReader { geo in
                        Color.clear.preference(key: PanelSummaryHeight.self, value: geo.size.height)
                    }
                }
            if showingMore, let trip = live.trip {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    more(trip, at: context.date)
                }
                .padding(.horizontal, 20).padding(.top, 10).padding(.bottom, 20)
            }
        }
    }

    private var summary: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Trip details").font(.zooxTitle).accessibilityAddTraits(.isHeader)
                Spacer()
                Button { close() } label: {
                    Image(systemName: "xmark").font(.system(size: 22, weight: .medium)).frame(width: 44, height: 44).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("live-details-close")
            }
            .padding(.bottom, 18)
            if let trip = live.trip {
                TimelineView(.periodic(from: .now, by: 1)) { _ in
                    VStack(alignment: .leading, spacing: 0) {
                        LiveTimeline(trip: trip)
                        ZooxRule().padding(.vertical, 18)
                        if let ride = live.ride {
                            HStack {
                                Text("Estimated price").font(.zooxRow)
                                Spacer()
                                FareLabel(ride: ride)
                            }
                            .padding(.bottom, 24)
                        }
                        moreButton
                    }
                }
            } else {
                Text("This ride has ended. It'll show up in your trip history.").font(.zooxBody)
            }
        }
        .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 20)
    }

    /// Drawn like Zoox's outlined mint button.
    private var moreButton: some View {
        Button {
            Haptic.tick()
            withAnimation(.spring(duration: 0.4, bounce: 0)) { showingMore.toggle() }
        } label: {
            Label(showingMore ? "Show less" : "More ride info", systemImage: showingMore ? "chevron.up" : "chevron.down")
                .font(AppFont.zoox(17, strong: true, relativeTo: .body))
                .foregroundStyle(Palette.accent)
                .padding(.horizontal, 24)
                .frame(minHeight: 54)
                .overlay { RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(Palette.zooxDim.opacity(0.7), lineWidth: 1.5) }
                .contentShape(.rect)
        }
        .buttonStyle(PressScaleStyle())
        .frame(maxWidth: .infinity)
        .accessibilityIdentifier("live-details-more")
    }

    private func more(_ trip: LiveTrip, at date: Date) -> some View {
        VStack(alignment: .leading, spacing: 28) {
            now(trip, at: date)
            if let cents = live.centsSoFar(now: date) { meter(cents) }
            car(trip, at: date)
            if !trip.facts.isEmpty { fromZoox(trip.facts) }
        }
    }

    private func now(_ trip: LiveTrip, at date: Date) -> some View {
        ZooxSection(title: "Right now") {
            if let arrival = live.arrival {
                ZooxLine(label: trip.phase == .riding ? "You arrive" : "Picks you up",
                        note: live.arrivalNote,
                        value: "\(Fmt.time(max(arrival, date)))\n\(LiveClock.minutes(until: arrival, now: date)) min")
            }
            if let left = live.metersLeft {
                ZooxLine(label: trip.phase == .riding ? "Miles to go" : "Miles away", value: miles(left))
            }
            if let done = live.progress {
                ZooxLine(label: "Of the way there", value: "\(Int(done * 100))%")
            }
            if trip.phase == .riding {
                ZooxLine(label: "Speed", value: live.mph.map { "\(Fmt.int($0)) mph" } ?? "–")
                if live.topMph > 0 {
                    ZooxLine(label: "Top speed", note: "Since you opened the app", value: "\(Fmt.int(live.topMph)) mph")
                }
                if live.trackedMeters > 0 {
                    ZooxLine(label: "Tracked so far", note: "Since you opened the app", value: miles(live.trackedMeters))
                }
            }
            if let since = live.boardedAt {
                ZooxLine(label: "Riding for", value: LiveClock.stopwatch(date.timeIntervalSince(since)))
            }
            if let booked = trip.requestedAt {
                ZooxLine(label: "Since booking", value: LiveClock.stopwatch(date.timeIntervalSince(booked)))
            }
        }
    }

    private func meter(_ cents: Int) -> some View {
        ZooxSection(title: "Price") {
            ZooxLine(label: "Meter so far", note: "What Zoox's Las Vegas prices add up to", value: "≈ \(Fmt.money(cents))")
        }
    }

    private func car(_ trip: LiveTrip, at date: Date) -> some View {
        ZooxSection(title: "Your Zoox") {
            if let plate = trip.plate { ZooxLine(label: "License plate", value: plate.uppercased()) }
            if let source = live.routeSource { ZooxLine(label: "Route from", value: source.title) }
            ZooxLine(label: "Position from", value: positionSource(trip))
            if live.mode == .zoox, let at = live.lastChecked {
                ZooxLine(label: "Zoox checked", value: "\(max(0, Int(date.timeIntervalSince(at))))s ago")
            }
        }
    }

    private func fromZoox(_ facts: [LiveFact]) -> some View {
        ZooxSection(title: "Everything Zoox sent") {
            ForEach(facts) { fact in
                VStack(alignment: .leading, spacing: 2) {
                    Text(fact.name).font(.zooxSmall).foregroundStyle(Palette.zooxDim)
                    Text(fact.value).font(.zooxBody).textSelection(.enabled)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private func positionSource(_ trip: LiveTrip) -> String {
        if live.mode == .demo { return "Demo" }
        if trip.vehicle != nil { return "Zoox" }
        return live.vehicle != nil ? "This phone" : "Not known yet"
    }

    private func miles(_ meters: Double) -> String { "\(Fmt.fixed(meters / TripParser.metersPerMile, 2)) mi" }
}

/// Pickup, the ride and the drop-off down one line, each with its time.
private struct LiveTimeline: View {
    @Environment(LiveRide.self) private var live
    let trip: LiveTrip

    var body: some View {
        VStack(spacing: 0) {
            stop(trip.pickup.name ?? "Pickup", label: "Pickup", at: pickupTime, first: true)
            HStack(spacing: 18) {
                Rectangle().frame(width: 4).frame(width: 34)
                Group {
                    if let minutes { Text("\(Text("\(minutes) min").font(AppFont.zoox(15.5, strong: true, relativeTo: .subheadline))) ride") } else { Text("Ride") }
                }
                .font(.zooxSmall).foregroundStyle(Palette.zooxDim)
                .padding(.vertical, 6)
                Spacer(minLength: 0)
            }
            .fixedSize(horizontal: false, vertical: true)
            stop(trip.dropoff.name ?? "Drop-off", label: "Drop-off", at: dropoffTime, first: false)
        }
    }

    private func stop(_ name: String, label: String, at time: Date?, first: Bool) -> some View {
        HStack(spacing: 18) {
            VStack(spacing: 0) {
                Rectangle().frame(width: 4).opacity(first ? 0 : 1)
                Rectangle().frame(width: 4).opacity(first ? 1 : 0)
            }
            .frame(width: 34)
            .overlay {
                if first {
                    Circle().frame(width: 17, height: 17)
                } else {
                    Image(systemName: "flag.fill").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.onInk)
                        .frame(width: 32, height: 32).background(Palette.route, in: .circle)
                }
            }
            .accessibilityHidden(true)
            Text(name).font(.zooxRow).padding(.vertical, 9)
            Spacer(minLength: 0)
            Text(Fmt.time(time)).font(.zooxSmall.monospacedDigit()).foregroundStyle(Palette.zooxDim)
        }
        .fixedSize(horizontal: false, vertical: true)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(label), \(name), \(Fmt.time(time))")
    }

    private var pickupTime: Date? {
        trip.pickedUpAt ?? live.boardedAt ?? (trip.phase == .toPickup ? live.arrival : nil)
    }

    /// Zoox's planned time for the drive itself.
    private var planned: Double? { trip.legs.last { $0.endsAtDropoff == true }?.seconds }

    private var dropoffTime: Date? {
        if trip.phase == .riding { return live.arrival }
        guard let pickupTime, let planned else { return nil }
        return pickupTime.addingTimeInterval(planned)
    }

    private var minutes: Int? {
        let seconds = pickupTime.flatMap { start in dropoffTime.map { $0.timeIntervalSince(start) } } ?? planned
        return seconds.map { max(1, Int(($0 / 60).rounded())) }
    }
}
