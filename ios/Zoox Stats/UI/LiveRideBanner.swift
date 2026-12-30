import SwiftUI

/// The big card at the top of Overview during a ride. Its numbers tick by themselves; tapping it opens the live view.
struct LiveRideBanner: View {
    @Environment(LiveRide.self) private var live

    var body: some View {
        if let trip = live.trip {
            NavigationLink(value: Route.live) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    card(trip, now: context.date)
                }
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityHint("Opens the live map")
            .accessibilityIdentifier("live-ride-banner")
        }
    }

    private func card(_ trip: LiveTrip, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 7) {
                LiveDot()
                Text(live.mode == .demo ? "Demo ride" : "Live").foregroundStyle(Palette.mapTint)
                Text(trip.title).foregroundStyle(Palette.zooxDim).lineLimit(1)
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.system(size: 13, weight: .bold)).foregroundStyle(Palette.zooxDim)
            }
            .font(AppFont.zoox(13.5, strong: true, relativeTo: .footnote))

            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    headline(trip, now: now)
                    Text(destination(trip)).font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Palette.zooxDim).lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            if let done = live.progress {
                Capsule().fill(Palette.button).frame(height: 6)
                    .overlay {
                        GeometryReader { geo in Capsule().fill(Palette.mapTint).frame(width: max(8, geo.size.width * done)) }
                    }
                    .animation(.easeInOut(duration: 0.6), value: done)
                    .accessibilityHidden(true)
            }

            HStack(spacing: 0) {
                if trip.phase == .riding { number(live.mph.map { Fmt.int($0) } ?? "–", "mph") }
                number(live.metersLeft.map { Fmt.fixed($0 / TripParser.metersPerMile, 1) } ?? "–", trip.phase == .riding ? "mi to go" : "mi away")
                if let since = live.boardedAt {
                    number(LiveClock.stopwatch(now.timeIntervalSince(since)), "riding")
                } else if let since = trip.requestedAt {
                    number(LiveClock.stopwatch(now.timeIntervalSince(since)), "since booking")
                }
            }
        }
        .padding(18)
        .background(Palette.soft, in: .rect(cornerRadius: 20, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Palette.mapTint, lineWidth: 1.5) }
        .contentShape(.rect(cornerRadius: 20, style: .continuous))
    }

    @ViewBuilder private func headline(_ trip: LiveTrip, now: Date) -> some View {
        if let arrival = live.arrival {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                Text("\(LiveClock.minutes(until: arrival, now: now))").font(AppFont.zoox(42, strong: true, relativeTo: .largeTitle)).contentTransition(.numericText())
                Text("min").font(.zooxHeading).foregroundStyle(Palette.zooxDim)
                Text(Fmt.time(max(arrival, now))).font(AppFont.zoox(15, strong: true, relativeTo: .subheadline).monospacedDigit()).padding(.leading, 4)
            }
            .foregroundStyle(Color.primary)
            .lineLimit(1)
            .minimumScaleFactor(0.7)
        } else {
            Text(trip.phase == .riding && !trip.isPullingOver ? "Enjoy the ride" : trip.title)
                .font(AppFont.zoox(27, strong: true, relativeTo: .title)).foregroundStyle(Color.primary).lineLimit(1).minimumScaleFactor(0.5)
        }
    }

    private func destination(_ trip: LiveTrip) -> String {
        if trip.phase == .riding { return trip.dropoff.name.map { "To \($0)" } ?? "Tap for the live map" }
        return trip.pickup.name.map { "Pickup at \($0)" } ?? "Tap for the live map"
    }

    private func number(_ value: String, _ label: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(value).font(AppFont.zoox(20, strong: true, relativeTo: .title3).monospacedDigit()).foregroundStyle(Color.primary)
            Text(label).font(AppFont.zoox(12.5, relativeTo: .caption)).foregroundStyle(Palette.zooxDim)
        }
        .lineLimit(1)
        .minimumScaleFactor(0.7)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A softly blinking mint dot. Its brightness comes from the clock, not from a repeating animation:
/// one of those can catch the text around it while the card is still moving into place, and bounce it forever.
private struct LiveDot: View {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20, paused: reduceMotion)) { context in
            let wave = (1 + cos(context.date.timeIntervalSinceReferenceDate * .pi / 0.9)) / 2
            Circle().fill(Palette.mapTint).opacity(reduceMotion ? 1 : 0.3 + 0.7 * wave)
        }
        .frame(width: 8, height: 8)
    }
}
