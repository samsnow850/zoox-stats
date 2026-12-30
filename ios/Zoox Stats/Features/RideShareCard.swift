import CoreLocation
import MapboxMaps
import SwiftUI
import UIKit

/// Makes a shareable picture of a ride: a route map and key numbers.
@MainActor
enum RideCardRenderer {
    struct Snap {
        var image: UIImage
        var route: [CGPoint]
        var pickup: CGPoint?
        var dropoff: CGPoint?
    }

    static let mapSize = CGSize(width: 336, height: 238)

    private final class ProjectionBox {
        var route: [CGPoint] = []
        var pickup: CGPoint?
        var dropoff: CGPoint?
        var resumed = false
    }

    static func snapshot(_ ride: Ride, dark: Bool) async -> Snap? {
        let path = Selectors.displayPath(ride)
        let points = path + [ride.pickup.coordinate, ride.dropoff.coordinate].compactMap { $0 }
        guard !points.isEmpty else { return nil }
        let coords = points.map(\.clLocation)
        let options = MapSnapshotOptions(
            size: mapSize,
            pixelRatio: 3,
            showsLogo: false,
            showsAttribution: false
        )
        let snapshotter = Snapshotter(options: options)
        if let json = dark ? ZooxBasemap.darkJSON : ZooxBasemap.lightJSON {
            snapshotter.styleJSON = json
        } else {
            snapshotter.mapStyle = dark ? ZooxBasemap.dark : ZooxBasemap.light
        }
        if coords.count == 1 {
            snapshotter.setCamera(to: CameraOptions(center: coords[0], zoom: 14.5))
        } else {
            var camera = snapshotter.camera(
                for: coords,
                padding: UIEdgeInsets(top: 32, left: 32, bottom: 32, right: 32),
                bearing: 0,
                pitch: 0
            )
            if let zoom = camera.zoom, zoom > 16.5 {
                camera.zoom = 16.5
            }
            snapshotter.setCamera(to: camera)
        }

        let routeCoords = path.map(\.clLocation)
        let pickupCoord = (ride.pickup.coordinate ?? path.first)?.clLocation
        let dropoffCoord = (ride.dropoff.coordinate ?? path.last)?.clLocation
        let box = ProjectionBox()

        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                snapshotter.start { overlay in
                    box.route = routeCoords.map { overlay.pointForCoordinate($0) }
                    box.pickup = pickupCoord.map { overlay.pointForCoordinate($0) }
                    box.dropoff = dropoffCoord.map { overlay.pointForCoordinate($0) }
                } completion: { result in
                    withExtendedLifetime(snapshotter) {}
                    guard !box.resumed else { return }
                    box.resumed = true
                    switch result {
                    case let .success(image):
                        continuation.resume(returning: Snap(
                            image: image,
                            route: box.route,
                            pickup: box.pickup,
                            dropoff: box.dropoff
                        ))
                    case let .failure(error):
                        print("[ShareCard] Mapbox snapshot failed: \(error)")
                        continuation.resume(returning: nil)
                    }
                }
            }
        } onCancel: {
            Task { @MainActor in
                snapshotter.cancel()
            }
        }
    }

    static func render(_ ride: Ride, snap: Snap?, draft: RideCardDraft, dark: Bool) -> UIImage? {
        let renderer = ImageRenderer(content: RideShareCard(ride: ride, snap: snap, draft: draft, dark: dark))
        renderer.scale = 3
        return renderer.uiImage
    }
}

struct RideShareCard: View {
    let ride: Ride
    let snap: RideCardRenderer.Snap?
    let draft: RideCardDraft
    let dark: Bool

    private var paper: Color { dark ? Color(hex: 0x121B19) : Luna.cream }
    private var ink: Color { dark ? Luna.cream : Luna.ink }
    private var accent: Color { dark ? Luna.mint : Color(hex: 0x087758) }

    private var mapSnapshot: RideCardRenderer.Snap? { draft.showMap ? snap : nil }
    private var muted: Color { ink.opacity(0.66) }

    var body: some View {
        VStack(spacing: 0) {
            artwork
                .clipShape(.rect(cornerRadius: 21, style: .continuous))
                .padding(12)
            VStack(alignment: .leading, spacing: 18) {
                metadata
                HStack(spacing: 10) {
                    routeStack
                    if mapSnapshot != nil {
                        ZooxVehicleImage().frame(width: 94)
                    }
                }
                metrics
            }
            .padding(.horizontal, 20)
            .padding(.top, 6)
            .padding(.bottom, 20)
        }
        .frame(width: RideCardRenderer.mapSize.width + 24)
        .foregroundStyle(ink)
        .background(paper, in: .rect(cornerRadius: 32, style: .continuous))
        .shadow(color: .black.opacity(dark ? 0.3 : 0.12), radius: 10, y: 5)
        // JPEG has no alpha channel. Include the space around all four corners in the export.
        .padding(20)
        .background(LinearGradient(
            colors: dark ? [Color(hex: 0x25463F), Color(hex: 0x0B1312)] : [Luna.sage, Color(hex: 0xEAF5F1)],
            startPoint: .topLeading, endPoint: .bottomTrailing
        ))
        .dynamicTypeSize(.large)
        .environment(\.colorScheme, dark ? .dark : .light)
    }

