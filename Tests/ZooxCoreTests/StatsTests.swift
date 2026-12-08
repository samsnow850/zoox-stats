import Foundation
import Testing
@testable import ZooxCore

// Run with TZ=UTC so local hours and days are deterministic.

private func place(_ name: String?, _ lat: Double? = nil, _ lng: Double? = nil) -> Place { Place(name: name, lat: lat, lng: lng) }
private func date(_ s: String) -> Date { DateParsing.parse(s)! }

private let counter = Box(0)

private func ride(
    _ start: String?,
    id: String? = nil,
    miles: Double? = 2,
    duration: Double? = 10,
    cents: Int? = 1000,
    plate: String? = nil,
    vehicle: String? = nil,
    pickup: Place = Place(name: "A St, Town"),
    dropoff: Place = Place(name: "B St, Town"),
    path: [Coordinate]? = nil
) -> Ride {
    counter.value += 1
    return Ride(id: id ?? "r\(counter.value)", startTime: start.map(date), endTime: nil, miles: miles, durationMinutes: duration, amountCents: cents, plate: plate, vehicleName: vehicle, pickup: pickup, dropoff: dropoff, path: path)
}

@Suite struct ComputeStatsTests {
    @Test func handlesNoRides() {
        let s = Stats.compute([], year: nil)
        #expect(s.rideCount == 0)
        #expect(s.totalMiles == 0)
        #expect(s.avgMiles == nil)
        #expect(s.totalSpendCents == nil)
        #expect(s.personality == nil)
        #expect(s.busiestDay == nil)
        #expect(s.longestStreakDays == 0)
        #expect(s.peakHour == nil)
    }

    @Test func totalsMilesMinutesAndSpend() {
        let s = Stats.compute([
            ride("2026-03-02T12:00:00Z", miles: 3, duration: 15, cents: 1200),
            ride("2026-03-03T12:00:00Z", miles: 5, duration: 25, cents: 1800),
            ride("2026-03-04T12:00:00Z", miles: nil, duration: nil, cents: nil),
        ], year: 2026)
        #expect(s.rideCount == 3)
        #expect(s.totalMiles == 8)
        #expect(s.avgMiles == 4)
        #expect(s.totalMinutes == 40)
        #expect(s.avgMinutes == 20)
        #expect(s.totalSpendCents == 3000)
        #expect(s.spendKnownRides == 2)
        #expect(s.periodLabel == "2026")
    }

    @Test func filtersByYear() {
        let rides = [ride("2025-12-31T23:00:00Z"), ride("2026-01-01T10:00:00Z"), ride("2026-06-01T10:00:00Z")]
        #expect(Stats.availableYears(rides) == [2026, 2025])
        #expect(Stats.compute(rides, year: 2026).rideCount == 2)
        #expect(Stats.compute(rides, year: 2025).rideCount == 1)
        #expect(Stats.compute(rides, year: nil).rideCount == 3)
        #expect(Stats.compute(rides, year: nil).periodLabel == "All time")
    }

    @Test func busiestDayStreakAndPeaks() {
        let s = Stats.compute([
            ride("2026-03-02T09:00:00Z"), ride("2026-03-03T09:00:00Z"), ride("2026-03-03T17:00:00Z"),
            ride("2026-03-03T09:30:00Z"), ride("2026-03-04T09:00:00Z"), ride("2026-03-10T09:00:00Z"),
        ], year: 2026)
        #expect(s.busiestDay?.date == "2026-03-03")
        #expect(s.busiestDay?.count == 3)
        #expect(s.longestStreakDays == 3)
        #expect(s.peakHour == 9)
        #expect(s.peakWeekday == 2)
        #expect(s.peakMonth == 2)
        #expect(s.byHour[9] == 5)
    }

