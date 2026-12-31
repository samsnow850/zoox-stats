import Foundation

// Zoox's trip JSON is undocumented and has been observed under several shapes, so this parser
// accepts a range of field names and units and normalises them. If a field comes out empty,
// check the structure on the Diagnostics screen and add the real key name to the relevant list.

nonisolated enum TripParser {
    // MARK: Primitive readers

    static func pick(_ o: JSON, _ keys: [String]) -> JSON? {
        for k in keys {
            if let v = o[k], v.isPresent { return v }
        }
        return nil
    }

    /// JavaScript's `String(v)`, for the few places that compare stringified values.
    static func jsString(_ v: JSON?) -> String {
        switch v {
        case nil: return ""
        case .null?: return "null"
        case let .bool(b)?: return b ? "true" : "false"
        case let .number(n)?: return n == n.rounded() && abs(n) < 1e15 ? String(Int64(n)) : String(n)
        case let .string(s)?: return s
        case .array?, .object?: return ""
        }
    }

    private static let numberPattern = try! NSRegularExpression(pattern: #"-?\d+(?:\.\d+)?|-?\.\d+"#)

    static func toNumber(_ v: JSON?) -> Double? {
        switch v {
        case let .number(n)?: return n.isFinite ? n : nil
        case let .string(s)?:
            let cleaned = s.replacingOccurrences(of: ",", with: "")
            let range = NSRange(cleaned.startIndex..., in: cleaned)
            guard let m = numberPattern.firstMatch(in: cleaned, range: range), let r = Range(m.range, in: cleaned) else { return nil }
            guard let n = Double(cleaned[r]), n.isFinite else { return nil }
            return n
        default: return nil
        }
    }

    /// Accepts ISO strings, epoch seconds or milliseconds (number or numeric string), and {seconds}.
    static func toDate(_ v: JSON?, zone: TimeZone? = nil) -> Date? {
        guard let v, v.isPresent else { return nil }
        var ms: Double?
        switch v {
        case .object:
            if let s = toNumber(pick(v, ["seconds", "_seconds"])) { ms = s * 1000 }
        case let .number(n):
            ms = n < 1e11 ? n * 1000 : n
        case let .string(raw):
            let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            if t.range(of: #"^\d+(\.\d+)?$"#, options: .regularExpression) != nil, let n = Double(t) {
                ms = n < 1e11 ? n * 1000 : n
            } else {
                return DateParsing.parse(t, zone: zone)
            }
        default: return nil
        }
        guard let ms, ms.isFinite else { return nil }
        return Date(timeIntervalSince1970: ms / 1000)
    }

    static let metersPerMile = 1609.344

    // MARK: Distance and money

    static func milesFrom(_ o: JSON) -> Double? {
        if let mi = toNumber(pick(o, ["miles", "distanceMiles", "distance_miles"])) { return mi }
        if let m = toNumber(pick(o, ["distanceMeters", "distance_meters"])) { return m / metersPerMile }
        if let km = toNumber(pick(o, ["distanceKm", "distance_km"])) { return km * 1000 / metersPerMile }

        let d = o["distance"]
        if let d, d.isObject {
            if let dm = toNumber(pick(d, ["miles"])) { return dm }
            if let meters = toNumber(pick(d, ["meters", "distanceMeters"])) { return meters / metersPerMile }
            guard let value = toNumber(pick(d, ["value", "amount"])) else { return nil }
            let unitValue = pick(d, ["unit", "units", "uom"])
            let unit = (unitValue == nil ? "m" : jsString(unitValue)).lowercased()
            if unit.hasPrefix("mi") { return value }
            if unit.hasPrefix("k") { return value * 1000 / metersPerMile }
            return value / metersPerMile
        }
        // A bare `distance` number is assumed to be meters.
        guard let bare = toNumber(d) else { return nil }
        return bare / metersPerMile
    }

    private static func jsRound(_ x: Double) -> Int? {
        Int(exactly: (x + 0.5).rounded(.down))
    }

    static func amountCentsFrom(_ o: JSON) -> Int? {
        if let cents = toNumber(pick(o, ["amountCents", "amount_cents", "fareCents", "fare_cents", "totalCents", "total_cents"])) {
            return jsRound(cents)
        }
        for key in ["fare", "totalAmount", "total_amount", "totalFare", "price", "total"] {
            guard let v = o[key], v != .null else { continue }
            if v.isObject {
                if let c = toNumber(pick(v, ["cents", "amountCents", "amount_cents"])) { return jsRound(c) }
                if let amt = toNumber(pick(v, ["amount", "value", "total", "totalAmount"])) { return jsRound(amt * 100) }
            } else if let n = toNumber(v) {
                // Bare numbers and strings like "$12.34" are treated as dollars.
                return jsRound(n * 100)
            }
        }
        return nil
    }

    // MARK: Places

    static func validCoord(_ lat: Double, _ lng: Double) -> Bool {
        abs(lat) <= 90 && abs(lng) <= 180 && !(lat == 0 && lng == 0)
    }

    static func coordsFrom(_ o: JSON, depth: Int = 0) -> Coordinate? {
        if let lat = toNumber(pick(o, ["latitude", "lat"])), let lng = toNumber(pick(o, ["longitude", "lng", "lon", "long"])), validCoord(lat, lng) {
            return Coordinate(lat: lat, lng: lng)
        }
        if depth < 3 {
            for k in ["location", "coordinate", "coordinates", "position", "latLng", "actual", "requested", "point", "geo"] {
                if let v = o[k], v.isObject, let c = coordsFrom(v, depth: depth + 1) { return c }
            }
        }
        return nil
    }

    static func nameFrom(_ o: JSON, depth: Int = 0) -> String? {
        let s = pick(o, ["name", "displayDescription", "display_description", "address", "formattedAddress", "formatted_address", "label", "title", "actualAddress", "requestedAddress", "requestedSearchText"])
        if case let .string(str)? = s {
            let t = str.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { return t }
        }
        if let s, s.isObject, depth < 3, let n = nameFrom(s, depth: depth + 1) { return n }
        if depth < 3 {
            for k in ["actual", "requested", "location", "place"] {
                if let v = o[k], v.isObject, let n = nameFrom(v, depth: depth + 1) { return n }
            }
        }
        return nil
    }

    static func placeFrom(_ v: JSON?) -> Place {
        if case let .string(s)? = v {
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            return Place(name: t.isEmpty ? nil : t, lat: nil, lng: nil)
        }
        guard let v, v.isObject else { return .empty }
        let c = coordsFrom(v)
        return Place(name: nameFrom(v), lat: c?.lat, lng: c?.lng)
    }

    static func flatPlace(_ o: JSON, prefixes: [String]) -> Place {
        for p in prefixes {
            let name = pick(o, ["\(p)Name", "\(p)_name", "\(p)Address", "\(p)_address"])
            let lat = toNumber(pick(o, ["\(p)Latitude", "\(p)_latitude", "\(p)Lat", "\(p)_lat"]))
            let lng = toNumber(pick(o, ["\(p)Longitude", "\(p)_longitude", "\(p)Lng", "\(p)_lng", "\(p)Lon", "\(p)_lon"]))
            let hasCoords = lat != nil && lng != nil && validCoord(lat!, lng!)
            let nameString = name?.stringValue
            if nameString != nil || hasCoords {
                let trimmed = nameString?.trimmingCharacters(in: .whitespacesAndNewlines)
                return Place(name: trimmed?.isEmpty == false ? trimmed : nil, lat: hasCoords ? lat : nil, lng: hasCoords ? lng : nil)
            }
        }
        return .empty
    }

    static func merge(_ a: Place, _ b: Place) -> Place {
        Place(name: a.name ?? b.name, lat: a.lat ?? b.lat, lng: a.lng ?? b.lng)
    }

    static let pickupKeys = ["pickup", "pickupLocation", "pickup_location", "origin", "startLocation", "start_location", "from"]
    static let dropoffKeys = ["dropoff", "dropOff", "dropoffLocation", "dropoff_location", "destination", "endLocation", "end_location", "to"]

    private static func kindOf(_ w: JSON) -> String { jsString(pick(w, ["type", "kind", "role"])) }

    static func endpoints(_ o: JSON) -> (pickup: Place, dropoff: Place) {
        var pickup = placeFrom(pick(o, pickupKeys))
        var dropoff = placeFrom(pick(o, dropoffKeys))

        let wps = waypoints(o)
        if !wps.isEmpty {
            let pu = wps.first(where: { kindOf($0).range(of: "pick", options: .caseInsensitive) != nil }) ?? (wps.count >= 2 ? wps[0] : nil)
            let dof = wps.first(where: { kindOf($0).range(of: "drop|dest", options: [.regularExpression, .caseInsensitive]) != nil }) ?? (wps.count >= 2 ? wps[wps.count - 1] : nil)
            if let pu { pickup = merge(pickup, placeFrom(pu)) }
            if let dof { dropoff = merge(dropoff, placeFrom(dof)) }
        }

        pickup = merge(pickup, flatPlace(o, prefixes: ["pickup", "start", "origin"]))
        dropoff = merge(dropoff, flatPlace(o, prefixes: ["dropoff", "dropOff", "end", "destination"]))
        return (pickup, dropoff)
    }

    // MARK: Route

    static let maxPathPoints = 120

    private static func directCoords(_ o: JSON) -> Coordinate? {
        guard let lat = toNumber(pick(o, ["latitude", "lat"])), let lng = toNumber(pick(o, ["longitude", "lng", "lon", "long"])), validCoord(lat, lng) else { return nil }
        return Coordinate(lat: lat, lng: lng)
    }

    private static func round5(_ x: Double) -> Double { ((x * 1e5) + 0.5).rounded(.down) / 1e5 }

    /// Collects every coordinate found under `paths` (or the waypoints) in document order.
    static func routePath(_ raw: JSON, pickup: Place, dropoff: Place) -> [Coordinate]? {
        var pts: [Coordinate] = []
        func push(_ lat: Double, _ lng: Double) {
            let r = Coordinate(lat: round5(lat), lng: round5(lng))
            if pts.last != r { pts.append(r) }
        }
        func walk(_ v: JSON, _ depth: Int) {
            if depth > 8 { return }
            switch v {
            case let .array(items):
                // GeoJSON-style [lng, lat] pairs of numbers.
                if items.count == 2, case let .number(lng) = items[0], case let .number(lat) = items[1], validCoord(lat, lng) {
                    push(lat, lng)
                    return
                }
                for item in items { walk(item, depth + 1) }
            case let .object(entries):
                if let c = directCoords(v) {
                    push(c.lat, c.lng)
                    return
                }
                for e in entries { walk(e.value, depth + 1) }
            default: return
            }
        }
        if let source = raw["paths"].flatMap({ $0 == .null ? nil : $0 }) ?? raw["waypoints"] {
            walk(source, 0)
        }

        if pts.count < 2 {
            pts.removeAll()
            if let lat = pickup.lat, let lng = pickup.lng { push(lat, lng) }
            if let lat = dropoff.lat, let lng = dropoff.lng { push(lat, lng) }
        }
        if pts.count < 2 { return nil }
        if pts.count <= maxPathPoints { return pts }
        let step = Double(pts.count - 1) / Double(maxPathPoints - 1)
        return (0 ..< maxPathPoints).map { pts[Int((Double($0) * step + 0.5).rounded(.down))] }
    }

    /// Waypoints can sit on the trip itself or inside each entry of `paths`.
    static func waypoints(_ o: JSON) -> [JSON] {
        var out: [JSON] = []
        if let list = o["waypoints"]?.arrayValue { out += list.filter(\.isObject) }
        if let paths = o["paths"]?.arrayValue {
            for path in paths {
                if let list = path["waypoints"]?.arrayValue { out += list.filter(\.isObject) }
            }
        }
        return out
    }

    static let waypointTimeKeys = ["completionTime", "completedAt", "completed_at", "completion_time"]

    /// Zoox records completed stops on the path legs. Requested waypoints often have no times.
    static func timedStops(_ raw: JSON) -> [JSON] {
        (raw["paths"]?.arrayValue ?? []) + waypoints(raw)
    }

    /// Only completed events qualify, never an ETA.
    static func completion(_ wps: [JSON], kind: String, zone: TimeZone? = nil) -> Date? {
        for w in wps {
            guard kindOf(w).range(of: kind, options: [.regularExpression, .caseInsensitive]) != nil else { continue }
            if let d = toDate(pick(w, waypointTimeKeys), zone: zone) { return d }
        }
        return nil
    }

    private static func isApproach(_ path: JSON) -> Bool {
        let stop = path["waypoints"]?.arrayValue?.last(where: { $0.isObject })
        return kindOf(path).localizedCaseInsensitiveContains("pick") ||
            (stop.map { kindOf($0).localizedCaseInsensitiveContains("pick") } ?? false)
    }

    /// Sum of per-leg durations in seconds (`paths[].duration` and friends), as minutes.
    static func pathsMinutes(_ o: JSON) -> Double? {
        guard let paths = o["paths"]?.arrayValue else { return nil }
        var secs = 0.0
        for path in paths where path.isObject && !isApproach(path) {
            if let d = toNumber(pick(path, ["duration", "durationSeconds", "duration_seconds", "travelTime"])), d > 0 { secs += d }
        }
        return secs > 0 ? secs / 60 : nil
    }

    /// Sum of the legs' distances (`paths[].distance`, meters), or nil if there are none.
    static func pathsMiles(_ o: JSON) -> Double? {
        guard let paths = o["paths"]?.arrayValue else { return nil }
        var meters = 0.0
        for path in paths where path.isObject && !isApproach(path) {
            if let d = toNumber(path["distance"]), d > 0 { meters += d }
        }
        return meters > 0 ? meters / metersPerMile : nil
    }

    // MARK: Trips

    // Field lists copied from the Zoox app's own trip parser, in its order of preference.
    static let createdKeys = ["created", "createdAt", "created_at"]
    static let startKeys = ["pickupTime", "pickUpTime", "pickup_time", "startTime", "start_time", "startedAt"]
    static let endKeys = ["dropOffTime", "dropoffTime", "drop_off_time", "endTime", "end_time", "completedAt", "completionTime"]

    enum DropReason: String, CaseIterable { case cancelled, incomplete, unreadable }

    enum Verdict {
        case ride(Ride)
        case dropped(DropReason)

        var ride: Ride? { if case let .ride(r) = self { return r } else { return nil } }
    }

    static func status(_ o: JSON) -> String {
        jsString(pick(o, ["status", "state"])).trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
    }

    private static func plausible(_ m: Double?) -> Bool {
        guard let m else { return false }
        return m >= 0.5 && m <= 6 * 60
    }

    private static func trimmedString(_ v: JSON?) -> String? {
        guard case let .string(s)? = v else { return nil }
        let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
        return t.isEmpty ? nil : t
    }

    /// `requireCompletion` applies the Zoox app's own rules for live trips: a trip needs an id
    /// and an end time (which falls back to the creation time). It is off for file imports.
    static func classify(_ raw: JSON, requireCompletion: Bool = false) -> Verdict {
        guard raw.isObject else { return .dropped(.unreadable) }
        // The Zoox app skips exactly these two spellings.
        let st = status(raw)
        if st == "CANCELED" || st == "CANCELLED" { return .dropped(.cancelled) }
        // A ride still going has no real end yet; Overview shows it instead.
        if requireCompletion, LiveTripParser.liveTrip(raw, accountId: "") != nil { return .dropped(.incomplete) }

        let stops = timedStops(raw)
        let (pickup, dropoff) = endpoints(raw)
        let city = trimmedString(raw["city"])
        let zone = HomeData.serviceArea(pickup: pickup, dropoff: dropoff, city: city)?.timeZone
        let created = toDate(pick(raw, createdKeys), zone: zone)
        let pickupTime = completion(stops, kind: "pick", zone: zone) ?? toDate(pick(raw, startKeys), zone: zone)
        let startTime = created ?? pickupTime
        let endTime = completion(stops, kind: "drop|dest", zone: zone) ?? toDate(pick(raw, endKeys), zone: zone)

        let idRaw = pick(raw, ["id", "rideId", "ride_id", "tripId", "trip_id", "uuid"])
        if requireCompletion {
            if idRaw == nil { return .dropped(.unreadable) }
            if endTime == nil && created == nil { return .dropped(.incomplete) }
        } else if (idRaw == nil || idRaw == .bool(false) || idRaw == .number(0)), startTime == nil, endTime == nil {
            return .dropped(.unreadable)
        }

        var duration = toNumber(pick(raw, ["durationMinutes", "duration_minutes", "minutes"]))
        if duration == nil, let secs = toNumber(pick(raw, ["durationSeconds", "duration_seconds"])) { duration = secs / 60 }
        if !plausible(duration) { duration = nil }
        // Request creation includes the wait. Only time completed travel.
        if duration == nil, let pickupTime, let endTime {
            let elapsed = endTime.timeIntervalSince(pickupTime) / 60
            if plausible(elapsed) { duration = elapsed }
        }
        if duration == nil, let m = pathsMinutes(raw), plausible(m) { duration = m }

        let robot = raw["robot"].flatMap { $0.isObject ? $0 : nil }
        let plate = trimmedString(pick(raw, ["licensePlate", "license_plate", "plate"]) ?? robot.flatMap { pick($0, ["licensePlate", "license_plate", "plate"]) })
        let vehicle = trimmedString(pick(raw, ["vehicleName", "vehicle_name"]) ?? robot.flatMap { pick($0, ["name", "vehicleName"]) })

        let id: String
        switch idRaw {
        case let .string(s)?: id = s
        case .number?: id = jsString(idRaw)
        default: id = "\(startTime.map { DateParsing.iso($0) } ?? "?")|\(pickup.name ?? "")|\(dropoff.name ?? "")"
        }

        let miles = pathsMiles(raw) ?? milesFrom(raw)
        return .ride(Ride(
            id: id,
            startTime: startTime,
            pickupTime: pickupTime,
            hasRequestTime: created != nil,
            endTime: endTime,
            miles: miles.flatMap { $0 >= 0 ? $0 : nil },
            durationMinutes: duration,
            amountCents: amountCentsFrom(raw),
            plate: plate,
            vehicleName: vehicle,
            pickup: pickup,
            dropoff: dropoff,
            path: routePath(raw, pickup: pickup, dropoff: dropoff),
            city: city
        ))
    }

    static let idKeys = ["id", "rideId", "ride_id", "tripId", "trip_id", "uuid"]

    /// The trip's own id, when it has one.
    static func tripId(_ raw: JSON) -> String? {
        guard raw.isObject, let v = pick(raw, idKeys) else { return nil }
        switch v {
        case let .string(s): return s.isEmpty ? nil : s
        case .number: return jsString(v)
        default: return nil
        }
    }

    /// True once Zoox is finished with a trip (completed or cancelled), so it never needs fetching again.
    /// A trip from the last few hours is always fetched again, so a ride saved too early corrects itself.
    static func isSettled(_ raw: JSON, now: Date = Date()) -> Bool {
        guard tripId(raw) != nil else { return false }
        if let created = toDate(pick(raw, createdKeys)), now.timeIntervalSince(created) < 3 * 3600 { return false }
        switch classify(raw, requireCompletion: true) {
        case .ride, .dropped(.cancelled): return true
        case .dropped: return false
        }
    }

    /// Returns nil for things that aren't (completed) rides, e.g. cancelled trips.
    static func parseTrip(_ raw: JSON, requireCompletion: Bool = false) -> Ride? {
        classify(raw, requireCompletion: requireCompletion).ride
    }

    struct Report {
        var rides: [Ride]
        var dropped: [DropReason: Int]
        var duplicates: Int
        /// How many raw trips had each status value (statuses only; nothing personal).
        var statuses: [(status: String, count: Int)]
    }

    /// Parses raw trips and explains what happened to each one. Rides come back oldest first.
    static func report(_ list: [JSON], requireCompletion: Bool = false) -> Report {
        var byKey: [String: Ride] = [:]
        var order: [String] = []
        var dropped: [DropReason: Int] = [.cancelled: 0, .incomplete: 0, .unreadable: 0]
        var statuses: [(status: String, count: Int)] = []
        var duplicates = 0
        for raw in list {
            var st = raw.isObject ? status(raw) : "(not an object)"
            if st.isEmpty { st = "(none)" }
            if let i = statuses.firstIndex(where: { $0.status == st }) { statuses[i].count += 1 } else { statuses.append((st, 1)) }
            switch classify(raw, requireCompletion: requireCompletion) {
            case let .dropped(reason):
                dropped[reason, default: 0] += 1
            case let .ride(ride):
                // Same id AND same start/end: a true duplicate. (An id alone isn't trusted to be unique.)
                let key = "\(ride.id)|\(ride.startTime?.timeIntervalSince1970 ?? -1)|\(ride.endTime?.timeIntervalSince1970 ?? -1)"
                if byKey[key] != nil {
                    duplicates += 1
                } else {
                    byKey[key] = ride
                    order.append(key)
                }
            }
        }
        let rides = order.compactMap { byKey[$0] }.sorted { a, b in
            let x = a.startTime.map { DateParsing.iso($0) } ?? ""
            let y = b.startTime.map { DateParsing.iso($0) } ?? ""
            return x < y
        }
        return Report(rides: rides, dropped: dropped, duplicates: duplicates, statuses: statuses)
    }

    /// Parses a list of raw trips, drops non-rides and duplicates, and sorts oldest first.
    static func parseTrips(_ list: [JSON], requireCompletion: Bool = false) -> [Ride] {
        report(list, requireCompletion: requireCompletion).rides
    }
}

// MARK: - Dates

nonisolated enum DateParsing {
    private static let isoFractional: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    private static let isoPlain: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()

    /// Formats a date like JavaScript's `toISOString()`: UTC with milliseconds.
    static func iso(_ d: Date) -> String { isoFractional.string(from: d) }

    private static func formatter(_ pattern: String, utc: Bool) -> DateFormatter {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = pattern
        f.timeZone = utc ? TimeZone(identifier: "UTC") : nil
        return f
    }

    // Defaults for timestamps without a known trip city or explicit time zone.
    private static let fallbacks: [DateFormatter] = [
        formatter("yyyy-MM-dd'T'HH:mm:ss.SSS", utc: false),
        formatter("yyyy-MM-dd'T'HH:mm:ss", utc: false),
        formatter("yyyy-MM-dd'T'HH:mm", utc: false),
        formatter("yyyy-MM-dd HH:mm:ss.SSS", utc: false),
        formatter("yyyy-MM-dd HH:mm:ss", utc: false),
        formatter("yyyy-MM-dd HH:mm", utc: false),
        formatter("yyyy-MM-dd h:mm a", utc: false),
        formatter("yyyy-MM-dd HH:mm:ssZZZZZ", utc: false),
        formatter("yyyy-MM-dd", utc: true),
        formatter("MM/dd/yyyy HH:mm:ss", utc: false),
        formatter("MM/dd/yyyy HH:mm", utc: false),
        formatter("MM/dd/yyyy h:mm a", utc: false),
        formatter("MM/dd/yyyy", utc: false),
        formatter("EEE, dd MMM yyyy HH:mm:ss zzz", utc: false),
        formatter("MMM d, yyyy h:mm a", utc: false),
        formatter("MMM d, yyyy", utc: false),
    ]

    private static let fraction = try! NSRegularExpression(pattern: #"(\.\d{3})\d+"#)

    static func parse(_ text: String, zone: TimeZone? = nil) -> Date? {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty else { return nil }
        // Trim sub-millisecond digits, which ISO8601DateFormatter rejects.
        let normalized = fraction.stringByReplacingMatches(in: t, range: NSRange(t.startIndex..., in: t), withTemplate: "$1")
        if let d = isoFractional.date(from: normalized) ?? isoPlain.date(from: normalized) { return d }
        // ISO with a ".5" style fraction (fewer than 3 digits).
        if let padded = padFraction(normalized), let d = isoFractional.date(from: padded) { return d }
        // Only strings without an explicit zone need a default. Never mutate
        // a formatter shared by simultaneous sync and import operations.
        for f in fallbacks {
            if let zone, let local = f.copy() as? DateFormatter {
                local.timeZone = zone
                if let d = local.date(from: normalized) { return d }
            } else if let d = f.date(from: normalized) { return d }
        }
        return nil
    }

    private static func padFraction(_ s: String) -> String? {
        guard let r = s.range(of: #"\.\d{1,2}(?=[Z+-])"#, options: .regularExpression) else { return nil }
        var frac = String(s[r])
        while frac.count < 4 { frac += "0" }
        return s.replacingCharacters(in: r, with: frac)
    }
}
