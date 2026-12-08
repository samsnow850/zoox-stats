import Foundation
import Observation

@MainActor
@Observable
final class RideStore {
    struct SyncSummary {
        var returned: Int
        var kept: Int
        var dropped: [TripParser.DropReason: Int]
        var duplicates: Int
        var statuses: [(status: String, count: Int)]
        /// True when no trip had a completion time, so non-cancelled trips were kept instead.
        var lenient: Bool
        /// Trips in each page Zoox answered.
        var pages: [Int]
        var reportedTotal: Int?
    }

    enum Status: Equatable {
        enum Reason { case blocked, login, other }
        case idle
        case syncing(fetched: Int, total: Int?)
        case error(Reason, String)

        var isSyncing: Bool { if case .syncing = self { return true } else { return false } }
    }

    private(set) var ready = false
    private(set) var rides: [Ride] = []
    private(set) var source: RideSource?
    private(set) var syncedAt: Date?
    private(set) var tokens: ZooxTokens?
    private(set) var status: Status = .idle
    /// Requests made during the most recent sync (this session only).
    private(set) var requestLog: [ZooxClient.RequestLogEntry] = []
    private(set) var lastSync: SyncSummary?
    /// Structure of the trips Zoox returned, with personal values hidden.
    private(set) var schema: [Schema.Group] = []

    private let sessionId = ZooxClient.newSessionId()

    /// How old a sync can get before opening the app refreshes it.
    static let staleAfter: TimeInterval = 3 * 3600

    init() {
        tokens = TokenVault.load()
        if let saved = RideFile.load() {
            rides = saved.rides
            source = saved.source
            syncedAt = saved.syncedAt
        }
        ready = true
    }

    private func commit(_ next: [Ride], source src: RideSource) throws {
        let now = Date()
        try RideFile.save(RideStoreData(rides: next, source: src, syncedAt: now))
        rides = next
        source = src
        syncedAt = now
    }

    /// Syncs when signed in and the last sync is a few hours old.
    func syncIfStale() {
        guard tokens != nil, !status.isSyncing else { return }
        if let syncedAt, source == .zoox, Date().timeIntervalSince(syncedAt) < Self.staleAfter { return }
        Task { await sync() }
    }

    func sync() async {
        guard !status.isSyncing else { return }
        status = .syncing(fetched: 0, total: nil)
        var log: [ZooxClient.RequestLogEntry] = []
        defer { requestLog = Array(log.suffix(8)) }
        do {
            let raw = try await ZooxClient.fetchAllTrips(
                getToken: { [weak self] force in
                    try await ZooxClient.accessToken(
                        load: { TokenVault.load() },
                        save: { fresh in
                            try TokenVault.save(fresh)
                            self?.tokens = fresh
                        },
                        force: force
                    )
                },
                sessionId: sessionId,
                onProgress: { [weak self] p in self?.status = .syncing(fetched: p.fetched, total: p.total) },
                onRequest: { log.append($0) }
            )
            // Zoox's own rule: a ride counts once it was completed and not cancelled.
            var report = TripParser.report(raw, requireCompletion: true)
            var lenient = false
            if report.rides.isEmpty, !raw.isEmpty {
                // No trip carried a completion time where we look for one. Rather than show nothing,
                // keep every non-cancelled trip and say so.
                let relaxed = TripParser.report(raw)
                if !relaxed.rides.isEmpty {
                    report = relaxed
                    lenient = true
                }
            }
            schema = Schema.byStatus(raw)
            lastSync = SyncSummary(
                returned: raw.count,
                kept: report.rides.count,
                dropped: report.dropped,
                duplicates: report.duplicates,
                statuses: report.statuses,
                lenient: lenient,
                pages: log.filter { $0.result == "ok" }.map { $0.items ?? 0 },
                reportedTotal: log.last(where: { $0.total != nil })?.total
            )

            if report.rides.isEmpty {
                let kept = rides.isEmpty ? "" : " Your saved rides were left alone."
                let d = report.dropped
                let why = raw.isEmpty
                    ? "Zoox returned an empty ride list."
                    : "Zoox returned \(raw.count) \(raw.count == 1 ? "trip" : "trips"), but none counted as a ride (\(d[.cancelled] ?? 0) cancelled, \(d[.incomplete] ?? 0) not completed, \(d[.unreadable] ?? 0) unreadable)."
                status = .error(.other, "\(why)\(kept) Open Diagnostics to see the data's structure.")
                return
            }
            try commit(report.rides, source: .zoox)
            status = .idle
        } catch ZooxError.blocked {
            status = .error(.blocked, ZooxError.blockedMessage)
        } catch let ZooxError.loginRequired(message) {
            TokenVault.clear()
            tokens = nil
            status = .error(.login, message)
        } catch {
            status = .error(.other, error.localizedDescription)
        }
    }

    func connect(_ t: ZooxTokens) async {
        try? TokenVault.save(t)
        tokens = t
        status = .idle
        await sync()
    }

    func disconnect() {
        TokenVault.clear()
        tokens = nil
        status = .idle
    }

    @discardableResult
    func importText(_ text: String) throws -> Int {
        let parsed = try RideImport.parse(text)
        try commit(parsed, source: .import)
        status = .idle
        return parsed.count
    }

    func clearData() {
        RideFile.clear()
        rides = []
        source = nil
        syncedAt = nil
        status = .idle
    }
}
