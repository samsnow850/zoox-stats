import Foundation

/// One ride, cut down to what widgets need.
nonisolated struct WidgetRide: Codable, Hashable, Identifiable {
    var id: String
    var date: Date?
    var zone: String?

    var localDay: Date? {
        guard let date, let zone, let timeZone = TimeZone(identifier: zone) else { return date }
        var cal = Calendar.current
        cal.timeZone = timeZone
        return Calendar.current.date(from: cal.dateComponents([.year, .month, .day], from: date))
    }
    var miles: Double?
    var minutes: Double?
    /// What Zoox charged; 0 for a free ride, nil when no fare is on record.
    var cents: Int?
    var from: String
    var to: String
    /// Identify the pickup and drop-off, so places can be counted.
    var placeKeys: [String]
    var vehicle: String?
}

/// Everything widgets can show, saved by the app in the shared App Group after every change.
/// It holds rides rather than totals, so "This month" is still right when the month turns over with the app closed.
nonisolated struct WidgetData: Codable {
    /// Newest first.
    var rides: [WidgetRide]
    var monthlyGoal: Int
    var updatedAt: Date

    static let groupId = "group.com.samuelsnow.zooxstats"
    private static var url: URL? {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupId)?.appendingPathComponent("widget-data.json")
    }

    static func load() -> WidgetData? {
        guard let url, let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(WidgetData.self, from: data)
    }

    func save() throws {
        guard let url = Self.url else { throw CocoaError(.fileNoSuchFile) }
        try JSONEncoder().encode(self).write(to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
    }

    /// Made-up rides for previews before anything has synced.
    static let sample: WidgetData = {
        let stops = ["Resorts World", "Area15", "Topgolf", "Luxor", "The Sphere", "Fashion Show"]
        let now = Date()
        let rides = (0 ..< 86).map { i in
            let miles = 1.4 + Double((i * 7) % 11) * 0.42
            let from = stops[i % stops.count], to = stops[(i * 5 + 2) % stops.count]
            return WidgetRide(
                id: "sample-\(i)", date: now.addingTimeInterval(-Double(i) * 2.3 * 86_400 - 5_400), miles: miles, minutes: miles * 4.1,
                cents: i % 3 == 0 ? 0 : 1_400 + (i * 37) % 900, from: from, to: to == from ? "Home" : to,
                placeKeys: [from, to], vehicle: "ZX-\(100 + i % 23)"
            )
        }
        return WidgetData(rides: rides, monthlyGoal: 15, updatedAt: now)
    }()
}

/// The span of time a widget counts.
nonisolated enum WidgetPeriod: String, Codable, CaseIterable, Identifiable {
    case week, month, year, all
    var id: String { rawValue }

    var title: String {
        switch self {
        case .week: "Last 7 days"
        case .month: "This month"
        case .year: "This year"
        case .all: "All time"
        }
    }

    var shortTitle: String {
        switch self {
        case .week: "7 days"
        case .month: "Month"
        case .year: "Year"
        case .all: "All"
        }
    }
}

/// A number a widget can show.
nonisolated enum WidgetStat: String, Codable, CaseIterable, Identifiable {
    case rides, miles, hours, spend, averageMiles, averageMinutes, longestRide, places, vehicles, freeRides, co2, weekStreak, monthGoal
    var id: String { rawValue }

    var title: String {
        switch self {
        case .rides: "Rides"
        case .miles: "Miles"
        case .hours: "Hours"
        case .spend: "Money spent"
        case .averageMiles: "Average distance"
        case .averageMinutes: "Average time"
        case .longestRide: "Longest ride"
        case .places: "Places visited"
        case .vehicles: "Vehicles ridden"
        case .freeRides: "Free rides"
        case .co2: "CO2 saved"
        case .weekStreak: "Week streak"
        case .monthGoal: "Monthly goal"
        }
    }

    var symbol: String {
        switch self {
        case .rides: "car.side.fill"
        case .miles: "point.topleft.down.to.point.bottomright.curvepath"
        case .hours: "clock.fill"
        case .spend: "dollarsign.circle.fill"
        case .averageMiles: "ruler.fill"
        case .averageMinutes: "timer"
        case .longestRide: "arrow.left.and.right"
        case .places: "mappin.and.ellipse"
        case .vehicles: "number"
        case .freeRides: "gift.fill"
        case .co2: "leaf.fill"
        case .weekStreak: "flame.fill"
        case .monthGoal: "target"
        }
    }

    /// Streaks and the goal have their own time span.
    var usesPeriod: Bool { self != .weekStreak && self != .monthGoal }
    /// Can be added up per day or month, so it can be drawn as bars.
    var isChartable: Bool { [.rides, .miles, .hours, .spend].contains(self) }
}

