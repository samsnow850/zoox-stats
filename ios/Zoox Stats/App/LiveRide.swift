import CoreLocation
import Foundation
import MapKit
import Observation
import UIKit

/// Everything the live map needs: the ride in progress, where the car is, and the road ahead.
@MainActor
@Observable
final class LiveRide {
    enum Mode { case none, zoox, demo }

    private(set) var mode: Mode = .none
    private(set) var trip: LiveTrip?
    /// True only while the rider asked for a check, so background checks don't flash a spinner.
    private(set) var checkingManually = false
    private(set) var lastChecked: Date?
    /// The status of the newest trip Zoox listed, shown when no ride is found.
    private(set) var newestStatus: String?
    private(set) var problem: String?
    /// When the rider got in. Nil when Zoox didn't say and we didn't see it happen.
    private(set) var boardedAt: Date?
    /// Where the car has been since we started watching.
    private(set) var trail: [Coordinate] = []
    /// The drive to the next stop, trimmed to the part still ahead.
    private(set) var ahead: [Coordinate] = []
    private(set) var metersLeft: Double?
    /// Our own arrival time, worked out from the route above.
    private(set) var routeArrival: Date?
    /// Zoox's own arrival time, when it sends one.
    private(set) var zooxArrival: Date?
    /// Fastest speed and distance seen since we started watching this ride.
    private(set) var topMph: Double = 0
    private(set) var trackedMeters: Double = 0
    let location = LocationTracker()

    private var demoVehicle: Coordinate?
    private var demoHeading: Double?
    private var demoMph: Double?
    /// Coordinates looked up for stops Zoox only named.
    private var resolved: [String: Coordinate] = [:]

    @ObservationIgnored private weak var store: RideStore?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var demoTask: Task<Void, Never>?
    /// How many live maps are on screen. Two overlap for a moment when switching tabs.
    @ObservationIgnored private var viewers = 0
    private var viewing: Bool { viewers > 0 }
    @ObservationIgnored private var checking = false
    @ObservationIgnored private var oldestFirst = Set<String>()
    @ObservationIgnored private var geocoding = Set<String>()
    private var route: PlannedRoute?
    /// Meters of `route` already behind the car.
    @ObservationIgnored private var along = 0.0
    /// Position updates in a row that were away from the route.
    @ObservationIgnored private var strayed = 0
    @ObservationIgnored private var plan: [Coordinate]?
    private var clues = ArrivalClues()
    /// Zoox's plan for the drive to the next stop, and whether its time counts down as the car drives.
    @ObservationIgnored private var leg: LiveLeg?
    @ObservationIgnored private var legArrival: Date?
    @ObservationIgnored private var lastMove: Date?
    @ObservationIgnored private var askingTraffic = false
    @ObservationIgnored private var trafficAt = Date.distantPast
    @ObservationIgnored private var routing = false
    @ObservationIgnored private var routeTarget: Coordinate?
    @ObservationIgnored private var routedAt = Date.distantPast

    init() {
        location.onFix = { [weak self] _ in self?.moved() }
    }

    // MARK: Derived

    var isLive: Bool { trip != nil }

    /// Where the car is: Zoox's own position when it sends one, otherwise this phone once the rider is on board.
    var vehicle: Coordinate? {
        if mode == .demo { return demoVehicle }
        guard let trip else { return nil }
        return trip.vehicle ?? (trip.phase == .riding ? location.coordinate : nil)
    }

    var heading: Double? {
        if mode == .demo { return demoHeading }
        return trip?.vehicle != nil ? trip?.heading : location.course
    }

    /// Only known while riding: it's the phone's own speed.
    var mph: Double? {
        if mode == .demo { return demoMph }
        return trip?.phase == .riding ? location.mph : nil
    }

    func coordinate(for place: Place) -> Coordinate? { place.coordinate ?? place.name.flatMap { resolved[$0] } }
    var pickup: Coordinate? { trip.flatMap { coordinate(for: $0.pickup) } }
    var dropoff: Coordinate? { trip.flatMap { coordinate(for: $0.dropoff) } }

    /// The next stop: the pickup spot until the rider is on board, then the drop-off.
    var target: Coordinate? {
        guard let trip else { return nil }
        switch trip.phase {
        case .riding: return dropoff
        case .toPickup, .atPickup: return pickup
        case .finding: return nil
        }
    }

