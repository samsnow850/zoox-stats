import SwiftUI

/// The small "i" that explains an estimated price. Opens the pricing page.
struct FareInfoButton: View {
    let topic: PricingTopic
    var label = "About this price"
    @Environment(RiderSession.self) private var rider: RiderSession?
    @State private var open = false

    var body: some View {
        Button {
            Haptic.tick()
            open = true
        } label: {
            Image(systemName: "info.circle.fill")
                .font(.system(size: 14, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .frame(width: 30, height: 30)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(label)
        .accessibilityIdentifier("fare-info")
        .sheet(isPresented: $open) {
            if rider != nil {
                RiderPageLayer(back: { open = false }) { PricingPage(topic: topic) }
            } else {
                PricingPage(topic: topic).presentationDetents([.large])
            }
        }
    }
}

/// What a ride cost. Free rides show the estimated price crossed out, with an "i" that explains it.
struct FareLabel: View {
    let ride: Ride
    var font: Font = .subheadline.weight(.medium)
    var freeLabel = "Free"

    var body: some View {
        let free = ZooxFare.isFree(ride)
        if let paid = ZooxFare.paidCents(ride) {
            Text(Fmt.money(paid)).font(font.monospacedDigit()).foregroundStyle(Palette.zooxDim)
        } else if let e = ZooxFare.estimate(ride) {
            HStack(spacing: 0) {
                VStack(alignment: .trailing, spacing: 1) {
                    Text(free ? Fmt.money(e.total) : "≈ \(Fmt.money(e.total))")
                        .font(font.monospacedDigit())
                        .strikethrough(free)
                        .foregroundStyle(Palette.zooxDim)
                        .accessibilityLabel(free ? "Free ride, about \(Fmt.money(e.total)) if charged" : "About \(Fmt.money(e.total))")
                    if free { Text(freeLabel).font(AppFont.zoox(12.5, strong: true, relativeTo: .caption)).foregroundStyle(Palette.accent) }
                }
                FareInfoButton(topic: .ride(ride, e, free: free))
            }
        } else {
            Text(free ? freeLabel : "–").font(font).foregroundStyle(free ? Palette.accent : .secondary)
        }
    }
}

#Preview("Trip totals") {
    VStack(alignment: .trailing, spacing: 20) {
        ForEach([0, 2345, -1], id: \.self) { amount in
            let ride = Ride(id: "example", miles: 4, durationMinutes: 16,
                            amountCents: amount < 0 ? nil : amount, pickup: .empty, dropoff: .empty)
            FareLabel(ride: ride, font: .zooxHeading, freeLabel: Fmt.money(0))
        }
    }
    .padding(24)
    .background(Palette.zooxPage)
}
