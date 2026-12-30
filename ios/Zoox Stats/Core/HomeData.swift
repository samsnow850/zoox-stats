import Foundation

/// Everything the home screen shows, worked out once from the rides (optionally for one city).
nonisolated struct HomeSnapshot {
    enum Metric: String, CaseIterable, Identifiable {
        case rides = "Rides", miles = "Miles", hours = "Hours"
        var id: String { rawValue }
    }

    struct City: Identifiable, Hashable {
        var id: String
        var city: String
        var state: String
        var rides: Int
        var miles: Double
        var center: Coordinate
    }

    struct GrowthLine: Identifiable {
        var id: String
        var label: String
        /// Cumulative rides at the end of each day that had a ride.
        var points: [(date: Date, total: Int)]
    }

    struct Week {
        var start: Date
        var end: Date
        var rides: Int
        var miles: Double
        var days: [ChartPoint]
        var perDay: [Int] { days.map { $0.ids.count } }
        var mainCity: String?
        var isBest: Bool
    }

    // Totals in scope
    var rides = 0
    var miles = 0.0
    var hours = 0.0
    var ridesLast30 = 0
    var milesLast30 = 0.0
    var hoursLast30 = 0.0

    var activeDays = 0

    var rideIDs: [String] = []
    var allRides = 0

    var cities: [City] = []
    var last7 = 0
    var vehicles = 0
    var recentDays: [ChartPoint] = []
    var growth90: [Int] = []
    var latest: Ride?
    var week: Week?
    var newVehicles: [(vehicle: VehicleProfile, city: String?)] = []
    var growthLines: [GrowthLine] = []
    var firstRide: Date?

    func value(_ m: Metric) -> Double {
        switch m {
        case .rides: Double(rides)
        case .miles: miles
        case .hours: hours
        }
    }

    func last30(_ m: Metric) -> Double {
        switch m {
        case .rides: Double(ridesLast30)
        case .miles: milesLast30
        case .hours: hoursLast30
        }
    }
}

