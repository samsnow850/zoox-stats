import Foundation

struct RankedPlace: Hashable { var label: String; var count: Int }
struct RankedRoute: Hashable { var from: String; var to: String; var count: Int }
struct Personality: Hashable { var id: String; var title: String; var blurb: String }

struct WrappedStats {
    struct Day: Hashable { var date: String; var count: Int; var miles: Double }
    struct LongestMiles: Hashable { var miles: Double; var date: String?; var from: String; var to: String }
    struct LongestMinutes: Hashable { var minutes: Double; var date: String?; var from: String; var to: String }

    var year: Int?
    var periodLabel: String
    var rideCount: Int

    var totalMiles: Double
    /// Rides whose distance was missing and was estimated from pickup/dropoff coordinates.
    var estimatedMilesRides: Int
    var avgMiles: Double?
    var totalMinutes: Double
    var avgMinutes: Double?
    var totalSpendCents: Int?
    var spendKnownRides: Int

    var firstRide: Date?
    var lastRide: Date?
    var busiestDay: Day?
    var longestStreakDays: Int

    var byMonth: [Int]
    /// index 0 = Sunday
    var byWeekday: [Int]
    var byHour: [Int]
    var peakHour: Int?
    var peakWeekday: Int?
    var peakMonth: Int?

    var topPickups: [RankedPlace]
    var topDropoffs: [RankedPlace]
    var topRoutes: [RankedRoute]
    var uniquePlaces: Int

    var longestByMiles: LongestMiles?
    var longestByMinutes: LongestMinutes?

    var nightRides: Int
    var weekendRides: Int
    var topVehicle: RankedPlace?
    var uniqueVehicles: Int

    var milesComparison: String?
    var personality: Personality?
}

enum Stats {
    static var calendar: Calendar { Calendar.current }

    static func rideDate(_ r: Ride) -> Date? { r.startTime ?? r.endTime }

    static func year(of r: Ride) -> Int? { rideDate(r).map { calendar.component(.year, from: $0) } }

