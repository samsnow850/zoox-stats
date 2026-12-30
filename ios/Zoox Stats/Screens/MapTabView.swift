import MapboxMaps
import MapKit
import SwiftUI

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

struct MapTabView: View {
    enum Mode: String, CaseIterable { case live = "Live", routes = "Routes", places = "Places", zones = "Zones" }

    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router
    @Environment(LiveRide.self) private var live
    @State private var mode: Mode = .routes
    /// The ride the map already opened itself for, so it doesn't pull you back to Live.
    @State private var openedFor: String?
    @State private var year: Int?
    @State private var headerHeight: CGFloat = 0

    var body: some View {
        content
            .environment(\.mapHeaderHeight, headerHeight)
            .safeAreaInset(edge: .top) {
                header
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { headerHeight = $0 }
            }
            .toolbar(.hidden, for: .navigationBar)
            .navigationTitle("Map")
            .onAppear { openRequestedLayer() }
            .onChange(of: router.mapLayer) { openRequestedLayer() }
            .onChange(of: live.trip?.id) { openRequestedLayer() }
    }

    private func modeSymbol(_ m: Mode) -> String {
        switch m {
        case .live: "dot.radiowaves.left.and.right"
        case .routes: "scribble.variable"
        case .places: "mappin.circle.fill"
        case .zones: "square.dashed.inset.filled"
        }
    }

    @ViewBuilder private var content: some View {
        if mode == .live {
            LiveRideView()
        } else if store.rides.isEmpty && mode != .zones {
            EmptyStateView(symbol: "map", title: "Nothing to map yet", message: "Sync your Zoox rides on the Overview tab, and every trip will show up here.")
                .screenBackground()
        } else {
            mapBody
        }
    }

    private func openRequestedLayer() {
        if live.mode == .zoox, let id = live.trip?.id, openedFor != id {
            openedFor = id
            mode = .live
        }
        if let layer = router.mapLayer {
            mode = layer
            router.mapLayer = nil
        }
    }

    private var header: some View {
        VStack(spacing: 8) {
            PillSegments(selection: $mode, options: Mode.allCases.map { .init(value: $0, title: $0.rawValue, symbol: modeSymbol($0)) })
                .frame(maxWidth: 400)
                .background(Palette.floating, in: .rect(cornerRadius: 17, style: .continuous))
                .padding(.horizontal, 10)
            if store.accounts.count > 1 {
                AccountMenu()
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(Palette.floating, in: .capsule)
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 4)
    }

    private var mapBody: some View {
        RideMapLayer(mode: mode, year: $year)
    }
}

/// One ride's route with pickup and drop-off pins, fitted to the frame.
struct RouteMap: View {
    @Environment(\.colorScheme) private var scheme
    let points: [Coordinate]
    var pickup: Coordinate?
    var dropoff: Coordinate?
    var height: CGFloat = 280
    var receipt = false

    var body: some View {
        let all = points + [pickup, dropoff].compactMap { $0 }
        let initial: Viewport = Selectors.region(for: all).map {
            .region($0.mkRegion).padding(SwiftUI.EdgeInsets(top: receipt ? 20 : 64, leading: 28, bottom: 28, trailing: 28))
        } ?? .city
        MapboxMaps.Map(initialViewport: initial) {
            if points.count >= 2 {
                PolylineAnnotation(id: "detail-route", lineCoordinates: points.map(\.clLocation))
                    .lineColor(Palette.route.mapColor(scheme))
                    .lineWidth(5)
                    .lineJoin(.round)
            }
            if let pickup { MapViewAnnotation(coordinate: pickup.clLocation) { pin(false) }.allowOverlap(true).variableAnchors([.init(anchor: receipt ? .center : .bottom)]) }
            if let dropoff { MapViewAnnotation(coordinate: dropoff.clLocation) { pin(true) }.allowOverlap(true).variableAnchors([.init(anchor: receipt ? .center : .bottom)]) }
        }
        .zooxStyle(scheme)
        .id(all)
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .mapCredits(trailing: 14)
        .frame(height: height)
        .clipShape(.rect(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder private func pin(_ dropoff: Bool) -> some View {
        if receipt {
            Circle().fill(dropoff ? Color.mint : .blue).frame(width: 23, height: 23)
                .overlay(Circle().fill(.white).frame(width: 8, height: 8))
                .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
        } else {
            StopPin(label: dropoff ? "Drop-off" : "Pickup", flag: dropoff)
        }
    }
}

/// A single place pin.
struct PlaceMap: View {
    @Environment(\.colorScheme) private var scheme
    let point: Coordinate
    var height: CGFloat = 200

    var body: some View {
        MapboxMaps.Map(initialViewport: .region(MKCoordinateRegion(center: point.clLocation, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)))) {
            MapViewAnnotation(coordinate: point.clLocation) { Image(systemName: "mappin.circle.fill").font(.title).foregroundStyle(Palette.accent).background(.white, in: Circle()) }
        }
        .zooxStyle(scheme)
        .mapCredits(trailing: 14)
        .frame(height: height)
        .clipShape(.rect(cornerRadius: 18, style: .continuous))
    }
}
