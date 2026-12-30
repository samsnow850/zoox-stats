import MapboxMaps
import MapKit
import SwiftUI

extension ServiceArea {
    /// A camera that shows the whole zone inside the map's safe area.
    func camera(top: CGFloat = 24, bottom: CGFloat = 24, side: CGFloat = 22) -> Viewport {
        return .zone(
            border.map(\.clLocation),
            padding: SwiftUI.EdgeInsets(top: top, leading: side, bottom: bottom, trailing: side)
        )
    }
}

/// Vehicle photo for ride details and sharing.
struct ZooxVehicleImage: View {
    var body: some View {
        Image("ZooxVehicle")
            .resizable()
            .interpolation(.high)
            .scaledToFit()
            .accessibilityHidden(true)
    }
}

/// Layers and controls for the same map that displays Routes and Places.
extension RideMapLayer {
    static let country = MKCoordinateRegion(
        center: CLLocationCoordinate2D(latitude: 35.5, longitude: -100.0),
        span: MKCoordinateSpan(latitudeDelta: 26, longitudeDelta: 56)
    )

    static let countryViewport: Viewport = .region(country).padding(
        SwiftUI.EdgeInsets(top: 32, leading: 48, bottom: 24, trailing: 32)
    )

    @MapboxMaps.MapContentBuilder
    var zones: some MapboxMaps.MapContent {
        ForEvery(ZoneGeometry.all) { zone in
            let area = zone.area
            serviceBoundary(
                id: "zones-\(zone.id)",
                zone.border,
                fill: Palette.mapTint.opacity(selectedArea?.id == area.id ? 0.28 : 0.18).mapColor(scheme),
                border: Palette.mapTint.mapColor(scheme),
                width: selectedArea?.id == area.id ? 3 : 2
            )
            if selectedArea == nil {
                let rides = zoneCounts[area.id] ?? 0
                CircleAnnotation(id: "dot-\(area.id)", centerCoordinate: zone.center)
                    .circleRadius(rides > 0 ? 5 : 3.5)
                    .circleColor(Palette.mapTint.mapColor(scheme))
                    .circleStrokeColor(Palette.zooxHeader.mapColor(scheme))
                    .circleStrokeWidth(1.5)
                    .onTapGesture { _ in
                        openArea(area)
                        return true
                    }
                MapViewAnnotation(coordinate: zone.center) {
                    CityPin(area: area, rides: rides) { openArea(area) }
                }
                .allowOverlap(true)
                .enableSymbolLayerCollision(true)
                .variableAnchors([CityPin.anchor(for: area.id)])
            }
        }
    }

    @ViewBuilder var allCitiesButton: some View {
        if selectedArea != nil {
            Button(action: showAllCities) {
                Label("All cities", systemImage: "chevron.left")
                    .font(AppFont.zoox(14.5, strong: true, relativeTo: .subheadline))
                    .padding(.horizontal, 14).frame(height: 40)
                    .background(Palette.floating, in: .capsule)
            }
            .buttonStyle(PressScaleStyle())
            .padding(.leading, 16).padding(.top, 6)
            .transition(.move(edge: .leading).combined(with: .opacity))
            .accessibilityIdentifier("zones-back")
        }
    }

    var zonesBar: some View {
        Group {
            if let selected = selectedArea {
                ZoneCard(area: selected, rides: zoneCounts[selected.id] ?? 0)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            } else {
                cityStrip(zoneCounts)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 8)
        .animation(.spring(duration: 0.45, bounce: 0.15), value: selectedArea?.id)
    }

    private func openArea(_ area: ServiceArea) {
        Haptic.press()
        selectedArea = area
        moveCamera(to: area.camera(top: 52, bottom: 28, side: 24))
    }

    private func showAllCities() {
        Haptic.soft()
        selectedArea = nil
        moveCamera(to: Self.countryViewport)
    }

    private func cityStrip(_ counts: [String: Int]) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text("\(ZooxZone.areas.count) ZOOX CITIES · TAP ONE TO SEE ITS ZONE")
                .font(AppFont.title(10)).tracking(1).foregroundStyle(Palette.zooxDim)
                .padding(.horizontal, 10).padding(.vertical, 5)
                .background(Palette.floating, in: .capsule)
            ScrollView(.horizontal) {
                HStack(spacing: 8) {
                    ForEach(ZooxZone.areas) { area in
                        Button { openArea(area) } label: {
                            HStack(spacing: 6) {
                                Text(area.city.uppercased()).font(AppFont.title(11))
                                if let n = counts[area.id], n > 0 {
                                    Text("\(n)").font(.caption2.weight(.bold)).foregroundStyle(Palette.onInk)
                                        .padding(.horizontal, 6).padding(.vertical, 2)
                                        .background(Palette.accent, in: .capsule)
                                }
                            }
                            .padding(.horizontal, 12).frame(height: 36)
                            .background(Palette.floating, in: .capsule)
                        }
                        .buttonStyle(PressScaleStyle())
                        .accessibilityIdentifier("zone-chip-\(area.id)")
                    }
                }
            }
            .scrollIndicators(.hidden)
        }
    }
}

/// Keep the dot geographically accurate and place the name on the less crowded side.
private struct CityPin: View {
    let area: ServiceArea
    let rides: Int
    let action: () -> Void

    static func anchor(for city: String) -> ViewAnnotationAnchorConfig {
        switch city {
        case "sanFrancisco", "atlanta": .init(anchor: .bottom, offsetY: 8)
        case "fosterCity": .init(anchor: .topRight, offsetX: 8, offsetY: -6)
        case "losAngeles", "austin": .init(anchor: .top, offsetY: -8)
        case "miami": .init(anchor: .right, offsetX: -8)
        default: .init(anchor: .left, offsetX: 8)
        }
    }

    var body: some View {
        Button(action: action) {
            Text(area.city)
                .font(.system(size: 11.5, weight: .semibold))
                .fixedSize()
                .foregroundStyle(Palette.ink)
                .padding(.horizontal, 5).padding(.vertical, 3)
                .background(Palette.zooxHeader.opacity(0.96), in: .rect(cornerRadius: 6))
                .shadow(color: .black.opacity(0.16), radius: 2, y: 1)
                .contentShape(.rect)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel("\(area.city) service zone")
        .accessibilityValue(Fmt.rides(rides))
        .accessibilityIdentifier("zone-pin-\(area.id)")
    }
}

/// Details for the city you zoomed into.
private struct ZoneCard: View {
    let area: ServiceArea
    let rides: Int

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Circle().fill(Palette.mapTint).frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 4) {
                Text(area.city).font(.zooxHeading).lineLimit(1).minimumScaleFactor(0.6)
                HStack(spacing: 14) {
                    stat(area.squareMiles >= 10 ? Fmt.int(area.squareMiles) : Fmt.fixed(area.squareMiles, 1), "sq mi")
                    stat("\(rides)", rides == 1 ? "your ride" : "your rides")
                }
                .padding(.top, 2)
            }
            Spacer(minLength: 0)
        }
        .padding(16)
        .background(Palette.floating, in: .rect(cornerRadius: 24, style: .continuous))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 3) {
            Text(value).font(AppFont.display(20))
            Text(label).font(AppFont.zoox(12.5, relativeTo: .caption)).foregroundStyle(Palette.zooxDim)
        }
    }
}
