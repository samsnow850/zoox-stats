import Foundation

// MARK: - Goals and streaks

nonisolated enum Streaks {
    struct Goal {
        var ridesThisMonth: Int
        var ridesLastMonth: Int
        var daysLeft: Int
        var monthName: String
    }

    static func goal(_ rides: [Ride], now: Date) -> Goal {
        let cal = Stats.calendar
        guard let thisMonth = cal.dateInterval(of: .month, for: now),
              let lastStart = cal.date(byAdding: .month, value: -1, to: thisMonth.start) else {
            return Goal(ridesThisMonth: 0, ridesLastMonth: 0, daysLeft: 0, monthName: "")
        }
        var this = 0, last = 0
        for r in rides {
            guard let d = Stats.localDay(r) else { continue }
            if d >= thisMonth.start, d < thisMonth.end { this += 1 } else if d >= lastStart, d < thisMonth.start { last += 1 }
        }
        let today = cal.startOfDay(for: now)
        let daysLeft = (cal.dateComponents([.day], from: today, to: thisMonth.end).day ?? 1)
        let month = cal.component(.month, from: now)
        return Goal(ridesThisMonth: this, ridesLastMonth: last, daysLeft: max(0, daysLeft), monthName: Fmt.months[month - 1])
    }

    /// Weeks in a row with at least one ride. A week without a ride yet doesn't break it until it's over.
    static func weekStreak(_ rides: [Ride], now: Date) -> (current: Int, best: Int, ridingThisWeek: Bool) {
        let cal = Stats.calendar
        var weeks = Set<Date>()
        for r in rides {
            if let d = Stats.localDay(r), let w = cal.dateInterval(of: .weekOfYear, for: d)?.start { weeks.insert(w) }
        }
        guard let thisWeek = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return (0, 0, false) }
        let ridingThisWeek = weeks.contains(thisWeek)
        var cursor = ridingThisWeek ? thisWeek : (cal.date(byAdding: .weekOfYear, value: -1, to: thisWeek) ?? thisWeek)
        var current = 0
        while weeks.contains(cursor) {
            current += 1
            guard let prev = cal.date(byAdding: .weekOfYear, value: -1, to: cursor) else { break }
            cursor = prev
        }
        var best = 0, run = 0
        var previous: Date?
        for w in weeks.sorted() {
            if let p = previous, cal.date(byAdding: .weekOfYear, value: 1, to: p) == w { run += 1 } else { run = 1 }
            best = max(best, run)
            previous = w
        }
        return (current, max(best, current), ridingThisWeek)
    }
}

// MARK: - Milestones

nonisolated struct Milestone: Identifiable, Hashable {
    enum Kind: String { case rides, miles, hours, places, special }
    var id: String
    var kind: Kind
    var title: String
    var detail: String
    var symbol: String
    var achievedAt: Date?
    /// 0...1 toward unlocking it.
    var progress: Double
    var achieved: Bool { progress >= 1 }
}