    @Test func ranksPlacesAndRoutes() {
        let home = place("1 Home Way, Town"), work = place("9 Work Rd, Town"), bar = place("5 Bar St, Town")
        let s = Stats.compute([
            ride("2026-03-02T09:00:00Z", pickup: home, dropoff: work),
            ride("2026-03-03T09:00:00Z", pickup: home, dropoff: work),
            ride("2026-03-04T09:00:00Z", pickup: home, dropoff: bar),
            ride("2026-03-05T09:00:00Z", pickup: work, dropoff: home),
        ], year: 2026)
        #expect(s.topPickups.first == RankedPlace(label: "1 Home Way", count: 3))
        #expect(s.topDropoffs.first?.label == "9 Work Rd")
        #expect(s.topRoutes.first == RankedRoute(from: "1 Home Way", to: "9 Work Rd", count: 2))
        #expect(s.uniquePlaces == 3)
    }

    @Test func sameAddressDifferentCasingIsOnePlace() {
        let s = Stats.compute([ride("2026-03-02T09:00:00Z", pickup: place("1  Home Way")), ride("2026-03-03T09:00:00Z", pickup: place("1 home way"))], year: nil)
        #expect(s.topPickups.first?.count == 2)
    }

    @Test func longestRides() {
        let s = Stats.compute([
            ride("2026-03-02T09:00:00Z", miles: 3, duration: 40),
            ride("2026-03-03T09:00:00Z", miles: 12, duration: 20, pickup: place("Far St, X")),
        ], year: nil)
        #expect(s.longestByMiles?.miles == 12)
        #expect(s.longestByMiles?.from == "Far St")
        #expect(s.longestByMiles?.date == "2026-03-03")
        #expect(s.longestByMinutes?.minutes == 40)
    }

    @Test func estimatesMissingDistances() {
        let s = Stats.compute([ride("2026-03-02T09:00:00Z", miles: nil, pickup: place(nil, 36.1, -115.17), dropoff: place(nil, 36.2, -115.17))], year: nil)
        #expect(s.estimatedMilesRides == 1)
        #expect(s.totalMiles > 8 && s.totalMiles < 9.2)
    }

    @Test func labelsPlaces() {
        #expect(Stats.placeLabel(place(nil, 36.1234, -115.5678)) == "Near 36.123, -115.568")
        #expect(Stats.placeLabel(place(nil)) == "Unknown spot")
        #expect(Stats.placeLabel(place("12 Main St, Springfield, NV")) == "12 Main St")
    }

    @Test func nightAndWeekendRides() {
        let s = Stats.compute([ride("2026-03-07T22:00:00Z"), ride("2026-03-08T02:00:00Z"), ride("2026-03-09T12:00:00Z")], year: nil)
        #expect(s.nightRides == 2)
        #expect(s.weekendRides == 2)
    }

    @Test func personalities() {
        let night = Stats.compute([ride("2026-03-02T23:00:00Z"), ride("2026-03-03T23:30:00Z"), ride("2026-03-04T01:00:00Z"), ride("2026-03-05T12:00:00Z")], year: nil)
        #expect(night.personality?.id == "night-owl")
        let habit = Stats.compute((0 ..< 6).map { ride("2026-03-0\($0 + 2)T13:00:00Z") }, year: nil)
        #expect(habit.personality?.id == "creature-of-habit")
        let weekend = Stats.compute([
            ride("2026-03-07T13:00:00Z", pickup: place("P1"), dropoff: place("D1")),
            ride("2026-03-08T13:00:00Z", pickup: place("P2"), dropoff: place("D2")),
            ride("2026-03-14T13:00:00Z", pickup: place("P1"), dropoff: place("D3")),
            ride("2026-03-18T13:00:00Z", pickup: place("P4"), dropoff: place("D1")),
        ], year: nil)
        #expect(weekend.personality?.id == "weekend-cruiser")
    }

    @Test func tracksVehiclesPlateFirst() {
        let s = Stats.compute([
            ride("2026-03-02T09:00:00Z", vehicle: "Zoox 3"), ride("2026-03-03T09:00:00Z", vehicle: "Zoox 3"), ride("2026-03-04T09:00:00Z", vehicle: "Zoox 5"),
        ], year: nil)
        #expect(s.topVehicle == RankedPlace(label: "Zoox 3", count: 2))
        #expect(s.uniqueVehicles == 2)
        let plates = Stats.compute([ride("2026-03-02T09:00:00Z", plate: "8ABC123", vehicle: "zx-41"), ride("2026-03-03T09:00:00Z", plate: "8ABC123", vehicle: "zx-41")], year: nil)
        #expect(plates.topVehicle?.label == "8ABC123")
    }