    @ViewBuilder private var metadata: some View {
        let date = draft.showDate ? Stats.rideDate(ride) : nil
        let plate = draft.showPlate ? ride.displayPlate : nil
        if date != nil || plate != nil {
            HStack(spacing: 10) {
                if date != nil {
                    Text(Stats.localDateTime(ride))
                        .font(.rider(14)).foregroundStyle(muted)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
                if let plate {
                    if date != nil { Spacer(minLength: 0) }
                    Text(plate)
                        .font(.rider(12, true)).tracking(0.6)
                        .lineLimit(1).minimumScaleFactor(0.75)
                        .padding(.horizontal, 8).padding(.vertical, 4)
                        .overlay(RoundedRectangle(cornerRadius: 6).stroke(ink.opacity(0.24)))
                }
            }
        }
    }

    private var routeStack: some View {
        VStack(alignment: .leading, spacing: 14) {
            place(ride.pickup, "Pickup", color: accent)
            place(ride.dropoff, "Drop-off", color: Luna.coral)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func place(_ place: Place, _ label: String, color: Color) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Circle().fill(color).frame(width: 8, height: 8)
                Text(label).font(.rider(12)).foregroundStyle(muted)
            }
            Text(Stats.placeLabel(place)).font(.rider(17, true))
                .lineLimit(2).minimumScaleFactor(0.82).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var metrics: some View {
        let miles = Stats.rideMiles(ride)?.miles
        let minutes = Stats.rideMinutes(ride)?.minutes
        let speed: Double? = {
            guard let miles, let minutes, minutes > 0, miles > 0 else { return nil }
            return miles / minutes * 60
        }()
        return HStack(spacing: 0) {
            stat(miles.map { Fmt.fixed($0, 1) } ?? "–", "Miles")
            divider
            stat(minutes.map { Fmt.int($0) } ?? "–", "Minutes")
            divider
            stat(speed.map { Fmt.int($0) } ?? "–", "Avg mph")
        }
        .padding(.vertical, 13)
        .background(dark ? Luna.mint.opacity(0.09) : Luna.sage.opacity(0.46),
                    in: .rect(cornerRadius: 18, style: .continuous))
    }

    private var divider: some View { Rectangle().fill(ink.opacity(0.13)).frame(width: 1, height: 32) }

    @ViewBuilder private var artwork: some View {
        if let snap = mapSnapshot {
            ZStack(alignment: .topLeading) {
                Image(uiImage: snap.image).resizable().frame(width: RideCardRenderer.mapSize.width, height: RideCardRenderer.mapSize.height)
                if snap.route.count >= 2 {
                    Path { p in p.addLines(snap.route) }
                        .stroke(accent, style: StrokeStyle(lineWidth: 5, lineCap: .round, lineJoin: .round))
                } else if let a = snap.pickup, let b = snap.dropoff {
                    Path { p in p.move(to: a); p.addLine(to: b) }
                        .stroke(accent, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [2, 8]))
                }
                if let a = snap.pickup { dot(accent).position(a) }
                if let b = snap.dropoff { dot(Luna.coral).position(b) }
            }
            .frame(width: RideCardRenderer.mapSize.width, height: RideCardRenderer.mapSize.height)
        } else {
            ZStack {
                LinearGradient(colors: dark ? [Color(hex: 0x31544D), Color(hex: 0x1B302C)] : [Color(hex: 0xE8F6F1), Luna.sage],
                               startPoint: .top, endPoint: .bottom)
                ZooxVehicleImage().frame(width: 264)
                    .shadow(color: .black.opacity(0.17), radius: 7, y: 6)
            }
            .frame(width: RideCardRenderer.mapSize.width, height: 196)
        }
    }

    private func dot(_ color: Color) -> some View {
        Circle().fill(color).frame(width: 14, height: 14).overlay(Circle().stroke(.white, lineWidth: 3))
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 3) {
            Text(value).font(.rider(26, true)).lineLimit(1).minimumScaleFactor(0.5)
            Text(label).font(.rider(12)).foregroundStyle(muted)
        }
        .frame(maxWidth: .infinity)
    }
}
