import Foundation

nonisolated enum Fmt {
    static let weekdays = ["Sunday", "Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]
    static let weekdaysShort = ["S", "M", "T", "W", "T", "F", "S"]
    static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    static let monthsShort = ["J", "F", "M", "A", "M", "J", "J", "A", "S", "O", "N", "D"]

    private static let us = Locale(identifier: "en_US")

    static func int(_ n: Double) -> String {
        (n + 0.5).rounded(.down).formatted(.number.locale(us).precision(.fractionLength(0)))
    }

    static func int(_ n: Int) -> String { n.formatted(.number.locale(us)) }

    static func rides(_ count: Int) -> String {
        "\(int(count)) \(count == 1 ? "ride" : "rides")"
    }

    static func wait(_ minutes: Double) -> String {
        minutes > 0 && minutes < 1 ? "< 1 min" : duration(minutes)
    }

    static func fixed(_ n: Double, _ digits: Int) -> String { String(format: "%.\(digits)f", n) }

    static func miles(_ n: Double) -> String { n >= 100 ? "\(int(n)) mi" : "\(fixed(n, 1)) mi" }

    static func duration(_ minutes: Double) -> String {
        let m = Int((minutes + 0.5).rounded(.down))
        if m < 60 { return "\(m) min" }
        let h = m / 60
        let rest = m % 60
        return rest > 0 ? "\(h) h \(rest) min" : "\(h) h"
    }

    static func money(_ cents: Double) -> String {
        "$" + (cents / 100).formatted(.number.locale(us).precision(.fractionLength(2)))
    }

    static func money(_ cents: Int) -> String { money(Double(cents)) }

    static func hour(_ h: Int) -> String {
        if h == 0 { return "12 am" }
        if h == 12 { return "12 pm" }
        return h < 12 ? "\(h) am" : "\(h - 12) pm"
    }

    /// "YYYY-MM-DD" day key → "March 4".
    static func day(_ key: String?) -> String {
        guard let key, key.count >= 10 else { return "" }
        let parts = key.prefix(10).split(separator: "-")
        guard parts.count == 3, let m = Int(parts[1]), let d = Int(parts[2]), (1 ... 12).contains(m) else { return "" }
        return "\(months[m - 1]) \(d)"
    }

    private static func styled(_ date: Date?, _ format: Date.FormatStyle) -> String {
        guard let date else { return "" }
        return date.formatted(format.locale(us))
    }

    /// "Mar 4"
    static func dateShort(_ d: Date?) -> String { styled(d, .dateTime.month(.abbreviated).day()) }
    /// "Mar 4, 2026"
    static func dateMedium(_ d: Date?) -> String { styled(d, .dateTime.month(.abbreviated).day().year()) }
    /// "Wednesday, March 4, 2026"
    static func dateLong(_ d: Date?) -> String { styled(d, .dateTime.weekday(.wide).month(.wide).day().year()) }
    /// "6:00 PM"
    static func time(_ d: Date?, in zone: TimeZone = .current) -> String {
        var format = Date.FormatStyle.dateTime.hour().minute()
        format.timeZone = zone
        return styled(d, format)
    }

    /// "Mar 4, 2026 at 6:00 PM"
    static func dateTime(_ d: Date?) -> String { d == nil ? "" : "\(dateMedium(d)) at \(time(d))" }

    enum Direction { case up, down, flat }

    static func delta(_ current: Int, _ previous: Int) -> (text: String, direction: Direction) {
        let diff = current - previous
        if diff == 0 { return ("same as before", .flat) }
        return ("\(diff > 0 ? "+" : "−")\(int(abs(diff)))", diff > 0 ? .up : .down)
    }
}
