import MapKit
import MapboxMaps
import SwiftUI

struct RiderZone: View {
  @Environment(\.colorScheme) private var scheme
  let city: String
  let home: Bool
  var expanded = false
  var bottomMargin: CGFloat? = nil
  var userPoint: Coordinate? = nil

  var body: some View {
    GeometryReader { _ in
      if let zone = ZooxZone.areas.first(where: { $0.city == city }) {
        let border = zone.border.map(\.clLocation)
        let inset: CGFloat = home ? 30 : 16
        MapboxMaps.Map(initialViewport: .zone(
          border, padding: .init(top: inset, leading: inset, bottom: inset, trailing: inset)
        )) {
          serviceBoundary(
            id: "rider-\(zone.id)-\(home)",
            border,
            fill: Palette.mapTint.opacity(home ? 0.03 : 0.20).mapColor(scheme),
            border: (home ? Color(light: 0x889C97, dark: 0xA2B9B4) : Palette.mapTint).mapColor(scheme),
            width: 2
          )
          if home {
            let dot = (userPoint.flatMap { zone.contains($0) ? $0 : nil }) ?? zone.center
            MapViewAnnotation(coordinate: dot.clLocation) { RiderDot() }
          }
        }
        .zooxStyle(scheme)
        .id(zone.id)
        .allowsHitTesting(expanded)
        .accessibilityHidden(!expanded)
        .mapCredits(bottom: bottomMargin ?? (expanded ? 34 : 12), trailing: home ? 18 : 14)
        .clipShape(RoundedRectangle(cornerRadius: expanded ? 0 : home ? 34 : 9))
        .overlay(
          RoundedRectangle(cornerRadius: expanded ? 0 : home ? 34 : 9).strokeBorder(
            Palette.card, lineWidth: home && !expanded ? 4 : 0).allowsHitTesting(false))
      }
    }
  }
}

struct RiderDot: View {
  var body: some View {
    Circle().fill(.blue).frame(width: 15, height: 15).overlay(
      Circle().stroke(.white, lineWidth: 1.5)
    ).shadow(color: .blue, radius: 7)
  }
}

struct RiderMap: View {
  @Environment(RiderSession.self) var ride
  @Environment(\.colorScheme) private var scheme
  @State private var camera: Viewport = .city
  @State private var path = PathWalker(points: [])
  @State private var center = RiderStop.henry.point.clLocation

  var phase: RiderSession.Phase { ride.phase }
  var picking: Bool { phase == .pickup || phase == .drop }
  var pickup: Coordinate { ride.pickup.point }
  var drop: Coordinate { ride.drop.point }
  var approach: Bool { phase == .approaching || phase == .finding }
  var showsMapControl: Bool { picking || phase == .review || approach }
  var drive: Bool { phase == .review || phase == .travel || phase == .soon || approach }
  var origin: Coordinate {
    if ride.mirroringLive, let v = ride.liveVehicle { return v }
    return approach ? Coordinate(lat: pickup.lat + 0.002, lng: pickup.lng - 0.003) : pickup
  }
  var goal: Coordinate { approach ? pickup : drop }
  var walkStart: Coordinate { ride.walkStart }
  /// How much of the map's bottom the panel over it covers.
  var bottomInset: CGFloat { phase == .pin ? 108 : phase == .canceled ? 34 : 36 }

