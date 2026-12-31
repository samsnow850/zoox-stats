import Foundation

/// Every Zoox the rider has been in, worked out from their rides.
nonisolated struct VehicleProfile: Identifiable, Hashable {
    var key: String
    var name: String { plate ?? "Zoox" }
    var plate: String?
    var rides: Int
    var miles: Double
    var minutes: Double
    var firstSeen: Date?
    var lastSeen: Date?
    var firstDay: Date?
    var lastDay: Date?
    var daysActive: Int
    /// Rank by rides, 1 = most ridden.
    var rank: Int
    var id: String { key }
    /// First ridden in the last 7 days.
    func isNew(now: Date) -> Bool { firstSeen.map { now.timeIntervalSince($0) < 7 * 86_400 } ?? false }
}

nonisolated enum Fleet {
    struct Summary {
        var vehicles: [VehicleProfile]
        var newThisWeek: Int
        var ridesWithVehicle: Int
        var favorite: VehicleProfile?
    }

    static func summary(_ rides: [Ride], now: Date) -> Summary {
        var groups: [String: [Ride]] = [:]
        for r in rides {
            guard let key = r.vehicleKey else { continue }
            groups[key, default: []].append(r)
        }
        var list: [VehicleProfile] = groups.map { key, rs in
            let dates = rs.compactMap(Stats.rideDate)
            let days = Set(rs.compactMap(Stats.localDay))
            return VehicleProfile(
                key: key,
                plate: rs.lazy.compactMap(\.displayPlate).first,
                rides: rs.count,
                miles: rs.reduce(0) { $0 + (Stats.rideMiles($1)?.miles ?? 0) },
                minutes: rs.reduce(0) { $0 + (Stats.rideMinutes($1)?.minutes ?? 0) },
                firstSeen: dates.min(), lastSeen: dates.max(),
                firstDay: days.min(), lastDay: days.max(), daysActive: days.count, rank: 0
            )
        }
        list.sort { a, b in a.rides != b.rides ? a.rides > b.rides : (a.lastSeen ?? .distantPast) > (b.lastSeen ?? .distantPast) }
        for i in list.indices { list[i].rank = i + 1 }
        return Summary(
            vehicles: list,
            newThisWeek: list.filter { $0.isNew(now: now) }.count,
            ridesWithVehicle: groups.values.reduce(0) { $0 + $1.count },
            favorite: list.first
        )
    }

    struct TimelineEvent: Identifiable, Hashable {
        var id: String
        var date: Date
        var title: String
        var detail: String
        var symbol: String
    }

    /// Notable moments with one vehicle: first ride, every 5th ride, longest ride, latest ride.
    static func timeline(_ rides: [Ride]) -> [TimelineEvent] {
        let dated = rides.compactMap { r in Stats.rideDate(r).map { (r, $0) } }.sorted { $0.1 < $1.1 }
        guard let first = dated.first else { return [] }
        var events = [TimelineEvent(id: "first", date: Stats.localDay(first.0) ?? first.1, title: "First ride together", detail: Selectors.rideTitle(first.0), symbol: "sparkles")]
        for (i, item) in dated.enumerated() where (i + 1) % 5 == 0 {
            events.append(TimelineEvent(id: "n\(i + 1)", date: Stats.localDay(item.0) ?? item.1, title: "Ride #\(i + 1)", detail: Selectors.rideTitle(item.0), symbol: "number"))
        }
        if let longest = dated.max(by: { (Stats.rideMiles($0.0)?.miles ?? 0) < (Stats.rideMiles($1.0)?.miles ?? 0) }),
           let mi = Stats.rideMiles(longest.0)?.miles, mi > 0, dated.count > 1 {
            events.append(TimelineEvent(id: "longest", date: Stats.localDay(longest.0) ?? longest.1, title: "Longest trip · \(Fmt.miles(mi))", detail: Selectors.rideTitle(longest.0), symbol: "ruler.fill"))
        }
        if let last = dated.last, dated.count > 1 {
            events.append(TimelineEvent(id: "last", date: Stats.localDay(last.0) ?? last.1, title: "Last seen", detail: Selectors.rideTitle(last.0), symbol: "eye.fill"))
        }
        var seen = Set<String>()
        return events.sorted { $0.date > $1.date }.filter { seen.insert($0.id).inserted }
    }
}

// MARK: - City

nonisolated enum City {
    /// "3355 Las Vegas Blvd S, Las Vegas, NV 89109, USA" → "Las Vegas".
    static func of(_ place: Place) -> String? {
        guard let name = place.name else { return nil }
        let parts = name.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        guard parts.count >= 2 else { return nil }

        for i in 1 ..< parts.count {
            if parts[i].range(of: #"^[A-Z]{2}( \d{5}(-\d{4})?)?$"#, options: .regularExpression) != nil, !parts[i - 1].isEmpty, i - 1 > 0 || parts.count == 2 {
                return parts[i - 1]
            }
        }
        return parts.last.flatMap { last in ZooxZone.areas.first { $0.city.caseInsensitiveCompare(last) == .orderedSame }?.city }
    }

    /// The city most of these rides started or ended in.
    static func main(_ rides: [Ride]) -> String? {
        var counts: [String: Int] = [:]
        for r in rides {
            for p in [r.pickup, r.dropoff] { if let c = of(p) { counts[c, default: 0] += 1 } }
        }
        return counts.max { $0.value < $1.value }?.key
    }
}
