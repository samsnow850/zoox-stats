import Foundation

/// Calendar days use the same local midnight convention as Stats.localDay.
nonisolated enum RidePeriod: Hashable {
    case allTime
    case year(Int)
    case days(ClosedRange<Date>)

    static var winterBreak: Self {
        let calendar = Stats.calendar
        let start = calendar.date(from: DateComponents(year: 2026, month: 12, day: 14))!
        let end = calendar.date(from: DateComponents(year: 2027, month: 1, day: 18))!
        return .days(start ... end)
    }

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
            if self == .winterBreak { return "UNR Winter Break" }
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