/// A stat's value, ready to draw: "412" over "miles".
nonisolated struct WidgetReading: Equatable {
    var value: String
    var label: String
}

nonisolated struct WidgetBar: Identifiable, Equatable {
    var id: Int
    var start: Date
    var unit: Calendar.Component
    var value: Double
    var label: String
}

nonisolated extension WidgetData {
    private static var calendar: Calendar { .current }

    /// The first moment a period covers, counted the way the app does it: a rolling week, calendar months and years.
    static func start(of period: WidgetPeriod, now: Date) -> Date? {
        switch period {
        case .week: now.addingTimeInterval(-7 * 86_400)
        case .month: calendar.dateInterval(of: .month, for: now)?.start
        case .year: calendar.dateInterval(of: .year, for: now)?.start
        case .all: nil
        }
    }

    func rides(in period: WidgetPeriod, now: Date) -> [WidgetRide] {
        guard let start = Self.start(of: period, now: now) else { return rides }
        return rides.filter { r in
            guard let instant = r.date, instant <= now else { return false }
            if period == .week { return instant >= start }
            guard let day = r.localDay else { return false }
            return day >= start && day <= now
        }
    }

    func reading(_ stat: WidgetStat, _ period: WidgetPeriod, now: Date) -> WidgetReading {
        let list = stat.usesPeriod ? rides(in: period, now: now) : rides
        let miles = list.compactMap(\.miles), minutes = list.compactMap(\.minutes)
        switch stat {
        case .rides:
            return .init(value: Self.number(list.count), label: list.count == 1 ? "ride" : "rides")
        case .miles:
            return .init(value: Self.decimal(miles.reduce(0, +)), label: "miles")
        case .hours:
            let total = minutes.reduce(0, +)
            return total < 60 ? .init(value: Self.number(Int(total.rounded())), label: "minutes") : .init(value: Self.decimal(total / 60), label: "hours")
        case .spend:
            let known = list.compactMap(\.cents)
            return .init(value: known.isEmpty ? "–" : Self.money(known.reduce(0, +)), label: "spent")
        case .averageMiles:
            return .init(value: miles.isEmpty ? "–" : Self.decimal(miles.reduce(0, +) / Double(miles.count)), label: "mi a ride")
        case .averageMinutes:
            return .init(value: minutes.isEmpty ? "–" : Self.number(Int((minutes.reduce(0, +) / Double(minutes.count)).rounded())), label: "min a ride")
        case .longestRide:
            return .init(value: miles.max().map(Self.decimal) ?? "–", label: "mi longest")
        case .places:
            let count = Set(list.flatMap(\.placeKeys)).count
            return .init(value: Self.number(count), label: count == 1 ? "place" : "places")
        case .vehicles:
            let count = Set(list.compactMap { $0.vehicle?.lowercased() }).count
            return .init(value: Self.number(count), label: count == 1 ? "vehicle" : "vehicles")
        case .freeRides:
            let count = list.filter { $0.cents == 0 }.count
            return .init(value: Self.number(count), label: count == 1 ? "free ride" : "free rides")
        case .co2:
            // Same figures as `Impact` in the app: 400 g a mile for a gas car, 110 g for an electric Zoox.
            return .init(value: Self.number(Int((miles.reduce(0, +) * 0.29).rounded())), label: "kg CO2 saved")
        case .weekStreak:
            return .init(value: Self.number(weekStreak(now: now)), label: "week streak")
        case .monthGoal:
            return .init(value: "\(ridesThisMonth(now: now))/\(monthlyGoal)", label: "month goal")
        }
    }

    func ridesThisMonth(now: Date) -> Int { rides(in: .month, now: now).count }

    /// Weeks in a row with a ride. This week only counts once it has one, but doesn't break the run.
    func weekStreak(now: Date) -> Int {
        let cal = Self.calendar
        func week(_ d: Date) -> Date? { cal.dateInterval(of: .weekOfYear, for: d)?.start }
        let weeks = Set(rides.compactMap { $0.localDay.flatMap(week) })
        guard var cursor = week(now) else { return 0 }
        func back() { cursor = cal.date(byAdding: .weekOfYear, value: -1, to: cursor) ?? .distantPast }
        if !weeks.contains(cursor) { back() }
        var count = 0
        while weeks.contains(cursor) { count += 1; back() }
        return count
    }

    /// The period cut into days, months or years, oldest first.
    func bars(_ stat: WidgetStat, _ period: WidgetPeriod, now: Date) -> [WidgetBar] {
        let cal = Self.calendar
        let list = rides(in: period, now: now).filter { $0.date != nil }
        var unit: Calendar.Component = period == .week || period == .month ? .day : .month
        var first = Self.start(of: period, now: now) ?? list.compactMap(\.localDay).min() ?? now
        if period == .all {
            let months = cal.dateComponents([.month], from: first, to: now).month ?? 0
            if months > 23 { unit = .year }
            // A new rider still gets a few bars' worth of width.
            if months < 5 { first = cal.date(byAdding: .month, value: -5, to: now) ?? first }
        }
        let end: Date = switch period {
        case .month: cal.dateInterval(of: .month, for: now)?.end ?? now
        case .year: cal.dateInterval(of: .year, for: now)?.end ?? now
        default: now
        }
        var totals: [Date: Double] = [:]
        for r in list {
            guard let d = r.localDay, let key = cal.dateInterval(of: unit, for: d)?.start else { continue }
            totals[key, default: 0] += Self.amount(stat, r)
        }
        var out: [WidgetBar] = []
        var cursor = cal.dateInterval(of: unit, for: first)?.start ?? first
        while cursor < end || out.isEmpty, out.count < 40 {
            out.append(WidgetBar(id: out.count, start: cursor, unit: unit, value: totals[cursor] ?? 0, label: Self.barLabel(cursor, unit: unit, period: period)))
            guard let next = cal.date(byAdding: unit, value: 1, to: cursor) else { break }
            cursor = next
        }
        return out
    }

    private static func amount(_ stat: WidgetStat, _ r: WidgetRide) -> Double {
        switch stat {
        case .miles: r.miles ?? 0
        case .hours: (r.minutes ?? 0) / 60
        case .spend: Double(r.cents ?? 0)
        default: 1
        }
    }

    private static func barLabel(_ d: Date, unit: Calendar.Component, period: WidgetPeriod) -> String {
        switch (unit, period) {
        case (.day, .week): return String(d.formatted(.dateTime.weekday(.narrow)))
        case (.day, _):
            let day = calendar.component(.day, from: d)
            return day % 7 == 1 ? "\(day)" : ""
        case (.year, _): return d.formatted(.dateTime.year(.twoDigits))
        default: return d.formatted(.dateTime.month(.narrow))
        }
    }

    /// When a widget should redraw between now and tomorrow: each time a ride leaves the rolling week, and at midnight.
    func refreshDates(after now: Date) -> [Date] {
        let midnight = Self.calendar.dateInterval(of: .day, for: now)?.end ?? now.addingTimeInterval(86_400)
        let leaving = rides.compactMap { $0.date?.addingTimeInterval(7 * 86_400 + 1) }.filter { $0 > now && $0 < midnight }.sorted()
        return leaving.prefix(12) + [midnight]
    }

    // MARK: Text

    private static let us = Locale(identifier: "en_US")
    static func number(_ n: Int) -> String { n.formatted(.number.locale(us)) }
    static func decimal(_ n: Double) -> String {
        n >= 100 ? number(Int(n.rounded())) : n.formatted(.number.locale(us).precision(.fractionLength(1)))
    }
    static func money(_ cents: Int) -> String {
        cents >= 10_000 ? "$" + number(Int((Double(cents) / 100).rounded())) : "$" + (Double(cents) / 100).formatted(.number.locale(us).precision(.fractionLength(2)))
    }
}
