import Foundation

/// One part of a live trip as Zoox planned it: how long and how far it is, and where it ends.
nonisolated struct LiveLeg: Equatable {
    var seconds: Double
    var meters: Double
    var end: Coordinate?
    /// True when Zoox says this part ends at the drop-off, false for the pickup, nil when it doesn't say.
    var endsAtDropoff: Bool?

    var secondsPerMeter: Double { seconds / meters }
}

/// How long Zooxes really take around here, learned from the rider's own trips.
nonisolated struct ZooxHabits: Equatable {
    /// Time every ride needs whatever its length, like pulling in and out.
    var fixedSeconds = 0.0
    var secondsPerMeter = 1 / (Stats.cityMph / 2.23694)
    /// How much longer Zoox's way is than a straight line.
    var detour = 1.4

    func seconds(for meters: Double) -> Double {
        // Nearly there, most of the fixed time is already behind.
        fixedSeconds * min(1, meters / 800) + secondsPerMeter * meters
    }
}

/// Everything that says how long the rest of the drive takes.
nonisolated struct ArrivalClues {
    var habits = ZooxHabits()
    /// Pace of the drive to the next stop, from Zoox's own planned time.
    var zooxPace: Double?
    /// Pace in the traffic right now, from Apple Maps.
    var trafficPace: Double?
    /// What this ride has done so far while the app was watching.
    var watchedSeconds = 0.0
    var watchedMeters = 0.0

    func secondsLeft(_ route: PlannedRoute, along: Double, car: Coordinate, goal: Coordinate) -> Double {
        var meters = max(0, route.path.total - along)
        // Zoox often takes a longer way than Apple's fastest one.
        if route.source == .apple || route.source == .straight { meters = max(meters, PathWalker.meters(car, goal) * habits.detour) }

        var own = habits.seconds(for: meters)
        if route.source == .history, let whole = route.seconds, route.path.total > 0 {
            own = (own + whole * meters / route.path.total) / 2
        }
        if let trafficPace { own = max(own, trafficPace * meters) }
        own *= tonight(ahead: meters)

        // Zoox's plan wins, unless it couldn't be right.
        if let zooxPace, zooxPace * meters >= own * 0.5 { return zooxPace * meters }
        return own
    }

    /// Above 1 when this ride is going slower than usual. Counts for more the longer we've watched.
    private func tonight(ahead: Double) -> Double {
        guard watchedMeters > 800 else { return 1 }
        let expected = max(habits.secondsPerMeter, trafficPace ?? 0) * watchedMeters
        let ratio = min(max(watchedSeconds / expected, 0.7), 1.8)
        return 1 + (ratio - 1) * min(0.5, watchedMeters / (watchedMeters + ahead))
    }
}