    var arrival: Date? {
        guard let trip, trip.phase == .riding || trip.phase == .toPickup else { return nil }
        return arrivalFromZoox ? zooxArrival : routeArrival
    }

    /// Zoox knows its own plans best, unless its time couldn't be right for the distance left.
    var arrivalFromZoox: Bool {
        guard let zooxArrival else { return false }
        let left = zooxArrival.timeIntervalSinceNow
        guard left >= (metersLeft ?? 0) / 25 else { return false }
        // A time set at booking can be long out of date. Half of what the drive needs isn't believable.
        guard let own = routeArrival?.timeIntervalSinceNow, own > 240 else { return true }
        return left >= own * 0.5
    }

    /// Where the arrival time comes from, in words.
    var arrivalNote: String {
        if arrivalFromZoox { return "Zoox's time" }
        if clues.zooxPace != nil { return "From Zoox's planned drive time" }
        return clues.trafficPace != nil ? "Estimated from traffic and your past rides" : "Estimated from your past rides"
    }

    var routeSource: PlannedRoute.Source? { route?.source }

    // MARK: Lifecycle

    func start(store: RideStore) {
        self.store = store
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.check()
                let wait: Double = self.mode == .zoox ? 10 : (self.viewing ? 15 : 30)
                try? await Task.sleep(for: .seconds(wait))
            }
        }
    }

    func setForeground(_ active: Bool) {
        if active {
            if let store { start(store: store) }
            updateSensors()
        } else {
            loop?.cancel()
            loop = nil
            location.stop()
        }
    }

    /// Call when the live map appears and disappears. Location is only asked for while it's open.
    func setViewing(_ on: Bool) {
        viewers = max(0, viewers + (on ? 1 : -1))
        updateSensors()
        if on, mode == .none { Task { await check() } }
    }

    private func updateSensors() {
        if mode == .zoox || (viewing && mode == .none) { location.start(asking: viewing) } else { location.stop() }
        // Keep the screen on while watching a ride.
        UIApplication.shared.isIdleTimerDisabled = viewing && isLive
    }

    // MARK: Checking Zoox

    /// Asks Zoox whether a ride is in progress on any signed-in account.
    func check(manual: Bool = false) async {
        guard mode != .demo, let store, !checking else { return }
        let ids = store.connectedAccountIds
        guard !ids.isEmpty else {
            if mode == .zoox { clear() }
            problem = nil
            return
        }
        checking = true
        checkingManually = manual
        defer {
            checking = false
            checkingManually = false
        }

        var found: LiveTrip?
        var failed = false
        for id in ids {
            do {
                var raw = try await store.fetchTrips(account: id, newest: oldestFirst.contains(id))
                if !oldestFirst.contains(id), LiveTripParser.looksAscending(raw), store.account(id)?.settledIds?.isEmpty == false {
                    oldestFirst.insert(id)
                    raw = try await store.fetchTrips(account: id, newest: true)
                }
                newestStatus = Self.newest(raw) ?? newestStatus
                if let active = LiveTripParser.firstActive(raw, accountId: id) {
                    found = active
                    break
                }
            } catch {
                // Leaving the app cancels the request; that isn't a problem worth showing.
                if Task.isCancelled { return }
                failed = true
                problem = error.localizedDescription
                print("[Live] check failed: \(error.localizedDescription)")
            }
        }
        // The demo may have started, or the app closed, while Zoox was answering.
        guard mode != .demo, !Task.isCancelled else { return }
        if !failed || found != nil {
            problem = nil
            lastChecked = Date()
        }
        if let found {
            adopt(found)
        } else if mode == .zoox, !failed {
            print("[Live] ride finished")
            clear()
            // Bring the finished ride straight into the stats.
            Task { await store.sync() }
        }
    }

    private func adopt(_ found: LiveTrip) {
        let old = trip
        var new = found
        // Nobody gets back out mid-ride: a status we don't know can't undo being on board.
        if mode == .zoox, old?.id == new.id, old?.phase == .riding { new.phase = .riding }
        if old?.id != new.id || mode != .zoox {
            print("[Live] ride in progress: \(new.rawStatus)")
            print("[Live] Zoox sent: car position \(new.vehicle != nil), route \(new.plan?.count ?? 0) points, \(new.legs.count) planned times, arrival time \(new.etaSeconds != nil)")
            clear()
            if let from = new.pickup.coordinate ?? new.dropoff.coordinate, let store {
                clues.habits = RoutePlanner.habits(store.allRides, near: from)
                print("[Live] usual Zoox pace \(Fmt.fixed(1 / clues.habits.secondsPerMeter * 2.23694, 1)) mph plus \(Int(clues.habits.fixedSeconds))s, detour \(Fmt.fixed(clues.habits.detour, 2))x")
            }
        } else if old?.phase != new.phase {
            print("[Live] now \(new.rawStatus)")
            dropRoute()
            if new.phase == .riding { boardedAt = Date() }
        }
        mode = .zoox
        trip = new
        boardedAt = new.pickedUpAt ?? boardedAt
        zooxArrival = new.etaSeconds.flatMap { $0 > 0 && $0 < 3 * 3600 ? Date().addingTimeInterval($0) : nil }
        readLeg(new)
        zooxArrival = zooxArrival ?? legArrival
        updateSensors()
        resolveNames(new)
        moved()
    }

    /// Forgets the ride being shown.
    private func clear() {
        demoTask?.cancel()
        demoTask = nil
        mode = .none
        trip = nil
        boardedAt = nil
        zooxArrival = nil
        trail = []
        topMph = 0
        trackedMeters = 0
        clues = ArrivalClues()
        leg = nil
        legArrival = nil
        lastMove = nil
        demoVehicle = nil
        demoHeading = nil
        demoMph = nil
        dropRoute()
        updateSensors()
    }

    // MARK: Position and route

    private func dropRoute() {
        route = nil
        routeTarget = nil
        routedAt = .distantPast
        plan = nil
        along = 0
        strayed = 0
        ahead = []
        metersLeft = nil
        routeArrival = nil
        clues.trafficPace = nil
        trafficAt = .distantPast
    }

    /// The car moved, or we learned something new about the ride.
    private func moved() {
        guard mode == .zoox, let trip, let car = vehicle else { return }
        if trip.phase == .riding, trail.last.map({ PathWalker.meters($0, car) >= 8 }) ?? true {
            if let last = trail.last {
                let step = PathWalker.meters(last, car)
                trackedMeters += step
                // Longer gaps mean the app was closed; red lights are shorter.
                if let lastMove, Date().timeIntervalSince(lastMove) < 150 {
                    clues.watchedSeconds += Date().timeIntervalSince(lastMove)
                    clues.watchedMeters += step
                }
            }
            lastMove = Date()
            trail.append(car)
            if trail.count > 2000 { trail.removeFirst(500) }
        }
        topMph = max(topMph, mph ?? 0)
        followRoute(from: car)
    }

    /// Keeps the line, distance and arrival time matching where the car really is.
    private func followRoute(from car: Coordinate) {
        guard let trip, let goal = target else {
            dropRoute()
            return
        }
        if routeTarget != goal {
            dropRoute()
            routeTarget = goal
        }
        // Zoox changed its mind about the way there.
        if trip.plan != plan {
            plan = trip.plan
            if let fresh = RoutePlanner.zoox(plan, car: car, goal: goal) { use(fresh) }
        }
        if let route {
            let spot = route.path.nearest(car, from: along - 50)
            if spot.gap > RoutePlanner.offRouteMeters {
                strayed += 1
            } else {
                strayed = 0
                along = spot.along
            }
            show(from: car)
        }

        let age = Date().timeIntervalSince(routedAt)
        let due = switch route?.source {
        case nil: age > 5
        // One odd GPS reading isn't a turn; two in a row are.
        case _ where strayed >= 2: age > 5
        case .straight: age > 15
        // Traffic changes. Zoox's own route and past rides only change when the car leaves them.
        case .apple: age > 45
        default: false
        }
        if due, !routing { Task { await findRoute(from: car, to: goal) } }
        // Apple's own route already comes with traffic; the others need it asked for.
        if let source = route?.source, source == .zoox || source == .history { checkTraffic(from: car, to: goal) }
    }

    private func use(_ new: PlannedRoute) {
        if new.source != route?.source { print("[Live] route from \(new.source)") }
        route = new
        along = 0
        strayed = 0
    }

    private func show(from car: Coordinate) {
        guard let route, let goal = target, let rest = route.path.at(along) else { return }
        ahead = [car] + rest.ahead.dropFirst()
        metersLeft = max(0, route.path.total - along)
        routeArrival = Date().addingTimeInterval(clues.secondsLeft(route, along: along, car: car, goal: goal))
    }

    /// Best guess at the streets Zoox will take: its own plan, then how it drove there before, then Apple Maps.
    private func findRoute(from car: Coordinate, to goal: Coordinate) async {
        guard !routing else { return }
        routing = true
        defer { routing = false }
        routedAt = Date()
        if strayed >= 2 { print("[Live] the car left the route, finding a new one") }
        // The compass direction only means something while moving.
        let facing = (mph ?? 0) > 4 || trip?.vehicle != nil ? heading : nil
        if let known = RoutePlanner.zoox(plan, car: car, goal: goal)
            ?? RoutePlanner.history(store?.allRides ?? [], car: car, heading: facing, goal: goal) {
            use(known)
        } else {
            do {
                let found = try await AppleDrive.find(from: car, to: goal, facing: facing)
                guard mode == .zoox, target == goal else { return }
                let path = PathWalker(points: found.points)
                noteTraffic(found.seconds, meters: path.total)
                use(PlannedRoute(path: path, source: .apple, seconds: found.seconds))
            } catch {
                print("[Live] route failed: \(error.localizedDescription)")
                // An earlier route is still worth showing, unless the car left it.
                guard mode == .zoox, target == goal, route == nil || strayed >= 2 else { return }
                use(PlannedRoute(path: PathWalker(points: [car, goal]), source: .straight))
            }
        }
        let latest = vehicle ?? car
        if let route { along = route.path.nearest(latest).along }
        show(from: latest)
    }

    /// Looks up pickup and drop-off spots Zoox only named, so they can be pinned.
    private func resolveNames(_ t: LiveTrip) {
        for place in [t.pickup, t.dropoff] {
            guard place.coordinate == nil, let name = place.name, resolved[name] == nil, geocoding.insert(name).inserted else { continue }
            Task {
                do {
                    if let at = try await PlaceGeocoder.geocode(name) {
                        resolved[name] = Coordinate(lat: at.latitude, lng: at.longitude)
                        moved()
                    }
                } catch {
                    print("[Live] couldn't place a stop: \(error.localizedDescription)")
                }
            }
        }
    }
}

