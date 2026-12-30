import MapKit
@_spi(Restricted) import MapboxMaps
import SwiftUI
import UIKit

enum ZooxBasemap {
  static let accessToken = ZooxSecrets.mapboxAccessToken

  static func configure() {
    let defaults = UserDefaults.standard
    if defaults.object(forKey: "MGLMapboxMetricsEnabled") == nil {
      defaults.set(false, forKey: "MGLMapboxMetricsEnabled")
    }
    MapboxOptions.accessToken = accessToken
  }

  static let lightJSON = makeStyleJSON(dark: false)
  static let darkJSON = makeStyleJSON(dark: true)
  static let light: MapboxMaps.MapStyle = lightJSON.map { MapboxMaps.MapStyle(json: $0) } ?? .light
  static let dark: MapboxMaps.MapStyle = darkJSON.map { MapboxMaps.MapStyle(json: $0) } ?? .dark

  private static func makeStyleJSON(dark: Bool) -> String? {
    let land = dark ? "#191C20" : "#FFFFFF"
    let label = dark ? "#EDF3F2" : "#191F2B"
    let muted = dark ? "#ABB7BA" : "#575F70"
    let road = dark ? "#353A40" : "#E4E4E4"
    let major = dark ? "#51585D" : "#CBCBCB"
    let border = dark ? "#343C44" : "#C8CFD6"
    let name: [Any] = ["coalesce", ["get", "name_en"], ["get", "name"]]

    func layer(
      _ id: String,
      _ type: String,
      _ source: String,
      _ paint: [String: Any],
      _ filter: [Any] = [],
      _ layout: [String: Any] = [:],
      _ minimum: Int = 0
    ) -> [String: Any] {
      var data: [String: Any] = [
        "id": id,
        "type": type,
        "source": "streets",
        "source-layer": source,
        "paint": paint,
        "layout": layout,
        "minzoom": minimum,
      ]
      if !filter.isEmpty { data["filter"] = filter }
      return data
    }

    func width(_ small: Double, _ medium: Double, _ large: Double) -> [Any] {
      ["interpolate", ["exponential", 1.45], ["zoom"], 9, small, 13, medium, 17, large]
    }

    let rounded = ["line-join": "round", "line-cap": "round"]
    let font = ["DIN Pro Medium", "Arial Unicode MS Regular"]
    let layers: [[String: Any]] = [
      ["id": "land", "type": "background", "paint": ["background-color": land]],
      layer(
        "parks", "fill", "landuse",
        ["fill-color": dark ? "#203B33" : "#D4E7DA"],
        ["in", "class", "park", "grass", "wood", "cemetery", "pitch", "national_park", "scrub", "golf_course"]
      ),
      layer("water", "fill", "water", ["fill-color": dark ? "#122635" : "#BCE6EF"]),
      layer(
        "buildings", "fill", "building",
        [
          "fill-color": dark ? "#21252B" : "#F1F3F2",
          "fill-opacity": ["interpolate", ["linear"], ["zoom"], 15, 0, 16, 0.8],
        ],
        [], [:], 15
      ),
      layer(
        "borders", "line", "admin",
        [
          "line-color": border,
          "line-width": ["interpolate", ["linear"], ["zoom"], 2, 0.8, 8, 1.3],
        ],
        ["all", ["in", "admin_level", 0, 1], ["==", "maritime", "false"], ["==", "disputed", "false"], ["in", "worldview", "all", "US"]]
      ),
      layer(
        "streets", "line", "road",
        ["line-color": road, "line-width": width(0.15, 1.7, 7)],
        ["in", "class", "street", "street_limited", "service", "minor"],
        rounded, 10
      ),
      layer(
        "avenues", "line", "road",
        ["line-color": road, "line-width": width(0.6, 3, 10)],
        ["in", "class", "primary", "secondary", "tertiary"],
        rounded
      ),
      layer(
        "highways", "line", "road",
        ["line-color": major, "line-width": width(1, 5, 15)],
        ["in", "class", "motorway", "trunk", "motorway_link", "trunk_link"],
        rounded
      ),
      layer(
        "road-names", "symbol", "road",
        ["text-color": dark ? "#AEB7BC" : "#868993", "text-halo-color": land, "text-halo-width": 1],
        ["in", "class", "street", "street_limited", "primary", "secondary", "tertiary"],
        ["symbol-placement": "line", "text-field": name, "text-font": font, "text-size": 13, "symbol-spacing": 300],
        13
      ),
      layer(
        "districts", "symbol", "place_label",
        ["text-color": muted, "text-halo-color": land, "text-halo-width": 1.5],
        ["in", "class", "neighbourhood", "suburb", "settlement_subdivision"],
        [
          "text-field": ["upcase", name],
          "text-letter-spacing": 0.12,
          "text-font": font,
          "text-size": width(8, 12, 17),
          "text-max-width": 8,
        ],
        11
      ),
      layer(
        "cities", "symbol", "place_label",
        ["text-color": label, "text-halo-color": land, "text-halo-width": 1.6],
        ["in", "class", "settlement", "state", "country"],
        [
          "text-field": name,
          "text-font": font,
          "text-size": width(14, 21, 24),
          "text-padding": 10,
          "symbol-sort-key": ["get", "symbolrank"],
        ]
      ),
    ]
    let spec: [String: Any] = [
      "version": 8,
      "sources": ["streets": ["type": "vector", "url": "mapbox://mapbox.mapbox-streets-v8"]],
      "glyphs": "mapbox://fonts/mapbox/{fontstack}/{range}.pbf",
      "layers": layers,
    ]
    guard let data = try? JSONSerialization.data(withJSONObject: spec) else { return nil }
    return String(decoding: data, as: UTF8.self)
  }
}

