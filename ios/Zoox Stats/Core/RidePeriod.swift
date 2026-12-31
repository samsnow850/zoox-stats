import Foundation

/// Calendar days use the same local midnight convention as Stats.localDay.
nonisolated enum RidePeriod: Hashable {
    case allTime
    case year(Int)
    case days(ClosedRange<Date>)

    static func dates(from start: Date, through end: Date) -> Self {
        let calendar = Stats.calendar
        return .days(calendar.startOfDay(for: min(start, end)) ... calendar.startOfDay(for: max(start, end)))
    }

    var range: ClosedRange<Date>? {
        if case let .days(days) = self { return days }
        return nil
    }

    var year: Int? {
        if case let .year(year) = self { return year }
        return nil
    }

    var title: String {
        switch self {
        case .allTime: return "All time"
        case let .year(year): return String(year)
        case let .days(days):
            if days.lowerBound == days.upperBound { return Fmt.dateMedium(days.lowerBound) }
            return dateLabel
        }
    }

    var dateLabel: String {
        guard let range else { return "" }
        return "\(Fmt.dateMedium(range.lowerBound)) – \(Fmt.dateMedium(range.upperBound))"
    }

    func filter(_ rides: [Ride]) -> [Ride] {
        switch self {
        case .allTime: return rides
        case let .year(year): return rides.filter { Stats.year(of: $0) == year }
        case let .days(days):
            return rides.filter { ride in Stats.localDay(ride).map(days.contains) ?? false }
        }
    }
}

/// Persist calendar components so a favorite keeps its dates when the device changes time zones.
nonisolated struct FavoritePeriod: Codable, Hashable, Identifiable {
    let start: DateComponents
    let end: DateComponents
    var id: Self { self }

    init?(_ period: RidePeriod, calendar: Calendar = Stats.calendar) {
        guard let range = period.range else { return nil }
        start = calendar.dateComponents([.year, .month, .day], from: range.lowerBound)
        end = calendar.dateComponents([.year, .month, .day], from: range.upperBound)
    }

    func period(in calendar: Calendar = Stats.calendar) -> RidePeriod? {
        guard let first = calendar.date(from: start), let last = calendar.date(from: end), first <= last else { return nil }
        return .days(first ... last)
    }
}