nonisolated enum Milestones {
    private static let rideTargets = [1, 10, 25, 50, 100, 250, 500, 1000]
    private static let mileTargets: [Double] = [10, 50, 100, 250, 500, 1000, 2500, 5000]
    private static let hourTargets: [Double] = [1, 5, 10, 24, 50, 100]
    private static let placeTargets = [5, 10, 25, 50, 100]

    // swiftlint:disable:next function_body_length
    static func compute(_ rides: [Ride]) -> [Milestone] {
        let dated = rides.compactMap { r in Stats.rideDate(r).map { (r, $0) } }.sorted { $0.1 < $1.1 }
        var rideAt: [Int: Date] = [:], mileAt: [Double: Date] = [:], hourAt: [Double: Date] = [:], placeAt: [Int: Date] = [:]
        var miles = 0.0, minutes = 0.0
        var places = Set<String>()
        var firstNight: Date?, firstWeekend: Date?, firstLong: Date?, firstEarly: Date?
        var perDay: [String: Int] = [:]
        var bigDay: Date?
        var vehicles = Set<String>()
        var fiveVehicles: Date?
        for (i, (r, instant)) in dated.enumerated() {
            let d = Stats.localDay(r) ?? instant
            let cal = Stats.rideCalendar(r)
            let n = i + 1
            for t in rideTargets where n == t { rideAt[t] = d }
            let rideMiles = Stats.rideMiles(r)?.miles ?? 0
            let before = miles
            miles += rideMiles
            for t in mileTargets where before < t && miles >= t { mileAt[t] = d }
            let beforeMin = minutes
            minutes += Stats.rideMinutes(r)?.minutes ?? 0
            for t in hourTargets where beforeMin < t * 60 && minutes >= t * 60 { hourAt[t] = d }
            let beforePlaces = places.count
            for p in [r.pickup, r.dropoff] { if let k = Stats.placeKey(p) { places.insert(k) } }
            for t in placeTargets where beforePlaces < t && places.count >= t { placeAt[t] = d }
            let hour = cal.component(.hour, from: instant)
            if firstNight == nil, hour >= 21 || hour < 4 { firstNight = d }
            if firstEarly == nil, hour >= 4, hour < 7 { firstEarly = d }
            let wd = cal.component(.weekday, from: instant)
            if firstWeekend == nil, wd == 1 || wd == 7 { firstWeekend = d }
            if firstLong == nil, rideMiles >= 5 { firstLong = d }
            let key = Stats.dayKey(d)
            perDay[key, default: 0] += 1
            if bigDay == nil, perDay[key] == 4 { bigDay = d }
            if let key = r.vehicleKey { vehicles.insert(key) }
            if fiveVehicles == nil, vehicles.count >= 5 { fiveVehicles = d }
        }
        let count = dated.count
        let hours = minutes / 60
        var out: [Milestone] = []
        for t in rideTargets {
            out.append(Milestone(
                id: "rides-\(t)", kind: .rides, title: t == 1 ? "First ride" : "\(Fmt.int(t)) rides",
                detail: t == 1 ? "Your very first Zoox" : "Took \(Fmt.int(t)) Zoox rides",
                symbol: t == 1 ? "flag.checkered" : "car.fill", achievedAt: rideAt[t], progress: min(1, Double(count) / Double(t))
            ))
        }
        for t in mileTargets {
            out.append(Milestone(
                id: "miles-\(Int(t))", kind: .miles, title: "\(Fmt.int(t)) miles", detail: "Rode \(Fmt.int(t)) miles in total",
                symbol: "road.lanes", achievedAt: mileAt[t], progress: min(1, miles / t)
            ))
        }
        for t in hourTargets {
            out.append(Milestone(
                id: "hours-\(Int(t))", kind: .hours, title: t == 1 ? "1 hour" : "\(Int(t)) hours",
                detail: "Spent \(Int(t)) \(t == 1 ? "hour" : "hours") riding", symbol: "clock.fill", achievedAt: hourAt[t], progress: min(1, hours / t)
            ))
        }
        for t in placeTargets {
            out.append(Milestone(
                id: "places-\(t)", kind: .places, title: "\(t) places", detail: "Visited \(t) different spots",
                symbol: "mappin.and.ellipse", achievedAt: placeAt[t], progress: min(1, Double(places.count) / Double(t))
            ))
        }
        func special(_ id: String, _ title: String, _ detail: String, _ symbol: String, _ at: Date?) {
            out.append(Milestone(id: id, kind: .special, title: title, detail: detail, symbol: symbol, achievedAt: at, progress: at == nil ? 0 : 1))
        }
        special("night", "Night owl", "A ride after 9 pm", "moon.stars.fill", firstNight)
        special("early", "Early bird", "A ride before 7 am", "sunrise.fill", firstEarly)
        special("weekend", "Weekender", "A ride on a Saturday or Sunday", "sun.max.fill", firstWeekend)
        special("long", "Long haul", "A single ride of 5 miles or more", "ruler.fill", firstLong)
        special("bigday", "Big day", "4 rides in one day", "flame.fill", bigDay)
        special("fleet", "Fleet friend", "Rode in 5 different Zooxes", "car.2.fill", fiveVehicles)
        return out
    }
}

// MARK: - Compare periods

