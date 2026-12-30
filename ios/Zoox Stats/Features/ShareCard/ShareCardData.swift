import SwiftUI

/// Which rides a share card covers.
enum SharePeriod: String, CaseIterable, Identifiable {
    case selectedMonth = "Selected month"
    case thisWeek = "This week"
    case last7 = "Last 7 days"
    case thisMonth = "This month"
    case lastMonth = "Last month"
    case thisYear = "This year"
    case allTime = "All time"
    case custom = "Custom dates"

    var id: String { rawValue }

    var symbol: String {
        switch self {
        case .thisWeek, .last7: "calendar"
        case .selectedMonth, .thisMonth, .lastMonth: "calendar.badge.clock"
        case .thisYear: "sparkles"
        case .allTime: "infinity"
        case .custom: "calendar.badge.plus"
        }
    }
}

/// Everything one share card shows, for one date range.
struct ShareCardData {
    var period: SharePeriod
    var start: Date
    var end: Date
    var rides: Int
    var miles: Double
    var minutes: Double
    var vehicles: Int
    var places: Int
    var city: String?
    var spentCents: Int?
    var spentEstimated: Bool
    var busiestDay: (label: String, count: Int)?
    /// Rides per bucket (day, week or month, depending on the range) and a short label for some of them.
    var points: [ChartPoint]
    var buckets: [Int] { points.map { $0.ids.count } }
    var bucketLabels: [String]

    /// "MY WEEK IN ZOOX", "MY 2026 IN ZOOX"...
    var title: String {
        let cal = Stats.calendar
        switch period {
        case .thisWeek: return "My week in Zoox"
        case .last7: return "My last 7 days"
        case .selectedMonth, .thisMonth, .lastMonth: return "My \(Fmt.months[cal.component(.month, from: start) - 1]) in Zoox"
        case .thisYear: return "My \(String(cal.component(.year, from: start))) in Zoox"
        case .allTime: return "My Zoox, all time"
        case .custom: return "My Zoox rides"
        }
    }

    /// The date range for the corner of the card.
    var rangeLabel: String {
        let cal = Stats.calendar
        let sy = cal.component(.year, from: start), ey = cal.component(.year, from: end)
        if period == .allTime { return "Since \(start.formatted(.dateTime.month(.abbreviated).year()))" }
        if period == .thisYear { return "\(Fmt.dateShort(start)) – \(Fmt.dateShort(end)), \(ey)" }
        if cal.isDate(start, inSameDayAs: end) { return Fmt.dateMedium(start) }
        if sy != ey { return "\(Fmt.dateMedium(start)) – \(Fmt.dateMedium(end))" }
        if cal.component(.month, from: start) == cal.component(.month, from: end) {
            return "\(Fmt.dateShort(start)) – \(cal.component(.day, from: end)), \(ey)"
        }
        return "\(Fmt.dateShort(start)) – \(Fmt.dateShort(end)), \(ey)"
    }

    /// The range a period covers, ending now (or at the end of the custom range).
    static func interval(_ period: SharePeriod, custom: ClosedRange<Date>, rides: [Ride], now: Date) -> (Date, Date) {
        let cal = Stats.calendar
        let today = cal.startOfDay(for: now)
        switch period {
        case .selectedMonth: return (custom.lowerBound, min(custom.upperBound, now))
        case .thisWeek: return (cal.dateInterval(of: .weekOfYear, for: now)?.start ?? today, now)
        case .last7: return (cal.date(byAdding: .day, value: -6, to: today) ?? today, now)
        case .thisMonth: return (cal.dateInterval(of: .month, for: now)?.start ?? today, now)
        case .lastMonth:
            let thisStart = cal.dateInterval(of: .month, for: now)?.start ?? today
            let lastStart = cal.date(byAdding: .month, value: -1, to: thisStart) ?? thisStart
            return (lastStart, thisStart.addingTimeInterval(-1))
        case .thisYear: return (cal.dateInterval(of: .year, for: now)?.start ?? today, now)
        case .allTime: return (rides.compactMap(Stats.localDay).min() ?? today, now)
        case .custom:
            let end = cal.date(bySettingHour: 23, minute: 59, second: 59, of: custom.upperBound) ?? custom.upperBound
            return (cal.startOfDay(for: custom.lowerBound), end)
        }
    }

    static func make(_ all: [Ride], period: SharePeriod, custom: ClosedRange<Date>, now: Date) -> ShareCardData {
        let cal = Stats.calendar
        let (start, end) = interval(period, custom: custom, rides: all, now: now)
        let rides = all.filter { r in
            guard let day = Stats.localDay(r) else { return false }
            return period == .allTime || (day >= start && day <= end)
        }
        let paid = rides.compactMap(ZooxFare.paidCents)
        let est = rides.compactMap(ZooxFare.estimateCents)
        var places = Set<String>()
        var perDay: [String: (Date, Int)] = [:]
        for r in rides {
            for p in [r.pickup, r.dropoff] { if let k = Stats.placeKey(p) { places.insert(k) } }
            if let d = Stats.localDay(r) {
                let k = Stats.dayKey(d)
                perDay[k] = (perDay[k]?.0 ?? d, (perDay[k]?.1 ?? 0) + 1)
            }
        }
        var busiest: (label: String, count: Int)?
        if let top = perDay.values.max(by: { $0.1 < $1.1 }), top.1 >= 2 { busiest = (label: Fmt.dateShort(top.0), count: top.1) }
        let (buckets, labels) = bucket(rides, start: start, end: end, cal: cal)
        return ShareCardData(
            period: period, start: start, end: end, rides: rides.count,
            miles: rides.reduce(0) { $0 + (Stats.rideMiles($1)?.miles ?? 0) },
            minutes: rides.reduce(0) { $0 + (Stats.rideMinutes($1)?.minutes ?? 0) },
            vehicles: Set(rides.compactMap(\.vehicleKey)).count,
            places: places.count,
            city: City.main(rides) ?? City.main(all),
            spentCents: paid.isEmpty ? (est.isEmpty ? nil : est.reduce(0, +)) : paid.reduce(0, +),
            spentEstimated: paid.isEmpty,
            busiestDay: busiest,
            points: buckets, bucketLabels: labels
        )
    }

