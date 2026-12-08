import Foundation
import Testing
@testable import ZooxCore

func j(_ s: String) -> JSON { try! JSON.parse(s) }
func iso(_ d: Date?) -> String? { d.map(DateParsing.iso) }
func coords(_ path: [Coordinate]?) -> [[Double]]? { path?.map { [$0.lat, $0.lng] } }

@Suite struct ToNumberTests {
    @Test func handlesNumbersStringsAndCurrency() {
        #expect(TripParser.toNumber(.number(4)) == 4)
        #expect(TripParser.toNumber(.string("12.5")) == 12.5)
        #expect(TripParser.toNumber(.string("$1,234.50")) == 1234.5)
        #expect(TripParser.toNumber(.string("abc")) == nil)
        #expect(TripParser.toNumber(.number(.nan)) == nil)
        #expect(TripParser.toNumber(.null) == nil)
    }
}

@Suite struct ToDateTests {
    @Test func acceptsISOEpochSecondsMillisAndSeconds() {
        let want = "2026-03-04T10:00:00.000Z"
        #expect(iso(TripParser.toDate(.string("2026-03-04T10:00:00Z"))) == want)
        #expect(iso(TripParser.toDate(.number(1772618400))) == want)
        #expect(iso(TripParser.toDate(.number(1772618400000))) == want)
        #expect(iso(TripParser.toDate(.string("1772618400"))) == want)
        #expect(iso(TripParser.toDate(j(#"{"seconds": 1772618400}"#))) == want)
    }

    @Test func acceptsFractionalAndOffsetForms() {
        #expect(iso(TripParser.toDate(.string("2026-03-04T10:00:00.123456Z"))) == "2026-03-04T10:00:00.123Z")
        #expect(iso(TripParser.toDate(.string("2026-03-04T02:00:00-08:00"))) == "2026-03-04T10:00:00.000Z")
        #expect(iso(TripParser.toDate(.string("2026-03-04"))) == "2026-03-04T00:00:00.000Z")
    }

    @Test func returnsNilForJunk() {
        #expect(TripParser.toDate(.null) == nil)
        #expect(TripParser.toDate(.string("")) == nil)
        #expect(TripParser.toDate(.string("not a date")) == nil)
    }
}

