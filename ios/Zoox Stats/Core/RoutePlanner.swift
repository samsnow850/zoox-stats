import Foundation

/// The way to the next stop, and how sure we are that Zoox drives it.
nonisolated struct PlannedRoute {
    enum Source {
        /// Zoox sent the route itself.
        case zoox
        /// A Zoox took these streets to the same place on an earlier ride.
        case history
        case apple
        /// Nothing better was found: a straight line.
        case straight

        var title: String {
            switch self {
            case .zoox: "Zoox's own route"
            case .history: "Your past rides"
            case .apple: "Apple Maps"
            case .straight: "Not known yet"
            }
        }
    }

    var path: PathWalker
    var source: Source
    /// Time for the whole path, when the source knows it.
    var seconds: Double?
}

nonisolated enum RoutePlanner {
    /// Farther than this from the line means the car went another way. City GPS is often 30 m off.
    static let offRouteMeters = 60.0
    private static let nearbyMeters = 60_000.0

    /// The part of Zoox's planned route between the car and its next stop.
    static func zoox(_ plan: [Coordinate]?, car: Coordinate, goal: Coordinate) -> PlannedRoute? {
        guard let plan, plan.count >= 8 else { return nil }
        return stretch(PathWalker(points: plan), car: car, goal: goal).map { PlannedRoute(path: $0, source: .zoox, seconds: nil) }
    }

    /// The newest earlier ride that ended at the same place and drove past where the car is now, in the same direction.
    static func history(_ rides: [Ride], car: Coordinate, heading: Double?, goal: Coordinate) -> PlannedRoute? {
        let same = rides.filter { r in
            guard let path = r.path, path.count >= 8, let end = path.last else { return false }
            return PathWalker.meters(end, goal) < 150
        }
        for ride in same.sorted(by: { ($0.startTime ?? .distantPast) > ($1.startTime ?? .distantPast) }) {
            guard let path = ride.path else { continue }
            let whole = PathWalker(points: path)
            guard let rest = stretch(whole, car: car, goal: goal), let start = rest.at(0) else { continue }
            if let heading, turn(heading, start.heading) > 75 { continue }
            let pace = ride.durationMinutes.flatMap { whole.total > 300 ? $0 * 60 / whole.total : nil }
            return PlannedRoute(path: rest, source: .history, seconds: pace.map { $0 * rest.total })
        }
        return nil
    }

    /// Cuts out the part from the car to the goal. Nil when the path misses either one.
    private static func stretch(_ path: PathWalker, car: Coordinate, goal: Coordinate) -> PathWalker? {
        let from = path.nearest(car)
        guard from.gap <= offRouteMeters else { return nil }
        let to = path.nearest(goal, from: from.along)
        guard to.gap <= 200, to.along > from.along, let start = path.at(from.along), let end = path.at(to.along) else { return nil }
        // Both tails end the same way, so the difference in length is what lies between.
        let between = start.ahead.dropLast(max(0, end.ahead.count - 1))
        return PathWalker(points: Array(between) + [end.position])
    }

    /// Smallest angle between two compass directions.
    static func turn(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: 360)
        return min(d, 360 - d)
    }

    static func habits(_ rides: [Ride], near place: Coordinate) -> ZooxHabits {
        var drives: [(meters: Double, seconds: Double)] = [], detours: [Double] = []
        for ride in rides.sorted(by: { ($0.startTime ?? .distantPast) > ($1.startTime ?? .distantPast) }) {
            guard drives.count < 80 else { break }
            guard let a = ride.pickup.coordinate, let b = ride.dropoff.coordinate, PathWalker.meters(a, place) < nearbyMeters,
                  let miles = Stats.rideMiles(ride), !miles.estimated, miles.miles > 0.3,
                  let time = Stats.rideMinutes(ride), !time.estimated else { continue }
            let meters = miles.miles * TripParser.metersPerMile, straight = PathWalker.meters(a, b)
            let pace = time.minutes * 60 / meters
            // Skips rides slower than walking or faster than a highway: their times are wrong.
            guard pace > 0.03, pace < 0.8 else { continue }
            drives.append((meters, time.minutes * 60))
            if straight > 400 { detours.append(meters / straight) }
        }
        var out = ZooxHabits()
        if drives.count >= 5 { out.secondsPerMeter = median(drives.map { $0.seconds / $0.meters }) }
        if drives.count >= 8, let line = fit(drives) {
            out.fixedSeconds = line.fixed
            out.secondsPerMeter = line.pace
        }
        if detours.count >= 5 { out.detour = min(max(median(detours), 1), 2.5) }
        return out
    }

    /// Splits ride times into a fixed part and a part per meter, ignoring odd rides. Short trips are slower per mile than long ones.
    private static func fit(_ drives: [(meters: Double, seconds: Double)]) -> (fixed: Double, pace: Double)? {
        var slopes: [Double] = []
        for (i, a) in drives.enumerated() {
            for b in drives[(i + 1)...] where abs(a.meters - b.meters) > 500 {
                slopes.append((a.seconds - b.seconds) / (a.meters - b.meters))
            }
        }
        guard slopes.count >= 20 else { return nil }
        let pace = median(slopes)
        guard pace > 0.03, pace < 0.8 else { return nil }
        let fixed = median(drives.map { $0.seconds - pace * $0.meters })
        guard fixed >= 0, fixed <= 420 else { return nil }
        return (fixed, pace)
    }

    /// Zoox's planned drive to the next stop.
    static func leg(_ legs: [LiveLeg], to goal: Coordinate, riding: Bool) -> LiveLeg? {
        legs.last { $0.endsAtDropoff == riding } ?? legs.last { leg in
            leg.endsAtDropoff == nil && leg.end.map { PathWalker.meters($0, goal) < 300 } == true
        }
    }

    private static func median(_ v: [Double]) -> Double { v.sorted()[v.count / 2] }
}