    @Test func milesComparisons() {
        #expect(Stats.milesComparison(0.4) == nil)
        #expect(Stats.milesComparison(12)?.contains("Strip") == true)
        #expect(Stats.milesComparison(540)?.contains("Las Vegas to Los Angeles") == true)
        #expect(Stats.milesComparison(3000)?.contains("coast to coast") == true)
        #expect(Stats.milesComparison(30000)?.contains("around the Earth") == true)
    }
}

@Suite struct SelectorTests {
    private func r(_ start: String?, id: String? = nil, miles: Double? = 3, duration: Double? = 10, cents: Int? = 1000, plate: String? = nil, vehicle: String? = nil, pickup: Place = place("1 Home Way, Town", 36.1, -115.1), dropoff: Place = place("9 Work Rd, Town", 36.2, -115.2), path: [Coordinate]? = nil) -> Ride {
        ride(start, id: id, miles: miles, duration: duration, cents: cents, plate: plate, vehicle: vehicle, pickup: pickup, dropoff: dropoff, path: path)
    }

    @Test func groupsByMonthNewestFirst() {
        let secs = Selectors.groupByMonth([r("2026-01-05T10:00:00Z", miles: 2, cents: 500), r("2026-03-02T10:00:00Z"), r("2026-03-20T10:00:00Z", cents: nil), r("2025-12-31T10:00:00Z")])
        #expect(secs.map(\.title) == ["March 2026", "January 2026", "December 2025"])
        #expect(secs[0].rides.count == 2)
        #expect(iso(secs[0].rides[0].startTime) == "2026-03-20T10:00:00.000Z")
        #expect(secs[0].miles == 6)
        #expect(secs[0].spendCents == 1000)
        #expect(secs[1].spendCents == 500)
        #expect(Selectors.groupByMonth([r("2026-03-02T10:00:00Z"), r(nil)]).contains { $0.title == "Undated" })
    }

    @Test func searchesAddressesVehiclesPlatesAndMonths() {
        let rides = [r("2026-03-02T10:00:00Z", vehicle: "Zoox 4", pickup: place("100 Strip Blvd")), r("2026-04-02T10:00:00Z", plate: "ABC123", pickup: place("7 Arts Plaza"))]
        #expect(Selectors.search(rides, "strip").count == 1)
        #expect(Selectors.search(rides, "zoox 4").count == 1)
        #expect(Selectors.search(rides, "abc").count == 1)
        #expect(Selectors.search(rides, "april").count == 1)
        #expect(Selectors.search(rides, "2026-03").count == 1)
        #expect(Selectors.search(rides, "nothing here").isEmpty)
        #expect(Selectors.search(rides, "  ").count == 2)
        #expect(Selectors.search(rides, "strip april").isEmpty)
        #expect(Selectors.search(rides, "strip march").count == 1)
    }

    @Test func weekComparisonAndSeries() {
        let now = date("2026-06-15T12:00:00Z")
        let rides = [r("2026-06-14T12:00:00Z", miles: 4), r("2026-06-10T12:00:00Z", miles: 6), r("2026-06-05T12:00:00Z", miles: 5), r("2026-05-20T12:00:00Z")]
        let w = Selectors.weekCompare(rides, now: now)
        #expect(w.current.rides == 2)
        #expect(w.current.miles == 10)
        #expect(w.previous.rides == 1)
        #expect(w.previous.miles == 5)
        #expect(Selectors.weeklySeries(rides, now: now, weeks: 4) == [1, 0, 1, 2])
    }

