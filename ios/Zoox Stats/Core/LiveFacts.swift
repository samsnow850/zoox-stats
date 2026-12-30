import Foundation

/// One thing Zoox said about a ride in progress, ready to show.
nonisolated struct LiveFact: Equatable, Identifiable {
    var id: String
    var name: String
    var value: String
}

/// Turns the raw trip into readable lines, so the live view can show whatever Zoox sends, even fields this app doesn't know.
/// Account details, internal ids and bare coordinates are left out.
nonisolated enum LiveFacts {
    static let limit = 60
    private static let hidden = "token|phone|email|user|rider|passenger|customer|payment|card|secret|polyline|geometry"
    private static let coordinateKeys: Set<String> = ["lat", "latitude", "lng", "lon", "long", "longitude"]

    static func read(_ raw: JSON) -> [LiveFact] {
        var out: [LiveFact] = []
        walk(raw, path: [], into: &out)
        return out
    }

    private static func walk(_ value: JSON, path: [String], into out: inout [LiveFact]) {
        guard path.count <= 6, out.count < limit else { return }
        switch value {
        case let .object(entries):
            for (key, child) in entries where !isHidden(key) { walk(child, path: path + [words(key)], into: &out) }
        case let .array(items):
            // A list of plain numbers is a route or a coordinate.
            for (i, item) in items.prefix(6).enumerated() where item.isObject {
                walk(item, path: path.dropLast() + ["\(path.last ?? "Item") \(i + 1)"], into: &out)
            }
        default:
            guard let text = text(value, key: path.last ?? "") else { return }
            out.append(LiveFact(id: "\(out.count)-\(path.joined(separator: "."))", name: path.suffix(3).joined(separator: " · "), value: text))
        }
    }

    private static func isHidden(_ key: String) -> Bool {
        if coordinateKeys.contains(key.lowercased()) || key.lowercased() == "id" || key.lowercased() == "uuid" { return true }
        if key.hasSuffix("Id") || key.hasSuffix("ID") || key.lowercased().hasSuffix("_id") { return true }
        return key.range(of: hidden, options: [.regularExpression, .caseInsensitive]) != nil
    }

    /// "dropOffTime" and "drop_off_time" become "Drop off time".
    static func words(_ key: String) -> String {
        let spaced = key.replacingOccurrences(of: "([a-z0-9])([A-Z])", with: "$1 $2", options: .regularExpression)
            .replacingOccurrences(of: "_", with: " ").lowercased()
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }

    private static func text(_ value: JSON, key: String) -> String? {
        switch value {
        case let .bool(b): return b ? "Yes" : "No"
        case let .number(n):
            if n > 1e9, key.range(of: "time|created|updated| at$|eta|arriv", options: [.regularExpression, .caseInsensitive]) != nil {
                return moment(TripParser.toDate(value))
            }
            return n == n.rounded() ? Fmt.int(n) : Fmt.fixed(n, 2)
        case let .string(s):
            let t = s.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !t.isEmpty, t.count <= 200 else { return nil }
            if t.range(of: #"^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}"#, options: .regularExpression) != nil { return moment(TripParser.toDate(value)) ?? t }
            // Codes like DRIVING_TO_DROP_OFF.
            if t.range(of: "^[A-Z]+(_[A-Z]+)+$", options: .regularExpression) != nil { return words(t.lowercased()) }
            return t
        default: return nil
        }
    }

    private static func moment(_ d: Date?) -> String? {
        d.map { "\(Fmt.dateShort($0)), \(Fmt.time($0))" }
    }
}
