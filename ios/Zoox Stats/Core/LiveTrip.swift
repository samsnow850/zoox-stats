import Foundation

/// Where a ride in progress is in its life.
nonisolated enum LivePhase: Equatable {
    /// Zoox is still matching a vehicle.
    case finding
    /// A vehicle is driving to the pickup spot.
    case toPickup
    /// The vehicle is at the pickup spot, waiting.
    case atPickup
    /// The rider is on board.
    case riding
}

/// A ride that has not finished yet, read from the same trip data Zoox returns for history.
nonisolated struct LiveTrip: Equatable, Identifiable {
    var id: String
    var accountId: String
    var rawStatus: String
    var phase: LivePhase
    var pickup: Place
    var dropoff: Place
    var vehicleName: String?
    var plate: String?
    /// The vehicle's own position, when Zoox includes one.
    var vehicle: Coordinate?
    var heading: Double?
    /// Zoox's own time-to-arrival, when it includes one.
    var etaSeconds: Double?
    var requestedAt: Date?
    var pickedUpAt: Date?
    /// The route Zoox plans to drive, when it sends one.
    var plan: [Coordinate]?
    /// Zoox's planned time and distance for each part of the trip.
    var legs: [LiveLeg] = []
}

nonisolated extension LiveTrip {
    var isPullingOver: Bool { phase == .riding && LiveTripParser.isPullingOver(status: rawStatus) }
}