// MARK: - Clues about the arrival time

extension LiveRide {
    /// Picks Zoox's planned time for the drive to the next stop.
    private func readLeg(_ trip: LiveTrip) {
        let new = target.flatMap { RoutePlanner.leg(trip.legs, to: $0, riding: trip.phase == .riding) }
        if let new, let leg, new.meters == leg.meters, new.end == leg.end {
            // Same drive with less time on it: Zoox is counting down, so this is the time left.
            if new.seconds < leg.seconds || (legArrival != nil && new.seconds != leg.seconds) {
                legArrival = Date().addingTimeInterval(new.seconds)
            }
        } else {
            legArrival = nil
        }
        leg = new
        clues.zooxPace = legArrival == nil ? new?.secondsPerMeter : nil
    }

    /// Asks Apple Maps how fast traffic is moving toward the stop, about once a minute.
    private func checkTraffic(from car: Coordinate, to goal: Coordinate) {
        guard !askingTraffic, Date().timeIntervalSince(trafficAt) > 60 else { return }
        askingTraffic = true
        trafficAt = Date()
        Task {
            defer { askingTraffic = false }
            do {
                let found = try await AppleDrive.find(from: car, to: goal, facing: nil)
                guard mode == .zoox, target == goal else { return }
                noteTraffic(found.seconds, meters: PathWalker(points: found.points).total)
                show(from: vehicle ?? car)
            } catch {
                print("[Live] traffic check failed: \(error.localizedDescription)")
            }
        }
    }

