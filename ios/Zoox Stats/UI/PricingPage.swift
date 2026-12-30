import SwiftUI

/// What the pricing page explains: one ride, or every ride added up.
enum PricingTopic {
    case ride(Ride, ZooxFare.Estimate, free: Bool)
    case total(WrappedStats)
}

/// Laid out like the "Ride pricing" screen in the Zoox app: pale header, sage page, bold headings, thin dividers.
struct PricingPage: View {
    let topic: PricingTopic

    var body: some View {
        RideInfoSheet(title: "Ride pricing", closeId: "pricing-close") {
            switch topic {
            case let .ride(ride, estimate, free): RidePricing(ride: ride, estimate: estimate, free: free)
            case let .total(stats): TotalPricing(stats: stats)
            }
            ZooxRule()
            PublishedPrices()
            ZooxRule()
            PricingText("Estimated by this app from Zoox's published prices. It isn't a Zoox receipt.", muted: true)
        }
    }
}

/// Totals are calculated only when the rider opens a section's info button.
struct RideSummaryPage: View {
    let title: String
    let stats: WrappedStats
    let filtered: Bool
    let month: Date?

    var body: some View {
        RideInfoSheet(title: title, closeId: "ride-summary-close") {
            VStack(alignment: .leading, spacing: 14) {
                PricingHeading(filtered ? "Matching rides" : "Trip summary")
                PricingLine("Rides", Fmt.int(stats.rideCount))
                if stats.avgMiles != nil {
                    PricingLine("Distance", approximate(stats.estimatedMilesRides, Fmt.miles(stats.totalMiles)))
                }
                if stats.avgMinutes != nil {
                    PricingLine("Time riding", approximate(stats.estimatedMinutesRides, Fmt.duration(stats.totalMinutes)))
                }
                if let wait = stats.averageWait { PricingLine("Average wait", Fmt.wait(wait)) }
                if stats.uniquePlaces > 0 { PricingLine("Places visited", Fmt.int(stats.uniquePlaces)) }
                if stats.uniqueVehicles > 0 { PricingLine("Different Zooxes", Fmt.int(stats.uniqueVehicles)) }
            }
            .environment(\.countSection, "Trip summary")
            if stats.rideCount > 1 && (stats.avgMiles != nil || stats.avgMinutes != nil) {
                ZooxRule()
                VStack(alignment: .leading, spacing: 14) {
                    PricingHeading("Average ride")
                    if let miles = stats.avgMiles {
                        PricingLine("Distance", approximate(stats.estimatedMilesRides, Fmt.miles(miles)))
                    }
                    if let minutes = stats.avgMinutes {
                        PricingLine("Duration", approximate(stats.estimatedMinutesRides, Fmt.duration(minutes)))
                    }
                }
                .environment(\.countSection, "Average ride")
            }
            ZooxRule()
            VStack(alignment: .leading, spacing: 14) {
                PricingHeading("Ride pricing")
                if stats.freeRides > 0 { PricingLine("Free rides", Fmt.int(stats.freeRides)) }
                if let paid = stats.totalSpendCents {
                    PricingLine(stats.spendKnownRides == stats.rideCount ? "You paid" : "Recorded payments", Fmt.money(paid))
                }
                if stats.freeEstimates > 0 { PricingLine("Estimated savings", Fmt.money(stats.freeValueCents)) }
                if stats.estimatedValueCents != nil, let total = stats.totalValueCents {
                    PricingLine("Estimated total value", "≈ " + Fmt.money(total), strong: true)
                    PricingText("Includes recorded payments and estimated fares for free rides or trips without a recorded price.", muted: true)
                } else if stats.totalSpendCents == nil {
                    PricingText("No fare information available.", muted: true)
                }
            }
        }
        .environment(\.countSection, "Trip summary pricing")
        .safeAreaInset(edge: .bottom, spacing: 0) {
            if let month {
                NavigationLink {
                    WeekShareView(month: month)
                        .toolbar(.visible, for: .navigationBar)
                } label: {
                    Label(filtered ? "Share all rides this month" : "Share your rides", systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.pill)
                .accessibilityIdentifier("share-month")
                .padding(.horizontal, 24)
                .padding(.vertical, 10)
                .background(Palette.zooxPage)
            }
        }
    }

    private func approximate(_ estimatedCount: Int, _ value: String) -> String {
        estimatedCount > 0 ? "≈ " + value : value
    }
}

private struct RideInfoSheet<Content: View>: View {
    let title: String
    let closeId: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            ZooxSheetHeader(title: title, closeId: closeId)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) { content }
                .padding(.horizontal, 24).padding(.top, 28).padding(.bottom, 40)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(.primary)
        .background(Palette.zooxPage.ignoresSafeArea())
    }
}

