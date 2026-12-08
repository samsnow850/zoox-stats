import MapKit
import SwiftUI

extension Coordinate {
    var clLocation: CLLocationCoordinate2D { CLLocationCoordinate2D(latitude: lat, longitude: lng) }
}

extension Selectors.Region {
    var mkRegion: MKCoordinateRegion {
        MKCoordinateRegion(
            center: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
            span: MKCoordinateSpan(latitudeDelta: latitudeDelta, longitudeDelta: longitudeDelta)
        )
    }
}

struct MapTabView: View {
    enum Mode: String, CaseIterable { case routes = "Routes", places = "Places" }

    private static let maxRoutes = 400
    private static let maxPlaces = 60

    @Environment(RideStore.self) private var store
    @State private var mode: Mode = .routes
    @State private var year: Int?
    @State private var selected: Selectors.PlaceAgg?
    @State private var camera: MapCameraPosition = .automatic

    var body: some View {
        if store.rides.isEmpty {
            EmptyStateView(symbol: "map", title: "Nothing to map yet", message: "Sync your Zoox rides on the Overview tab, and every trip will show up here.")
                .navigationTitle("Map")
        } else {
            mapBody
        }
    }

    private var mapBody: some View {
        let years = Stats.availableYears(store.rides)
        let scoped = year == nil ? store.rides : store.rides.filter { Stats.year(of: $0) == year }
        let routes = Array(scoped.map { Selectors.ridePoints($0) }.filter { $0.count >= 2 }.suffix(Self.maxRoutes))
        let places = Array(Selectors.aggregatePlaces(scoped).filter { $0.coordinate != nil }.prefix(Self.maxPlaces))
        let points = mode == .routes ? routes.flatMap { $0 } : places.compactMap(\.coordinate)
        let maxCount = max(1, places.map(\.count).max() ?? 1)

        return Map(position: $camera) {
            if mode == .routes {
                ForEach(Array(routes.enumerated()), id: \.offset) { _, pts in
                    MapPolyline(coordinates: pts.map(\.clLocation))
                        .stroke(Palette.mapTint.opacity(0.6), style: StrokeStyle(lineWidth: 3, lineCap: .round, lineJoin: .round))
                }
            } else {
                ForEach(places) { p in
                    Annotation(p.label, coordinate: p.coordinate!.clLocation, anchor: .center) {
                        let size = 18 + (Double(p.count) / Double(maxCount) * 22).rounded()
                        Text("\(p.count)")
                            .font(.system(size: 10, weight: .heavy))
                            .foregroundStyle(.white)
                            .frame(width: size, height: size)
                            .background(selected?.key == p.key ? Color.orange : Palette.mapTint, in: .circle)
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                            .onTapGesture { selected = p }
                    }
                    .annotationTitles(.hidden)
                }
            }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .onTapGesture { selected = nil }
        .safeAreaInset(edge: .top) {
            Picker("Map layer", selection: $mode) {
                ForEach(Mode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .frame(width: 220)
            .padding(.top, 8)
        }
        .safeAreaInset(edge: .bottom) {
            VStack(spacing: 10) {
                if let selected {
                    NavigationLink(value: Route.place(selected.key)) {
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(selected.label).font(.headline).foregroundStyle(.primary).lineLimit(1)
                                Text("\(selected.pickups) pickups · \(selected.dropoffs) drop-offs").font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Text("View rides").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.tint)
                        }
                        .padding(14)
                        .background(.regularMaterial, in: .rect(cornerRadius: 18, style: .continuous))
                    }
                    .buttonStyle(.plain)
                }
                if years.count > 1 {
                    YearPills(selection: $year, years: years)
                        .padding(8)
                        .background(.regularMaterial, in: .rect(cornerRadius: 14, style: .continuous))
                }
            }
            .padding(.horizontal, 16)
            .padding(.bottom, 8)
        }
        .toolbar(.hidden, for: .navigationBar)
        .navigationTitle("Map")
        .onAppear { fit(points) }
        .onChange(of: mode) { fit(points) }
        .onChange(of: year) { fit(points) }
    }

    /// Refit whenever the visible data changes.
    private func fit(_ points: [Coordinate]) {
        selected = nil
        guard let region = Selectors.region(for: points) else { return }
        withAnimation { camera = .region(region.mkRegion) }
    }
}

/// One ride's route with pickup and drop-off pins, fitted to the frame.
struct RouteMap: View {
    let points: [Coordinate]
    var pickup: Coordinate?
    var dropoff: Coordinate?
    var height: CGFloat = 280

    var body: some View {
        let all = points + [pickup, dropoff].compactMap { $0 }
        Map(initialPosition: Selectors.region(for: all).map { .region($0.mkRegion) } ?? .automatic, interactionModes: [.pan, .zoom]) {
            if points.count >= 2 {
                MapPolyline(coordinates: points.map(\.clLocation))
                    .stroke(Palette.mapTint, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
            }
            if let pickup { Marker("Pickup", coordinate: pickup.clLocation).tint(.green) }
            if let dropoff { Marker("Drop-off", coordinate: dropoff.clLocation).tint(.red) }
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .frame(height: height)
        .clipShape(.rect(cornerRadius: 20, style: .continuous))
    }
}

/// A single place pin.
struct PlaceMap: View {
    let point: Coordinate
    var height: CGFloat = 200

    var body: some View {
        Map(initialPosition: .region(MKCoordinateRegion(center: point.clLocation, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01))), interactionModes: []) {
            Marker("", coordinate: point.clLocation).tint(.red)
        }
        .mapStyle(.standard(pointsOfInterest: .excludingAll))
        .frame(height: height)
        .clipShape(.rect(cornerRadius: 20, style: .continuous))
    }
}
