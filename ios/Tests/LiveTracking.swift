import Foundation
import CoreLocation

// Keep real location, place search and routing services out of tests.
@MainActor final class LocationTracker {
    var onFix: ((CLLocation) -> Void)?
    var coordinate: Coordinate?
    var course: Double?
    var mph: Double?
    var running = false
    func start(asking: Bool) { running = true }
    func stop() { running = false; coordinate = nil; mph = nil }
    func move(to point: Coordinate, speed: Double) {
        precondition(running)
        coordinate = point
        mph = speed
        onFix?(CLLocation(latitude: point.lat, longitude: point.lng))
    }
}

extension PlaceGeocoder {
    static func geocode(_ name: String) async throws -> CLLocationCoordinate2D? { nil }
}

enum AppleDrive {
    static func find(from: Coordinate, to: Coordinate, facing: Double?) async throws -> (points: [Coordinate], seconds: Double) {
        throw URLError(.notConnectedToInternet)
    }
}

@MainActor func checkLiveTracking() async throws {
    let start = Date(timeIntervalSince1970: Date.now.timeIntervalSince1970.rounded(.down) - 420)
    let route = (0...10).map { [-115.17, 36.11 + Double($0) / 1000] }
    let line = String(decoding: try JSONEncoder().encode(route), as: UTF8.self)
    let active = #"[{"id":"trip","status":"RIDING","pickupTime":"\#(DateParsing.iso(start))","dropoff":{"lat":36.12,"lng":-115.17},"route":\#(line)}]"#
    var reply = active
    let store = RideStore(transport: { _ in HTTPResponse(status: 200, body: Data(reply.utf8)) })
    precondition(store.isConnected)
    let live = LiveRide()
    live.start(store: store)
    defer { live.setForeground(false) }
    for _ in 0..<100 where live.trip == nil { try await Task.sleep(for: .milliseconds(10)) }
    precondition(live.trip?.phase == .riding && live.boardedAt == start && live.location.running)
    live.location.move(to: Coordinate(lat: 36.11, lng: -115.17), speed: 12)
    precondition(live.mph == 12 && (1100...1120).contains(live.metersLeft ?? -1))
    live.location.move(to: Coordinate(lat: 36.115, lng: -115.17), speed: 20)
    precondition(live.mph == 20 && (550...560).contains(live.metersLeft ?? -1))
    live.setForeground(false)
    precondition(!live.location.running && live.mph == nil)
    live.setForeground(true)
    precondition(live.location.running)
    reply = #"[{"id":"trip","status":"COMPLETED","dropoffTime":"2026-11-01T09:00:00Z"}]"#
    for _ in 0..<50 where live.trip != nil {
        await live.check()
        try await Task.sleep(for: .milliseconds(10))
    }
    precondition(live.trip == nil && !live.location.running && live.metersLeft == nil && live.boardedAt == nil)
    reply = active
    await live.check()
    precondition(live.location.running)
    let id = live.trip!.accountId
    store.disconnect(id)
    live.accountsChanged(store.connectedAccountIds)
    precondition(!live.location.running && live.trip == nil && live.mph == nil)
    precondition(store.requestLog.isEmpty && store.lastSync == nil && store.schema.isEmpty)
    print("Live speed, route progress, timing, backgrounding, completion and sign-out passed")
}
