import Foundation

/// What a ride cost, or would have cost. Uses the prices on Zoox's own "Ride pricing" page for Las Vegas,
/// the one city that charges (December 2026). Resort, event, airport and surge charges can't be known, so they're left out.
nonisolated enum ZooxFare {
    static let baseCents = 1_200.0
    static let perMileCents = 150.0
    static let perMinuteCents = 40.0
    /// Nevada's Transportation Connection Tax.
    static let tax = 0.03

    /// Cities where Zoox says rides are free for now, by service area id and by name.
    static let freeCities = ["sanFrancisco": "San Francisco", "austin": "Austin", "miami": "Miami"]

    /// Real money charged. A $0 fare counts as not paid.
    static func paidCents(_ r: Ride) -> Int? { r.amountCents.flatMap { $0 > 0 ? $0 : nil } }

    /// Zoox charged $0, or sent no fare in a city where rides are free.
    static func isFree(_ r: Ride) -> Bool {
        if let c = r.amountCents { return c <= 0 }
        return HomeData.city(of: r).map { freeCities[$0.id] != nil } ?? false
    }

    /// Every part of an estimated price, in cents.
    struct Estimate {
        var miles: Double
        var minutes: Double
        var base: Int
        var distance: Int
        var time: Int
        var tax: Int
        var total: Int { base + distance + time + tax }
    }

    static func estimate(_ r: Ride) -> Estimate? {
        guard let miles = Stats.rideMiles(r)?.miles else { return nil }
        let minutes = Stats.rideMinutes(r)?.minutes ?? 0
        let base = Int(baseCents)
        let distance = Int((perMileCents * miles).rounded())
        let time = Int((perMinuteCents * minutes).rounded())
        return Estimate(
            miles: miles, minutes: minutes, base: base, distance: distance, time: time,
            tax: Int((Double(base + distance + time) * tax).rounded())
        )
    }

    static func estimateCents(_ r: Ride) -> Int? { estimate(r)?.total }

    /// What was paid, or the estimate when nothing was.
    static func valueCents(_ r: Ride) -> Int? { paidCents(r) ?? estimateCents(r) }

    /// All of these rides added up: "$62.10", or "≈ $62.10" when some prices are estimates.
    static func totalLabel(_ rides: [Ride]) -> String? {
        let values = rides.compactMap(valueCents)
        guard !values.isEmpty else { return nil }
        let exact = rides.allSatisfy { paidCents($0) != nil }
        return (exact ? "" : "≈ ") + Fmt.money(values.reduce(0, +))
    }
}