    private func noteTraffic(_ seconds: Double, meters: Double) {
        // The last few meters say nothing about traffic.
        if meters > 200 { clues.trafficPace = seconds / meters }
    }
}

// MARK: - Demo

extension LiveRide {
    func startDemo() {
        clear()
        mode = .demo
        demoTask = Task { [weak self] in await self?.runDemo() }
    }

    /// A made-up ride down Market Street in San Francisco, played faster than real life.
    private func runDemo() async {
        let start = Coordinate(lat: 37.7786, lng: -122.4146)
        let pickup = Coordinate(lat: 37.7843, lng: -122.4076)
        let dropoff = Coordinate(lat: 37.7945, lng: -122.3948)
        trip = LiveTrip(
            id: "demo", accountId: "", rawStatus: "DEMO", phase: .toPickup,
            pickup: Place(name: "Powell Street", lat: pickup.lat, lng: pickup.lng),
            dropoff: Place(name: "Ferry Building", lat: dropoff.lat, lng: dropoff.lng),
            vehicleName: "Demo Zoox"
        )
        demoVehicle = start
        updateSensors()
        guard await demoDrive(PathWalker(points: [start, pickup])) else { return }
        trip?.phase = .atPickup
        ahead = []
        metersLeft = nil
        routeArrival = nil
        try? await Task.sleep(for: .seconds(3))
        guard !Task.isCancelled else { return }
        trip?.phase = .riding
        boardedAt = Date()
        guard await demoDrive(PathWalker(points: [pickup, dropoff])) else { return }
        try? await Task.sleep(for: .seconds(2))
        if !Task.isCancelled { clear() }
    }

