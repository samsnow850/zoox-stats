import Foundation

/// Public sample credentials only open fictional data. They never create a Zoox session.
nonisolated enum DemoAccount {
    static let phone = "2025550147"
    static let password = "RideDemo120"

    static func signIn(phone input: String, password entered: String, now: Date = Date()) -> Account? {
        let digits = input.filter(\.isNumber)
        guard input.allSatisfy({ $0.isNumber || "+() .-".contains($0) || $0.isWhitespace }),
              digits == phone || digits == "1" + phone, entered == password else { return nil }
        return Account(id: "demo", name: "Demo rider", phoneNumber: "+1" + phone,
                       rides: rides(now: now), profileName: "Alex")
    }

    private struct Route {
        let city: String
        let start: String
        let end: String
        let miles: Double
        let path: [Coordinate]

        init(_ city: String, _ start: String, _ end: String, _ miles: Double, _ points: [(Double, Double)]) {
            self.city = city
            self.start = start
            self.end = end
            self.miles = miles
            path = points.map { Coordinate(lat: $0.0, lng: $0.1) }
        }
    }

    private static let routes = [
        Route("Las Vegas", "Park Avenue", "Flamingo", 1.2, [
            (36.1041,-115.1755), (36.1041,-115.1728), (36.1104,-115.1728), (36.1151,-115.1728)]),
        Route("Las Vegas", "Flamingo", "Convention Center", 2.4, [
            (36.1151,-115.1728), (36.1245,-115.1720), (36.1290,-115.1697), (36.1322,-115.1665), (36.1322,-115.1561)]),
        Route("Las Vegas", "Mandalay Bay", "Park Avenue", 1.5, [
            (36.0920,-115.1757), (36.0920,-115.1729), (36.1041,-115.1728), (36.1041,-115.1755)]),
        Route("San Francisco", "Ferry Building", "Oracle Park", 1.7, [
            (37.7954,-122.3936), (37.7921,-122.3907), (37.7886,-122.3877), (37.7847,-122.3883),
            (37.7803,-122.3893), (37.7787,-122.3908)]),
        Route("San Francisco", "Oracle Park", "Mission Bay", 1.1, [
            (37.7787,-122.3908), (37.7764,-122.3936), (37.7721,-122.3926), (37.7680,-122.3918), (37.7682,-122.3897)]),
        Route("Las Vegas", "Mandalay Bay", "Convention Center", 3.9, [
            (36.0920,-115.1757), (36.0920,-115.1729), (36.1151,-115.1728), (36.1245,-115.1720),
            (36.1322,-115.1665), (36.1322,-115.1561)])
    ]

    private static func rides(now: Date) -> [Ride] {
        (0..<120).map { i in
            let route = routes[(i * 7 + i / 9) % routes.count]
            let reverse = (i / 6) % 2 == 1
            let points = reverse ? Array(route.path.reversed()) : route.path
            let a = points[0], b = points[points.count - 1]
            let minutes = Double(4 + i % 8) + (route.miles * 3).rounded()
            let hours = i < 7 ? i * 24 : 168 + (i - 7) * 84 + i % 5 * 3
            let end = now.addingTimeInterval(-Double(hours * 3600 + 600))
            let pickup = end.addingTimeInterval(-minutes * 60)
            return Ride(id: "demo-\(i)", startTime: pickup.addingTimeInterval(-240),
                        pickupTime: pickup, hasRequestTime: true, endTime: end,
                        miles: route.miles, durationMinutes: minutes,
                        amountCents: i % 4 == 0 ? 0 : 450 + i % 13 * 75,
                        vehicleName: "Demo \(101 + i % 11)",
                        pickup: Place(name: (reverse ? route.end : route.start) + ", Demo", lat: a.lat, lng: a.lng),
                        dropoff: Place(name: (reverse ? route.start : route.end) + ", Demo", lat: b.lat, lng: b.lng),
                        path: points, city: route.city)
        }
    }
}
