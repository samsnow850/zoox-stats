import MapKit
import SwiftUI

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

    var cityMenu: some View {
        Menu {
            Button("All cities", systemImage: "globe.americas") {
                selectedArea = nil
                camera = Self.country
            }
            ForEach(ZooxZone.areas.sorted { $0.city < $1.city }) { area in
                Button { openArea(area) } label: {
                    Text(area.city)
                    Text("\(Fmt.fixed(area.squareMiles, 1)) sq mi · \(Fmt.rides(zoneCounts[area.id] ?? 0))")
                }
            }
            if store.accounts.count > 1 { AccountMenu() }
        } label: {
            HStack(spacing: 5) {
                Text(selectedArea?.city ?? "Cities").lineLimit(1).minimumScaleFactor(0.7)
                Image(systemName: "chevron.down").font(.caption2)
            }
            .font(.subheadline.weight(.semibold)).padding(.horizontal, 12).frame(height: 40).mapControl()
        }
    }

    func openArea(_ area: ServiceArea) {
        Haptic.press()
        selectedArea = area
        focus(area)
    }
}
