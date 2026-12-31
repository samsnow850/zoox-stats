import Foundation

/// A formatted number split into the part that counts and the text around it:
/// "$1,234.50" → prefix "$", 1234.5, 2 decimals, suffix "".
nonisolated struct NumberToken: Equatable {
    var prefix: String
    var value: Double
    var decimals: Int
    var grouped: Bool
    var suffix: String
    var isDuration = false

    static func parse(_ text: String) -> NumberToken? {
        // Animate multi-part durations as elapsed minutes, including the rollover to hours.
        let prefix = text.hasPrefix("≈ ") ? "≈ " : ""
        let parts = text.dropFirst(prefix.count).split(separator: " ")
        if (parts.count == 2 || parts.count == 4), parts[1] == "h",
           let hours = Double(parts[0]), hours.isFinite,
           parts.count == 2 || (parts[3] == "min" && Int(parts[2]) != nil) {
            let minutes = parts.count == 4 ? Double(parts[2]) ?? 0 : 0
            return NumberToken(prefix: prefix, value: hours * 60 + minutes, decimals: 0,
                               grouped: false, suffix: "", isDuration: true)
        }
        let chars = Array(text)
        guard let start = chars.firstIndex(where: \.isNumber) else { return nil }
        // Dates, identifiers and bounds such as "< 1 min" must stay literal.
        guard ["", "+", "$", "≈ ", "≈ $"].contains(String(chars[..<start])) else { return nil }
        var end = start
        var sawDot = false
        while end < chars.count {
            let c = chars[end]
            if c.isNumber || c == "," {
                end += 1
            } else if c == ".", !sawDot, end + 1 < chars.count, chars[end + 1].isNumber {
                sawDot = true
                end += 1
            } else {
                break
            }
        }
        let token = String(chars[start ..< end])
        let suffix = String(chars[end...])
        // Only one number per string, or it would look odd ("4h 20m").
        guard !suffix.contains(where: \.isNumber) else { return nil }
        guard let value = Double(token.replacingOccurrences(of: ",", with: "")), value.isFinite else { return nil }
        let decimals = token.split(separator: ".").dropFirst().first?.count ?? 0
        return NumberToken(
            prefix: String(chars[..<start]), value: value, decimals: decimals,
            grouped: token.contains(",") || value >= 1000, suffix: suffix
        )
    }

    func text(for v: Double) -> String {
        if isDuration { return prefix + Fmt.duration(v) }
        if [" ride", " rides", " ride that day", " rides that day"].contains(suffix) {
            return prefix + Fmt.rides(Int(v.rounded())) + (suffix.hasSuffix("that day") ? " that day" : "")
        }
        let number = v.formatted(
            .number
                .precision(.fractionLength(decimals))
                .grouping(grouped ? .automatic : .never)
                .locale(Locale(identifier: "en_US"))
        )
        return prefix + number + suffix
    }
}

/// One key per display location across view recreation and backgrounding.
/// This set lives only for the app process and never includes a changing total.
nonisolated enum CountMetric: Hashable {
    case homeBlock(HomeSnapshot.Metric)
    case total(HomeSnapshot.Metric)
    case comparison(String)
    case last14Days, growth90Days, monthlyGoal, spending, repeatRoute, longestRide

    case strip(String), wrapped(HomeSnapshot.Metric)
    case row(section: String, label: String)
    case weeklyRecap, fleetSize, milestones, growthTotal, rideHistory, tripGroup
    case city(String)

    @MainActor private static var seen: Set<Self> = []

    @MainActor func canPlay(value: Double, reduceMotion: Bool) -> Bool {
        value.isFinite && value > 0 && !reduceMotion && !Self.seen.contains(self)
    }

    @MainActor func claim(value: Double, reduceMotion: Bool) -> Bool {
        guard canPlay(value: value, reduceMotion: reduceMotion) else { return false }
        return Self.seen.insert(self).inserted
    }
}
