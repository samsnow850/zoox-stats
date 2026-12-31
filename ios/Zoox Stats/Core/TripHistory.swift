import Foundation

nonisolated struct RouteTiming {
    typealias Time = (id: String, minutes: Double)
    let count: Int
    let fastest: Time
    let slowest: Time
    let median: Double

    init?(_ rides: [Ride]) {
        let times = rides.compactMap { ride -> Time? in
            guard let duration = Stats.rideMinutes(ride), !duration.estimated else { return nil }
            return (ride.id, duration.minutes)
        }.sorted { $0.minutes < $1.minutes }
        guard times.count >= 2, let first = times.first, let last = times.last else { return nil }
        count = times.count
        fastest = first
        slowest = last
        median = (times[(count - 1) / 2].minutes + times[count / 2].minutes) / 2
    }
}

nonisolated struct RideFilters: Equatable {
    enum Fare: String, CaseIterable { case all = "All fares", free = "Free", paid = "Paid" }
    var fare: Fare = .all
    var city: String?
    var place: String?

    static func cityName(_ ride: Ride) -> String? {
        HomeData.city(of: ride)?.city ?? ride.city ?? City.of(ride.pickup) ?? City.of(ride.dropoff)
    }

    func matches(_ ride: Ride) -> Bool {
        if let city, Self.cityName(ride) != city { return false }
        if let place, Stats.placeKey(ride.pickup) != place && Stats.placeKey(ride.dropoff) != place { return false }
        switch fare {
        case .all: return true
        case .free: return ZooxFare.isFree(ride)
        case .paid: return ZooxFare.paidCents(ride) != nil
        }
    }
}

nonisolated struct MonthlyFare {
    var paid = 0
    var saved = 0
    var unknown = 0
    var missingEstimate = 0
    var known = 0

    init(_ rides: [Ride]) {
        for ride in rides {
            if let amount = ZooxFare.paidCents(ride) {
                paid += amount
            } else if ZooxFare.isFree(ride) {
                if let value = ZooxFare.estimateCents(ride) { saved += value }
                else { missingEstimate += 1 }
            } else {
                unknown += 1
                continue
            }
            known += 1
        }
    }

    var label: String {
        guard known > 0 else { return "No known fares" }
        let savings = saved > 0 ? "≈ " + Fmt.money(saved) : (missingEstimate > 0 ? "–" : Fmt.money(0))
        let suffix = unknown + missingEstimate > 0 ? " · Partial" : ""
        return "Paid \(Fmt.money(paid)) · Saved \(savings)" + suffix
    }
}
