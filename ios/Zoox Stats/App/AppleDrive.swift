import CoreLocation
import Foundation
import MapKit

/// Asks Apple Maps for the drive between two spots.
enum AppleDrive {
    private struct NoRoute: Error {}

    private static func mapItem(_ point: Coordinate) -> MKMapItem {
        if #available(iOS 26, *) {
            return MKMapItem(location: CLLocation(latitude: point.lat, longitude: point.lng), address: nil)
        }
        return MKMapItem(placemark: MKPlacemark(coordinate: point.clLocation))
    }

    static func find(from a: Coordinate, to b: Coordinate, facing: Double?) async throws -> (points: [Coordinate], seconds: TimeInterval) {
        let request = MKDirections.Request()
        request.source = mapItem(a)
        request.destination = mapItem(b)
        request.transportType = .automobile
        request.requestsAlternateRoutes = true
        let choices = try await MKDirections(request: request).calculate().routes.filter { $0.polyline.pointCount >= 2 }.map { route in
            let count = route.polyline.pointCount
            var buffer = [CLLocationCoordinate2D](repeating: CLLocationCoordinate2D(), count: count)
            route.polyline.getCoordinates(&buffer, range: NSRange(location: 0, length: count))
            return (points: buffer.map { Coordinate(lat: $0.latitude, lng: $0.longitude) }, seconds: route.expectedTravelTime)
        }
        // Apple doesn't know which way the car faces. Prefer a way that doesn't start by turning around.
        func cost(_ c: (points: [Coordinate], seconds: TimeInterval)) -> Double {
            guard let facing, let start = PathWalker(points: c.points).at(25) else { return c.seconds }
            return c.seconds + (RoutePlanner.turn(facing, start.heading) > 120 ? 240 : 0)
        }
        guard let best = choices.min(by: { cost($0) < cost($1) }) else { throw NoRoute() }
        return best
    }
}
