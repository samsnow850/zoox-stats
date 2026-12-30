import SwiftUI
import UIKit

/// The card under the live map.
struct LiveSheet: View {
    @Environment(LiveRide.self) private var live

    var body: some View {
        Group {
            if let trip = live.trip { ActiveRideCard(trip: trip) } else { IdleRideCard() }
        }
        .padding(.horizontal, 20).padding(.top, 24).padding(.bottom, 14)
        .frame(maxWidth: 560)
        .frame(maxWidth: .infinity)
        .background {
            UnevenRoundedRectangle(topLeadingRadius: 32, topTrailingRadius: 32, style: .continuous)
                .fill(Palette.canvas.shadow(.drop(color: .black.opacity(0.15), radius: 10)))
                .ignoresSafeArea(edges: .bottom)
        }
        .animation(.snappy, value: live.trip?.phase)
    }
}

/// The words for each part of a ride, shared by the card and the Overview banner.
extension LivePhase {
    var title: String {
        switch self {
        case .finding: "Finding your Zoox"
        case .toPickup: "On its way to you"
        case .atPickup: "Your Zoox is here"
        case .riding: "Riding now"
        }
    }
}

extension LiveTrip {
    /// What's happening right now, in words.
    var title: String { isPullingOver ? "Finding a spot to pull over" : phase.title }
}

/// Times that tick while a ride is on screen.
enum LiveClock {
    static func minutes(until arrival: Date, now: Date) -> Int { max(1, Int((arrival.timeIntervalSince(now) / 60).rounded(.up))) }

    static func stopwatch(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
    }
}

// MARK: - Riding

/// Just the arrival time, the car to look for and a way to the details, like Zoox's own panel.
private struct ActiveRideCard: View {
    @Environment(LiveRide.self) private var live
    let trip: LiveTrip
    @State private var showingDetails = false

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            HStack(alignment: .center, spacing: 16) {
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    VStack(alignment: .leading, spacing: 8) {
                        headline(now: context.date).lineLimit(2).minimumScaleFactor(0.8)
                        subline(now: context.date).foregroundStyle(Palette.zooxDim)
                        if trip.phase == .toPickup, live.arrival != nil, let name = trip.pickup.name {
                            Text("Pickup at \(name)").font(.zooxBody).foregroundStyle(Palette.zooxDim)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                // Once on board there's no car left to look for.
                if let plate = trip.plate, trip.phase == .toPickup || trip.phase == .atPickup {
                    CarToLookFor(plate: plate)
                }
            }
            if live.mode != .demo, live.location.isDenied, trip.vehicle == nil { LocationOffNotice() }
            HStack(spacing: 14) {
                if live.mode == .demo {
                    Button { live.stopDemo() } label: { Text("End demo").frame(maxWidth: .infinity) }
                        .accessibilityIdentifier("live-stop-demo")
                }
                Button {
                    Haptic.soft()
                    showingDetails = true
                } label: {
                    Label("Trip details", systemImage: "point.topleft.down.to.point.bottomright.curvepath").frame(maxWidth: .infinity)
                }
                .accessibilityIdentifier("live-details")
            }
            .buttonStyle(.pillQuiet)
        }
        .bottomPanel(isPresented: $showingDetails) { LiveDetailsView() }
    }

    private func headline(now: Date) -> Text {
        let plain = Font.zooxTitle, strong = AppFont.zoox(27, strong: true, relativeTo: .title)
        guard !trip.isPullingOver, let arrival = live.arrival else { return Text(trip.title).font(plain) }
        let minutes = Text("\(LiveClock.minutes(until: arrival, now: now)) min").font(strong)
        return Text("\(Text(trip.phase == .riding ? "Arriving in" : "See you in").font(plain)) \(minutes)")
    }

    private func subline(now: Date) -> Text {
        guard let arrival = live.arrival else {
            let place = trip.phase == .riding ? trip.dropoff.name.map { "Going to \($0)" } : trip.pickup.name.map { "Pickup at \($0)" }
            return Text(place ?? "Details show up as Zoox sends them").font(.zooxBody)
        }
        let time = Text(Fmt.time(max(arrival, now))).font(AppFont.zoox(17, strong: true, relativeTo: .body))
        return Text("\(Text(trip.phase == .riding ? "Getting to your stop at" : "Pickup time").font(.zooxBody)) \(time)")
    }
}

private struct CarToLookFor: View {
    let plate: String

    var body: some View {
        VStack(spacing: 6) {
            Text("License plate").font(.zooxSmall).foregroundStyle(Palette.zooxDim)
            Text(plate)
                .font(AppFont.zoox(18, strong: true, relativeTo: .headline)).tracking(1.5)
                .lineLimit(1).minimumScaleFactor(0.6)
                .padding(.horizontal, 10).padding(.vertical, 7)
                .overlay { RoundedRectangle(cornerRadius: 9, style: .continuous).strokeBorder(Palette.zooxRule, lineWidth: 1.5) }
        }
        .accessibilityElement(children: .combine)
    }
}

private struct LocationOffNotice: View {
    @Environment(\.openURL) private var openURL

    var body: some View {
        VStack(spacing: 10) {
            Notice(tone: .info, text: "Turn on location for this app to see your Zoox move on the map.")
            Button("Open Settings") {
                if let url = URL(string: UIApplication.openSettingsURLString) { openURL(url) }
            }
            .buttonStyle(.pillQuiet)
        }
        .frame(maxWidth: .infinity)
    }
}

// MARK: - No ride yet

private struct IdleRideCard: View {
    @Environment(LiveRide.self) private var live
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 14) {
                Circle().fill(Palette.zooxDim).frame(width: 9, height: 9)
                VStack(alignment: .leading, spacing: 3) {
                    Text("No ride right now").font(.zooxHeading).lineLimit(1).minimumScaleFactor(0.7)
                    Text(subtitle).font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                }
                Spacer(minLength: 0)
            }
            if let problem = live.problem { Notice(tone: .warn, text: problem) }
            if live.location.isDenied { LocationOffNotice() }
            HStack(spacing: 10) {
                if store.isConnected {
                    Button { Task { await live.check(manual: true) } } label: {
                        Group {
                            if live.checkingManually { ProgressView().tint(Palette.onInk) } else { Text("Check now") }
                        }
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.pill)
                    .disabled(live.checkingManually)
                    .accessibilityIdentifier("live-check")
                } else {
                    Button {
                        router.signInTarget = nil
                        router.showSignIn = true
                    } label: { Text("Connect Zoox").frame(maxWidth: .infinity) }
                    .buttonStyle(.pill)
                }
                Button { live.startDemo() } label: { Text("See a demo").frame(maxWidth: .infinity) }
                    .buttonStyle(.pillQuiet)
                    .accessibilityIdentifier("live-demo")
            }
        }
    }

    private var subtitle: String {
        guard store.isConnected else { return "Connect your Zoox account and your ride shows up here by itself." }
        guard let at = live.lastChecked else { return "Book in the Zoox app and your ride shows up here by itself." }
        let newest = live.newestStatus.map { " Your latest trip is \"\($0)\"." } ?? ""
        return "Checked at \(Fmt.time(at)).\(newest) Book in the Zoox app and it shows up here by itself."
    }
}

