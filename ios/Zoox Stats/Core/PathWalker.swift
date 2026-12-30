import Foundation

/// Walks along a drawn route by distance, giving the position and the way the car faces.
nonisolated struct PathWalker {
    let points: [Coordinate]
    private let cumulative: [Double]
    let total: Double

    init(points: [Coordinate]) {
        self.points = points
        var sums: [Double] = [0]
        for (a, b) in zip(points, points.dropFirst()) { sums.append((sums.last ?? 0) + PathWalker.meters(a, b)) }
        cumulative = sums
        total = sums.last ?? 0
    }

    static func meters(_ a: Coordinate, _ b: Coordinate) -> Double {
        let from = Place(name: nil, lat: a.lat, lng: a.lng), to = Place(name: nil, lat: b.lat, lng: b.lng)
        return (Stats.haversineMiles(from, to) ?? 0) * TripParser.metersPerMile
    }

    static func bearing(_ a: Coordinate, _ b: Coordinate) -> Double {
        let la = a.lat * .pi / 180, lb = b.lat * .pi / 180
        let dl = (b.lng - a.lng) * .pi / 180
        let y = sin(dl) * cos(lb)
        let x = cos(la) * sin(lb) - sin(la) * cos(lb) * cos(dl)
        return (atan2(y, x) * 180 / .pi + 360).truncatingRemainder(dividingBy: 360)
    }

    /// Position and heading after `d` meters, and the part of the route still ahead.
    func at(_ d: Double) -> (position: Coordinate, heading: Double, ahead: [Coordinate])? {
        guard points.count >= 2 else { return nil }
        let dist = min(max(d, 0), total)
        var i = 1
        while i < points.count - 1, cumulative[i] < dist { i += 1 }
        let length = max(cumulative[i] - cumulative[i - 1], 0.001)
        let t = min(max((dist - cumulative[i - 1]) / length, 0), 1)
        let a = points[i - 1], b = points[i]
        let position = Coordinate(lat: a.lat + (b.lat - a.lat) * t, lng: a.lng + (b.lng - a.lng) * t)
        return (position, PathWalker.bearing(a, b), [position] + Array(points[i...]))
    }

    /// The spot on the route closest to `c`: how far along it is, and how far `c` is from it, in meters.
    /// Looks past `from` first, so a route that crosses itself doesn't jump back.
    func nearest(_ c: Coordinate, from: Double = 0) -> (along: Double, gap: Double) {
        let onward = search(c, from: from)
        if from <= 0 || onward.gap <= RoutePlanner.offRouteMeters { return onward }
        let anywhere = search(c, from: 0)
        return anywhere.gap < onward.gap ? anywhere : onward
    }

    /// Zoox sometimes drives the same street twice. Of the spots that fit about equally well, the first one wins,
    /// so the car never skips the loop in between.
    private func search(_ c: Coordinate, from: Double) -> (along: Double, gap: Double) {
        var spots: [(along: Double, gap: Double)] = []
        // Meters per degree of latitude.
        let north = 111_195.0, east = north * cos(c.lat * .pi / 180)
        for i in points.indices.dropLast() where cumulative[i + 1] >= from {
            let a = points[i], b = points[i + 1]
            let bx = (b.lng - a.lng) * east, by = (b.lat - a.lat) * north
            let cx = (c.lng - a.lng) * east, cy = (c.lat - a.lat) * north
            let len = bx * bx + by * by
            // A long straight piece may start well behind the car.
            let length = cumulative[i + 1] - cumulative[i]
            let first = length > 0 ? min(max((from - cumulative[i]) / length, 0), 1) : 0
            let t = len > 0 ? min(max((cx * bx + cy * by) / len, first), 1) : 0
            spots.append((cumulative[i] + length * t, hypot(cx - bx * t, cy - by * t)))
        }
        guard let closest = spots.map(\.gap).min() else { return (0, .infinity) }
        let enough = closest + 15
        guard let start = spots.firstIndex(where: { $0.gap <= enough }) else { return (0, .infinity) }
        var best = spots[start]
        for spot in spots[start...] {
            // Past the first pass, or more than a GPS wobble further on.
            if spot.gap > enough || spot.along > best.along + 60 { break }
            if spot.gap < best.gap { best = spot }
        }
        return best
    }
}
