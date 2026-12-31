import MapKit
import SwiftUI

struct RideMapLayer: View {
    let mode: MapTabView.Mode
    @Binding var year: Int?

    @Environment(RideStore.self) var store
    @State private var layer: MapLayerData?
    @State private var selected: Selectors.PlaceAgg?
    @State var camera = Self.country
    @State private var satellite = false
    @State private var recenter = 0
    @State private var fittedKey: Key?
    @State var selectedArea: ServiceArea?
    var zoneCounts: [String: Int] { layer?.zoneCounts ?? [:] }
    @AppStorage("zoox.map.showZone") private var showZone = true

    private struct Key: Hashable {
        var version: Int
        var year: Int?
        var account: String?
    }

    private var key: Key {
        Key(version: store.version, year: mode == .areas ? nil : year, account: store.selectedId)
    }

    private struct Revision: Hashable {
        let data: UUID?
        let mode: MapTabView.Mode
        let boundaries: Bool
        let city: String?
    }

    private var pins: [StreetMap.Pin] {
        switch mode {
        case .areas:
            return selectedArea == nil ? ZoneGeometry.all.map { zone in
                StreetMap.Pin(point: zone.center, name: zone.area.city, badge: "", city: true) {
                    openArea(zone.area)
                }
            } : []
        case .places:
            return (layer?.places ?? []).compactMap { place in
                guard let point = place.coordinate else { return nil }
                return StreetMap.Pin(point: point.clLocation, name: place.label, badge: String(place.count)) {
                    selected = place
                }
            }
        case .routes: return []
        }
    }

    var body: some View {
        ZStack {
            StreetMap(region: camera,
                      revision: Revision(data: layer?.id, mode: mode, boundaries: showZone, city: selectedArea?.id),
                      pins: pins,
                      lines: mode == .routes ? (layer?.routes ?? []).map {
                          StreetMap.Line(points: $0.coords, width: $0.lineWidth, opacity: $0.opacity)
                      } : [],
                      boundaries: mode == .areas || showZone ? ZoneGeometry.all : [],
                      satellite: satellite, recenter: recenter)
                .ignoresSafeArea()
            VStack(spacing: 8) {
                HStack(alignment: .top) {
                    HStack(spacing: 2) {
                        ForEach([false, true], id: \.self) { aerial in
                            Button { satellite = aerial } label: {
                                Text(aerial ? "Satellite" : "Map")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10).frame(height: 34)
                                    .background(satellite == aerial ? Color(hex: 0x334456) : .clear, in: .rect(cornerRadius: 9))
                            }
                            .accessibilityAddTraits(satellite == aerial ? .isSelected : [])
                        }
                    }
                    .buttonStyle(.plain).padding(3).mapControl()
                    Spacer()
                    VStack(spacing: 8) {
                        if mode == .areas {
                            cityMenu
                        } else {
                            filters
                        }
                        mapButton("scope", label: "Recenter map") {
                            if let selectedArea { focus(selectedArea) }
                            else if mode == .areas { camera = Self.country }
                            else { fit() }
                            recenter += 1
                        }
                    }
                }
                Spacer()
                if mode != .areas, let layer, mode == .routes ? layer.routes.isEmpty : layer.places.isEmpty {
                    Text(mode == .routes ? "No routes for these rides" : "No mapped places for these rides")
                        .font(.subheadline).padding(12).mapControl()
                }
                if let selected {
                    HStack {
                        NavigationLink(value: Route.place(selected.key)) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(selected.label).font(.headline).lineLimit(1)
                                Text("\(selected.pickups) pickups · \(selected.dropoffs) drop-offs").font(.caption)
                            }
                            Spacer()
                            Image(systemName: "chevron.right")
                        }
                        Button { self.selected = nil } label: {
                            Image(systemName: "xmark").frame(width: 44, height: 44)
                        }.accessibilityLabel("Dismiss place")
                    }
                    .buttonStyle(.plain).padding(.leading, 14).padding(.vertical, 8).mapControl()
                }
            }
            .padding(.horizontal, 14).padding(.top, 62).padding(.bottom, 5)
        }
        .task(id: key) {
            let next = key
            let built = await MapLayerBuilder.build(rides: store.rides, year: next.year)
            guard !Task.isCancelled else { return }
            layer = built
        }
        .onChange(of: layer?.id) {
            // The initial Areas view may have switched to Routes while the data loaded.
            guard let built = layer else { return }
            let next = key
            // Refit for a new year, not when a background sync adds a ride while you're looking around.
            if fittedKey == nil || fittedKey?.account != next.account || fittedKey?.year != next.year {
                selected = nil
                if mode != .areas { fit() }
            } else if let key = selected?.key {
                selected = built.places.first { $0.key == key }
            }
            fittedKey = next
        }
        .onChange(of: store.selectedId) { year = nil }
        .onChange(of: mode, initial: true) {
            selected = nil
            selectedArea = nil
            if mode == .areas {
                camera = Self.country
            } else {
                fit()
            }
        }
    }

    private var filters: some View {
        Menu {
            Toggle("Service areas", isOn: $showZone)
            if let years = layer?.years, !years.isEmpty {
                Picker("Year", selection: $year) {
                    Text("All time").tag(Int?.none)
                    ForEach(years, id: \.self) { Text(String($0)).tag(Optional($0)) }
                }
            }
            if store.accounts.count > 1 { AccountMenu() }
        } label: {
            HStack(spacing: 5) {
                if let year { Text(String(year)).font(.caption.bold()) }
                Image(systemName: "square.3.layers.3d")
            }.frame(minWidth: 44, minHeight: 44).mapControl()
        }
        .accessibilityLabel("Map layers and filters")
    }

    private func mapButton(_ symbol: String, label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.headline).frame(width: 44, height: 44).mapControl()
        }.accessibilityLabel(label)
    }

    private func fit() {
        selected = nil
        guard let layer, let region = mode == .routes ? layer.routeRegion : layer.placeRegion else { camera = Self.country; return }
        camera = region.mkRegion
    }

    func focus(_ area: ServiceArea) {
        if let region = Selectors.region(for: area.border) { camera = region.mkRegion }
    }
}
