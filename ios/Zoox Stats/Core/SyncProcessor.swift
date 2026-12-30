import Foundation

/// Asks for one full download when a fix changes which trips count as finished, so wrongly saved rides get corrected.
nonisolated enum LibraryRepair {
    private static let key = "zoox.parser.version"
    private static let current = 4

    static func apply(_ accounts: [Account]) -> [Account] {
        let upgrade = UserDefaults.standard.integer(forKey: key) < current
        if upgrade { UserDefaults.standard.set(current, forKey: key) }
        return accounts.map { account in
            // Retry an interrupted upgrade if the disk cache still contains only request times.
            let legacy = account.source == .zoox && !account.rides.isEmpty && account.rides.allSatisfy {
                $0.pickupTime == nil && $0.startTime != nil && $0.startTime == $0.endTime
            }
            guard upgrade || legacy else { return account }
            var account = account
            account.fullScanAt = nil
            if account.source == .zoox { account.syncedAt = nil }
            return account
        }
    }
}

/// Turns the trips Zoox sent into saved rides. Runs off the main thread so syncing never freezes the app.
nonisolated enum SyncProcessor {
    struct Output {
        var rides: [Ride]
        var report: TripParser.Report
        var lenient: Bool
        var schema: [Schema.Group]?
        var settledIds: [String]?
        var freshRideCount: Int
    }

    /// `raw` holds every trip on a full scan, or just the new and unfinished ones when `merge` is true;
    /// then they are folded into `existing` instead of replacing it.
    @concurrent
    static func run(raw: [JSON], existing: [Ride], merge: Bool, priorSettled: [String]) async -> Output {
        // Zoox's own rule: a ride counts once it was completed and not cancelled.
        var report = TripParser.report(raw, requireCompletion: true)
        var lenient = false
        // A ride still going is never kept this way; it counts once it ends.
        let ended = report.rides.isEmpty ? raw.filter { LiveTripParser.liveTrip($0, accountId: "") == nil } : []
        if !ended.isEmpty {
            // No trip carried a completion time where we look for one. Rather than show nothing,
            // keep every non-cancelled trip and say so.
            let relaxed = TripParser.report(ended)
            if !relaxed.rides.isEmpty {
                report = relaxed
                lenient = true
            }
        }

        var rides = report.rides
        if merge {
            let fresh = Set(report.rides.map(\.id))
            rides = existing.filter { !fresh.contains($0.id) } + report.rides
            rides.sort { a, b in
                let x = a.startTime.map { DateParsing.iso($0) } ?? ""
                let y = b.startTime.map { DateParsing.iso($0) } ?? ""
                return x < y
            }
        }

        // Remember which trips are finished so the next sync can skip them. Not safe when completion
        // times were missing (lenient), so those accounts keep doing full scans.
        var settled: [String]?
        if !lenient {
            var set = merge ? Set(priorSettled) : []
            for item in raw where TripParser.isSettled(item) {
                if let id = TripParser.tripId(item) { set.insert(id) }
            }
            settled = set.isEmpty ? nil : Array(set)
        }

        return Output(
            rides: rides,
            report: report,
            lenient: lenient,
            schema: raw.isEmpty ? nil : Schema.byStatus(raw),
            settledIds: settled,
            freshRideCount: report.rides.count
        )
    }
}
