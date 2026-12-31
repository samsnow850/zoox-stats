import SwiftUI

struct LiveRideBanner: View {
    @Environment(LiveRide.self) private var live

    var body: some View {
        if live.trip?.phase == .riding {
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    LiveDot()
                    Text("You’re on a trip right now").font(.zooxHeading)
                }
                TimelineView(.periodic(from: .now, by: 1)) { context in
                    HStack(spacing: 8) {
                        number(live.mph.map { Fmt.int($0) } ?? "–", "mph")
                        number(live.metersLeft.map { Fmt.fixed($0 / TripParser.metersPerMile, 1) } ?? "–", "Miles to go")
                        number(live.boardedAt.map { Self.stopwatch(context.date.timeIntervalSince($0)) } ?? "–", "Riding time")
                    }
                }
            }
            .padding(18)
            .background(Palette.soft, in: .rect(cornerRadius: 20))
            .allowsHitTesting(false)
            .accessibilityIdentifier("live-ride-banner")
        }
    }

    static func stopwatch(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds))
        let h = s / 3600, m = (s % 3600) / 60, sec = s % 60
        return h > 0 ? String(format: "%d:%02d:%02d", h, m, sec) : String(format: "%d:%02d", m, sec)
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
