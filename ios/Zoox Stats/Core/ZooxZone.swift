import Foundation

/// One city where Zoox runs, with the border of its service zone.
nonisolated struct ServiceArea: Identifiable, Hashable {
    var id: String
    var city: String
    var state: String
    var border: [Coordinate]

    var title: String { "\(city), \(state)" }

    var timeZone: TimeZone {
        switch state {
        case "NV", "CA": TimeZone(identifier: "America/Los_Angeles")!
        case "TX": TimeZone(identifier: "America/Chicago")!
        case "FL", "GA": TimeZone(identifier: "America/New_York")!
        default: .current
        }
    }

    var center: Coordinate {
        let lats = border.map(\.lat), lngs = border.map(\.lng)
        return Coordinate(lat: ((lats.min() ?? 0) + (lats.max() ?? 0)) / 2, lng: ((lngs.min() ?? 0) + (lngs.max() ?? 0)) / 2)
    }

    struct Bounds { var minLat: Double; var maxLat: Double; var minLng: Double; var maxLng: Double }

    var bounds: Bounds {
        let lats = border.map(\.lat), lngs = border.map(\.lng)
        return Bounds(minLat: lats.min() ?? 0, maxLat: lats.max() ?? 0, minLng: lngs.min() ?? 0, maxLng: lngs.max() ?? 0)
    }

    /// Area in square miles (flat-earth approximation, fine at city scale).
    var squareMiles: Double {
        let lat0 = center.lat * .pi / 180
        let mx = 69.172 * cos(lat0), my = 69.0
        var sum = 0.0
        for i in border.indices {
            let a = border[i], b = border[(i + 1) % border.count]
            sum += (a.lng * mx) * (b.lat * my) - (b.lng * mx) * (a.lat * my)
        }
        return abs(sum) / 2
    }

    /// Whether a point is inside the zone (ray casting).
    func contains(_ p: Coordinate) -> Bool {
        var inside = false
        var j = border.count - 1
        for i in border.indices {
            let a = border[i], b = border[j]
            if (a.lat > p.lat) != (b.lat > p.lat),
               p.lng < (b.lng - a.lng) * (p.lat - a.lat) / (b.lat - a.lat) + a.lng {
                inside.toggle()
            }
            j = i
        }
        return inside
    }
}

/// Helpers across every service zone.
nonisolated enum ZooxZone {
    static var areas: [ServiceArea] { ServiceArea.all }

    // Avoid walking every city's polygon for each calendar and filter lookup.
    private static let bounds = areas.map(\.bounds)

    static func area(containing p: Coordinate) -> ServiceArea? {
        for (area, box) in zip(areas, bounds) where
            (box.minLat...box.maxLat).contains(p.lat) && (box.minLng...box.maxLng).contains(p.lng) {
            if area.contains(p) { return area }
        }
        return nil
    }

    static func contains(_ p: Coordinate) -> Bool { area(containing: p) != nil }

    /// Rides with a known pickup, and how many of them started inside any zone.
    static func share(_ rides: [Ride]) -> (inside: Int, known: Int) {
        var inside = 0, known = 0
        for r in rides {
            guard let c = r.pickup.coordinate else { continue }
            known += 1
            if contains(c) { inside += 1 }
        }
        return (inside, known)
    }

    /// Rides that started in each zone, by zone id.
    static func ridesByArea(_ rides: [Ride]) -> [String: Int] {
        var out: [String: Int] = [:]
        for r in rides {
            if let c = r.pickup.coordinate, let a = area(containing: c) {
                out[a.id, default: 0] += 1
            } else if r.isImported, let a = HomeData.city(of: r) {
                out[a.id, default: 0] += 1
            }
        }
        return out
    }
}