nonisolated enum Compare {
    enum Period: String, CaseIterable, Identifiable {
        case week = "Week", month = "Month", year = "Year"
        var id: String { rawValue }
        var component: Calendar.Component {
            switch self {
            case .week: .weekOfYear
            case .month: .month
            case .year: .year
            }
        }
        var thisLabel: String { "This \(rawValue.lowercased())" }
        var lastLabel: String { "Last \(rawValue.lowercased())" }
    }

    struct Totals { var rides = 0; var miles = 0.0; var minutes = 0.0; var places = 0 }

    struct Result {
        var period: Period
        /// So far this period.
        var current: Totals
        /// The previous period up to the same point.
        var previousToDate: Totals
        /// The whole previous period.
        var previousFull: Totals
        /// Cumulative rides per day (or month for a year) for this period and the last.
        var currentSeries: [Int]
        var previousSeries: [Int]
        var elapsedSteps: Int
        var currentStart: Date
        var previousStart: Date
        var currentIDs: [[String]]
        var previousIDs: [[String]]
    }

    static func result(_ rides: [Ride], period: Period, now: Date) -> Result? {
        let cal = Stats.calendar
        guard let this = cal.dateInterval(of: period.component, for: now),
              let lastStart = cal.date(byAdding: period.component, value: -1, to: this.start),
              let last = cal.dateInterval(of: period.component, for: lastStart) else { return nil }
        let elapsed = now.timeIntervalSince(this.start)
        let stepUnit: Calendar.Component = period == .year ? .month : .day
        func step(_ d: Date, from start: Date) -> Int {
            cal.dateComponents([stepUnit], from: start, to: d).value(for: stepUnit) ?? 0
        }
        let steps = period == .year ? 12 : (period == .week ? 7 : 31)
        var cur = Totals(), prevTD = Totals(), prevFull = Totals()
        var curPlaces = Set<String>(), tdPlaces = Set<String>(), fullPlaces = Set<String>()
        var curSteps = Array(repeating: [String](), count: steps), prevSteps = curSteps
        func add(_ t: inout Totals, _ places: inout Set<String>, _ r: Ride) {
            t.rides += 1
            t.miles += Stats.rideMiles(r)?.miles ?? 0
            t.minutes += Stats.rideMinutes(r)?.minutes ?? 0
            for p in [r.pickup, r.dropoff] { if let k = Stats.placeKey(p) { places.insert(k) } }
        }
        for r in rides {
            guard let d = Stats.localDay(r) else { continue }
            if d >= this.start, d < this.end, (Stats.rideDate(r) ?? d) <= now {
                add(&cur, &curPlaces, r)
                curSteps[min(steps - 1, max(0, step(d, from: this.start)))].append(r.id)
            } else if d >= last.start, d < last.end {
                add(&prevFull, &fullPlaces, r)
                prevSteps[min(steps - 1, max(0, step(d, from: last.start)))].append(r.id)
                let time = Stats.rideDate(r).map { Stats.rideCalendar(r).dateComponents([.hour, .minute, .second], from: $0) }
                let local = time.flatMap { cal.date(byAdding: $0, to: d) } ?? d
                if local.timeIntervalSince(last.start) <= elapsed { add(&prevTD, &tdPlaces, r) }
            }
        }
        cur.places = curPlaces.count
        prevTD.places = tdPlaces.count
        prevFull.places = fullPlaces.count
        let lastSteps = period == .month ? (cal.range(of: .day, in: .month, for: last.start)?.count ?? 31) : steps
        return Result(
            period: period, current: cur, previousToDate: prevTD, previousFull: prevFull,
            currentSeries: running(curSteps.map(\.count)), previousSeries: Array(running(prevSteps.map(\.count)).prefix(lastSteps)),
            elapsedSteps: min(steps, step(now, from: this.start) + 1),
            currentStart: this.start, previousStart: last.start, currentIDs: curSteps, previousIDs: prevSteps
        )
    }

    private static func running(_ v: [Int]) -> [Int] {
        var total = 0
        return v.map { total += $0; return total }
    }

    /// "+25%", "−10%", "new" or "same".
    static func change(_ now: Double, _ before: Double) -> (text: String, direction: Fmt.Direction) {
        if abs(now - before) < 0.05 { return ("same", .flat) }
        if before <= 0 { return ("new", .up) }
        let pct = Int(((now - before) / before * 100).rounded())
        if pct == 0 { return ("same", .flat) }
        return ("\(pct > 0 ? "+" : "−")\(abs(pct))%", pct > 0 ? .up : .down)
    }
}

// MARK: - Cost and carbon

nonisolated enum Impact {
    /// AAA "Your Driving Costs" 2024: about 82¢ per mile to own and run a new car (15,000 mi a year).
    static let carCentsPerMile = 82.0
    /// Typical downtown parking for a short stop.
    static let parkingCentsPerRide = 1_200.0
    /// EPA: an average gas car emits about 400 g of CO2 per mile.
    static let gasGramsPerMile = 400.0
    /// An electric robotaxi on the US grid: about 0.3 kWh per mile at roughly 370 g per kWh.
    static let evGramsPerMile = 110.0
    /// A grown tree soaks up about 22 kg of CO2 a year.
    static let treeKgPerYear = 22.0

    struct Summary {
        var miles: Double
        var rides: Int
        var carCostCents: Double
        var parkingCents: Double
        var co2SavedKg: Double
        var gasCo2Kg: Double
        var treeYears: Double
        var gallonsSaved: Double
    }

    static func summary(miles: Double, rides: Int) -> Summary {
        let gas = miles * gasGramsPerMile / 1000
        let saved = miles * (gasGramsPerMile - evGramsPerMile) / 1000
        return Summary(
            miles: miles, rides: rides,
            carCostCents: miles * carCentsPerMile,
            parkingCents: Double(rides) * parkingCentsPerRide,
            co2SavedKg: saved, gasCo2Kg: gas,
            treeYears: saved / treeKgPerYear,
            gallonsSaved: miles / 25.4
        )
    }

    static func kg(_ v: Double) -> String { v >= 1000 ? "\(Fmt.fixed(v / 1000, 1)) t" : "\(Fmt.int(v)) kg" }
}
