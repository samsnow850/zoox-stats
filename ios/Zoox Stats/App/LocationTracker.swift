import CoreLocation
import Foundation
import Observation

/// The phone's own position. Inside a Zoox, that is the car's position too.
@MainActor
@Observable
final class LocationTracker: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private(set) var current: CLLocation?
    private(set) var authorization: CLAuthorizationStatus = .notDetermined
    private(set) var running = false
    /// Called for every accepted fix.
    @ObservationIgnored var onFix: (@MainActor (CLLocation) -> Void)?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBest
        manager.distanceFilter = 8
        manager.activityType = .automotiveNavigation
        authorization = manager.authorizationStatus
    }

    var isDenied: Bool { authorization == .denied || authorization == .restricted }

    var coordinate: Coordinate? {
        guard let c = current?.coordinate, CLLocationCoordinate2DIsValid(c) else { return nil }
        return Coordinate(lat: c.latitude, lng: c.longitude)
    }

    /// Speed in miles per hour, or nil when the phone doesn't know.
    var mph: Double? {
        guard let s = current?.speed, s >= 0 else { return nil }
        return s * 2.23694
    }

    var course: Double? {
        guard let c = current?.course, c >= 0 else { return nil }
        return c
    }

    /// Starts following the phone. Only asks for permission when `asking`, which is while the live map is open.
    func start(asking: Bool) {
        if manager.authorizationStatus == .notDetermined {
            guard asking else { return }
            manager.requestWhenInUseAuthorization()
        }
        guard !running else { return }
        running = true
        manager.startUpdatingLocation()
        print("[Location] started")
    }

    func stop() {
        guard running else { return }
        running = false
        manager.stopUpdatingLocation()
        // An old fix would put the car in the wrong place next time.
        current = nil
        print("[Location] stopped")
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        Task { @MainActor in
            for loc in locations where loc.horizontalAccuracy >= 0 && loc.horizontalAccuracy < 100 {
                self.current = loc
                self.onFix?(loc)
            }
        }
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorization = status
            if self.running, status == .authorizedWhenInUse || status == .authorizedAlways {
                self.manager.startUpdatingLocation()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        print("[Location] error: \(error.localizedDescription)")
    }
}
