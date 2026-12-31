import CoreLocation
import Foundation
import MapKit

/// Looks up coordinates for pickup and drop-off spots Zoox only named, and remembers the answers,
/// so distance and ride time can be worked out for every ride.
@MainActor
final class PlaceGeocoder {
    private static let key = "zoox.geocache.v1"
    /// Names Apple couldn't find are stored as an empty list so they aren't asked about again.
    private var cache: [String: [Double]]

    init() {
        let data = UserDefaults.standard.data(forKey: Self.key)
        cache = data.flatMap { try? JSONDecoder().decode([String: [Double]].self, from: $0) } ?? [:]
    }

    static func geocode(_ name: String) async throws -> CLLocationCoordinate2D? {
        if #available(iOS 26, *) {
            guard let request = MKGeocodingRequest(addressString: name) else { return nil }
            return try await request.mapItems.first?.location.coordinate
        }
        do {
            return try await CLGeocoder().geocodeAddressString(name).first?.location?.coordinate
        } catch let error as CLError where error.code == .geocodeFoundNoResult {
            return nil
        }
    }

    func coordinate(for name: String) -> Coordinate? {
        guard let v = cache[name], v.count == 2 else { return nil }
        return Coordinate(lat: v[0], lng: v[1])
    }

    func needsLookup(_ name: String) -> Bool { cache[name] == nil }

    /// Looks up to `limit` new names, a little apart so Apple's geocoder doesn't throttle us.
    /// Returns true when it learned something new.
    func lookup(_ names: [String], limit: Int = 40) async -> Bool {
        var learned = false
        for name in names.prefix(limit) {
            if Task.isCancelled { break }
            do {
                if let c = try await Self.geocode(name), CLLocationCoordinate2DIsValid(c) {
                    cache[name] = [c.latitude, c.longitude]
                    learned = true
                } else {
                    cache[name] = []
                }
            } catch let error as MKError where error.code == .placemarkNotFound {
                cache[name] = []
            } catch {
                // Leave failed requests uncached so transient errors can be retried.
                break
            }
            try? await Task.sleep(for: .milliseconds(1100))
        }
        if let data = try? JSONEncoder().encode(cache) { UserDefaults.standard.set(data, forKey: Self.key) }
        return learned
    }
}