nonisolated enum HomeData {
    static func city(of r: Ride) -> ServiceArea? {
        serviceArea(pickup: r.pickup, dropoff: r.dropoff, city: r.city)
    }

    static func serviceArea(pickup: Place, dropoff: Place, city: String?) -> ServiceArea? {
        if let point = pickup.coordinate, let area = ZooxZone.area(containing: point) { return area }
        if let point = dropoff.coordinate, let area = ZooxZone.area(containing: point) { return area }
        // Receipts name the city and pickup curbs can fall outside the zone.
        for name in [city, City.of(pickup), City.of(dropoff)].compactMap({ $0 }) {
            if let area = ZooxZone.areas.first(where: { $0.city.caseInsensitiveCompare(name) == .orderedSame }) { return area }
        }
        return nil
    }

    // swiftlint:disable:next function_body_length
    @concurrent
    static func build(_ history: [Ride], city cityId: String?, now: Date, period: RidePeriod = .allTime, includeTrends: Bool = false) async -> HomeSnapshot {
        let all = period.filter(history)
        let cal = Stats.calendar
        var s = HomeSnapshot()
        let areaOf: [String: ServiceArea?] = Dictionary(all.map { ($0.id, city(of: $0)) }, uniquingKeysWith: { a, _ in a })
        let rides = cityId == nil ? all : all.filter { areaOf[$0.id]??.id == cityId }
        let day: TimeInterval = 86_400
        let today = cal.startOfDay(for: now)

        func miles(_ r: Ride) -> Double { Stats.rideMiles(r)?.miles ?? 0 }
        func hours(_ r: Ride) -> Double { (Stats.rideMinutes(r)?.minutes ?? 0) / 60 }

        s.allRides = all.count

        // Cities, always across every ride so the pills keep their counts.
        var cityMap: [String: HomeSnapshot.City] = [:]
        for r in all {
            guard let a = areaOf[r.id] ?? nil else { continue }
            var c = cityMap[a.id] ?? HomeSnapshot.City(id: a.id, city: a.city, state: a.state, rides: 0, miles: 0, center: a.center)
            c.rides += 1
            c.miles += miles(r)
            cityMap[a.id] = c
        }
        s.cities = cityMap.values.sorted { $0.rides > $1.rides }

        // Scoped totals and windows.
        let dated = rides.compactMap { r in Stats.rideDate(r).map { (r, $0) } }.sorted { $0.1 < $1.1 }
        let calendarDays = dated.compactMap { r, _ in Stats.localDay(r).map { (r, $0) } }.sorted { $0.1 < $1.1 }
        s.rides = rides.count
        s.rideIDs = rides.filter { Stats.rideDate($0) == nil }.map(\.id) + dated.map { $0.0.id }
        s.miles = rides.reduce(0) { $0 + miles($1) }
        s.hours = rides.reduce(0) { $0 + hours($1) }
        for (r, d) in dated {
            let age = now.timeIntervalSince(d)
            if age < 30 * day {
                s.ridesLast30 += 1
                s.milesLast30 += miles(r)
                s.hoursLast30 += hours(r)
            }
            if age < 7 * day { s.last7 += 1 }
        }
        s.activeDays = Set(calendarDays.map(\.1)).count
        s.firstRide = calendarDays.first?.1
        s.latest = dated.last?.0 ?? rides.first
        s.vehicles = Set(rides.compactMap(\.vehicleKey)).count

        // This week so far.
        if let wk = cal.dateInterval(of: .weekOfYear, for: now) {
            var wRides = 0, wMiles = 0.0
            var cityCounts: [String: Int] = [:]
            var weekTotals: [Date: Int] = [:]
            for (r, d) in calendarDays {
                if let ws = cal.dateInterval(of: .weekOfYear, for: d)?.start { weekTotals[ws, default: 0] += 1 }
                guard d >= wk.start, d < wk.end else { continue }
                wRides += 1
                wMiles += miles(r)
                if let c = areaOf[r.id] ?? nil { cityCounts[c.city, default: 0] += 1 }
            }
            let best = weekTotals.filter { $0.key != wk.start }.values.max() ?? 0
            let end = cal.date(byAdding: .day, value: 6, to: wk.start) ?? wk.end
            s.week = HomeSnapshot.Week(
                start: wk.start, end: end, rides: wRides, miles: wMiles, days: ChartPoint.days(rides, starting: wk.start, count: 7),
                mainCity: cityCounts.max { $0.value < $1.value }?.key,
                isBest: wRides > 0 && wRides > best
            )
        }

        guard includeTrends else { return s }
        let start90 = cal.date(byAdding: .day, value: -89, to: today) ?? today
        let before90 = calendarDays.prefix { $0.1 < start90 }.count
        s.recentDays = ChartPoint.days(rides, starting: start90, count: 90)
        var running = before90
        s.growth90 = [before90] + s.recentDays.map { running += $0.ids.count; return running }

        // Zooxes most recently ridden for the first time.
        let fleet = Fleet.summary(rides, now: now).vehicles
        let vehicleCity: [String: String] = Dictionary(
            rides.compactMap { r -> (String, String)? in
                guard let k = r.vehicleKey, let c = areaOf[r.id] ?? nil else { return nil }
                return (k, c.city)
            },
            uniquingKeysWith: { _, b in b }
        )
        s.newVehicles = fleet
            .sorted { ($0.firstSeen ?? .distantPast) > ($1.firstSeen ?? .distantPast) }
            .prefix(5)
            .map { (vehicle: $0, city: vehicleCity[$0.key]) }

        // Growth: total plus one line per city.
        s.growthLines = growthLines(dated: calendarDays, areaOf: areaOf, cities: cityId == nil ? s.cities : [])
        return s
    }

    private static func growthLines(dated: [(Ride, Date)], areaOf: [String: ServiceArea?], cities: [HomeSnapshot.City]) -> [HomeSnapshot.GrowthLine] {
        let cal = Stats.calendar
        func line(id: String, label: String, _ dates: [Date]) -> HomeSnapshot.GrowthLine {
            var out: [(date: Date, total: Int)] = []
            var total = 0
            for d in dates {
                total += 1
                let day = cal.startOfDay(for: d)
                if let last = out.last, last.date == day { out[out.count - 1].total = total } else { out.append((date: day, total: total)) }
            }
            return HomeSnapshot.GrowthLine(id: id, label: label, points: out)
        }
        var lines = [line(id: "all", label: "All rides", dated.map(\.1))]
        if cities.count > 1 {
            for c in cities.prefix(4) {
                let dates = dated.filter { (areaOf[$0.0.id] ?? nil)?.id == c.id }.map(\.1)
                lines.append(line(id: c.id, label: c.city, dates))
            }
        }
        return lines
    }
}

