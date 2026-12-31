import Foundation

// Turns raw trip JSON into a privacy-safe "skeleton": field names and value types are kept, but
// names, addresses, coordinates, ids, plates and timestamps are replaced by placeholders. It lets
// someone share the *shape* of Zoox's data for debugging without sharing the data itself.

nonisolated enum Schema {
    /// String values that are safe to show as-is (short enum-like fields).
    static let safeValueKeys: Set<String> = ["status", "state", "type", "kind", "role", "currency", "unit", "units", "uom", "vehicleType", "serviceType"]
    static let maxDepth = 7
    static let maxKeys = 60

    static func skeleton(_ value: JSON, key: String = "", depth: Int = 0) -> JSON {
        if depth > maxDepth { return .string("…") }
        switch value {
        case .null: return .null
        case let .bool(b): return .bool(b)
        // Epoch timestamps are numbers too; just say it's a number.
        case .number: return .string("<number>")
        case let .string(s):
            if safeValueKeys.contains(key), s.count <= 40 { return .string(s) }
            if s.range(of: #"^\d{4}-\d{2}-\d{2}[T ]\d{2}:\d{2}"#, options: .regularExpression) != nil { return .string("<time>") }
            return .string("<string:\(s.utf16.count)>")
        case let .array(items):
            guard let first = items.first else { return .array([]) }
            return .object([("_array", .number(Double(items.count))), ("_first", skeleton(first, key: key, depth: depth + 1))])
        case let .object(entries):
            var out: [(key: String, value: JSON)] = []
            for (i, e) in entries.enumerated() {
                if i >= maxKeys {
                    out.append(("_more", .string("…")))
                    break
                }
                out.append((e.key, skeleton(e.value, key: e.key, depth: depth + 1)))
            }
            return .object(out)
        }
    }

    struct Group: Identifiable {
        var status: String
        var count: Int
        var shape: JSON
        var id: String { status }
    }

    /// One skeleton per distinct status (up to `max`), each tagged with how many trips had it.
    static func byStatus(_ raw: [JSON], max: Int = 4) -> [Group] {
        var groups: [(status: String, count: Int, first: JSON)] = []
        for item in raw {
            let s: String
            if item.isObject {
                let st = TripParser.pick(item, ["status", "state"])
                if case let .string(v)? = st, !v.trimmingCharacters(in: .whitespaces).isEmpty {
                    s = v.trimmingCharacters(in: .whitespaces).uppercased()
                } else {
                    s = "(none)"
                }
            } else {
                s = "(not an object)"
            }
            if let i = groups.firstIndex(where: { $0.status == s }) { groups[i].count += 1 } else { groups.append((s, 1, item)) }
        }
        // A stable sort, like Array.prototype.sort.
        let sorted = groups.enumerated().sorted { a, b in a.element.count != b.element.count ? a.element.count > b.element.count : a.offset < b.offset }
        return sorted.prefix(max).map { Group(status: $0.element.status, count: $0.element.count, shape: skeleton($0.element.first)) }
    }
}
