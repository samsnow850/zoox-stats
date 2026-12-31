import CoreLocation
import Foundation
import MapKit
import Observation

/// Tracks a real trip for the Overview banner.
@MainActor
@Observable
final class LiveRide {
    enum Mode { case none, zoox }

    private(set) var mode: Mode = .none
    private(set) var trip: LiveTrip?
    private(set) var boardedAt: Date?
    private(set) var metersLeft: Double?
    let location = LocationTracker()

    /// Coordinates looked up for stops Zoox only named.
    private var resolved: [String: Coordinate] = [:]

    @ObservationIgnored private weak var store: RideStore?
    @ObservationIgnored private var loop: Task<Void, Never>?
    @ObservationIgnored private var checking = false
    @ObservationIgnored private var oldestFirst = Set<String>()
    @ObservationIgnored private var geocoding = Set<String>()
    private var route: PlannedRoute?
    /// Meters of `route` already behind the car.
    @ObservationIgnored private var along = 0.0
    /// Position updates in a row that were away from the route.
    @ObservationIgnored private var strayed = 0
    @ObservationIgnored private var plan: [Coordinate]?
    @ObservationIgnored private var routing = false
    @ObservationIgnored private var routeTarget: Coordinate?
    @ObservationIgnored private var routedAt = Date.distantPast

    init() {
        location.onFix = { [weak self] _ in self?.moved() }
    }

    // MARK: Derived

    /// Where the car is: Zoox's own position when it sends one, otherwise this phone once the rider is on board.
    var vehicle: Coordinate? {
        guard let trip else { return nil }
        return trip.vehicle ?? (trip.phase == .riding ? location.coordinate : nil)
    }

    var heading: Double? {
        return trip?.vehicle != nil ? trip?.heading : location.course
    }

    /// Only known while riding: it's the phone's own speed.
    var mph: Double? {
        return trip?.phase == .riding ? location.mph : nil
    }

    func coordinate(for place: Place) -> Coordinate? { place.coordinate ?? place.name.flatMap { resolved[$0] } }
    private var target: Coordinate? {
        guard let trip, trip.phase == .riding else { return nil }
        return coordinate(for: trip.dropoff)
    }

    // MARK: Lifecycle

    func start(store: RideStore) {
        self.store = store
        guard loop == nil else { return }
        loop = Task { [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.check()
                let wait: Double = self.mode == .zoox ? 10 : 30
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

    func accountsChanged(_ connected: [String]) {
        if let trip, !connected.contains(trip.accountId) { clear() }
    }

    private func updateSensors() {
        if trip?.phase == .riding { location.start(asking: true) } else { location.stop() }
    }

    // MARK: Checking Zoox

    /// Asks Zoox whether a ride is in progress on any signed-in account.
    func check() async {
        guard let store, !checking else { return }
        let ids = store.connectedAccountIds
        accountsChanged(ids)
        guard !ids.isEmpty else { return }
        checking = true
        defer {
            checking = false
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
                if let active = LiveTripParser.firstActive(raw, accountId: id) {
                    found = active
                    if active.phase == .riding { break }
                }
            } catch {
                // Leaving the app cancels the request; that isn't a problem worth showing.
                if Task.isCancelled { return }
                failed = true
                print("[Live] check failed: \(error.localizedDescription)")
            }
        }
        guard !Task.isCancelled else { return }
        accountsChanged(store.connectedAccountIds)
        if let found, store.hasTokens(found.accountId) {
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
        if mode == .zoox, old?.id == new.id, old?.accountId == new.accountId, old?.phase == .riding { new.phase = .riding }
        if old?.id != new.id || old?.accountId != new.accountId || mode != .zoox {
            clear()
        } else if old?.phase != new.phase {
            print("[Live] now \(new.rawStatus)")
            dropRoute()
            if new.phase == .riding { boardedAt = Date() }
        }
        mode = .zoox
        trip = new
        boardedAt = new.pickedUpAt ?? boardedAt ?? (new.phase == .riding ? Date() : nil)
        updateSensors()
        guard new.phase == .riding else { return }
        resolveDropoff(new.dropoff)
        moved()
    }

    /// Forgets the ride being shown.
    private func clear() {
        mode = .none
        trip = nil
        boardedAt = nil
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
        metersLeft = nil
    }

    /// The car moved, or we learned something new about the ride.
    private func moved() {
        guard trip?.phase == .riding, let car = vehicle else { return }
        followRoute(from: car)
    }

    /// Update remaining distance as the car moves.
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
            updateDistance()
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
    }

    private func use(_ new: PlannedRoute) {
        if new.source != route?.source { print("[Live] route from \(new.source)") }
        route = new
        along = 0
        strayed = 0
    }

    private func updateDistance() {
        guard let route else { return }
        metersLeft = max(0, route.path.total - along)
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
        updateDistance()
    }

    /// Resolve a named drop-off only when the trip is underway.
    private func resolveDropoff(_ place: Place) {
        guard place.coordinate == nil, let name = place.name, resolved[name] == nil,
              geocoding.insert(name).inserted else { return }
        Task {
            defer { geocoding.remove(name) }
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