    static func dayKey(_ d: Date) -> String {
        let c = calendar.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!)
    }

    private static func dayNumber(_ key: String) -> Int {
        let p = key.split(separator: "-").compactMap { Int($0) }
        var utc = Calendar(identifier: .gregorian)
        utc.timeZone = TimeZone(identifier: "UTC")!
        let date = utc.date(from: DateComponents(year: p[0], month: p[1], day: p[2]))!
        return Int((date.timeIntervalSince1970 / 86400).rounded())
    }

    static func availableYears(_ rides: [Ride]) -> [Int] {
        Array(Set(rides.compactMap { year(of: $0) })).sorted(by: >)
    }

    /// Short label for a place: the street part of an address, or a coordinate fallback.
    static func placeLabel(_ p: Place) -> String {
        if let name = p.name {
            let first = name.split(separator: ",", omittingEmptySubsequences: false).first.map { $0.trimmingCharacters(in: .whitespaces) } ?? ""
            return first.isEmpty ? name : first
        }
        if let lat = p.lat, let lng = p.lng { return "Near \(Fmt.fixed(lat, 3)), \(Fmt.fixed(lng, 3))" }
        return "Unknown spot"
    }

    static func placeKey(_ p: Place) -> String? {
        if let name = p.name {
            let collapsed = name.lowercased().replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression).trimmingCharacters(in: .whitespaces)
            return "n:\(collapsed)"
        }
        if let lat = p.lat, let lng = p.lng { return "c:\(Fmt.fixed(lat, 3)),\(Fmt.fixed(lng, 3))" }
        return nil
    }

    static func haversineMiles(_ a: Place, _ b: Place) -> Double? {
        guard let aLat = a.lat, let aLng = a.lng, let bLat = b.lat, let bLng = b.lng else { return nil }
        let r = 3958.8
        let rad = { (x: Double) in x * .pi / 180 }
        let dLat = rad(bLat - aLat)
        let dLng = rad(bLng - aLng)
        let h = pow(sin(dLat / 2), 2) + cos(rad(aLat)) * cos(rad(bLat)) * pow(sin(dLng / 2), 2)
        return 2 * r * asin(sqrt(h))
    }

    /// Streets are longer than straight lines; scale the crow-flies distance a little.
    static let roadFactor = 1.25

    static func rideMiles(_ r: Ride) -> (miles: Double, estimated: Bool)? {
        if let m = r.miles { return (m, false) }
        guard let straight = haversineMiles(r.pickup, r.dropoff) else { return nil }
        return (straight * roadFactor, true)
    }

    /// Counts labels by key, remembering insertion order for stable ties.
    struct Counter {
        private var entries: [String: (label: String, count: Int, order: Int)] = [:]
        mutating func add(_ key: String, _ label: String) {
            if let e = entries[key] {
                entries[key] = (e.label, e.count + 1, e.order)
            } else {
                entries[key] = (label, 1, entries.count)
            }
        }
        var size: Int { entries.count }
        func top(_ n: Int) -> [RankedPlace] {
            entries.values
                .sorted { a, b in a.count != b.count ? a.count > b.count : a.label.localizedCompare(b.label) == .orderedAscending }
                .prefix(n)
                .map { RankedPlace(label: $0.label, count: $0.count) }
        }
    }

    private static func argmax(_ values: [Int]) -> Int? {
        var best = -1
        var idx: Int?
        for (i, v) in values.enumerated() where v > best {
            best = v
            idx = i
        }
        return best > 0 ? idx : nil
    }

    static func milesComparison(_ miles: Double) -> String? {
        if miles < 1 { return nil }
        if miles >= 24_901 { return "That's \(Fmt.fixed(miles / 24_901, 1)) times around the Earth." }
        if miles >= 2_790 { return "That's \(Fmt.fixed(miles / 2_790, 1))× coast to coast, New York to Los Angeles." }
        if miles >= 270 { return "That's about \(Fmt.fixed(miles / 270, 1)) trips from Las Vegas to Los Angeles." }
        if miles >= 25 { return "That's about \(Fmt.int(miles / 4.2)) laps of the Las Vegas Strip." }
        let laps = max(1, Int((miles / 4.2 + 0.5).rounded(.down)))
        return "That's about \(laps) lap\(miles / 4.2 < 1.5 ? "" : "s") of the Las Vegas Strip."
    }

    static func compute(_ allRides: [Ride], year: Int?) -> WrappedStats {
        let cal = calendar
        let rides = year == nil ? allRides : allRides.filter { Stats.year(of: $0) == year }

        var byMonth = Array(repeating: 0, count: 12)
        var byWeekday = Array(repeating: 0, count: 7)
        var byHour = Array(repeating: 0, count: 24)
        var pickups = Counter()
        var dropoffs = Counter()
        var routes: [String: (route: RankedRoute, order: Int)] = [:]
        var places = Set<String>()
        var vehicles = Counter()
        var perDay: [String: (count: Int, miles: Double)] = [:]

        var totalMiles = 0.0, estimatedMilesRides = 0, totalMinutes = 0.0, minuteRides = 0, milesRides = 0
        var spend = 0, spendKnownRides = 0, nightRides = 0, weekendRides = 0, commuteRides = 0, datedRides = 0
        var longestByMiles: WrappedStats.LongestMiles?
        var longestByMinutes: WrappedStats.LongestMinutes?
        var firstTs: Date?
        var lastTs: Date?

        for r in rides {
            let d = rideDate(r)
            let mi = rideMiles(r)
            let from = placeLabel(r.pickup)
            let to = placeLabel(r.dropoff)
            let dateKey = d.map { dayKey($0) }

            if let mi {
                totalMiles += mi.miles
                milesRides += 1
                if mi.estimated { estimatedMilesRides += 1 }
                if longestByMiles == nil || mi.miles > longestByMiles!.miles {
                    longestByMiles = .init(miles: mi.miles, date: dateKey, from: from, to: to)
                }
            }
            if let m = r.durationMinutes, m >= 0.5 {
                totalMinutes += m
                minuteRides += 1
                if longestByMinutes == nil || m > longestByMinutes!.minutes {
                    longestByMinutes = .init(minutes: m, date: dateKey, from: from, to: to)
                }
            }
            if let c = r.amountCents {
                spend += c
                spendKnownRides += 1
            }

            if let d, let dateKey {
                datedRides += 1
                let c = cal.dateComponents([.month, .weekday, .hour], from: d)
                let h = c.hour!
                let dow = c.weekday! - 1
                byMonth[c.month! - 1] += 1
                byWeekday[dow] += 1
                byHour[h] += 1
                if h >= 21 || h < 5 { nightRides += 1 }
                if dow == 0 || dow == 6 { weekendRides += 1 }
                if (1 ... 5).contains(dow), (6 ... 9).contains(h) || (16 ... 18).contains(h) { commuteRides += 1 }
                if firstTs == nil || d < firstTs! { firstTs = d }
                if lastTs == nil || d > lastTs! { lastTs = d }
                var day = perDay[dateKey] ?? (0, 0)
                day.count += 1
                day.miles += mi?.miles ?? 0
                perDay[dateKey] = day
            }

            let pk = placeKey(r.pickup)
            let dk = placeKey(r.dropoff)
            if let pk {
                pickups.add(pk, from)
                places.insert(pk)
            }
            if let dk {
                dropoffs.add(dk, to)
                places.insert(dk)
            }
            if let pk, let dk {
                let rk = "\(pk)>\(dk)"
                if let e = routes[rk] {
                    routes[rk] = (RankedRoute(from: e.route.from, to: e.route.to, count: e.route.count + 1), e.order)
                } else {
                    routes[rk] = (RankedRoute(from: from, to: to, count: 1), routes.count)
                }
            }

            // The plate is what a rider recognises; Zoox's internal vehicle name is an opaque code.
            if let vehicle = r.plate ?? r.vehicleName { vehicles.add(vehicle.lowercased(), vehicle) }
        }

        // Busiest day and longest daily streak.
        var busiestDay: WrappedStats.Day?
        for (date, v) in perDay {
            if let b = busiestDay {
                if v.count > b.count || (v.count == b.count && v.miles > b.miles) || (v.count == b.count && v.miles == b.miles && date < b.date) {
                    busiestDay = .init(date: date, count: v.count, miles: v.miles)
                }
            } else {
                busiestDay = .init(date: date, count: v.count, miles: v.miles)
            }
        }
        let dayNums = perDay.keys.map { dayNumber($0) }.sorted()
        var longestStreakDays = dayNums.isEmpty ? 0 : 1
        var run = 1
        if dayNums.count > 1 {
            for i in 1 ..< dayNums.count {
                run = dayNums[i] == dayNums[i - 1] + 1 ? run + 1 : 1
                longestStreakDays = max(longestStreakDays, run)
            }
        }

        let topRoutes = routes.values
            .sorted { a, b in
                if a.route.count != b.route.count { return a.route.count > b.route.count }
                let c = a.route.from.localizedCompare(b.route.from)
                return c == .orderedSame ? a.order < b.order : c == .orderedAscending
            }
            .prefix(5)
            .map(\.route)

        var stats = WrappedStats(
            year: year,
            periodLabel: year.map(String.init) ?? "All time",
            rideCount: rides.count,
            totalMiles: totalMiles,
            estimatedMilesRides: estimatedMilesRides,
            avgMiles: milesRides > 0 ? totalMiles / Double(milesRides) : nil,
            totalMinutes: totalMinutes,
            avgMinutes: minuteRides > 0 ? totalMinutes / Double(minuteRides) : nil,
            totalSpendCents: spendKnownRides > 0 ? spend : nil,
            spendKnownRides: spendKnownRides,
            firstRide: firstTs,
            lastRide: lastTs,
            busiestDay: busiestDay,
            longestStreakDays: longestStreakDays,
            byMonth: byMonth,
            byWeekday: byWeekday,
            byHour: byHour,
            peakHour: argmax(byHour),
            peakWeekday: argmax(byWeekday),
            peakMonth: argmax(byMonth),
            topPickups: pickups.top(5),
            topDropoffs: dropoffs.top(5),
            topRoutes: Array(topRoutes),
            uniquePlaces: places.count,
            longestByMiles: longestByMiles,
            longestByMinutes: longestByMinutes,
            nightRides: nightRides,
            weekendRides: weekendRides,
            topVehicle: vehicles.top(1).first,
            uniqueVehicles: vehicles.size,
            milesComparison: milesComparison(totalMiles),
            personality: nil
        )
        stats.personality = personality(stats, commuteRides: commuteRides, datedRides: datedRides)
        return stats
    }

    private static func pct(_ n: Int, _ d: Int) -> Int {
        d == 0 ? 0 : Int((Double(n) / Double(d) * 100 + 0.5).rounded(.down))
    }

    static func personality(_ s: WrappedStats, commuteRides: Int, datedRides: Int) -> Personality? {
        if s.rideCount == 0 { return nil }
        let dated = Double(datedRides)
        let night = datedRides > 0 ? Double(s.nightRides) / dated : 0
        let weekend = datedRides > 0 ? Double(s.weekendRides) / dated : 0
        let commute = datedRides > 0 ? Double(commuteRides) / dated : 0
        let topPickupShare = s.topPickups.first.map { Double($0.count) / Double(s.rideCount) } ?? 0
        let topRouteShare = s.topRoutes.first.map { Double($0.count) / Double(s.rideCount) } ?? 0

        if s.rideCount >= 3, night >= 0.35 {
            return Personality(id: "night-owl", title: "The Night Owl", blurb: "\(pct(s.nightRides, datedRides))% of your rides started after 9 pm. The city looks better with the lights on.")
        }
        // A habit needs a route that actually repeats, not one that merely tops a short list.
        if s.rideCount >= 3, (s.topRoutes.first?.count ?? 0) >= 3, topRouteShare >= 0.25, topPickupShare >= 0.35 {
            return Personality(id: "creature-of-habit", title: "The Creature of Habit", blurb: "\(pct(s.topRoutes[0].count, s.rideCount))% of your rides were the same trip. You know exactly where you're going.")
        }
        if s.rideCount >= 3, commute >= 0.5 {
            return Personality(id: "commuter", title: "The Commuter", blurb: "\(pct(commuteRides, datedRides))% of your rides were weekday rush-hour trips. Let the car do the driving.")
        }
        if s.rideCount >= 3, weekend >= 0.5 {
            return Personality(id: "weekend-cruiser", title: "The Weekend Cruiser", blurb: "\(pct(s.weekendRides, datedRides))% of your rides happened on a Saturday or Sunday. Weekdays are for other people.")
        }
        if s.rideCount >= 4, Double(s.uniquePlaces) >= Double(s.rideCount) * 1.2 {
            return Personality(id: "explorer", title: "The Explorer", blurb: "\(s.uniquePlaces) different places in \(s.rideCount) rides. You rarely go the same way twice.")
        }
        return Personality(id: "smooth-rider", title: "The Smooth Rider", blurb: "A bit of everything, at your own pace. No hands required.")
    }

    /// Plain-text recap for the share sheet.
    static func shareText(_ s: WrappedStats) -> String {
        var lines = ["My \(s.periodLabel) in Zoox", "\(s.rideCount) rides"]
        if s.totalMiles > 0 { lines.append("\(Fmt.miles(s.totalMiles)) traveled") }
        if s.totalMinutes > 0 { lines.append("\(Fmt.duration(s.totalMinutes)) riding") }
        if let p = s.topPickups.first { lines.append("Top pickup: \(p.label)") }
        if let p = s.personality { lines.append("I'm \(p.title)") }
        return lines.joined(separator: "\n")
    }
}