  var body: some View {
    let progress =
      phase == .travel
      ? Double(ride.elapsed) / 40 : phase == .approaching ? Double(ride.elapsed) / 20 : 0
    let step = path.at(path.total * progress)
    let aheadCoords: [Coordinate] = {
      if ride.mirroringLive {
        if ride.liveAhead.count >= 2 { return ride.liveAhead }
        return [origin, goal]
      }
      return step?.ahead ?? [origin, goal]
    }()

    MapboxMaps.Map(viewport: $camera) {
      if phase != .pin {
        if ride.mirroringLive, ride.liveTrail.count >= 2 {
          PolylineAnnotation(
            id: "rider-live-trail",
            lineCoordinates: ride.liveTrail.map(\.clLocation)
          )
          .lineColor(Palette.route.opacity(0.3).mapColor(scheme))
          .lineWidth(4)
          .lineJoin(.round)
        }
        if drive {
          PolylineAnnotation(
            id: "rider-drive",
            lineCoordinates: aheadCoords.map(\.clLocation)
          )
          .lineColor(Palette.route.mapColor(scheme))
          .lineWidth(4)
          .lineJoin(.round)
        }
        if phase == .pickup || approach || phase == .review || phase == .canceled {
          if ride.pickupWalkMeters >= 20 {
            walk(walkStart, pickup)
          }
          MapViewAnnotation(coordinate: walkStart.clLocation) { RiderDot() }.allowOverlap(true)
        }
        if [.drop, .review, .travel, .soon, .arrived, .rating].contains(phase) {
          if ride.dropoffWalkMeters >= 20 {
            walk(drop, ride.destination.point)
          }
          MapViewAnnotation(coordinate: ride.destination.point.clLocation) {
            Image(systemName: "flag.fill").font(.system(size: 12)).foregroundStyle(Palette.onInk)
              .frame(width: 24, height: 24).background(Palette.ink, in: Circle())
          }.allowOverlap(true)
        }
        if phase == .pickup || phase == .review || approach { pin(pickup, true) }
        if [.drop, .review, .travel, .soon].contains(phase) { pin(drop, false) }
        if phase == .rating { MapViewAnnotation(coordinate: drop.clLocation) { RiderDot() } }
        if ride.active && phase != .finding || phase == .ended {
          let moving = phase == .travel || phase == .soon || phase == .approaching
          let parked: [RiderSession.Phase] = [.ready, .boarding, .start]
          let point: Coordinate = {
            if ride.mirroringLive, let v = ride.liveVehicle { return v }
            return moving ? step?.position ?? origin : parked.contains(phase) ? pickup : drop
          }()
          let heading: Double = {
            if ride.mirroringLive, let h = ride.liveHeading { return h }
            return moving ? step?.heading ?? 0 : 82
          }()
          MapViewAnnotation(coordinate: point.clLocation) {
            TopDownZoox(heading: heading).shadow(
              color: ride.chime ? .purple : .black.opacity(0.65), radius: ride.chime ? 18 : 3)
          }.allowOverlap(true)
        }
      }
    }
    .zooxStyle(scheme)
    .additionalSafeAreaInsets(
      SwiftUI.EdgeInsets(
        top: 64,
        leading: 0,
        bottom: bottomInset,
        trailing: 0
      )
    )
    .onCameraChanged { event in if phase == .pin { center = event.cameraState.center } }
    .mapCredits(bottom: showsMapControl ? 124 : bottomInset + 10, trailing: showsMapControl ? 34 : 18)
    .overlay {
      if phase == .pin {
        Image(systemName: "mappin.circle.fill").font(.system(size: 40)).offset(y: -20)
      }
    }
    .overlay(alignment: .bottomTrailing) {
      if phase == .pin {
        Button(ride.pinShortcut.map { "Save as " + $0.rawValue } ?? "Use this spot") {
          ride.selectPlace(
            .init("Map pin", center.latitude, center.longitude), for: ride.pinShortcut)
        }
        .riderCTA().padding(20).padding(.bottom, 34)
      } else if showsMapControl {
        Button {
          if approach { ride.overlay = .walking } else { focus() }
        } label: {
          Image(systemName: approach ? "figure.walk" : "scope").font(.system(size: 21))
            .riderSquare()
        }.accessibilityLabel(approach ? "Walking directions" : "Recenter").padding(20).padding(
          .bottom, 34)
      }
    }
    .onChange(of: pickup) { focus() }
    .onChange(of: drop) { focus() }
    .onChange(of: ride.liveVehicle) { if ride.mirroringLive { focus() } }
    .task(id: RouteKey(phase: phase, origin: origin, goal: goal, mirroring: ride.mirroringLive)) {
      if ride.mirroringLive {
        if ride.liveAhead.count >= 2 {
          path = PathWalker(points: ride.liveAhead)
        }
        focus()
        return
      }
      if phase == .review || phase == .travel, let historical = ride.matchedHistoricalRoute, historical.count >= 2 {
        path = PathWalker(points: historical)
        focus()
        return
      }
      path = PathWalker(points: [origin, Coordinate(lat: goal.lat, lng: origin.lng), goal])
      focus()
      if drive, let route = try? await AppleDrive.find(from: origin, to: goal, facing: nil),
        !Task.isCancelled
      {
        path = PathWalker(points: route.points)
        if phase == .review || phase == .travel {
          ride.applyRoute(points: route.points, seconds: route.seconds)
        }
        focus()
      }
    }
  }