nonisolated enum LiveTripParser {
    private static func matches(_ s: String, _ pattern: String) -> Bool {
        s.range(of: pattern, options: [.regularExpression, .caseInsensitive]) != nil
    }

    private static let terminal = "COMPLET|FINISH|DONE|CANCEL|ENDED|SUCCE|FAIL|EXPIRE|REJECT|NO_?SHOW|DROPPED"
    private static let activeWords = "REQUEST|SEARCH|PEND|MATCH|ASSIGN|DISPATCH|ROUTE|ARRIV|WAIT|PROGRESS|ONGOING|ACTIVE|RIDING|ON_?TRIP|ONBOARD|PICKED|PICKING|BOARD|TRANSIT"

    /// Zoox's own words for a car on its way, like DRIVING_TO_DROP_OFF. These win over an end time, which may only be an estimate.
    private static let enRoute = "DRIVING|TO_?DROP|TO_?PICK|DROPPING|PULLING|PULL_?OVER|FINDING|PARKING"

    /// True for statuses that clearly describe a ride that is still going. Unknown statuses are
    /// never treated as live, so finished rides can't be mistaken for one.
    static func isActive(status: String) -> Bool {
        let s = status.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty, !matches(s, "INACTIVE|NOT_?ACTIVE"), !matches(s, terminal) else { return false }
        return matches(s, activeWords) || matches(s, enRoute)
    }

    static func phase(status s: String, pickupDone: Bool, hasVehicle: Bool = false) -> LivePhase {
        // Once the rider was picked up, words like "searching" are about the drop-off spot, not about finding a car.
        if pickupDone { return .riding }
        if matches(s, "WAIT|AT_?PICK_?UP|ARRIVED"), !matches(s, "DROP|DEST") { return .atPickup }
        if matches(s, "RIDING|ONBOARD|ON_?TRIP|PICKED|TRANSIT|DROP|DEST") { return .riding }
        if matches(s, "REQUEST|SEARCH|PEND|FINDING"), !hasVehicle { return .finding }
        return .toPickup
    }

    /// On board and close to the end, while the car looks for a place to stop.
    static func isPullingOver(status s: String) -> Bool { matches(s, "PULL|SEARCH|FINDING|PARKING|STOPPING") }

    private static let vehiclePointKeys = ["vehicleLocation", "vehicle_location", "vehiclePosition", "currentLocation", "current_location", "robotLocation", "carLocation", "liveLocation"]
    private static let vehicleHolderKeys = ["vehicle", "robot", "car"]
    private static let vehicleInnerKeys = ["location", "position", "coordinate", "currentLocation", "gps", "latLng", "lastKnownLocation"]

    private static func holderObject(_ raw: JSON) -> JSON? {
        for k in vehicleHolderKeys {
            if let v = raw[k], v.isObject { return v }
        }
        return nil
    }

    static func vehicleCoordinate(_ raw: JSON) -> Coordinate? {
        for k in vehiclePointKeys {
            if let v = raw[k], v.isObject, let c = TripParser.coordsFrom(v) { return c }
        }
        if let holder = holderObject(raw) {
            if let c = TripParser.coordsFrom(holder, depth: 1) { return c }
            for k in vehicleInnerKeys {
                if let v = holder[k], v.isObject, let c = TripParser.coordsFrom(v) { return c }
            }
        }
        return nil
    }

    private static func heading(_ raw: JSON) -> Double? {
        let keys = ["heading", "bearing", "course"]
        if let h = TripParser.toNumber(TripParser.pick(raw, keys)) { return h }
        if let holder = holderObject(raw) {
            if let h = TripParser.toNumber(TripParser.pick(holder, keys)) { return h }
            for k in vehicleInnerKeys {
                if let v = holder[k], v.isObject, let h = TripParser.toNumber(TripParser.pick(v, keys)) { return h }
            }
        }
        for k in vehiclePointKeys {
            if let v = raw[k], v.isObject, let h = TripParser.toNumber(TripParser.pick(v, keys)) { return h }
        }
        return nil
    }

    private static func etaSeconds(_ raw: JSON, now: Date) -> Double? {
        func read(_ o: JSON) -> Double? {
            if let s = TripParser.toNumber(TripParser.pick(o, ["etaSeconds", "eta_seconds", "etaSec", "secondsToArrival"])), s >= 0 { return s }
            if let m = TripParser.toNumber(TripParser.pick(o, ["etaMinutes", "eta_minutes", "minutesToArrival"])), m >= 0 { return m * 60 }
            guard let v = TripParser.pick(o, ["eta", "estimatedArrival", "estimatedArrivalTime", "arrivalTime"]) else { return nil }
            if case .string = v, let d = TripParser.toDate(v) { return max(0, d.timeIntervalSince(now)) }
            if let n = TripParser.toNumber(v), n >= 0 {
                if n > 1e9 { return max(0, (n > 1e11 ? n / 1000 : n) - now.timeIntervalSince1970) }
                return n
            }
            return nil
        }
        if let s = read(raw) { return s }
        if let holder = holderObject(raw), let s = read(holder) { return s }
        return nil
    }

    static func liveTrip(_ raw: JSON, accountId: String, now: Date = Date()) -> LiveTrip? {
        guard raw.isObject else { return nil }
        let st = TripParser.status(raw)
        guard isActive(status: st) else { return nil }
        let wps = TripParser.timedStops(raw)
        // A drop-off or end time on record means the ride is over, whatever the status says.
        if TripParser.completion(wps, kind: "drop|dest") != nil { return nil }
        if !matches(st, enRoute), TripParser.toDate(TripParser.pick(raw, TripParser.endKeys)) != nil { return nil }
        let created = TripParser.toDate(TripParser.pick(raw, TripParser.createdKeys))
        if let created, now.timeIntervalSince(created) > 8 * 3600 { return nil }
        let (pickup, dropoff) = TripParser.endpoints(raw)
        let recordedPickup = TripParser.completion(wps, kind: "pick")
        let pickupTime = TripParser.toDate(TripParser.pick(raw, ["pickupTime", "pickup_time", "pickUpTime"]))
        let pickedUp = recordedPickup ?? pickupTime.flatMap {
            $0 <= now && now.timeIntervalSince($0) <= 8 * 3600 && Self.phase(status: st, pickupDone: false) == .riding ? $0 : nil
        }
        let robot = raw["robot"].flatMap { $0.isObject ? $0 : nil }
        let plate = TripParser.pick(raw, ["licensePlate", "license_plate", "plate"]) ?? robot.flatMap { TripParser.pick($0, ["licensePlate", "license_plate", "plate"]) }
        let name = TripParser.pick(raw, ["vehicleName", "vehicle_name"]) ?? robot.flatMap { TripParser.pick($0, ["name", "vehicleName"]) }
        let idRaw = TripParser.pick(raw, ["id", "rideId", "ride_id", "tripId", "trip_id", "uuid"])
        let id = idRaw.map { TripParser.jsString($0) }.flatMap { $0.isEmpty ? nil : $0 } ?? "live"
        func clean(_ v: JSON?) -> String? {
            guard case let .string(s)? = v else { return nil }
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return t.isEmpty ? nil : t
        }
        let phase = phase(status: st, pickupDone: pickedUp != nil, hasVehicle: clean(name) != nil || clean(plate) != nil)
        return LiveTrip(
            id: id,
            accountId: accountId,
            rawStatus: st,
            phase: phase,
            pickup: pickup,
            dropoff: dropoff,
            vehicleName: clean(name),
            plate: clean(plate),
            vehicle: vehicleCoordinate(raw),
            heading: heading(raw),
            etaSeconds: LivePlan.secondsToStop(raw, riding: phase == .riding, now: now) ?? etaSeconds(raw, now: now),
            requestedAt: created,
            pickedUpAt: pickedUp,
            plan: LivePlan.route(raw),
            legs: LivePlan.legs(raw)
        )
    }

    /// The most recently created ride in the list that is still going.
    static func firstActive(_ list: [JSON], accountId: String) -> LiveTrip? {
        let live = list.compactMap { liveTrip($0, accountId: accountId) }
        return live.max { ($0.requestedAt ?? .distantPast) < ($1.requestedAt ?? .distantPast) }
    }

    /// True when the first page runs oldest to newest, meaning a ride in progress would be on the last page.
    static func looksAscending(_ list: [JSON]) -> Bool {
        let dates = list.compactMap { $0.isObject ? TripParser.toDate(TripParser.pick($0, TripParser.createdKeys)) : nil }
        guard let first = dates.first, let last = dates.last, dates.count >= 2 else { return false }
        return first < last
    }
}
