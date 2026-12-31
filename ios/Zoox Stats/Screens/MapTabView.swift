import MapKit
import SwiftUI

struct MapTabView: View {
    enum Mode: String, CaseIterable { case routes = "Routes", places = "Places", areas = "Areas" }

    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router
    @State private var mode: Mode = .areas
    @State private var year: Int?
    @State private var opened = false

    var body: some View {
        RideMapLayer(mode: mode, year: $year)
            .overlay(alignment: .top) {
                HStack(spacing: 3) {
                    ForEach(Mode.allCases, id: \.self) { item in
                        Button { mode = item } label: {
                            Text(item.rawValue)
                                .font(.subheadline.weight(.semibold))
                                .lineLimit(1).minimumScaleFactor(0.75)
                                .frame(maxWidth: .infinity, minHeight: 40)
                                .background(mode == item ? Color(hex: 0x334456) : .clear, in: .rect(cornerRadius: 10))
                        }
                        .accessibilityAddTraits(mode == item ? .isSelected : [])
                    }
                }
                .buttonStyle(.plain)
                .padding(3).frame(maxWidth: 340).mapControl()
                .padding(.horizontal, 16).padding(.top, 6)
            }
            .toolbar(.hidden, for: .navigationBar)
            .toolbarBackground(.hidden, for: .tabBar)
            .navigationTitle("Map")
            .onAppear {
                if !opened {
                    mode = store.rides.isEmpty ? .areas : .routes
                    opened = true
                }
                openRequestedLayer()
            }
            .onChange(of: router.mapLayer) { openRequestedLayer() }
    }

    private func openRequestedLayer() {
        if let layer = router.mapLayer {
            mode = layer
            router.mapLayer = nil
        }
    }
}

extension View {
    func mapControl() -> some View {
        foregroundStyle(.white)
            .background(Color(hex: 0x0D141D).opacity(0.94), in: .rect(cornerRadius: 13))
            .overlay { RoundedRectangle(cornerRadius: 13).strokeBorder(.white.opacity(0.16)).allowsHitTesting(false) }
            .shadow(color: .black.opacity(0.2), radius: 5, y: 2)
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
        if let region = Selectors.region(for: all) {
            let pins: [StreetMap.Pin] = [
                pickup.map { .init(point: $0.clLocation, name: "Pickup", badge: "A") },
                dropoff.map { .init(point: $0.clLocation, name: "Drop-off", badge: "B") }
            ].compactMap { $0 }
            StreetMap(region: region.mkRegion, revision: all, pins: pins,
                      lines: [.init(points: points.map(\.clLocation))], interactive: false)
                .frame(height: height)
                .clipShape(.rect(cornerRadius: 18))
        }
    }
}

struct PlaceMap: View {
    let point: Coordinate
    var height: CGFloat = 200

    var body: some View {
        StreetMap(region: MKCoordinateRegion(center: point.clLocation, span: MKCoordinateSpan(latitudeDelta: 0.01, longitudeDelta: 0.01)),
                  revision: point, pins: [.init(point: point.clLocation, name: "Place", badge: "•")])
            .frame(height: height)
            .clipShape(.rect(cornerRadius: 18))
    }
}