    /// Days for up to 3 weeks, weeks for up to ~6 months, months beyond that.
    private static func bucket(_ rides: [Ride], start: Date, end: Date, cal: Calendar) -> ([ChartPoint], [String]) {
        let days = max(1, (cal.dateComponents([.day], from: cal.startOfDay(for: start), to: cal.startOfDay(for: end)).day ?? 0) + 1)
        let unit: Calendar.Component = days <= 21 ? .day : days <= 190 ? .weekOfYear : .month
        let first = cal.dateInterval(of: unit, for: start)?.start ?? start
        var starts: [Date] = []
        var cursor = first
        while cursor <= end, starts.count < 40 {
            starts.append(cursor)
            cursor = cal.date(byAdding: unit, value: 1, to: cursor) ?? end.addingTimeInterval(1)
        }
        if starts.isEmpty { starts = [first] }
        var ids = Array(repeating: [String](), count: starts.count)
        for r in rides {
            guard let d = Stats.localDay(r), let i = starts.lastIndex(where: { $0 <= d }) else { continue }
            ids[i].append(r.id)
        }
        let every = max(1, starts.count / 7)
        let labels: [String] = starts.enumerated().map { i, s in
            guard i % every == 0 else { return "" }
            switch unit {
            case .day: return String(Fmt.weekdays[cal.component(.weekday, from: s) - 1].prefix(1))
            case .month: return String(Fmt.monthsShort[cal.component(.month, from: s) - 1].prefix(3))
            default: return Fmt.dateShort(s)
            }
        }
        let points = starts.indices.map { i -> ChartPoint in
            let firstDay = max(starts[i], start)
            let lastDay = i + 1 < starts.count ? starts[i + 1].addingTimeInterval(-1) : end
            if cal.isDate(firstDay, inSameDayAs: lastDay) { return .day(firstDay, ids: ids[i]) }
            return ChartPoint(title: "\(Fmt.dateMedium(firstDay)) – \(Fmt.dateMedium(lastDay))", ids: ids[i])
        }
        return (points, labels)
    }
}

/// Card color themes.
enum ShareTheme: String, CaseIterable, Identifiable {
    case midnight = "Midnight", mint = "Mint", paper = "Paper", sunset = "Sunset"
    var id: String { rawValue }

    var foreground: Color { self == .midnight ? Luna.cream : Luna.ink }
    var accent: Color {
        switch self {
        case .midnight: Luna.mint
        case .mint: Luna.ink
        case .paper: Luna.green
        case .sunset: Luna.ink
        }
    }
    var muted: Color { foreground.opacity(0.6) }
    var tile: Color { foreground.opacity(self == .midnight ? 0.08 : 0.09) }
    var barOff: Color { foreground.opacity(0.13) }
    var swatch: [Color] {
        switch self {
        case .midnight: [Luna.ink, Luna.mint]
        case .mint: [Luna.mint, Luna.sage]
        case .paper: [Luna.fog, Luna.cream]
        case .sunset: [Luna.amber, Luna.coral]
        }
    }

    @ViewBuilder
    func background(size: CGSize) -> some View {
        switch self {
        case .midnight:
            ZStack {
                Luna.ink
                RadialGradient(colors: [Luna.mint.opacity(0.32), .clear], center: .topTrailing, startRadius: 0, endRadius: size.width)
                RadialGradient(colors: [Luna.violet.opacity(0.35), .clear], center: .bottomLeading, startRadius: 0, endRadius: size.width * 0.9)
            }
        case .mint:
            ZStack {
                Luna.mint
                RadialGradient(colors: [Luna.cream.opacity(0.55), .clear], center: .top, startRadius: 0, endRadius: size.width)
            }
        case .paper:
            ZStack {
                Luna.fog
                RadialGradient(colors: [Luna.mint.opacity(0.3), .clear], center: .topTrailing, startRadius: 0, endRadius: size.width * 0.9)
            }
        case .sunset:
            LinearGradient(colors: [Luna.amber, Luna.coral], startPoint: .topLeading, endPoint: .bottomTrailing)
        }
    }
}

enum CardFormat: String, CaseIterable, Identifiable {
    case story = "Story", square = "Square", wide = "Wide"
    var id: String { rawValue }
    var size: CGSize {
        switch self {
        case .story: CGSize(width: 360, height: 640)
        case .square: CGSize(width: 400, height: 400)
        case .wide: CGSize(width: 640, height: 360)
        }
    }
    var symbol: String {
        switch self {
        case .story: "rectangle.portrait"
        case .square: "square"
        case .wide: "rectangle"
        }
    }
}

struct ShareCardOptions: Equatable {
    var format: CardFormat = .story
    var theme: ShareTheme = .midnight
    var name: String?
    var showSpent = true
    var showCity = true
    var showChart = true
}