    @Test func placesAndVehicles() {
        let home = place("1 Home Way, Town", 36.1, -115.1), work = place("9 Work Rd, Town", 36.2, -115.2)
        let rides = [
            r("2026-03-02T10:00:00Z", vehicle: "Zoox 3", pickup: home, dropoff: work),
            r("2026-03-03T10:00:00Z", vehicle: "Zoox 3", pickup: home, dropoff: work),
            r("2026-03-04T10:00:00Z", vehicle: "Zoox 5", pickup: work, dropoff: home),
            r("2026-03-05T10:00:00Z", plate: "ZZZ", pickup: place("Nowhere"), dropoff: place(nil)),
        ]
        let places = Selectors.aggregatePlaces(rides)
        let h = places.first { $0.label == "1 Home Way" }
        #expect(h?.pickups == 2)
        #expect(h?.dropoffs == 1)
        #expect(h?.count == 3)
        #expect(h?.rideIds.count == 3)
        #expect(h?.lat == 36.1)
        #expect(!places.contains { $0.label == "Unknown spot" })

        let v = Selectors.aggregateVehicles(rides)
        #expect(v.map(\.label) == ["Zoox 3", "Zoox 5", "ZZZ"])
        #expect(v.map(\.rides) == [2, 1, 1])
        #expect(iso(v[0].lastRide) == "2026-03-03T10:00:00.000Z")
        #expect(Selectors.rides(forPlace: "n:1 home way, town", in: rides).count == 3)
        #expect(Selectors.rides(forVehicle: "zoox 3", in: rides).count == 2)
        #expect(iso(Selectors.rides(forVehicle: "zoox 3", in: rides).first?.startTime) == "2026-03-03T10:00:00.000Z")
    }

    @Test func yearTableBucketsPointsAndRegion() {
        let t = Selectors.yearTable([r("2025-05-01T10:00:00Z", cents: nil), r("2026-05-01T10:00:00Z"), r("2026-06-01T10:00:00Z")])
        #expect(t.map(\.year) == [2026, 2025])
        #expect(t.map(\.rides) == [2, 1])
        #expect(t[0].spendCents == 2000)
        #expect(t[1].spendCents == nil)

        let b = Selectors.distanceBuckets([r("2026-01-01T00:00:00Z", miles: 1), r("2026-01-01T00:00:00Z", miles: 3), r("2026-01-01T00:00:00Z", miles: 25), r("2026-01-01T00:00:00Z", miles: nil, pickup: place("a"), dropoff: place("b"))])
        #expect(b.map(\.count) == [1, 1, 0, 0, 1])

        let one = r("2026-01-01T00:00:00Z")
        #expect(coords(Selectors.ridePoints(one)) == [[36.1, -115.1], [36.2, -115.2]])
        let pathed = r("2026-01-01T00:00:00Z", path: [Coordinate(lat: 1, lng: 2), Coordinate(lat: 3, lng: 4), Coordinate(lat: 5, lng: 6)])
        #expect(coords(Selectors.ridePoints(pathed)) == [[1, 2], [3, 4], [5, 6]])
        #expect(Selectors.ridePoints(r("2026-01-01T00:00:00Z", pickup: place("x"), dropoff: place("y"))).isEmpty)

        #expect(Selectors.region(for: []) == nil)
        let reg = Selectors.region(for: [Coordinate(lat: 36, lng: -115), Coordinate(lat: 37, lng: -114)])
        #expect(reg?.latitude == 36.5)
        #expect((reg?.latitudeDelta ?? 0) > 1)
        #expect(Selectors.region(for: [Coordinate(lat: 36, lng: -115)])?.latitudeDelta == 0.01)
    }

    @Test func sortsInBothDirectionsWithMissingLast() {
        let a = r("2026-03-01T10:00:00Z", id: "a", miles: 5, duration: 20, cents: 1500)
        let b = r("2026-03-03T10:00:00Z", id: "b", miles: 2, duration: 40, cents: 900)
        let c = r("2026-03-02T10:00:00Z", id: "c", miles: 9, duration: 10, cents: 2400)
        let ids = { (list: [Ride]) in list.map(\.id).joined() }
        let rides = [a, b, c]
        #expect(ids(Selectors.sort(rides, by: .date, descending: true)) == "bca")
        #expect(ids(Selectors.sort(rides, by: .date, descending: false)) == "acb")
        #expect(ids(Selectors.sort(rides, by: .distance, descending: true)) == "cab")
        #expect(ids(Selectors.sort(rides, by: .distance, descending: false)) == "bac")
        #expect(ids(Selectors.sort(rides, by: .duration, descending: true)) == "bac")
        #expect(ids(Selectors.sort(rides, by: .fare, descending: true)) == "cab")
        #expect(ids(Selectors.sort(rides, by: .fare, descending: false)) == "bac")

        let none = r("2026-03-04T10:00:00Z", id: "n", miles: nil, duration: nil, cents: nil, pickup: place("x"), dropoff: place("y"))
        for key in [Selectors.SortKey.distance, .duration, .fare] {
            #expect(Selectors.sort([none] + rides, by: key, descending: true).last?.id == "n")
            #expect(Selectors.sort([none] + rides, by: key, descending: false).last?.id == "n")
        }
        let t1 = r("2026-03-01T10:00:00Z", id: "t1", miles: 3), t2 = r("2026-03-02T10:00:00Z", id: "t2", miles: 3)
        #expect(ids(Selectors.sort([t2, t1], by: .distance, descending: true)) == "t1t2")
    }

