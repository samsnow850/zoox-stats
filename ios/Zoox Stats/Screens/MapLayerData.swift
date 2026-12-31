import MapKit

nonisolated extension Coordinate {
    var clLocation: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lng) }
}

nonisolated extension Selectors.Region {
    var mkRegion: MKCoordinateRegion {
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            span: MKCoordinateSpan(latitudeDelta: latitudeDelta, longitudeDelta: longitudeDelta)
        )
    }
}

/// Everything the history map draws, worked out once in the background instead of on every frame.
nonisolated struct MapLayerData {
    struct Route: Identifiable {
        let id: Int
        let coords: [CLLocationCoordinate2D]
        /// How many rides took this same trip. Repeats share one line, drawn bolder.
        var rides = 1

        var lineWidth: CGFloat { 2.5 + min(3, log2(Double(rides))) }
        var opacity: Double { min(0.9, 0.5 + log2(Double(rides)) * 0.1) }
    }

    let id = UUID()
    var count = 0
    var miles = 0.0
    var routes: [Route] = []
    var places: [Selectors.PlaceAgg] = []
    var years: [Int] = []
    var zoneCounts: [String: Int] = [:]
    var routeRegion: Selectors.Region?
    var placeRegion: Selectors.Region?
}

nonisolated enum MapLayerBuilder {
    /// Distinct trips drawn at most. Repeated trips are merged first, so this covers far more rides.
    static let maxRoutes = 400
    static let maxPlaces = 60
    /// Far fewer points than a ride carries: at city scale nobody can tell, and the map stays smooth.
    static let maxPointsPerRoute = 28

    @concurrent
    static func build(rides: [Ride], year: Int?) async -> MapLayerData {
        let scoped = year.map { RidePeriod.year($0).filter(rides) } ?? rides
        // A receipt has no route, and a straight line through the city would be made up.
        let lines = scoped.filter { !$0.isImported }.map { Selectors.ridePoints($0) }.filter { $0.count >= 2 }
        let places = Array(Selectors.aggregatePlaces(scoped).filter { $0.coordinate != nil }.prefix(maxPlaces))

        var data = MapLayerData()
        data.count = scoped.count
        data.miles = scoped.compactMap { Stats.rideMiles($0)?.miles }.reduce(0, +)
        data.zoneCounts = ZooxZone.ridesByArea(scoped)
        data.years = Stats.availableYears(rides)
        data.places = places
        data.routes = merged(lines)
        data.routeRegion = Selectors.region(for: lines.flatMap { $0 })
        data.placeRegion = Selectors.region(for: places.compactMap(\.coordinate))
        return data
    }

    /// One line per distinct trip: rides whose start and end land within ~100 m of each other
    /// (either direction) are drawn once, weighted by how many there were. Hundreds of stacked,
    /// see-through lines were what made panning stutter.
    private static func merged(_ lines: [[Coordinate]]) -> [MapLayerData.Route] {
        func cell(_ c: Coordinate) -> String { String(format: "%.3f,%.3f", c.lat, c.lng) }
        var order: [String] = []
        var groups: [String: (pts: [Coordinate], rides: Int)] = [:]
        for pts in lines.reversed() { // newest first, so each trip keeps its latest path
            guard let a = pts.first, let b = pts.last else { continue }
            let ends = [cell(a), cell(b)].sorted()
            let key = ends[0] + "|" + ends[1]
            if groups[key] == nil {
                order.append(key)
                groups[key] = (pts, 1)
            } else {
                groups[key]?.rides += 1
            }
        }
        let kept = order.compactMap { k in groups[k] }
            .enumerated()
            .sorted { $0.element.rides != $1.element.rides ? $0.element.rides > $1.element.rides : $0.offset < $1.offset }
            .prefix(maxRoutes)
        // Lightest first, so the busiest trips draw on top.
        return kept.reversed().enumerated().map { i, g in
            MapLayerData.Route(id: i, coords: thin(g.element.pts).map(\.clLocation), rides: g.element.rides)
        }
    }

    private static func thin(_ pts: [Coordinate]) -> [Coordinate] {
        guard pts.count > maxPointsPerRoute else { return pts }
        let step = Double(pts.count - 1) / Double(maxPointsPerRoute - 1)
        return (0 ..< maxPointsPerRoute).map { pts[Int((Double($0) * step).rounded())] }
    }
}

/// Service area shapes, worked out once rather than on every map redraw.
nonisolated struct ZoneGeometry: Identifiable {
    let area: ServiceArea
    let border: [CLLocationCoordinate2D]
    let center: CLLocationCoordinate2D
    var id: String { area.id }

    static let all: [ZoneGeometry] = ZooxZone.areas.map { a in
        let c = a.center
        return ZoneGeometry(
            area: a,
            border: a.border.map(\.clLocation),
            center: c.clLocation
        )
    }
}
