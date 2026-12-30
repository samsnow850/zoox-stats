import Foundation

/// Finds the route and arrival time inside a live trip, in any of the shapes Zoox might send them.
nonisolated enum LivePlan {
    private static let routeKeys = ["paths", "path", "route", "plannedRoute", "planned_route", "routePolyline", "encodedPolyline", "polyline"]

    static func route(_ raw: JSON) -> [Coordinate]? {
        for key in routeKeys {
            guard let value = raw[key] else { continue }
            var points: [Coordinate] = []
            walk(value, key: key, depth: 0, into: &points)
            if points.count >= 8 { return points }
        }
        return nil
    }

    /// The planned time and distance of each part of the trip. Anything faster than a highway or slower than walking isn't one.
    static func legs(_ raw: JSON) -> [LiveLeg] {
        (raw["paths"]?.arrayValue ?? []).compactMap { path in
            guard path.isObject,
                  let seconds = TripParser.toNumber(TripParser.pick(path, ["duration", "durationSeconds", "duration_seconds", "travelTime"])),
                  let meters = TripParser.toNumber(TripParser.pick(path, ["distance", "distanceMeters", "distance_meters"])),
                  meters > 50, seconds / meters > 0.03, seconds / meters < 2 else { return nil }
            var points: [Coordinate] = []
            walk(path, key: "path", depth: 0, into: &points)
            let stop = path["waypoints"]?.arrayValue?.last { $0.isObject }
            let type = stop.map { TripParser.jsString(TripParser.pick($0, ["type", "kind", "role"])) } ?? ""
            func says(_ words: String) -> Bool { type.range(of: words, options: [.regularExpression, .caseInsensitive]) != nil }
            return LiveLeg(
                seconds: seconds, meters: meters,
                end: stop.flatMap { TripParser.coordsFrom($0) } ?? points.last,
                endsAtDropoff: says("drop|dest") ? true : says("pick") ? false : nil
            )
        }
    }

    private static func walk(_ v: JSON, key: String, depth: Int, into out: inout [Coordinate]) {
        guard depth <= 8 else { return }
        switch v {
        case let .string(s):
            if key.range(of: "poly|shape|geometry|route|path|points|encoded", options: [.regularExpression, .caseInsensitive]) != nil { decode(s).forEach { add($0, to: &out) } }
        case let .array(items):
            // GeoJSON-style [lng, lat].
            if items.count == 2, case let .number(lng) = items[0], case let .number(lat) = items[1] {
                if TripParser.validCoord(lat, lng) { add(Coordinate(lat: lat, lng: lng), to: &out) }
            } else {
                items.forEach { walk($0, key: key, depth: depth + 1, into: &out) }
            }
        case let .object(entries):
            if let lat = TripParser.toNumber(TripParser.pick(v, ["latitude", "lat"])), let lng = TripParser.toNumber(TripParser.pick(v, ["longitude", "lng", "lon", "long"])) {
                if TripParser.validCoord(lat, lng) { add(Coordinate(lat: lat, lng: lng), to: &out) }
            } else {
                // Stops listed next to a route aren't part of its line.
                for e in entries where e.key.range(of: "waypoint|stop", options: [.regularExpression, .caseInsensitive]) == nil {
                    walk(e.value, key: e.key, depth: depth + 1, into: &out)
                }
            }
        default: return
        }
    }

    private static func add(_ c: Coordinate, to out: inout [Coordinate]) {
        if out.last != c { out.append(c) }
    }

    /// Google's "encoded polyline" text, which many map services use for routes. Empty when the text isn't one.
    static func decode(_ text: String) -> [Coordinate] {
        let bytes = Array(text.utf8)
        guard bytes.count >= 16, bytes.allSatisfy({ (63 ... 126).contains($0) }) else { return [] }
        var out: [Coordinate] = [], i = 0, lat = 0, lng = 0
        func next() -> Int? {
            var shift = 0, result = 0
            while i < bytes.count, shift < 35 {
                let b = Int(bytes[i]) - 63
                i += 1
                result |= (b & 0x1F) << shift
                shift += 5
                if b < 0x20 { return result & 1 == 1 ? ~(result >> 1) : result >> 1 }
            }
            return nil
        }
        while i < bytes.count {
            guard let a = next(), let b = next() else { return [] }
            lat += a
            lng += b
            let c = Coordinate(lat: Double(lat) / 1e5, lng: Double(lng) / 1e5)
            guard TripParser.validCoord(c.lat, c.lng) else { return [] }
            out.append(c)
        }
        return out
    }

    /// Seconds until the next stop, from Zoox's time for that stop or, on board, for the end of the ride.
    static func secondsToStop(_ raw: JSON, riding: Bool, now: Date) -> Double? {
        let kind = riding ? "drop|dest" : "pick"
        let keys = ["eta", "estimatedArrivalTime", "estimatedArrival", "estimated_arrival_time", "arrivalTime", "arrival_time", "expectedArrivalTime", "estimatedTime", "plannedArrivalTime"]
        for stop in TripParser.waypoints(raw) {
            let type = TripParser.jsString(TripParser.pick(stop, ["type", "kind", "role"]))
            guard type.range(of: kind, options: [.regularExpression, .caseInsensitive]) != nil else { continue }
            if let s = ahead(TripParser.pick(stop, keys), now: now) { return s }
        }
        return riding ? ahead(TripParser.pick(raw, TripParser.endKeys), now: now) : nil
    }

    /// Only a real moment that's still to come counts.
    private static func ahead(_ v: JSON?, now: Date) -> Double? {
        guard let d = TripParser.toDate(v), d > now, d < now.addingTimeInterval(3 * 3600) else { return nil }
        return d.timeIntervalSince(now)
    }
}