    @Test func heatmapForAYear() {
        let h = Selectors.heatmap([r("2026-01-01T10:00:00Z"), r("2026-01-01T18:00:00Z"), r("2026-03-15T10:00:00Z"), r("2025-12-31T10:00:00Z")], year: 2026)
        #expect(h.rangeLabel == "2026")
        #expect(h.months.count == 12)
        #expect(Array(h.months.map(\.label).prefix(3)) == ["Jan", "Feb", "Mar"])
        #expect(h.months.map(\.cells.count) == [31, 28, 31, 30, 31, 30, 31, 31, 30, 31, 30, 31])
        #expect(h.activeDays == 2)
        #expect(h.max == 2)
        #expect(h.months[0].cells[0] == .init(date: "2026-01-01", count: 2))
        #expect(h.months[2].cells[14].count == 1)
        #expect(h.months[5].cells[0].count == 0)
    }

    @Test func heatmapLeapYearAndAllTime() {
        #expect(Selectors.heatmap([], year: 2028).months[1].cells.count == 29)
        let h = Selectors.heatmap([r("2026-06-10T10:00:00Z"), r("2024-01-01T10:00:00Z")], year: nil)
        #expect(h.rangeLabel == "The last year")
        #expect(h.months.count == 12)
        #expect(h.months[11].label == "Jun")
        #expect(h.months[0].label == "Jul")
        #expect(h.months[11].cells[9].count == 1)
        #expect(h.activeDays == 1)
        #expect(Selectors.heatmap([], year: 2026).activeDays == 0)
    }

    @Test func daypartsMilestonesAndTime() {
        var byHour = Array(repeating: 0, count: 24)
        byHour[8] = 3; byHour[13] = 1; byHour[22] = 4; byHour[2] = 2
        let parts = Selectors.dayparts(byHour)
        #expect(parts.map(\.kind) == [.morning, .afternoon, .evening, .night])
        #expect(parts.map(\.count) == [3, 1, 0, 6])
        #expect(parts[3].share == 0.6)
        #expect(Selectors.dayparts(Array(repeating: 0, count: 24))[0].share == 0)

        let m10 = Selectors.milesMilestone(10)
        #expect(m10.passed == nil)
        #expect(m10.next?.label == "a marathon")
        #expect(m10.progress == 10 / 26.2)
        let m = Selectors.milesMilestone(385)
        #expect(m.passed == "Las Vegas to Los Angeles")
        #expect(m.next?.miles == 500)
        #expect(abs(m.progress - (385.0 - 270) / (500 - 270)) < 1e-9)
        let far = Selectors.milesMilestone(30000)
        #expect(far.passed == "around the Earth")
        #expect(far.next == nil)
        #expect(far.progress == 1)

        #expect(Selectors.timeComparison(10) == nil)
        #expect(Selectors.timeComparison(240)?.contains("2 movies") == true)
        #expect(Selectors.timeComparison(60)?.contains("sitcom") == true)
        #expect(Selectors.timeComparison(3000)?.contains("2.1 full days") == true)
    }
}

