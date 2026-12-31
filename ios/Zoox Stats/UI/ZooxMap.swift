import MapKit
import SwiftUI

struct StreetMap: UIViewRepresentable {
    struct Pin {
        let point: CLLocationCoordinate2D
        let name: String
        let badge: String
        var city = false
        var action: (() -> Void)?
    }

    struct Line {
        let points: [CLLocationCoordinate2D]
        var width: CGFloat = 5
        var opacity: Double = 1
    }

    var region: MKCoordinateRegion
    var revision: AnyHashable
    var pins: [Pin] = []
    var lines: [Line] = []
    var boundaries: [ZoneGeometry] = []
    var interactive = true
    var satellite = false
    var recenter = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> MKMapView {
        let map = MKMapView()
        map.delegate = context.coordinator
        map.isRotateEnabled = false
        map.isPitchEnabled = false
        map.showsBuildings = false
        map.pointOfInterestFilter = .excludingAll
        map.isUserInteractionEnabled = interactive
        map.overrideUserInterfaceStyle = .dark
        map.backgroundColor = UIColor(red: 0.098, green: 0.124, blue: 0.16, alpha: 1)
        return map
    }

    func updateUIView(_ map: MKMapView, context: Context) {
        let coordinator = context.coordinator
        if coordinator.recenter != recenter ||
            coordinator.region?.center.latitude != region.center.latitude ||
            coordinator.region?.center.longitude != region.center.longitude ||
            coordinator.region?.span.latitudeDelta != region.span.latitudeDelta ||
            coordinator.region?.span.longitudeDelta != region.span.longitudeDelta {
            map.setRegion(region, animated: coordinator.region != nil && !reduceMotion)
            coordinator.region = region
            coordinator.recenter = recenter
        }
        guard coordinator.revision != revision || coordinator.satellite != satellite else { return }
        coordinator.revision = revision
        map.removeAnnotations(map.annotations)
        map.removeOverlays(map.overlays)
        if coordinator.satellite != satellite {
            coordinator.satellite = satellite
            if satellite {
                map.preferredConfiguration = MKHybridMapConfiguration(elevationStyle: .flat)
            } else {
                let base = MKStandardMapConfiguration(elevationStyle: .flat, emphasisStyle: .default)
                base.pointOfInterestFilter = .excludingAll
                map.preferredConfiguration = base
            }
        }
        coordinator.styles.removeAll()
        for area in boundaries {
            map.addOverlay(MKPolygon(coordinates: area.border, count: area.border.count), level: .aboveLabels)
        }
        for line in lines where line.points.count > 1 {
            let path = MKPolyline(coordinates: line.points, count: line.points.count)
            coordinator.styles[ObjectIdentifier(path)] = line
            map.addOverlay(path, level: .aboveLabels)
        }
        map.addAnnotations(pins.map { Marker($0) })
    }

    final class Marker: MKPointAnnotation {
        let pin: Pin
        init(_ pin: Pin) {
            self.pin = pin
            super.init()
            coordinate = pin.point
            title = pin.name
        }
    }

    final class StopView: MKAnnotationView {
        private let label = UILabel()
        private let dot = UILabel()

        func configure(_ pin: Pin) {
            let mint = Coordinator.mint
            let size: CGFloat = pin.city ? 22 : 29
            label.text = pin.city ? pin.name : nil
            label.font = .systemFont(ofSize: 12, weight: .semibold)
            label.textColor = .white
            label.layer.shadowColor = UIColor.black.cgColor
            label.layer.shadowOpacity = 1
            label.layer.shadowRadius = 2
            label.layer.shadowOffset = .zero
            label.sizeToFit()
            let width = max(40, label.bounds.width + 6)
            let height: CGFloat = pin.city ? 48 : 40
            bounds = CGRect(x: 0, y: 0, width: width, height: height)
            let y = pin.city ? height - size / 2 - 4 : height / 2
            centerOffset = CGPoint(x: 0, y: height / 2 - y)
            label.center = CGPoint(x: width / 2, y: 11)
            dot.frame = CGRect(x: (width - size) / 2, y: y - size / 2, width: size, height: size)
            dot.text = pin.city ? "●" : pin.badge
            dot.font = .systemFont(ofSize: 12, weight: .bold)
            dot.adjustsFontSizeToFitWidth = true
            dot.textAlignment = .center
            dot.backgroundColor = UIColor(red: 0.025, green: 0.045, blue: 0.07, alpha: 0.96)
            dot.textColor = mint
            dot.layer.borderColor = mint.cgColor
            dot.layer.borderWidth = 1.6
            dot.layer.cornerRadius = size / 2
            dot.clipsToBounds = true
            if dot.superview == nil { addSubview(dot); addSubview(label) }
            displayPriority = pin.action == nil ? .required : .defaultHigh
            isAccessibilityElement = true
            accessibilityLabel = pin.city ? pin.name : pin.name + " " + pin.badge
            accessibilityTraits = pin.action == nil ? .staticText : .button
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var region: MKCoordinateRegion?
        static let mint = UIColor(red: 0.27, green: 0.88, blue: 0.79, alpha: 1)
        var satellite: Bool?
        var recenter = 0
        var revision: AnyHashable?
        var styles: [ObjectIdentifier: Line] = [:]

        func mapView(_ mapView: MKMapView, rendererFor overlay: MKOverlay) -> MKOverlayRenderer {
            let tint = Self.mint
            if let area = overlay as? MKPolygon {
                let renderer = MKPolygonRenderer(polygon: area)
                renderer.fillColor = tint.withAlphaComponent(0.13)
                renderer.strokeColor = tint
                renderer.lineWidth = 1.7
                return renderer
            }
            if let path = overlay as? MKPolyline, let style = styles[ObjectIdentifier(path)] {
                let renderer = MKPolylineRenderer(polyline: path)
                renderer.strokeColor = tint.withAlphaComponent(style.opacity)
                renderer.lineWidth = style.width
                renderer.lineJoin = .round
                renderer.lineCap = .round
                return renderer
            }
            return MKOverlayRenderer(overlay: overlay)
        }

        func mapView(_ mapView: MKMapView, viewFor annotation: MKAnnotation) -> MKAnnotationView? {
            if let cluster = annotation as? MKClusterAnnotation {
                let view = mapView.dequeueReusableAnnotationView(withIdentifier: "cities") as? StopView
                    ?? StopView(annotation: cluster, reuseIdentifier: "cities")
                view.annotation = cluster
                view.configure(Pin(point: cluster.coordinate, name: "Cities", badge: String(cluster.memberAnnotations.count)))
                view.accessibilityTraits = .button
                view.accessibilityHint = "Zoom in to show cities"
                return view
            }
            guard let marker = annotation as? Marker else { return nil }
            let view = mapView.dequeueReusableAnnotationView(withIdentifier: "stop") as? StopView
                ?? StopView(annotation: marker, reuseIdentifier: "stop")
            view.annotation = marker
            view.clusteringIdentifier = marker.pin.city ? "cities" : nil
            view.configure(marker.pin)
            return view
        }

        func mapView(_ mapView: MKMapView, didSelect view: MKAnnotationView) {
            if let cluster = view.annotation as? MKClusterAnnotation {
                mapView.deselectAnnotation(cluster, animated: false)
                mapView.showAnnotations(cluster.memberAnnotations, animated: !UIAccessibility.isReduceMotionEnabled)
                return
            }
            guard let marker = view.annotation as? Marker else { return }
            marker.pin.action?()
            mapView.deselectAnnotation(marker, animated: false)
        }
    }
}
