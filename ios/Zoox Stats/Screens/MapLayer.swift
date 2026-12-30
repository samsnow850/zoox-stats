import MapboxMaps
import MapKit
import SwiftUI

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

    var routes: [Route] = []
    var places: [Selectors.PlaceAgg] = []
    var maxPlaceCount = 1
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
        let scoped = year == nil ? rides : rides.filter { Stats.year(of: $0) == year }
        // A receipt has no route, and a straight line through the city would be made up.
        let lines = scoped.filter { !$0.isImported }.map { Selectors.ridePoints($0) }.filter { $0.count >= 2 }
        let places = Array(Selectors.aggregatePlaces(scoped).filter { $0.coordinate != nil }.prefix(maxPlaces))

        var data = MapLayerData()
        data.zoneCounts = ZooxZone.ridesByArea(rides)
        data.years = Stats.availableYears(rides)
        data.places = places
        data.maxPlaceCount = max(1, places.map(\.count).max() ?? 1)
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

/// Zone shapes for Mapbox, worked out once rather than on every map redraw.
nonisolated struct ZoneGeometry: Identifiable {
    let area: ServiceArea
    let border: [CLLocationCoordinate2D]
    let center: CLLocationCoordinate2D
    /// The top middle of the zone, where its name tag sits.
    let top: CLLocationCoordinate2D
    var id: String { area.id }

    static let all: [ZoneGeometry] = ZooxZone.areas.map { a in
        let c = a.center
        return ZoneGeometry(
            area: a,
            border: a.border.map(\.clLocation),
            center: c.clLocation,
            top: CLLocationCoordinate2D(latitude: a.bounds.maxLat, longitude: c.lng)
        )
    }
}