@Suite struct SchemaTests {
    @Test func hidesPersonalValues() {
        let shape = Schema.skeleton(j("""
        {"id":"secret-id-123","status":"COMPLETED","createdAt":"2026-03-04T10:00:00Z","fare":12.5,"licensePlate":"ABC1234",
         "paths":[{"distance":1609,"waypoints":[{"type":"PICKUP","displayDescription":"123 Home Street","location":{"latitude":36.1,"longitude":-115.1}}]}]}
        """))
        let text = shape.serialized
        for secret in ["secret-id-123", "2026-03-04", "ABC1234", "123 Home", "36.1", "-115.1", "12.5"] {
            #expect(!text.contains(secret), "leaked \(secret)")
        }
        #expect(shape["status"] == .string("COMPLETED"))
        #expect(shape["id"] == .string("<string:13>"))
        #expect(shape["createdAt"] == .string("<time>"))
        #expect(shape["fare"] == .string("<number>"))
        #expect(shape["paths"]?["_array"] == .number(1))
        #expect(text.contains(#""type":"PICKUP""#))
        #expect(text.contains(#""latitude":"<number>""#))
    }

    @Test func handlesNullBoolsEmptyArraysAndDepth() {
        #expect(Schema.skeleton(j(#"{"a":null,"b":true,"c":[]}"#)) == j(#"{"a":null,"b":true,"c":[]}"#))
        var deep = j(#"{"leaf":"x"}"#)
        for _ in 0 ..< 20 { deep = .object([("next", deep)]) }
        #expect(Schema.skeleton(deep).serialized.contains("…"))
    }

    @Test func groupsByStatus() {
        let out = Schema.byStatus(j(#"[{"status":"CANCELED","a":1},{"status":"CANCELED","a":2},{"status":"COMPLETED","a":3},{"a":4},"junk"]"#).arrayValue!)
        #expect(out.map(\.status) == ["CANCELED", "COMPLETED", "(none)", "(not an object)"])
        #expect(out.map(\.count) == [2, 1, 1, 1])
        let many = (0 ..< 10).map { JSON.object([("status", .string("S\($0)"))]) }
        #expect(Schema.byStatus(many, max: 3).count == 3)
    }
}

@Suite struct ImportTests {
    @Test func csvQuotesCommasAndCRLF() {
        #expect(RideImport.parseCSV("a,b\r\n\"x, y\",\"say \"\"hi\"\"\"\r\n") == [["a", "b"], ["x, y", "say \"hi\""]])
        #expect(RideImport.parseCSV("\u{FEFF}a,b\n\n1,2\n") == [["a", "b"], ["1", "2"]])
    }

    @Test func importsJSONArrayAndObject() throws {
        let rides = try RideImport.parse(#"[{"id":"a","startTime":"2026-01-02T08:00:00Z","miles":2}]"#)
        #expect(rides.count == 1)
        #expect(rides[0].miles == 2)
        #expect(try RideImport.parse(#"{"trips":[{"id":"a","startTime":"2026-01-02T08:00:00Z"}],"totalCount":1}"#).count == 1)
    }

    @Test func importsCSVWithFriendlyHeaders() throws {
        let csv = [
            "Ride ID,Start Time,End Time,Miles,Fare,Pickup,Dropoff,Pickup Latitude,Pickup Longitude",
            #"r1,2026-03-04T18:00:00Z,2026-03-04T18:20:00Z,4.5,$12.50,"3799 S Las Vegas Blvd, Las Vegas",600 E Charleston Blvd,36.1,-115.17"#,
            "r2,2026-03-05T18:00:00Z,,2,$8.00,A,B,,",
        ].joined(separator: "\n")
        let rides = try RideImport.parse(csv)
        #expect(rides.count == 2)
        #expect(rides[0].id == "r1")
        #expect(rides[0].miles == 4.5)
        #expect(rides[0].amountCents == 1250)
        #expect(rides[0].durationMinutes == 20)
        #expect(rides[0].pickup.name == "3799 S Las Vegas Blvd, Las Vegas")
        #expect(rides[0].pickup.lat == 36.1)
        #expect(rides[0].dropoff.name == "600 E Charleston Blvd")
    }

    @Test func clearErrors() {
        #expect(throws: ImportError.self) { try RideImport.parse("   ") }
        #expect(throws: ImportError(message: "That file isn't valid JSON.")) { try RideImport.parse("{oops") }
        for text in ["[]", "just,one,row"] {
            #expect { try RideImport.parse(text) } throws: { ($0 as? ImportError)?.message.contains("No rides found") == true }
        }
    }
}
