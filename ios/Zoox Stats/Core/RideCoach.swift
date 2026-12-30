import Foundation

/// Builds the words for ride notifications from the rider's own numbers.
/// Pure logic: no notification APIs here, so it's easy to reason about.
nonisolated enum RideCoach {
    struct Message: Equatable {
        var title: String
        var body: String
    }

    /// The next goal: 100 rides until you get there, then the next hundred (400 → 500).
    static func target(after count: Int) -> Int {
        count < 100 ? 100 : (count / 100 + 1) * 100
    }

    /// Milestones worth celebrating when a sync crosses them: 10, 25, 50, then every 100.
    static func passedMilestone(from before: Int, to after: Int) -> Int? {
        let small = [10, 25, 50].filter { before < $0 && after >= $0 }
        let hundreds = after / 100 > before / 100 ? after / 100 * 100 : nil
        return hundreds ?? small.last
    }

    struct Road {
        var count: Int
        var target: Int
        var left: Int { target - count }
        /// How far along to the target, as the Milestones screen shows it (389 of 400 is 97%).
        var percent: Int { min(99, count * 100 / max(1, target)) }
    }

    static func road(_ count: Int) -> Road { Road(count: count, target: target(after: count)) }

    static func ridesThisWeek(_ rides: [Ride], now: Date) -> Int {
        let cal = Stats.calendar
        guard let week = cal.dateInterval(of: .weekOfYear, for: now) else { return 0 }
        return rides.reduce(0) { n, r in
            guard let d = Stats.localDay(r), d >= week.start, d < week.end else { return n }
            return n + 1
        }
    }

    private static func rides(_ n: Int) -> String { "\(Fmt.int(n)) \(n == 1 ? "ride" : "rides")" }

    /// A short reaction to a big week, or nil when the week isn't notable yet.
    static func weekHype(_ week: Int) -> String? {
        switch week {
        case 50...: return "\(week) rides this week. That's insane."
        case 25..<50: return "\(week) rides this week. You basically live in a Zoox."
        case 10..<25: return "\(week) rides this week. Big week."
        default: return nil
        }
    }

    /// One line about the road to the next goal, worded for how close the rider is.
    static func roadLine(_ count: Int) -> String {
        let r = road(count)
        let goal = Fmt.int(r.target)
        switch r.left {
        case ...5: return "Oh my god, only \(rides(r.left)) to \(goal)!"
        case ...15: return "So close: \(rides(r.left)) to \(goal). You're \(r.percent)% there."
        default:
            if r.percent >= 75 { return "\(r.percent)% of the way to \(goal) rides. \(rides(r.left)) to go." }
            if r.percent >= 40 { return "You're \(r.percent)% of the way to \(goal) rides." }
            return "Road to \(goal): you're \(r.percent)% there, \(rides(r.left)) to go."
        }
    }

    /// What to say once a sync (or a run of them) has finished and brought in new rides.
    /// `before` is the count before the first of those syncs, `after` the count once all are done.
    static func syncMessage(before: Int, after: Int, week: Int) -> Message? {
        let added = after - before
        guard added > 0, before > 0 else { return nil }
        var body: String
        let title: String

        if let passed = passedMilestone(from: before, to: after) {
            title = "\(Fmt.int(passed)) rides!"
            body = "You just passed \(Fmt.int(passed)) Zoox rides. Next stop: \(Fmt.int(target(after: after)))."
        } else {
            title = added == 1 ? "New ride synced · \(Fmt.int(after)) total" : "\(added) new rides synced · \(Fmt.int(after)) total"
            body = roadLine(after)
        }
        if let hype = weekHype(week) { body += " " + hype }
        return Message(title: title, body: body)
    }

    /// The "hey" nudge scheduled for a few days from now.
    static func nudgeMessage(count: Int) -> Message {
        let r = road(count)
        let goal = Fmt.int(r.target)
        if r.left <= 15 {
            return Message(title: "Hey, you're \(rides(r.left)) away from \(goal)", body: "\(r.percent)% of the way there. Your next Zoox gets you closer.")
        }
        if r.percent >= 75 {
            return Message(title: "Hey, \(goal) rides is getting close", body: "You're at \(Fmt.int(count)). \(rides(r.left)) to go.")
        }
        return Message(title: "Hey, miss your Zoox?", body: "You're at \(Fmt.rides(count)), \(r.percent)% of the way to \(goal).")
    }

    /// What the Settings sample shows: the rider's real progress right now.
    static func statusMessage(count: Int, week: Int) -> Message {
        let r = road(count)
        var body = roadLine(count)
        if let hype = weekHype(week) { body += " " + hype }
        return Message(title: "Road to \(Fmt.int(r.target)) · \(Fmt.rides(count))", body: body)
    }
}
