import Foundation

nonisolated enum Selectors {
    private static func time(_ r: Ride) -> Double { Stats.rideDate(r)?.timeIntervalSince1970 ?? 0 }

    /// Newest first (stable for ties).
    static func newestFirst(_ rides: [Ride]) -> [Ride] {
        rides.enumerated().sorted { a, b in
            let x = time(a.element), y = time(b.element)
            return x != y ? x > y : a.offset < b.offset
        }.map(\.element)
    }

    static func rideTitle(_ r: Ride) -> String { "\(Stats.placeLabel(r.pickup)) → \(Stats.placeLabel(r.dropoff))" }

    // MARK: Rides list

    struct MonthSection: Identifiable {
        var id: String
        var title: String
        var rides: [Ride]
    }

    static func groupByMonth(_ rides: [Ride]) -> [MonthSection] {
        var sections: [MonthSection] = []
        var index: [String: Int] = [:]
        let cal = Stats.calendar
        for r in newestFirst(rides) {
            let d = Stats.localDay(r)
            let c = d.map { cal.dateComponents([.year, .month], from: $0) }
            let key = c.map { String(format: "%04d-%02d", $0.year!, $0.month!) } ?? "undated"
            if index[key] == nil {
                index[key] = sections.count
                sections.append(MonthSection(id: key, title: c.map { "\(Fmt.months[$0.month! - 1]) \($0.year!)" } ?? "Undated", rides: []))
            }
            let i = index[key]!
            sections[i].rides.append(r)
        }
        return sections.sorted {
            if $0.id == "undated" { return false }
            return $1.id == "undated" || $0.id > $1.id
        }
    }

    /// Search addresses, nicknames, notes, vehicles and dates together.
    static func search(_ rides: [Ride], _ query: String, notes: [String: String] = [:]) -> [Ride] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if q.isEmpty { return rides }
        let terms = q.split(whereSeparator: \.isWhitespace).map(String.init)
        let cal = Stats.calendar
        return rides.filter { r in
            var parts = [r.pickup.name, r.dropoff.name, r.vehicleName, r.plate, notes[r.id], r.city].compactMap { $0 }
            parts.append(Stats.placeLabel(r.pickup))
            parts.append(Stats.placeLabel(r.dropoff))
            if let d = Stats.localDay(r) {
                let c = cal.dateComponents([.year, .month], from: d)
                parts.append("\(Fmt.months[c.month! - 1]) \(c.year!) \(String(format: "%04d-%02d", c.year!, c.month!))")
            }
            let hay = parts.joined(separator: " ").lowercased()
            return terms.allSatisfy { hay.contains($0) }
        }
    }

    // MARK: Overview

    struct WindowTotals { var rides = 0; var miles = 0.0; var minutes = 0.0 }

    static let day: Double = 86_400

    private static func totals(_ rides: [Ride], from: Double, to: Double) -> WindowTotals {
        var t = WindowTotals()
        for r in rides {
            let ts = time(r)
            if ts >= from, ts < to {
                t.rides += 1
                t.miles += Stats.rideMiles(r)?.miles ?? 0
                t.minutes += Stats.rideMinutes(r)?.minutes ?? 0
            }
        }
        return t
    }

    /// Last 7 days against the 7 days before that.
    static func weekCompare(_ rides: [Ride], now: Date) -> (current: WindowTotals, previous: WindowTotals) {
        let end = now.timeIntervalSince1970
        return (totals(rides, from: end - 7 * day, to: end + 0.001), totals(rides, from: end - 14 * day, to: end - 7 * day))
    }

    /// Rides per rolling 7-day window, oldest first, ending at `now`.
    static func weeklySeries(_ rides: [Ride], now: Date, weeks: Int = 12) -> [Int] {
        let end = now.timeIntervalSince1970
        return stride(from: weeks - 1, through: 0, by: -1).map { i in
            let w = Double(i)
            return totals(rides, from: end - (w + 1) * 7 * day, to: end - w * 7 * day + (i == 0 ? 0.001 : 0)).rides
        }
    }

    // MARK: Places & vehicles

    struct PlaceAgg: Identifiable, Hashable {
        var key: String
        var label: String
        var fullName: String?
        var lat: Double?
        var lng: Double?
        var pickups = 0
        var dropoffs = 0
        var count = 0
        var rideIds: [String] = []
        var id: String { key }
        var coordinate: Coordinate? { lat.flatMap { la in lng.map { Coordinate(lat: la, lng: $0) } } }
    }

    static func aggregatePlaces(_ rides: [Ride]) -> [PlaceAgg] {
        var map: [String: (agg: PlaceAgg, latSum: Double, lngSum: Double, n: Int, order: Int)] = [:]
        func add(_ p: Place, _ r: Ride, pickup: Bool) {
            guard let key = Stats.placeKey(p) else { return }
            var e = map[key] ?? (PlaceAgg(key: key, label: Stats.placeLabel(p), fullName: p.name), 0, 0, 0, map.count)
            if pickup { e.agg.pickups += 1 } else { e.agg.dropoffs += 1 }
            e.agg.count += 1
            if !e.agg.rideIds.contains(r.id) { e.agg.rideIds.append(r.id) }
            if let lat = p.lat, let lng = p.lng {
                e.latSum += lat
                e.lngSum += lng
                e.n += 1
            }
            map[key] = e
        }
        for r in rides {
            add(r.pickup, r, pickup: true)
            add(r.dropoff, r, pickup: false)
        }
        return map.values
            .map { e -> (PlaceAgg, Int) in
                var a = e.agg
                a.lat = e.n > 0 ? e.latSum / Double(e.n) : nil
                a.lng = e.n > 0 ? e.lngSum / Double(e.n) : nil
                return (a, e.order)
            }
            .sorted { a, b in
                if a.0.count != b.0.count { return a.0.count > b.0.count }
                let c = a.0.label.localizedCompare(b.0.label)
                return c == .orderedSame ? a.1 < b.1 : c == .orderedAscending
            }
            .map(\.0)
    }

    struct VehicleAgg: Identifiable, Hashable {
        var key: String
        var label: String
        var rides = 0
        var miles = 0.0
        var minutes = 0.0
        var lastRide: Date?
        var id: String { key }
    }

    static func aggregateVehicles(_ rides: [Ride]) -> [VehicleAgg] {
        var map: [String: VehicleAgg] = [:]
        for r in rides {
            guard let key = r.vehicleKey else { continue }
            var v = map[key] ?? VehicleAgg(key: key, label: r.vehicleDisplayName)
            if let plate = r.displayPlate { v.label = plate }
            v.rides += 1
            v.miles += Stats.rideMiles(r)?.miles ?? 0
            v.minutes += Stats.rideMinutes(r)?.minutes ?? 0
            if let d = Stats.rideDate(r), v.lastRide == nil || d > v.lastRide! { v.lastRide = d }
            map[key] = v
        }
        return map.values.sorted { a, b in a.rides != b.rides ? a.rides > b.rides : a.label.localizedCompare(b.label) == .orderedAscending }
    }

    static func rides(forVehicle key: String, in rides: [Ride]) -> [Ride] {
        newestFirst(rides.filter { $0.vehicleKey == key })
    }

    static func rides(forPlace key: String, in rides: [Ride]) -> [Ride] {
        newestFirst(rides.filter { Stats.placeKey($0.pickup) == key || Stats.placeKey($0.dropoff) == key })
    }

    // MARK: Stats

    struct YearRow: Identifiable { var year: Int; var rides = 0; var miles = 0.0; var minutes = 0.0; var rideList: [Ride] = []; var total: String?; var id: Int { year } }

    static func yearTable(_ rides: [Ride]) -> [YearRow] {
        var map: [Int: YearRow] = [:]
        for r in rides {
            guard let y = Stats.year(of: r) else { continue }
            var row = map[y] ?? YearRow(year: y)
            row.rides += 1
            row.miles += Stats.rideMiles(r)?.miles ?? 0
            row.minutes += Stats.rideMinutes(r)?.minutes ?? 0
            row.rideList.append(r)
            map[y] = row
        }
        return map.values.sorted { $0.year > $1.year }.map { row in
            var row = row
            row.total = ZooxFare.totalLabel(row.rideList)
            return row
        }
    }

    private static let distances: [(label: String, title: String, upper: Double)] = [
        ("< 2 mi", "Under 2 miles", 2), ("2–5", "2 to 5 miles", 5), ("5–10", "5 to 10 miles", 10),
        ("10–20", "10 to 20 miles", 20), ("20+", "20 miles or more", .infinity)
    ]

    static func distanceIndex(_ ride: Ride) -> Int? {
        guard let miles = Stats.rideMiles(ride)?.miles else { return nil }
        return distances.firstIndex { miles < $0.upper }
    }

    static func distanceBuckets(_ rides: [Ride]) -> [(label: String, title: String, ids: [String])] {
        var ids = Array(repeating: [String](), count: distances.count)
        for ride in rides {
            if let index = distanceIndex(ride) { ids[index].append(ride.id) }
        }
        return distances.indices.map { (distances[$0].label, distances[$0].title, ids[$0]) }
    }

    struct Region: Equatable { var latitude: Double; var longitude: Double; var latitudeDelta: Double; var longitudeDelta: Double }

    /// Bounding region for a set of points, padded, for fitting a map.
    static func region(for points: [Coordinate]) -> Region? {
        guard let first = points.first else { return nil }
        var minLat = first.lat, maxLat = first.lat, minLng = first.lng, maxLng = first.lng
        for p in points {
            minLat = min(minLat, p.lat); maxLat = max(maxLat, p.lat)
            minLng = min(minLng, p.lng); maxLng = max(maxLng, p.lng)
        }
        return Region(
            latitude: (minLat + maxLat) / 2,
            longitude: (minLng + maxLng) / 2,
            latitudeDelta: max((maxLat - minLat) * 1.4, 0.01),
            longitudeDelta: max((maxLng - minLng) * 1.4, 0.01)
        )
    }

    /// Trim only the displayed route. Keep the recorded approach for live routing and exports.
    static func displayPath(_ ride: Ride) -> [Coordinate] {
        guard let path = ride.path, path.count >= 2 else { return [] }
        guard let pickup = ride.pickup.coordinate, path.first != pickup else { return path }

        // Pickup can fall between samples. Use the first close pass to preserve loops.
        let walker = PathWalker(points: path)
        let match = walker.nearest(pickup)
        guard match.gap <= RoutePlanner.offRouteMeters, match.along > 0,
              let start = walker.at(match.along) else { return path }
        // The match may be exactly on a recorded vertex, or at the very end of an approach.
        let rest = start.ahead.dropFirst().drop { PathWalker.meters($0, start.position) < 1 }
        return rest.isEmpty ? [] : [start.position] + rest
    }

    /// Points a ride contributes to a map: its visible path, or pickup/dropoff.
    static func ridePoints(_ r: Ride) -> [Coordinate] {
        let path = displayPath(r)
        if !path.isEmpty { return path }
        return [r.pickup.coordinate, r.dropoff.coordinate].compactMap { $0 }
    }

    // MARK: Sorting

    enum SortKey: String, CaseIterable, Identifiable {
        case date, distance, duration, fare
        var id: String { rawValue }
        var label: String { rawValue.capitalized }
        var descLabel: String { ["date": "Newest first", "distance": "Longest first", "duration": "Longest first", "fare": "Highest first"][rawValue]! }
        var ascLabel: String { ["date": "Oldest first", "distance": "Shortest first", "duration": "Shortest first", "fare": "Lowest first"][rawValue]! }
        var symbol: String { ["date": "calendar", "distance": "ruler", "duration": "clock", "fare": "creditcard"][rawValue]! }
    }

    private static func sortValue(_ r: Ride, _ key: SortKey) -> Double? {
        switch key {
        case .date: return Stats.rideDate(r)?.timeIntervalSince1970
        case .distance: return Stats.rideMiles(r)?.miles
        case .duration: return Stats.rideMinutes(r)?.minutes
        case .fare: return ZooxFare.valueCents(r).map(Double.init)
        }
    }

    /// Rides missing the sorted value always go last, whichever direction is chosen.
    static func sort(_ rides: [Ride], by key: SortKey, descending: Bool) -> [Ride] {
        rides.sorted { a, b in
            let va = sortValue(a, key), vb = sortValue(b, key)
            switch (va, vb) {
            case (nil, nil): return a.id < b.id
            case (nil, _): return false
            case (_, nil): return true
            case let (x?, y?):
                if x == y { return a.id < b.id }
                return descending ? x > y : x < y
            }
        }
    }

    // MARK: Wrapped helpers

    struct HeatCell: Hashable {
        var date: String
        var day: Date
        var ids: [String]
        var count: Int { ids.count }
    }
    struct HeatMonth: Hashable {
        var label: String
        var cells: [HeatCell]
        var range: Range<Int>
    }
    struct Heatmap {
        /// One row per month, with a cell for each day.
        var months: [HeatMonth]
        var points: [ChartPoint]
        var max: Int
        var activeDays: Int
        var rangeLabel: String
    }

    /// Rides per day laid out as one row per month: January to December for a year, or the twelve
    /// months ending with the latest ride for all time. Custom periods show their active months.
    static func heatmap(_ rides: [Ride], year: Int?, range: ClosedRange<Date>? = nil) -> Heatmap {
        let cal = Stats.calendar
        var groups: [String: [String]] = [:]
        var latest: Date?
        var activeMonths = Set<Date>()
        for r in rides {
            guard let d = Stats.localDay(r) else { continue }
            if let year, cal.component(.year, from: d) != year { continue }
            if let range {
                guard range.contains(d) else { continue }
                if let month = cal.dateInterval(of: .month, for: d) { activeMonths.insert(month.start) }
            }
            groups[Stats.dayKey(d), default: []].append(r.id)
            if latest == nil || d > latest! { latest = d }
        }
        let endRef = latest ?? Date()
        let startYear = year ?? cal.component(.year, from: endRef)
        let startMonth = year != nil ? 1 : cal.component(.month, from: endRef) - 11
        var months: [HeatMonth] = []
        var points: [ChartPoint] = []
        var maxCount = 0
        var active = 0
        let monthStarts = range != nil ? activeMonths.sorted() : (0 ..< 12).map {
            cal.date(from: DateComponents(year: startYear, month: startMonth + $0, day: 1))!
        }
        for first in monthStarts {
            let days = cal.range(of: .day, in: .month, for: first)!.count
            let c = cal.dateComponents([.year, .month], from: first)
            var cells: [HeatCell] = []
            for day in 1 ... days {
                let key = String(format: "%04d-%02d-%02d", c.year!, c.month!, day)
                let ids = groups[key] ?? []
                let n = ids.count
                maxCount = max(maxCount, n)
                if n > 0 { active += 1 }
                cells.append(HeatCell(date: key, day: cal.date(byAdding: .day, value: day - 1, to: first) ?? first, ids: ids))
            }
            let start = points.count
            points.append(contentsOf: cells.map { .day($0.day, ids: $0.ids) })
            months.append(HeatMonth(label: String(Fmt.months[c.month! - 1].prefix(3)), cells: cells, range: start ..< points.count))
        }
        let label = range.map { RidePeriod.days($0).title } ?? year.map(String.init) ?? "The last year"
        return Heatmap(months: months, points: points, max: maxCount, activeDays: active, rangeLabel: label)
    }

    struct Daypart: Hashable {
        enum Kind: String { case morning, afternoon, evening, night }
        var kind: Kind
        var label: String
        var hours: String
        var count: Int
        var share: Double
    }

    /// Rides grouped into four parts of the day: 5-11, 11-17, 17-21, 21-5.
    static func dayparts(_ byHour: [Int]) -> [Daypart] {
        func sum(_ hours: [Int]) -> Int { hours.reduce(0) { $0 + (byHour.indices.contains($1) ? byHour[$1] : 0) } }
        var parts = [
            Daypart(kind: .morning, label: "Morning", hours: "5 am – 11 am", count: sum([5, 6, 7, 8, 9, 10]), share: 0),
            Daypart(kind: .afternoon, label: "Afternoon", hours: "11 am – 5 pm", count: sum([11, 12, 13, 14, 15, 16]), share: 0),
            Daypart(kind: .evening, label: "Evening", hours: "5 pm – 9 pm", count: sum([17, 18, 19, 20]), share: 0),
            Daypart(kind: .night, label: "Night", hours: "9 pm – 5 am", count: sum([21, 22, 23, 0, 1, 2, 3, 4]), share: 0),
        ]
        let total = parts.reduce(0) { $0 + $1.count }
        for i in parts.indices { parts[i].share = total > 0 ? Double(parts[i].count) / Double(total) : 0 }
        return parts
    }

    static let milestones: [(miles: Double, label: String)] = [
        (26.2, "a marathon"), (100, "100 miles"), (270, "Las Vegas to Los Angeles"), (500, "500 miles"),
        (1000, "1,000 miles"), (2790, "coast to coast"), (5000, "5,000 miles"), (24901, "around the Earth"),
    ]

    /// The last milestone passed, the next one, and how far along the way to it you are (0-1).
    static func milesMilestone(_ miles: Double) -> (passed: String?, next: (label: String, miles: Double)?, progress: Double) {
        let passed = milestones.last { miles >= $0.miles }
        let next = milestones.first { $0.miles > miles }
        let base = passed?.miles ?? 0
        let progress = next.map { min(1, max(0, (miles - base) / ($0.miles - base))) } ?? 1
        return (passed?.label, next.map { ($0.label, $0.miles) }, progress)
    }

    /// A relatable comparison for time spent riding.
    static func timeComparison(_ minutes: Double) -> String? {
        if minutes < 30 { return nil }
        let days = minutes / 1440
        if days >= 1 { return "That's \(Fmt.fixed(days, 1)) full days on the road." }
        let movies = minutes / 120
        if movies >= 1.5 { return "That's about \(Fmt.int(movies)) movies' worth of time." }
        return "That's about \(Fmt.int(minutes / 25)) episodes of a sitcom."
    }
}