/// The trip, then every part of its price.
private struct RidePricing: View {
    let ride: Ride
    let estimate: ZooxFare.Estimate
    let free: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PricingHeading("Your trip")
            ZooxTripFacts(miles: Fmt.miles(estimate.miles), minutes: Fmt.duration(estimate.minutes))
            ZooxStops {
                ZooxStopRow(name: Stats.placeLabel(ride.pickup), time: Fmt.time(ride.pickupTime, in: Stats.rideCalendar(ride).timeZone))
            } dropoff: {
                ZooxStopRow(name: Stats.placeLabel(ride.dropoff), time: Fmt.time(ride.displayDropoffTime, in: Stats.rideCalendar(ride).timeZone))
            }
        }
        ZooxRule()
        VStack(alignment: .leading, spacing: 14) {
            PricingHeading(free ? "This ride was free" : "Estimated price")
            PricingText(free
                ? "Zoox didn't charge you. Here's about what it would have cost if they had:"
                : "Zoox didn't send a price for this ride. Here's our best estimate:")
            PricingLine("Base fare", Fmt.money(estimate.base))
            PricingLine("\(Fmt.miles(estimate.miles)) × $1.50", Fmt.money(estimate.distance))
            PricingLine("\(Fmt.duration(estimate.minutes)) × $0.40", Fmt.money(estimate.time))
            PricingLine("3% Transportation Connection Tax", Fmt.money(estimate.tax))
            ZooxRule()
            PricingLine("Estimated price", Fmt.money(estimate.total), strong: true, struck: free)
            if free { PricingLine("You paid", "Free", strong: true) }
        }
    }
}

/// What was paid, what was free, and both together.
private struct TotalPricing: View {
    let stats: WrappedStats

    var body: some View {
        let estimated = stats.estimatedValueCents ?? 0
        let other = stats.rideCount - stats.paidRides - stats.freeRides
        VStack(alignment: .leading, spacing: 14) {
            PricingHeading("All your rides")
            PricingText("What you paid, plus about what your free rides would have cost:")
            PricingLine("You paid · \(rides(stats.paidRides))", Fmt.money(stats.totalSpendCents ?? 0))
            if stats.freeRides > 0 { PricingLine("Free · \(rides(stats.freeRides))", "≈ \(Fmt.money(stats.freeValueCents))", struck: true) }
            if other > 0 { PricingLine("No price on record · \(rides(other))", "≈ \(Fmt.money(estimated - stats.freeValueCents))") }
            ZooxRule()
            PricingLine("All rides total", (estimated > 0 ? "≈ " : "") + Fmt.money(stats.totalValueCents ?? 0), strong: true)
        }
    }

    private func rides(_ n: Int) -> String { "\(Fmt.int(n)) \(n == 1 ? "ride" : "rides")" }
}

/// Zoox's own price list, city by city.
private struct PublishedPrices: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            PricingHeading("Las Vegas")
            PricingText("Total price is based on:")
            VStack(alignment: .leading, spacing: 6) {
                bullet("Base fare of $12 + $1.50/mile + $0.40/min")
                bullet("Variable charges, such as resort, special event (up to $40), airport or toll fees")
                bullet("3% Transportation Connection Tax")
            }
            PricingText("Zoox can also raise or lower prices with demand. Our estimates leave out the variable charges and demand pricing, so a real price could be different.")
        }
        ZooxRule()
        VStack(alignment: .leading, spacing: 14) {
            PricingHeading("San Francisco, Austin, Miami")
            PricingText("For a limited time, Zoox rides are free. We use the Las Vegas prices to estimate what they'd cost.")
        }
    }

    private func bullet(_ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text("•").accessibilityHidden(true)
            PricingText(text)
        }
        .padding(.leading, 8)
    }
}

// MARK: - Pieces

private struct PricingHeading: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).font(.zooxHeading).accessibilityAddTraits(.isHeader) }
}

private struct PricingText: View {
    let text: String
    var muted = false
    init(_ text: String, muted: Bool = false) { self.text = text; self.muted = muted }
    var body: some View {
        Text(text)
            .font(muted ? .zooxSmall : .zooxBody)
            .foregroundStyle(muted ? Palette.zooxDim : .primary)
            .lineSpacing(3)
            .fixedSize(horizontal: false, vertical: true)
    }
}

private struct PricingLine: View {
    let label: String
    let value: String
    var strong = false
    var struck = false
    init(_ label: String, _ value: String, strong: Bool = false, struck: Bool = false) {
        self.label = label
        self.value = value
        self.strong = strong
        self.struck = struck
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(label).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            StatValueText(label: label, value: value).monospacedDigit().strikethrough(struck).layoutPriority(1)
        }
        .font(strong ? .zooxHeading : .zooxBody)
        .accessibilityElement(children: .combine)
    }
}