/// A rough outline of the lower 48 states, for the dotted map. (longitude, latitude)
nonisolated enum USOutline {
    static let points: [(Double, Double)] = [
        (-124.7, 48.4), (-123.0, 49.0), (-95.2, 49.0), (-94.8, 49.4), (-89.6, 48.0), (-84.8, 46.6),
        (-82.4, 43.0), (-79.0, 43.3), (-76.5, 44.2), (-75.0, 45.0), (-71.5, 45.0), (-70.0, 46.7),
        (-67.8, 47.1), (-67.0, 44.8), (-70.0, 43.7), (-70.6, 41.8), (-71.5, 41.4), (-74.0, 40.6),
        (-74.2, 39.5), (-75.5, 38.5), (-76.0, 37.0), (-75.6, 35.3), (-77.0, 34.5), (-79.0, 33.4),
        (-81.0, 31.8), (-81.4, 30.3), (-80.1, 27.0), (-80.4, 25.2), (-81.1, 25.1), (-82.7, 27.8),
        (-83.0, 29.1), (-84.3, 30.0), (-86.5, 30.4), (-89.6, 30.2), (-89.4, 29.0), (-91.5, 29.5),
        (-94.0, 29.6), (-95.0, 29.0), (-97.2, 27.6), (-97.4, 25.9), (-99.5, 27.5), (-101.4, 29.8),
        (-103.0, 29.0), (-104.6, 29.6), (-106.5, 31.8), (-108.2, 31.3), (-111.0, 31.3), (-114.8, 32.5),
        (-117.1, 32.5), (-118.5, 34.0), (-120.6, 34.6), (-121.9, 36.6), (-122.5, 37.8), (-123.8, 39.6),
        (-124.2, 41.0), (-124.5, 42.8), (-124.0, 46.2),
    ]

    static let minLng = -125.0, maxLng = -66.5, minLat = 24.5, maxLat = 49.5

    /// Map position (0...1 each way, y down) for a coordinate.
    static func unit(lat: Double, lng: Double) -> (x: Double, y: Double) {
        ((lng - minLng) / (maxLng - minLng), (maxLat - lat) / (maxLat - minLat))
    }

    static func contains(lat: Double, lng: Double) -> Bool {
        var inside = false
        var j = points.count - 1
        for i in points.indices {
            let a = points[i], b = points[j]
            if (a.1 > lat) != (b.1 > lat), lng < (b.0 - a.0) * (lat - a.1) / (b.1 - a.1) + a.0 { inside.toggle() }
            j = i
        }
        return inside
    }

    /// Grid dots inside the outline, in unit coordinates.
    static let dots: [(x: Double, y: Double)] = {
        let cols = 48
        let rows = 26
        var out: [(x: Double, y: Double)] = []
        for r in 0 ..< rows {
            for c in 0 ..< cols {
                let x = (Double(c) + 0.5) / Double(cols)
                let y = (Double(r) + 0.5) / Double(rows)
                let lng = minLng + x * (maxLng - minLng)
                let lat = maxLat - y * (maxLat - minLat)
                if contains(lat: lat, lng: lng) { out.append((x: x, y: y)) }
            }
        }
        return out
    }()

    static let stateNames = [
        "CA": "California", "NV": "Nevada", "TX": "Texas", "FL": "Florida", "GA": "Georgia",
        "AZ": "Arizona", "WA": "Washington", "NY": "New York",
    ]
}