  private struct RouteKey: Hashable {
    var phase: RiderSession.Phase
    var origin: Coordinate
    var goal: Coordinate
    var mirroring: Bool
  }

  func focus() {
    if phase == .pin {
      let pinCenter = ride.hasRealLocation ? ride.userLocation : ride.homeArea.center
      center = pinCenter.clLocation
      camera = .region(
        MKCoordinateRegion(
          center: pinCenter.clLocation, latitudinalMeters: 12000,
          longitudinalMeters: 12000))
      return
    }
    let points: [Coordinate]
    if ride.mirroringLive {
      let livePts = [ride.liveVehicle, approach ? pickup : drop].compactMap { $0 }
      points = ride.liveAhead.count >= 2 ? ride.liveAhead + livePts : (livePts.isEmpty ? [pickup, drop] : livePts)
    } else if drive {
      points = path.points.isEmpty ? [origin, goal] : path.points
    } else {
      points = [
        phase == .pickup || [.ready, .boarding, .start, .canceled].contains(phase) ? pickup : drop
      ]
    }
    let rect = points.reduce(MKMapRect.null) {
      $0.union(MKMapRect(origin: MKMapPoint($1.clLocation), size: MKMapSize(width: 1, height: 1)))
    }
    camera = .rect(
      rect.insetBy(dx: -max(450, rect.width * 0.32), dy: -max(550, rect.height * 0.65)))
  }

  func walk(_ a: Coordinate, _ b: Coordinate) -> some MapboxMaps.MapContent {
    PolylineAnnotationGroup {
      PolylineAnnotation(lineCoordinates: [a.clLocation, b.clLocation])
        .lineColor(Palette.route.mapColor(scheme))
        .lineWidth(5)
    }
    .lineCap(.round)
    .lineDashArray([0.02, 2.2])
  }

  func pin(_ spot: Coordinate, _ first: Bool) -> some MapboxMaps.MapContent {
    MapViewAnnotation(coordinate: spot.clLocation) {
      Circle().fill(Palette.ink).frame(width: 14, height: 14).overlay(
        Circle().stroke(Palette.onInk, lineWidth: 2)
      )
      .overlay {
        Button {
          if phase == .review { ride.go(first ? .pickup : .drop) }
        } label: {
          HStack(spacing: 0) {
            if first && phase == .review {
              Text("\(ride.wait)\nmin").font(.rider(14, true)).multilineTextAlignment(.center)
                .foregroundStyle(.black).frame(width: 48, height: 44).background(
                  Color(light: 0x8BDBC3, dark: 0x8BDBC3))
            }
            VStack(spacing: 3) {
              Text(first ? (approach ? "Pickup area" : "Pickup") : "Drop-off")
              if picking {
                let mins = first ? ride.pickupWalkMinutes : max(1, ride.dropoffWalkMinutes)
                Label("\(mins) min", systemImage: "figure.walk")
              }
            }.padding(9)
            if phase == .review { Image(systemName: "chevron.right").padding(.trailing, 8) }
          }.font(.rider(14)).fixedSize().background(Palette.float).clipShape(
            RoundedRectangle(cornerRadius: 15)
          ).shadow(color: .black.opacity(0.22), radius: 4)
        }.offset(
          x: phase == .review ? (spot.lng > (pickup.lng + drop.lng) / 2 ? -50 : 50) : 0,
          y: phase == .review ? -14 : -36)
      }.frame(width: 215, height: 120)
    }.allowOverlap(true).ignoreCameraPadding(true)
  }
}