@Suite struct ParseTripTests {
    @Test func camelCaseTripWithWaypointsMetersAndFare() throws {
        let ride = try #require(TripParser.parseTrip(j("""
        {"rideId":"r1","status":"COMPLETED","startTime":"2026-03-04T18:00:00Z","endTime":"2026-03-04T18:20:00Z",
         "distanceMeters":8046.72,"fare":{"amount":12.5,"currency":"USD"},"robot":{"name":"Zoox 4","licensePlate":"ABC123"},
         "waypoints":[
           {"type":"PICKUP","displayDescription":"3799 S Las Vegas Blvd, Las Vegas","location":{"latitude":36.1,"longitude":-115.17}},
           {"type":"DROP_OFF","displayDescription":"600 E Charleston Blvd, Las Vegas","location":{"latitude":36.159,"longitude":-115.142}}]}
        """)))
        #expect(ride.id == "r1")
        #expect(abs((ride.miles ?? 0) - 5) < 1e-6)
        #expect(ride.durationMinutes == 20)
        #expect(ride.amountCents == 1250)
        #expect(ride.plate == "ABC123")
        #expect(ride.vehicleName == "Zoox 4")
        #expect(ride.pickup.name == "3799 S Las Vegas Blvd, Las Vegas")
        #expect(ride.pickup.lat == 36.1)
        #expect(ride.dropoff.lng == -115.142)
    }

    @Test func snakeCaseTripWithEpochSecondsAndCents() throws {
        let ride = try #require(TripParser.parseTrip(j("""
        {"ride_id":"r2","start_time":1772618400,"duration_seconds":600,"distance_miles":3.2,"fare_cents":899,"license_plate":"XYZ",
         "pickup":{"name":"A St","lat":36.1,"lng":-115.1},"dropoff":{"name":"B St","lat":36.2,"lng":-115.2}}
        """)))
        #expect(iso(ride.startTime) == "2026-03-04T10:00:00.000Z")
        #expect(ride.durationMinutes == 10)
        #expect(ride.miles == 3.2)
        #expect(ride.amountCents == 899)
        #expect(ride.pickup.name == "A St")
        #expect(ride.dropoff.lat == 36.2)
    }

    @Test func flatPickupDropoffFieldsAndStringFare() throws {
        let ride = try #require(TripParser.parseTrip(j("""
        {"id":7,"startedAt":"2026-01-02T08:00:00Z","pickupName":"Home","pickupLatitude":36.0,"pickupLongitude":-115.0,
         "dropoff_address":"Work","fare":"$7.25","distance":{"value":10,"unit":"km"}}
        """)))
        #expect(ride.id == "7")
        #expect(ride.pickup.name == "Home")
        #expect(ride.pickup.lat == 36.0)
        #expect(ride.dropoff.name == "Work")
        #expect(ride.amountCents == 725)
        #expect(abs((ride.miles ?? 0) - 6.2137) < 1e-3)
    }

    @Test func bareDistanceIsMeters() throws {
        let ride = try #require(TripParser.parseTrip(j(#"{"id":"x","startTime":"2026-01-02T08:00:00Z","distance":1609.344}"#)))
        #expect(abs((ride.miles ?? 0) - 1) < 1e-9)
    }

    @Test func derivesDurationAndRejectsAbsurdOnes() {
        #expect(TripParser.parseTrip(j(#"{"id":"a","startTime":"2026-01-02T08:00:00Z","endTime":"2026-01-02T08:12:00Z"}"#))?.durationMinutes == 12)
        let bad = TripParser.parseTrip(j(#"{"id":"b","startTime":"2026-01-02T08:00:00Z","endTime":"2026-01-05T08:00:00Z"}"#))
        #expect(bad != nil)
        #expect(bad?.durationMinutes == nil)
    }

    @Test func dropsCancelledTripsAndNonObjects() {
        #expect(TripParser.parseTrip(j(#"{"id":"c","status":"CANCELED","startTime":"2026-01-02T08:00:00Z"}"#)) == nil)
        #expect(TripParser.parseTrip(j(#"{"id":"c","status":"CANCELLED"}"#)) == nil)
        // Exact spellings only, like the Zoox app.
        #expect(TripParser.parseTrip(j(#"{"id":"c","status":"CANCELED_BY_RIDER","createdAt":"2026-01-02T08:00:00Z"}"#)) != nil)
        #expect(TripParser.parseTrip(.string("nope")) == nil)
        #expect(TripParser.parseTrip(.null) == nil)
        #expect(TripParser.parseTrip(j("{}")) == nil)
    }

    @Test func ignoresZeroZeroCoordinates() {
        let ride = TripParser.parseTrip(j(#"{"id":"z","startTime":"2026-01-02T08:00:00Z","pickup":{"name":"P","latitude":0,"longitude":0}}"#))
        #expect(ride != nil)
        #expect(ride?.pickup.lat == nil)
    }

    @Test func dedupesAndSortsOldestFirst() {
        let rides = TripParser.parseTrips(j("""
        [{"id":"b","startTime":"2026-02-01T00:00:00Z"},{"id":"a","startTime":"2026-01-01T00:00:00Z"},
         {"id":"a","startTime":"2026-01-01T00:00:00Z"},{"id":"c","status":"CANCELED","startTime":"2026-03-01T00:00:00Z"}]
        """).arrayValue!)
        #expect(rides.map(\.id) == ["a", "b"])
    }
}

@Suite struct ZooxShapeTests {
    static let base = """
    {"id":"abc","status":"COMPLETED","createdAt":"2026-03-04T17:50:00Z","paths":[
      {"distance":1609.344,"waypoints":[{"type":"PICKUP","completionTime":"2026-03-04T18:00:00Z","displayDescription":"1 Pickup St","location":{"latitude":36.1,"longitude":-115.1}}]},
      {"distance":3218.688,"waypoints":[{"type":"DROP_OFF","completionTime":"2026-03-04T18:20:00Z","displayDescription":"2 Dropoff Ave","location":{"latitude":36.2,"longitude":-115.2}}]}]}
    """

    static func trip(_ over: [(String, JSON)] = []) -> JSON {
        guard case var .object(entries) = j(base) else { fatalError() }
        for (k, v) in over {
            if let i = entries.firstIndex(where: { $0.key == k }) { entries[i].value = v } else { entries.append((k, v)) }
        }
        return .object(entries)
    }

    @Test func readsStartEndFromWaypointCompletionInsidePaths() throws {
        let ride = try #require(TripParser.parseTrip(Self.trip()))
        #expect(iso(ride.startTime) == "2026-03-04T18:00:00.000Z")
        #expect(iso(ride.endTime) == "2026-03-04T18:20:00.000Z")
        #expect(ride.durationMinutes == 20)
        #expect(ride.pickup.name == "1 Pickup St")
        #expect(ride.dropoff.lat == 36.2)
    }

    @Test func sumsPathLegsForDistance() throws {
        let ride = try #require(TripParser.parseTrip(Self.trip()))
        #expect(abs((ride.miles ?? 0) - 3) < 1e-9)
    }

    @Test func fallsBackToCreationTime() throws {
        let ride = try #require(TripParser.parseTrip(j(#"{"id":"n1","status":"COMPLETED","createdAt":"2026-05-06T12:00:00Z","paths":[]}"#), requireCompletion: true))
        #expect(iso(ride.startTime) == "2026-05-06T12:00:00.000Z")
        #expect(iso(ride.endTime) == "2026-05-06T12:00:00.000Z")
        #expect(iso(TripParser.parseTrip(Self.trip(), requireCompletion: true)?.startTime) == "2026-03-04T18:00:00.000Z")
    }

    @Test func requireCompletionNeedsIdAndDate() {
        #expect(TripParser.parseTrip(j(#"{"status":"COMPLETED","createdAt":"2026-05-06T12:00:00Z"}"#), requireCompletion: true) == nil)
        #expect(TripParser.parseTrip(j(#"{"id":"x","status":"COMPLETED"}"#), requireCompletion: true) == nil)
        #expect(TripParser.parseTrip(j(#"{"id":"x","status":"COMPLETED"}"#)) != nil)
    }

    @Test func explainsWhatHappenedToEveryTrip() {
        let report = TripParser.report([
            Self.trip([("id", .string("a"))]),
            Self.trip([("id", .string("b")), ("status", .string("CANCELED"))]),
            Self.trip([("id", .string("c")), ("status", .string("cancelled"))]),
            j(#"{"id":"d","status":"COMPLETED"}"#),
            Self.trip([("id", .string("a"))]),
            .string("garbage"),
            j("{}"),
        ], requireCompletion: true)
        #expect(report.rides.count == 1)
        #expect(report.dropped == [.cancelled: 2, .incomplete: 1, .unreadable: 2])
        #expect(report.duplicates == 1)
        let st = Dictionary(uniqueKeysWithValues: report.statuses.map { ($0.status, $0.count) })
        #expect(st["COMPLETED"] == 3)
        #expect(st["CANCELED"] == 1)
        #expect(st["CANCELLED"] == 1)
        #expect(st["(not an object)"] == 1)
    }

    @Test func doesNotMergeDifferentTripsSharingAnId() {
        let other = j(#"[{"distance":100,"waypoints":[{"type":"PICKUP","completionTime":"2026-04-01T10:00:00Z"},{"type":"DROP_OFF","completionTime":"2026-04-01T10:10:00Z"}]}]"#)
        let rides = TripParser.parseTrips([Self.trip([("id", .string("same"))]), Self.trip([("id", .string("same")), ("paths", other)])])
        #expect(rides.count == 2)
    }
}

@Suite struct RoutePathTests {
    @Test func collectsCoordinatesInOrderDroppingRepeats() {
        let ride = TripParser.parseTrip(j("""
        {"id":"p1","createdAt":"2026-03-04T10:00:00Z","paths":[
          {"waypoints":[{"type":"PICKUP","location":{"latitude":36.1,"longitude":-115.1}}]},
          {"waypoints":[{"type":"DROP_OFF","location":{"latitude":36.1,"longitude":-115.1}},{"type":"X","location":{"latitude":36.2,"longitude":-115.2}}]}]}
        """))
        #expect(coords(ride?.path) == [[36.1, -115.1], [36.2, -115.2]])
    }

    @Test func readsGeoJSONAndDownsamples() throws {
        let line = (0 ..< 500).map { i in "[\(-115 - Double(i) * 0.0001),\(36 + Double(i) * 0.0001)]" }.joined(separator: ",")
        let ride = try #require(TripParser.parseTrip(j(#"{"id":"p2","createdAt":"2026-03-04T10:00:00Z","paths":[{"geometry":{"coordinates":[\#(line)]}}]}"#)))
        let path = try #require(coords(ride.path))
        #expect(path.count == 120)
        #expect(path[0] == [36, -115])
        #expect(path[119] == [36.0499, -115.0499])
    }

    @Test func fallsBackToStraightLineOrNothing() {
        let ride = TripParser.parseTrip(j(#"{"id":"p3","createdAt":"2026-03-04T10:00:00Z","pickup":{"latitude":36.1,"longitude":-115.1},"dropoff":{"latitude":36.2,"longitude":-115.2}}"#))
        #expect(coords(ride?.path) == [[36.1, -115.1], [36.2, -115.2]])
        #expect(TripParser.parseTrip(j(#"{"id":"p4","createdAt":"2026-03-04T10:00:00Z"}"#))?.path == nil)
    }
}

@Suite struct DurationTests {
    @Test func unknownWhenBothFallBackToCreation() {
        let r = TripParser.classify(j(#"{"id":"a","status":"COMPLETED","created":"2026-03-01T10:00:00Z"}"#), requireCompletion: true).ride
        #expect(r != nil)
        #expect(r?.durationMinutes == nil)
    }

    @Test func spanOfWaypointTimestamps() {
        let r = TripParser.classify(j("""
        {"id":"b","created":"2026-03-01T10:00:00Z","paths":[{"waypoints":[{"type":"STOP","arrivalTime":"2026-03-01T10:05:00Z"},{"type":"STOP","arrivalTime":"2026-03-01T10:23:00Z"}]}]}
        """), requireCompletion: true).ride
        #expect(r?.durationMinutes == 18)
    }

    @Test func perLegDurationsInSeconds() {
        let r = TripParser.classify(j(#"{"id":"c","created":"2026-03-01T10:00:00Z","paths":[{"duration":600},{"duration":300}]}"#), requireCompletion: true).ride
        #expect(r?.durationMinutes == 15)
    }
}

@Suite struct JSONTests {
    @Test func keepsKeyOrderAndRoundTrips() {
        let text = #"{"b":1,"a":[true,null,"x\n\"y"],"c":{"z":2.5,"y":-3}}"#
        let v = j(text)
        #expect(v.objectEntries?.map(\.key) == ["b", "a", "c"])
        #expect(v.serialized == text)
        #expect(j(v.serialized) == v)
    }

    @Test func decodesUnicodeEscapes() {
        #expect(j(#""café 🚕""#) == .string("café 🚕"))
    }

    @Test func rejectsMalformedText() {
        #expect(throws: JSON.ParseError.self) { try JSON.parse("{\"a\":}") }
        #expect(throws: JSON.ParseError.self) { try JSON.parse("[1,2") }
    }
}