/// Keep one Mapbox view alive across history layers so transitions start at the current camera.
struct RideMapLayer: View {
    @Environment(\.colorScheme) var scheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.mapHeaderHeight) private var headerHeight
    let mode: MapTabView.Mode
    @Binding var year: Int?

    @Environment(RideStore.self) private var store
    @State private var layer: MapLayerData?
    @State private var selected: Selectors.PlaceAgg?
    @State private var camera: Viewport = .city
    @State private var fittedYear: Int??
    @State var selectedArea: ServiceArea?
    var zoneCounts: [String: Int] { layer?.zoneCounts ?? [:] }
    @State private var bottomInsetHeight: CGFloat = 0
    @AppStorage("zoox.map.showZone") private var showZone = true

    private struct Key: Hashable {
        var version: Int
        var year: Int?
    }

    var body: some View {
        MapboxMaps.Map(viewport: $camera) {
            if mode == .zones {
                zones
            } else if showZone {
                ForEvery(ZoneGeometry.all) { zone in
                    let area = zone.area
                    serviceBoundary(
                        id: "layer-\(zone.id)",
                        zone.border,
                        fill: Palette.mapTint.opacity(0.12).mapColor(scheme),
                        border: Palette.mapTint.opacity(0.9).mapColor(scheme),
                        width: 2.5,
                        dashed: true
                    )
                    MapViewAnnotation(coordinate: zone.top) {
                        ZoneTag(city: area.city)
                    }
                    .allowOverlap(false).variableAnchors([.init(anchor: .bottom)])
                }
            }
            if let layer, mode != .zones {
                if mode == .routes {
                    PolylineAnnotationGroup(layer.routes) { route in
                        PolylineAnnotation(id: String(route.id), lineCoordinates: route.coords)
                            .lineColor(Palette.mapTint.mapColor(scheme))
                            .lineOpacity(route.opacity)
                            .lineWidth(route.lineWidth)
                    }
                    .lineCap(.round)
                    .lineJoin(.round)
                } else {
                    ForEvery(layer.places) { p in
                        if let c = p.coordinate {
                            MapViewAnnotation(coordinate: c.clLocation) {
                                PlaceDot(count: p.count, maxCount: layer.maxPlaceCount, isSelected: selected?.key == p.key)
                                    .onTapGesture { selected = p }
                            }
                            .allowOverlap(true)
                        }
                    }
                }
            }
            TapInteraction { _ in
                selected = nil
                return false
            }
        }
        .zooxStyle(scheme)
        .additionalSafeAreaInsets(SwiftUI.EdgeInsets(top: headerHeight, leading: 0, bottom: bottomInsetHeight, trailing: 0))
        .ignoresSafeArea()
        .mapCredits()
        .overlay {
            if layer == nil && mode != .zones {
                ProgressView().padding(18).background(Palette.floating, in: .rect(cornerRadius: 16, style: .continuous))
            }
        }
        .overlay(alignment: .topTrailing) {
            if mode != .zones { zoneControls.padding(.trailing, 14).padding(.top, 6) }
        }
        .overlay(alignment: .topLeading) {
            if mode == .zones { allCitiesButton }
        }
        .safeAreaInset(edge: .bottom) {
            Group {
                if mode == .zones { zonesBar } else { bottomBar }
            }
            .onGeometryChange(for: CGFloat.self, of: \.size.height) { bottomInsetHeight = $0 }
        }
        .task(id: Key(version: store.version, year: year)) {
            let built = await MapLayerBuilder.build(rides: store.rides, year: year)
            guard !Task.isCancelled else { return }
            layer = built
            // Refit for a new year, not when a background sync adds a ride while you're looking around.
            fittedYear = .some(year)
        }
        .onChange(of: fittedYear) {
            if mode != .zones { fit() }
        }
        .onChange(of: mode, initial: true) {
            selected = nil
            selectedArea = nil
            if mode == .zones {
                moveCamera(to: Self.countryViewport)
            } else {
                fit()
            }
        }
    }

    private var bottomBar: some View {
        VStack(spacing: 10) {
            if let selected {
                NavigationLink(value: Route.place(selected.key)) {
                    HStack(spacing: 12) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(selected.label).font(AppFont.zoox(17, strong: true, relativeTo: .headline)).foregroundStyle(.primary).lineLimit(1)
                            Text("\(selected.pickups) pickups · \(selected.dropoffs) drop-offs").font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                        }
                        Spacer()
                        HStack(spacing: 4) {
                            Text("View rides").font(AppFont.zoox(15, strong: true, relativeTo: .subheadline))
                            Image(systemName: "chevron.right").font(.system(size: 11, weight: .bold))
                        }
                        .foregroundStyle(.primary)
                    }
                    .padding(14)
                    .background(Palette.floating, in: .rect(cornerRadius: 22, style: .continuous))
                }
                .buttonStyle(.plain)
                .transition(.move(edge: .bottom).combined(with: .opacity))
            }
            if let years = layer?.years, years.count > 1 {
                YearPills(selection: $year, years: years)
                    .padding(8)
                    .background(Palette.floating, in: .rect(cornerRadius: 14, style: .continuous))
            }
        }
        .animation(.snappy, value: selected?.key)
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
    }

    private var zoneControls: some View {
        VStack(spacing: 8) {
            mapButton(showZone ? "square.dashed.inset.filled" : "square.dashed", label: showZone ? "Hide Zoox zone" : "Show Zoox zone", on: showZone) {
                withAnimation(.snappy) { showZone.toggle() }
            }
            mapButton("scope", label: "Show your Zoox zone", on: false) {
                showZone = true
                selected = nil
                let area = ZooxZone.areas.max { (zoneCounts[$0.id] ?? 0) < (zoneCounts[$1.id] ?? 0) } ?? ZooxZone.areas[0]
                moveCamera(to: area.camera(top: 36, bottom: 28, side: 24))
            }
        }
    }

    private func mapButton(_ symbol: String, label: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button {
            Haptic.tick()
            action()
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .semibold))
                .foregroundStyle(on ? Palette.accent : Color.primary)
                .frame(width: 44, height: 44)
                .background(Palette.floating, in: .rect(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel(label)
    }

    private func fit() {
        selected = nil
        guard let layer, let region = mode == .routes ? layer.routeRegion : layer.placeRegion else { return }
        let target = Viewport.region(region.mkRegion).padding(SwiftUI.EdgeInsets(top: 28, leading: 24, bottom: 28, trailing: 24))
        moveCamera(to: target)
    }

    func moveCamera(to target: Viewport) {
        if reduceMotion {
            camera = target
        } else {
            withViewportAnimation(.fly(duration: 1.1)) { camera = target }
        }
    }
}

private struct ZoneTag: View {
    let city: String

    var body: some View {
        HStack(spacing: 5) {
            Circle().fill(Palette.mapTint).frame(width: 7, height: 7)
            Text(city).font(.system(size: 12, weight: .semibold))
        }
        .foregroundStyle(Palette.ink)
        .padding(.horizontal, 8).padding(.vertical, 4)
        .background(Palette.zooxHeader, in: .capsule)
        .shadow(color: .black.opacity(0.16), radius: 2, y: 1)
    }
}

private struct PlaceDot: View {
    let count: Int
    let maxCount: Int
    let isSelected: Bool

    var body: some View {
        let size = 18 + (Double(count) / Double(maxCount) * 22).rounded()
        Text("\(count)")
            .font(.system(size: 10, weight: .heavy))
            .foregroundStyle(Palette.canvas)
            .frame(width: size, height: size)
            .background(isSelected ? Palette.gold : Palette.mapTint, in: .circle)
            .overlay(Circle().stroke(Palette.canvas.opacity(0.8), lineWidth: 2))
    }
}
