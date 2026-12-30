import MapboxMaps
import MapKit
import SwiftUI

/// The live map: where your Zoox is, the road ahead, and when it arrives.
struct LiveRideView: View {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.mapHeaderHeight) private var headerHeight
    @Environment(LiveRide.self) private var live
    @State private var camera: Viewport = .city
    @State private var following = true
    @State private var sheetHeight: CGFloat = 0

    var body: some View {
        map
            .onChange(of: camera.isIdle) { _, idle in if idle, following { following = false } }
            .overlay(alignment: .topTrailing) { recenterButton }
            .safeAreaInset(edge: .bottom) {
                LiveSheet()
                    .onGeometryChange(for: CGFloat.self, of: \.size.height) { sheetHeight = $0 }
            }
            .onAppear {
                live.setViewing(true)
                recenter()
            }
            .onDisappear { live.setViewing(false) }
            .onChange(of: live.vehicle) { if following { recenter() } }
            .onChange(of: live.ahead.isEmpty) { if following { recenter() } }
            .onChange(of: live.trip?.phase) {
                following = true
                recenter()
            }
            .animation(.snappy, value: following)
    }

    private var map: some View {
        MapboxMaps.Map(viewport: $camera) {
            if live.trip?.phase != .riding, live.mode != .demo { Puck2D() }
            if live.trail.count >= 2 {
                PolylineAnnotation(id: "live-trail", lineCoordinates: live.trail.map(\.clLocation))
                    .lineColor(Palette.route.opacity(0.3).mapColor(scheme))
                    .lineWidth(6)
                    .lineJoin(.round)
            }
            if live.ahead.count >= 2 {
                PolylineAnnotation(id: "live-ahead", lineCoordinates: live.ahead.map(\.clLocation))
                    .lineColor(Palette.route.mapColor(scheme))
                    .lineWidth(6)
                    .lineJoin(.round)
            }
            if let p = live.pickup, live.trip?.phase != .riding {
                MapViewAnnotation(coordinate: p.clLocation) { StopPin(label: "Pickup") }
                    .allowOverlap(true).variableAnchors([.init(anchor: .bottom)])
            }
            if let d = live.dropoff {
                MapViewAnnotation(coordinate: d.clLocation) { StopPin(label: "Drop-off", flag: true) }
                    .allowOverlap(true).variableAnchors([.init(anchor: .bottom)])
            }
            if let v = live.vehicle {
                MapViewAnnotation(coordinate: v.clLocation) {
                    TopDownZoox(heading: live.heading)
                        .shadow(color: .black.opacity(0.4), radius: 3, y: 2)
                }.allowOverlap(true)
            }
        }
        .zooxStyle(scheme)
        .additionalSafeAreaInsets(SwiftUI.EdgeInsets(top: headerHeight, leading: 0, bottom: sheetHeight, trailing: 0))
        .ignoresSafeArea()
        .mapCredits()
    }

    @ViewBuilder private var recenterButton: some View {
        if !following {
            Button {
                Haptic.tick()
                following = true
                recenter()
            } label: {
                Image(systemName: "location.fill")
                    .font(.system(size: 16, weight: .semibold))
                    .frame(width: 44, height: 44)
                    .background(Palette.floating, in: .rect(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(PressScaleStyle())
            .padding(.trailing, 14)
            .padding(.top, 6)
            .accessibilityLabel("Follow the car")
            .accessibilityIdentifier("live-recenter")
            .transition(.scale.combined(with: .opacity))
        }
    }

    /// Frames the car and its next stop, or the whole trip when the car's position isn't known, or the phone.
    private func recenter() {
        var points = [live.vehicle, live.target].compactMap { $0 }
        if live.vehicle == nil { points = [live.pickup, live.dropoff].compactMap { $0 } }
        guard let first = points.first else {
            camera = live.location.coordinate != nil ? .followPuck(zoom: 14) : .city
            return
        }
        withViewportAnimation(.easeInOut(duration: live.mode == .demo ? 0.35 : 0.8)) {
            if points.count > 1, let region = Selectors.region(for: points) {
                var r = region.mkRegion
                r.span.latitudeDelta *= 1.25
                r.span.longitudeDelta *= 1.25
                camera = .region(r).padding(SwiftUI.EdgeInsets(top: 44, leading: 28, bottom: 16, trailing: 28))
            } else {
                camera = .camera(center: first.clLocation, zoom: 14)
            }
        }
    }
}

// MARK: - Map markers

/// A stop on the map the way Zoox marks it: a white label over a black dot, or the other way round in dark mode, with a flag at the drop-off.
struct StopPin: View {
    let label: String
    var flag = false

    var body: some View {
        VStack(spacing: 4) {
            Text(label)
                .font(AppFont.zoox(14, strong: true, relativeTo: .footnote))
                .foregroundStyle(.primary)
                .padding(.horizontal, 12).padding(.vertical, 7)
                .background(Palette.float.shadow(.drop(color: .black.opacity(0.2), radius: 4, y: 2)), in: .rect(cornerRadius: 13, style: .continuous))
            Image(systemName: flag ? "flag.fill" : "circle.fill")
                .font(.system(size: flag ? 10 : 7, weight: .bold))
                .foregroundStyle(Palette.onInk)
                .frame(width: 24, height: 24)
                .background(Palette.route, in: .circle)
                .overlay { Circle().strokeBorder(Palette.onInk, lineWidth: 1.5) }
        }
        // The dot's middle, not its edge, sits on the spot.
        .offset(y: 12)
        .allowsHitTesting(false)
    }
}
