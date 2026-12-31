import Foundation

@main
struct TripHistoryTests {
    @MainActor
    static func checkCountUp() {
        // run.sh executes this in two fresh processes, like separate app launches.
        for metric in HomeSnapshot.Metric.allCases {
            let block = CountMetric.homeBlock(metric)
            precondition(!block.claim(value: 0, reduceMotion: false))
            precondition(!block.claim(value: 12, reduceMotion: true))
            precondition(block.claim(value: 12, reduceMotion: false))
            precondition(!block.claim(value: 12, reduceMotion: false))
            precondition(!block.claim(value: 7, reduceMotion: false))
            precondition(CountMetric.total(metric).claim(value: 12, reduceMotion: false))
            precondition(CountMetric.wrapped(metric).claim(value: 12, reduceMotion: false))
        }
        let summary = CountMetric.row(section: "Summary", label: "Distance")
        precondition(summary.claim(value: 4, reduceMotion: false))
        precondition(!summary.claim(value: 8, reduceMotion: false))
        precondition(CountMetric.row(section: "Average ride", label: "Distance").claim(value: 4, reduceMotion: false))
        let time = NumberToken.parse("≈ 2 h 18 min")!
        precondition(time.value == 138 && time.text(for: 60) == "≈ 1 h")
        precondition(time.text(for: time.value) == "≈ 2 h 18 min")
        precondition(NumberToken.parse("$1,234.50")?.text(for: 1.5) == "$1.50")
        precondition(NumberToken.parse("9 rides")?.text(for: 1) == "1 ride")
        precondition(NumberToken.parse("12.4 mi")?.text(for: 0) == "0.0 mi")
        precondition(NumberToken.parse("Dec 31, 2025") == nil && NumberToken.parse("ZX-42") == nil)
        precondition(NumberToken.parse("< 1 min") == nil)
    }

    static func checkPeriods() async {
        func ride(_ id: String, _ timestamp: String?, city: String = "Las Vegas") -> Ride {
            Ride(id: id, pickupTime: timestamp.flatMap { ISO8601DateFormatter().date(from: $0) },
                 miles: 2, durationMinutes: 10, amountCents: 200, plate: "A",
                 pickup: Place(name: "Hotel"), dropoff: Place(name: "Park"), city: city)
        }
        let rides = [
            ride("before", "2026-12-14T07:59:59Z"),
            ride("first", "2026-12-14T08:00:00Z"),
            ride("newYear", "2027-01-01T08:00:00Z", city: "San Francisco"),
            ride("last", "2027-01-19T07:59:59Z"),
            ride("after", "2027-01-19T08:00:00Z"),
            ride("undated", nil)
        ]
        let period = RidePeriod.dates(from: Stats.localDay(rides[1])!, through: Stats.localDay(rides[3])!)
        precondition(period.dateLabel == "Dec 14, 2026 – Jan 18, 2027")
        precondition(period.filter(rides).map(\.id) == ["first", "newYear", "last"])
        let favorite = FavoritePeriod(period)!
        let encoded = try! JSONEncoder().encode([favorite])
        let restored = try! JSONDecoder().decode([FavoritePeriod].self, from: encoded)[0]
        precondition(restored.period() == period && FavoritePeriod(.allTime) == nil)
        var abroad = Stats.calendar
        abroad.timeZone = TimeZone(identifier: "Asia/Tokyo")!
        precondition(FavoritePeriod(restored.period(in: abroad)!, calendar: abroad) == favorite)
        let last = period.range!.upperBound.addingTimeInterval(3600)
        precondition(RidePeriod.dates(from: last, through: last).filter(rides).map(\.id) == ["last"])
        precondition(RidePeriod.dates(from: last, through: period.range!.lowerBound) == period)
        let january = RidePeriod.dates(from: Stats.localDay(rides[2])!, through: last)
        let custom = await StatsSnapshot.make(rides, period: january)
        precondition(custom.rides.map(\.id) == ["newYear", "last"])
        precondition(custom.days.count == 18 && custom.home.rides == 2)
        let start = ride("start", "2026-03-08T08:00:00Z")
        let end = ride("end", "2026-03-09T06:59:59Z")
        let next = ride("next", "2026-03-09T07:00:00Z")
        let springForward = RidePeriod.dates(from: Stats.localDay(start)!, through: Stats.localDay(end)!)
        precondition(springForward.filter([start, end, next]) == [start, end])
        precondition(RidePeriod.year(2026).filter(rides).count == 2)
        precondition(RidePeriod.allTime.filter(rides) == rides)
        let summary = await StatsSnapshot.make(rides, period: period)
        precondition(summary.stats.rideCount == 3 && summary.stats.totalMiles == 6)
        precondition(summary.stats.totalMinutes == 30 && summary.stats.totalSpendCents == 600)
        precondition(summary.stats.periodLabel == period.dateLabel && summary.stats.topRoutes.first?.count == 3)
        precondition(summary.months.map(\.id) == ["2027-01", "2026-12"])
        precondition(summary.days.count == 36 && summary.days.first?.ids == ["first"] && summary.days.last?.ids == ["last"])
        precondition(summary.heatmap.activeDays == 3 && summary.heatmap.months.count == 2)
        let home = await HomeData.build(rides, city: "lasVegas", now: .now, period: period)
        precondition(home.rideIDs == ["first", "last"] && home.latest?.id == "last")
        precondition(home.miles == 4 && home.activeDays == 2 && home.cities.count == 2)
        let empty = await StatsSnapshot.make(rides, period: .year(2024))
        precondition(empty.stats.rideCount == 0 && empty.home.latest == nil)
    }