extension Color {
  /// Resolves a dynamic color explicitly for the active SwiftUI color scheme so Mapbox annotations
  /// stay accurate even when the in-app appearance overrides the system setting.
  func mapColor(_ scheme: ColorScheme) -> UIColor {
    UIColor(self).resolvedColor(
      with: UITraitCollection(userInterfaceStyle: scheme == .dark ? .dark : .light)
    )
  }
}

extension MapboxMaps.Map {
  /// Mapbox's terms ask for its logo and info button on every map. Both are hidden here, so pair this with
  /// `mapCredits()`, which keeps the credits one tap away. To bring the logo back, set its visibility to `.visible`.
  func zooxStyle(_ scheme: ColorScheme) -> Self {
    var options = OrnamentOptions()
    options.scaleBar.visibility = .hidden
    options.compass.visibility = .hidden
    options.logo.visibility = .hidden
    options.attributionButton.visibility = .hidden
    var gestures = GestureOptions()
    gestures.rotateEnabled = false
    gestures.pitchEnabled = false
    return self
      .mapStyle(scheme == .dark ? ZooxBasemap.dark : ZooxBasemap.light)
      .ornamentOptions(options)
      .gestureOptions(gestures)
  }
}

private struct MapHeaderHeightKey: EnvironmentKey {
  static let defaultValue: CGFloat = 0
}

extension EnvironmentValues {
  var mapHeaderHeight: CGFloat {
    get { self[MapHeaderHeightKey.self] }
    set { self[MapHeaderHeightKey.self] = newValue }
  }
}

extension Viewport {
  static func region(_ region: MKCoordinateRegion) -> Self {
    let c = region.center
    let lat = region.span.latitudeDelta / 2
    let lon = region.span.longitudeDelta / 2
    return .overview(
      geometry: LineString([
        CLLocationCoordinate2D(latitude: c.latitude - lat, longitude: c.longitude - lon),
        CLLocationCoordinate2D(latitude: c.latitude + lat, longitude: c.longitude + lon),
      ]),
      maxZoom: 17
    )
  }

  static func rect(_ rect: MKMapRect) -> Self {
    .overview(
      geometry: LineString([
        rect.origin.coordinate,
        MKMapPoint(x: rect.maxX, y: rect.maxY).coordinate,
      ]),
      maxZoom: 17
    )
  }

  static func zone(
    _ coordinates: [CLLocationCoordinate2D],
    padding: SwiftUI.EdgeInsets = SwiftUI.EdgeInsets(top: 24, leading: 22, bottom: 24, trailing: 22),
    maxZoom: Double = 16.5
  ) -> Self {
    guard let first = coordinates.first else { return .city }
    return .overview(
      geometry: Polygon([coordinates + [first]]),
      geometryPadding: padding,
      maxZoom: maxZoom
    )
  }

  static var city: Self {
    .camera(center: CLLocationCoordinate2D(latitude: 37.765, longitude: -122.445), zoom: 11)
  }
}

@MapboxMaps.MapContentBuilder
func serviceBoundary(
  id: String,
  _ coordinates: [CLLocationCoordinate2D],
  fill: UIColor,
  border: UIColor,
  width: Double,
  dashed: Bool = false
) -> some MapboxMaps.MapContent {
  if let first = coordinates.first {
    let ring = coordinates + [first]
    PolygonAnnotation(id: "\(id)-fill", polygon: Polygon([ring])).fillColor(fill)
    if dashed {
      PolylineAnnotationGroup {
        PolylineAnnotation(id: "\(id)-line", lineCoordinates: ring)
          .lineColor(border)
          .lineWidth(width)
      }
      .lineJoin(.round)
      .lineDashArray([3, 2])
    } else {
      PolylineAnnotationGroup {
        PolylineAnnotation(id: "\(id)-line", lineCoordinates: ring)
          .lineColor(border)
          .lineWidth(width)
      }
      .lineJoin(.round)
    }
  }
}