    /// Returns false when the demo was stopped on the way.
    private func demoDrive(_ path: PathWalker) async -> Bool {
        var d = 0.0
        while d < path.total {
            guard !Task.isCancelled, let step = path.at(d) else { return false }
            demoVehicle = step.position
            demoHeading = step.heading
            demoMph = 22 + 3 * sin(d / 120)
            ahead = step.ahead
            metersLeft = path.total - d
            routeArrival = Date().addingTimeInterval((path.total - d) / 7)
            if trip?.phase == .riding {
                trail.append(step.position)
                trackedMeters = d
                topMph = max(topMph, demoMph ?? 0)
            }
            d += 14
            try? await Task.sleep(for: .milliseconds(250))
        }
        demoMph = 0
        return !Task.isCancelled
    }
}

// MARK: - Progress, price and small helpers

extension LiveRide {
    /// Meters driven so far. Falls back to an estimate when the app was opened partway.
    private var metersDone: Double? {
        guard trip?.phase == .riding, let pickup, let dropoff, let left = metersLeft else { return nil }
        return max(trackedMeters, PathWalker.meters(pickup, dropoff) * Stats.roadFactor - left, 0)
    }

    /// What the ride adds up to by now, from the time on board and the miles done.
    func centsSoFar(now: Date) -> Int? {
        guard trip?.phase == .riding, let boardedAt, let done = metersDone else { return nil }
        let miles = done / TripParser.metersPerMile
        let minutes = max(0, now.timeIntervalSince(boardedAt) / 60)
        let cents = ZooxFare.baseCents + ZooxFare.perMileCents * miles + ZooxFare.perMinuteCents * minutes
        return Int((cents * (1 + ZooxFare.tax)).rounded())
    }

    /// Share of the drive to the drop-off already done.
    var progress: Double? {
        guard let done = metersDone, let left = metersLeft, done + left > 100 else { return nil }
        return min(max(done / (done + left), 0.03), 1)
    }

    /// This ride as the pricing page wants it, so its price can be estimated before it ends.
    var ride: Ride? {
        guard let trip, let pickup, let dropoff else { return nil }
        return Ride(
            id: trip.id,
            miles: metersDone.flatMap { done in metersLeft.map { (done + $0) / TripParser.metersPerMile } },
            durationMinutes: boardedAt.flatMap { start in arrival.map { max(1, $0.timeIntervalSince(start) / 60) } },
            pickup: Place(name: trip.pickup.name, lat: pickup.lat, lng: pickup.lng),
            dropoff: Place(name: trip.dropoff.name, lat: dropoff.lat, lng: dropoff.lng)
        )
    }

    private static func newest(_ raw: [JSON]) -> String? {
        func created(_ t: JSON) -> Date { TripParser.toDate(TripParser.pick(t, TripParser.createdKeys)) ?? .distantPast }
        guard let latest = raw.filter(\.isObject).max(by: { created($0) < created($1) }) else { return nil }
        let words = TripParser.status(latest).replacingOccurrences(of: "_", with: " ").lowercased()
        return words.isEmpty ? nil : words
    }

    func stopDemo() {
        if mode == .demo { clear() }
    }
}