    static func main() async throws {
        await checkPeriods()
        checkCountUp()
        let raw = """
        {"id":"vegas","created":"2026-01-01T07:45:00Z","pickupTime":"2026-01-01T07:51:00Z",
         "dropoffTime":"2026-01-01T08:01:00Z","city":"Las Vegas","pickup":"The Park, Las Vegas, NV",
         "dropoff":"Hotel, Las Vegas, NV","miles":4,"amountCents":0}
        """
        func parse(_ text: String) throws -> Ride {
            let json = try JSON.parse(text)
            return TripParser.parseTrip(json)!
        }
        let history = try RideImport.parse("[\(raw)]")
        let csv = try RideImport.parse("id,pickup_time,dropoff_time,miles,pickup,dropoff\ncsv,2026-01-01T07:51:00Z,2026-01-01T08:01:00Z,4,\"Park, NV\",Hotel")
        precondition(history.first?.id == "vegas" && csv.first?.pickup.name == "Park, NV")
        var testAccount = Account(id: "test", name: "Test", rides: history, importedRides: csv, tripNotes: ["vegas": "note"])
        testAccount.removeRide("vegas")
        precondition(testAccount.shownRides == csv && testAccount.tripNotes?["vegas"] == nil)
        testAccount.removeRide("csv")
        precondition(testAccount.shownRides.isEmpty)
        let transport: HTTPTransport = { request in
            let first = request.url.query?.contains("offset=0") == true
            let body = first ? #"[{"id":"one"},{"id":"two"}]"# : #"[{"id":"three"}]"#
            return HTTPResponse(status: 200, body: Data(body.utf8))
        }
        let partial = try await ZooxClient.fetchAllTrips(getToken: { _ in "fixture" }, transport: transport, pageSize: 2, known: ["one","two"])
        let full = try await ZooxClient.fetchAllTrips(getToken: { _ in "fixture" }, transport: transport, pageSize: 2)
        precondition(partial.items.isEmpty && partial.log.count == 1)
        precondition(full.items.count == 3 && full.log.count == 2)
        let free = try parse(raw)
        precondition(free.durationMinutes == 10 && Stats.waitMinutes(free) == 6)
        precondition(ZooxFare.estimateCents(free) == 2266)
        precondition(Stats.year(of: free) == 2025)
        precondition(Stats.localDateTime(free).contains("Dec 31, 2025 at 11:51"))
        var cached = free
        cached.durationMinutes = 16
        cached.hasRequestTime = nil
        precondition(Stats.rideMinutes(cached)?.minutes == 10)
        let local = try parse(#"{"id":"local","pickupTime":"2025-12-31 23:51","city":"Las Vegas"}"#)
        precondition(local.pickupTime == free.pickupTime)
        let summer = try parse(#"{"id":"summer","pickupTime":"2026-07-04T04:30:00Z","pickup":"Resort, Las Vegas, NV"}"#)
        precondition(Stats.localDateTime(summer).contains("Jul 3, 2026 at 9:30"))
        let dst = try parse(#"{"id":"dst","pickupTime":"2026-03-08T09:55:00Z","dropoffTime":"2026-03-08T10:05:00Z","city":"Las Vegas"}"#)
        precondition(dst.durationMinutes == 10)
        let days = ChartPoint.days([dst, free], starting: Stats.localDay(free)!, count: 3)
        precondition(days.map(\.ids) == [[free.id], [], []])
        precondition(days[0].title.contains("2025") && days[1].title.contains("2026"))
        let march = Stats.calendar.date(from: DateComponents(year: 2026, month: 3, day: 31))!
        let comparison = Compare.result([dst], period: .month, now: march)!
        precondition(comparison.stepCount == 31 && comparison.readings(at: 30).count == 1)
        precondition(comparison.readings(at: 7).map(\.ids) == [[dst.id], []])
        precondition(comparison.readings(at: 8).first?.context?.contains("1 ride") == true)
        let jan = Stats.calendar.date(from: DateComponents(year: 2026, month: 1, day: 2))!
        let short = Compare.result([free], period: .month, now: jan)!
        precondition(short.readings(at: 30).map(\.ids) == [[free.id]])
        var reversed = free
        reversed.startTime = free.endTime
        precondition(Stats.waitMinutes(reversed) == nil)
        let supplied = try parse(raw.replacingOccurrences(of: "\"miles\":4", with: "\"durationMinutes\":8"))
        precondition(Stats.rideMinutes(supplied)?.minutes == 8)
        let noPickup = try parse(raw.replacingOccurrences(of: "pickupTime", with: "unavailable"))
        precondition(noPickup.durationMinutes == nil && Stats.rideMinutes(noPickup)?.estimated == true)
        precondition(Stats.waitMinutes(noPickup) == nil)
        let noRequest = try parse(raw.replacingOccurrences(of: "created", with: "unavailable"))
        precondition(Stats.waitMinutes(noRequest) == nil)
        let paths = try parse("""
        {"id":"paths","paths":[{"duration":600,"waypoints":[{"type":"PICKUP"}]},
        {"duration":1200,"waypoints":[{"type":"DESTINATION"}]}]}
        """)
        precondition(paths.durationMinutes == 20)
        var paid = free
        paid.id = "paid"
        paid.amountCents = 1700
        paid.startTime = paid.pickupTime
        paid.durationMinutes = 14
        var unknown = noPickup
        unknown.id = "unknown"
        unknown.amountCents = nil
        var miami = free
        miami.id = "miami"
        miami.city = "Miami"
        miami.amountCents = nil
        miami.pickup = .empty
        miami.dropoff = .empty
        precondition(Stats.year(of: miami) == 2026 && ZooxFare.isFree(miami))
        let rides = [free, paid, unknown, miami]
        let stats = Stats.compute(rides, year: 2025)
        precondition(stats.rideCount == 3 && stats.byHour[23] == 3 && stats.byMonth[11] == 3)
        precondition(stats.waitCount == 2 && stats.averageWait == 3 && stats.longestWait?.id == free.id)
        precondition(stats.longestByMinutes?.id == paid.id && stats.topRoutes.first?.count == 3)
        precondition(Stats.compute(rides, year: nil).longestStreakDates == ["2025-12-31", "2026-01-01"])
        let timing = RouteTiming([free, paid, unknown])
        precondition(timing?.median == 12 && timing?.fastest.id == free.id && timing?.slowest.id == paid.id)
        precondition(Selectors.groupByMonth(rides).map(\.id) == ["2026-01", "2025-12"])
        let calendar = Selectors.heatmap(rides, year: 2025)
        let last = calendar.months.last!.cells.last!
        precondition(last.ids == [free.id, paid.id, unknown.id] && last.count == 3)
        precondition(Stats.dayKey(last.day) == "2025-12-31")
        precondition(calendar.months.last?.cells.first?.ids == [])
        let leap = Selectors.heatmap([], year: 2024)
        precondition(leap.months[1].cells.last?.date == "2024-02-29")
        precondition(leap.points.count == 366 && leap.months[1].range.upperBound == leap.months[2].range.lowerBound)
        precondition(calendar.points[calendar.months[11].range.last!].ids == last.ids)
        let afterDST = try parse(#"{"id":"afterDST","pickupTime":"2026-03-09T07:20:00Z","city":"Las Vegas"}"#)
        let weekend = ChartPoint.days([dst, afterDST], starting: Stats.localDay(dst)!, count: 2)
        precondition(weekend.map(\.ids) == [[dst.id], [afterDST.id]])
        precondition(stats.monthIDs[11] == stats.hourIDs[23] && stats.hourIDs[23].count == 3)
        precondition(Selectors.distanceBuckets(rides)[1].ids.count == 4)
        let fares = MonthlyFare([paid, free, unknown])
        precondition(fares.paid == 1700 && fares.saved == 2266 && fares.unknown == 1)
        let key = Stats.placeKey(free.pickup)!
        let filter = RideFilters(fare: .free, city: "Las Vegas", place: key)
        precondition(rides.filter(filter.matches) == [free])
        precondition(rides.filter(RideFilters(fare: .paid).matches) == [paid])
        PlaceNicknames.set("Home", for: key)
        defer { PlaceNicknames.set(nil, for: key) }
        let notes = [paid.id: "Date night"]
        precondition(Selectors.search(rides, "HOME night december", notes: notes) == [paid])
        precondition(Selectors.search(rides, "park night", notes: notes) == [paid])
        let account = Account(id: "test", name: "Test", rides: rides, tripNotes: notes)
        let restored = try JSONDecoder().decode(Account.self, from: JSONEncoder().encode(account))
        precondition(restored.tripNotes == notes)
        let exported = try JSONEncoder().encode(restored.shownRides)
        precondition(!String(decoding: exported, as: UTF8.self).contains("Date night"))
        let legacy = try JSONDecoder().decode(Account.self, from: Data(#"{"id":"old","name":"Old","rides":[]}"#.utf8))
        precondition(legacy.tripNotes == nil)
        let fixedNow = DateParsing.parse("2026-01-02T12:00:00Z")!
        let goal = Streaks.goal(rides, now: fixedNow)
        precondition(goal.ridesThisMonth == 1 && goal.ridesLastMonth == 3)
        precondition(Compare.result(rides, period: .month, now: fixedNow)?.current.rides == 1)
        let home = await HomeData.build(rides, city: nil, now: free.endTime!)
        precondition(home.rides == 4 && home.cities.count == 2)
        let vegas = await HomeData.build(rides, city: HomeData.city(of: free)!.id, now: fixedNow, includeTrends: true)
        precondition(Set(vegas.rideIDs) == Set(last.ids))
        precondition(vegas.week?.days.flatMap(\.ids).count == 3)
        precondition(vegas.recentDays.count == 90 && vegas.growth90.count == 91)
        precondition(Set(vegas.recentDays[87].ids) == Set(last.ids))
        precondition(vegas.growth90[87] == 0 && vegas.growth90[88] == 3)
        let yearly = Compare.result(rides, period: .year, now: fixedNow)!
        precondition(yearly.readings(at: 0).map(\.ids) == [[miami.id], []])
        precondition(yearly.readings(at: 11).first?.ids == last.ids)
        precondition(Fmt.rides(1) == "1 ride" && Fmt.rides(2) == "2 rides")
        print("Trip history checks passed in \(TimeZone.current.identifier)")
    }
}
