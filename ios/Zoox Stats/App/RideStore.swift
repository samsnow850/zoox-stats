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
        var isIdle: Bool { if case .idle = self { return true } else { return false } }
    }

    private(set) var ready = false
    /// Every account, in the order they were added.
    private(set) var accounts: [Account] = []
    /// The account being shown; nil shows all of them together.
    private(set) var selectedId: String?
    /// Rides of the account(s) being shown, merged. Every screen reads this.
    private(set) var rides: [Ride] = []
    private(set) var notes: [String: String] = [:]
    private(set) var tokenMap: [String: ZooxTokens] = [:]
    private(set) var status: Status = .idle
    /// The account whose Zoox sign-in expired, if any.
    private(set) var loginNeededId: String?
    /// Requests made during the most recent sync (this session only).
    private(set) var requestLog: [ZooxClient.RequestLogEntry] = []
    private(set) var lastSync: SyncSummary?
    /// Structure of the trips Zoox returned, with personal values hidden.
    private(set) var schema: [Schema.Group] = []

    /// Bumps whenever `rides` is rebuilt, so screens can cache work keyed on it.
    private(set) var version = 0
    private var saveCounter = 0
    private let geocoder = PlaceGeocoder()
    private var geocoding = false
    /// Accounts whose profile endpoints were already tried this session.
    @ObservationIgnored var profileLookupTried: Set<String> = []
    private let sessionId = ZooxClient.newSessionId()
    static let importedId = "imported"

    /// Names given to places ("Home", "Work"). Setting one relabels every ride.
    private(set) var nicknames: [String: String] = PlaceNicknames.all
    /// Rides the rider wants to take each month.
    var monthlyGoal: Int = max(1, UserDefaults.standard.object(forKey: "zoox.goal.monthly") as? Int ?? 10) {
        didSet {
            guard !isDemo else { return }
            UserDefaults.standard.set(monthlyGoal, forKey: "zoox.goal.monthly")
            WidgetBridge.update(rides: rides, goal: monthlyGoal)
        }
    }


    /// How old a sync can get before opening the app checks for new rides again. Checking is cheap:
    /// it only asks Zoox for the newest rides.
    static let staleAfter: TimeInterval = 5 * 60
    /// Every so often a sync re-reads the whole history, in case an old ride changed.
    static let fullScanEvery: TimeInterval = 7 * 86_400

    private let transport: HTTPTransport
    private(set) var isDemo = false

    /// A separate, memory-only library with no access to saved accounts or tokens.
    init(demoAccount: Account) {
        transport = { _ in throw URLError(.notConnectedToInternet) }
        isDemo = true
        nicknames = [:]
        monthlyGoal = 10
        accounts = [demoAccount]
        selectedId = demoAccount.id
        rebuild()
        ready = true
    }

    init(transport: @escaping HTTPTransport = ZooxClient.urlSessionTransport) {
        self.transport = transport
        if let lib = LibraryFile.load() {
            accounts = LibraryRepair.apply(lib.accounts)
            selectedId = lib.selectedId
        } else if let old = RideFile.load() {
            migrateSingleAccount(old)
        } else if let legacy = TokenVault.load(id: "default") {
            migrateSingleAccount(nil, legacy: legacy)
        }
        for a in accounts {
            if let t = TokenVault.load(id: a.id) { tokenMap[a.id] = t }
        }
        if let selectedId, !accounts.contains(where: { $0.id == selectedId }) { self.selectedId = nil }
        rebuild()
        ready = true
    }

    /// The single-account version kept one ride file and one Keychain entry; turn them into the first account.
    private func migrateSingleAccount(_ old: RideStoreData?, legacy: ZooxTokens? = nil) {
        let id = old?.source == .import ? Self.importedId : UUID().uuidString
        let tokens = legacy ?? (old?.source == .import ? nil : TokenVault.load(id: "default"))
        var account = Account(
            id: id,
            name: old?.source == .import ? "Imported file" : "Account 1",
            phoneNumber: tokens?.phoneNumber,
            source: old?.source,
            syncedAt: old?.syncedAt,
            rides: old?.rides ?? []
        )
        if tokens == nil, old?.source != .import { account.name = "Account 1" }
        if let tokens, id != Self.importedId { try? TokenVault.save(tokens, id: id) }
        accounts = [account]
        do {
            try persist()
            if tokens != nil, id != Self.importedId { TokenVault.clear(id: "default") }
            RideFile.clear()
        } catch {
            print("[RideStore] migration save failed: \(error)")
        }
    }

    // MARK: Derived

    var isConnected: Bool { !tokenMap.isEmpty }
    func hasTokens(_ id: String) -> Bool { tokenMap[id] != nil }
    func account(_ id: String) -> Account? { accounts.first { $0.id == id } }
    var selectedAccount: Account? { selectedId.flatMap { account($0) } }
    var visibleAccounts: [Account] { selectedAccount.map { [$0] } ?? accounts }
    var totalRideCount: Int { accounts.reduce(0) { $0 + $1.rides.count + ($1.importedRides?.count ?? 0) } }
    /// Tokens of the shown account, or of any connected one (used by Diagnostics).
    var tokens: ZooxTokens? { visibleAccounts.lazy.compactMap { self.tokenMap[$0.id] }.first }
    var source: RideSource? {
        let v = visibleAccounts
        return v.contains { $0.source == .zoox } ? .zoox : v.compactMap(\.source).first
    }
    var syncedAt: Date? { visibleAccounts.compactMap(\.syncedAt).max() }

    private func rebuild() {
        var seen = Set<String>()
        var merged: [Ride] = []
        var visibleNotes: [String: String] = [:]
        for a in visibleAccounts {
            for r in a.shownRides where seen.insert(r.id).inserted {
                merged.append(r)
                visibleNotes[r.id] = a.tripNotes?[r.id]
            }
        }
        notes = visibleNotes
        rides = merged
        version += 1
        if !isDemo { WidgetBridge.update(rides: merged, goal: monthlyGoal) }
    }

    private func persist() throws {
        guard !isDemo else { return }
        saveCounter += 1
        try LibraryFile.save(Library(accounts: accounts, selectedId: selectedId), order: saveCounter)
    }

    /// Same as `persist`, but the file is written in the background.
    private func persistInBackground() {
        guard !isDemo else { return }
        let library = Library(accounts: accounts, selectedId: selectedId)
        saveCounter += 1
        let order = saveCounter
        Task { await LibraryFile.saveInBackground(library, order: order) }
    }

    private func store(_ rides: [Ride], source: RideSource, for id: String) throws {
        guard let i = accounts.firstIndex(where: { $0.id == id }) else { return }
        accounts[i].rides = rides
        accounts[i].source = source
        accounts[i].syncedAt = Date()
        try persist()
        rebuild()
    }

    // MARK: Accounts

    func select(_ id: String?) {
        selectedId = id
        persistInBackground()
        rebuild()
    }

    /// Signs out of one account; its synced rides stay, and any from receipts hide until the next sign-in.
    func disconnect(_ id: String) {
        guard !isDemo else { return }
        resetDiagnostics()
        TokenVault.clear(id: id)
        tokenMap[id] = nil
        if let i = accounts.firstIndex(where: { $0.id == id }) { accounts[i].signedOut = true }
        persistInBackground()
        rebuild()
        status = .idle
    }

    /// Removes an account and its rides.
    func remove(_ id: String) {
        guard !isDemo else { return }
        resetDiagnostics()
        TokenVault.clear(id: id)
        tokenMap[id] = nil
        accounts.removeAll { $0.id == id }
        if selectedId == id { selectedId = nil }
        if loginNeededId == id { loginNeededId = nil }
        try? persist()
        rebuild()
        status = .idle
    }

    /// Saves a fresh sign-in: into `target` when reconnecting, into the account with the same phone number,
    /// or as a new account. Then syncs it.
    func connect(_ t: ZooxTokens, replacing target: String? = nil) async {
        guard !isDemo else { return }
        let id: String
        if let target, accounts.contains(where: { $0.id == target }) {
            id = target
        } else if let phone = t.phoneNumber, let existing = accounts.first(where: { $0.phoneNumber == phone }) {
            id = existing.id
        } else {
            let fresh = Account(id: UUID().uuidString, name: "Account \(accounts.count + 1)", phoneNumber: t.phoneNumber)
            accounts.append(fresh)
            id = fresh.id
        }
        if let i = accounts.firstIndex(where: { $0.id == id }), let phone = t.phoneNumber { accounts[i].phoneNumber = phone }
        if let i = accounts.firstIndex(where: { $0.id == id }) { accounts[i].signedOut = nil }
        try? TokenVault.save(t, id: id)
        tokenMap[id] = t
        if loginNeededId == id { loginNeededId = nil }
        try? persist()
        rebuild()
        status = .idle
        await sync(account: id)
    }

    // MARK: Sync

    /// Syncs when signed in and the last sync is a few hours old.
    func syncIfStale() {
        guard isConnected, !status.isSyncing else { return }
        let stale = accounts.contains { a in
            guard tokenMap[a.id] != nil else { return false }
            guard let at = a.syncedAt, a.source == .zoox else { return true }
            return Date().timeIntervalSince(at) >= Self.staleAfter
        }
        if stale { Task { await sync() } }
    }

    private func syncOne(_ id: String, multi: Bool, full: Bool = false) async -> Status {
        guard let acct = account(id) else { return .idle }
        let name = acct.name
        func tag(_ m: String) -> String { multi ? "\(name): \(m)" : m }
        status = .syncing(fetched: 0, total: nil)

        // After the first full download, only ask for what's new.
        let recentFullScan = acct.fullScanAt.map { Date().timeIntervalSince($0) < Self.fullScanEvery } ?? false
        let canSkip = !full && acct.source == .zoox && !acct.rides.isEmpty && recentFullScan
        let known: Set<String> = canSkip ? Set(acct.settledIds ?? []) : []
        let merge = !known.isEmpty
        let started = Date()
        let transport = self.transport
        var log: [ZooxClient.RequestLogEntry] = []
        defer {
            requestLog += log.map { entry in
                var labeled = entry
                labeled.accountName = name
                return labeled
            }
        }
        do {
            let fetch = try await ZooxClient.fetchAllTrips(
                getToken: { [weak self] force in
                    try await ZooxClient.accessToken(
                        load: { TokenVault.load(id: id) },
                        save: { fresh in
                            try TokenVault.save(fresh, id: id)
                            self?.tokenMap[id] = fresh
                        },
                        force: force, transport: transport
                    )
                },
                sessionId: sessionId, transport: transport,
                known: known,
                onProgress: { [weak self] p in self?.status = .syncing(fetched: p.fetched, total: p.total) }
            )
            log = fetch.log
            let out = await SyncProcessor.run(
                raw: fetch.items, existing: acct.rides, merge: merge, priorSettled: acct.settledIds ?? []
            )
            let report = out.report
            if let schema = out.schema { self.schema = schema }
            lastSync = SyncSummary(
                returned: fetch.items.count,
                kept: report.rides.count,
                dropped: report.dropped,
                duplicates: report.duplicates,
                statuses: report.statuses,
                lenient: out.lenient,
                pages: log.filter { $0.result == "ok" }.map { $0.items ?? 0 },
                reportedTotal: log.last(where: { $0.total != nil })?.total
            )

            if report.rides.isEmpty, !merge {
                let kept = acct.rides.isEmpty ? "" : " Your saved rides were left alone."
                let d = report.dropped
                let n = fetch.items.count
                let counts = "\(d[.cancelled] ?? 0) cancelled, \(d[.incomplete] ?? 0) not completed, \(d[.unreadable] ?? 0) unreadable"
                let why = n == 0
                    ? "Zoox returned an empty ride list."
                    : "Zoox returned \(n) \(n == 1 ? "trip" : "trips"), but none counted as a ride (\(counts))."
                let next = Status.error(.other, tag("\(why)\(kept) Open Diagnostics to see the data's structure."))
                status = next
                return next
            }

            guard let i = accounts.firstIndex(where: { $0.id == id }) else { return .idle }
            let changed = out.rides.count != accounts[i].rides.count || report.rides.count > 0
            if changed { accounts[i].rides = out.rides }
            accounts[i].source = .zoox
            accounts[i].syncedAt = Date()
            accounts[i].settledIds = out.settledIds
            if !merge { accounts[i].fullScanAt = out.settledIds == nil ? nil : Date() }
            learnName(id, trips: fetch.items)
            persistInBackground()
            if changed { rebuild() }
            let mode = merge ? "incremental" : "full scan"
            let took = String(format: "%.1f", Date().timeIntervalSince(started))
            print("[RideStore] synced \(name): \(out.rides.count) rides, \(report.rides.count) new or updated, \(log.count) requests, \(mode), \(took)s")
            status = .idle
            Task { await fillMissingCoordinates() }
            return .idle
        } catch ZooxError.blocked {
            let next = Status.error(.blocked, ZooxError.blockedMessage)
            status = next
            return next
        } catch let ZooxError.loginRequired(message) {
            TokenVault.clear(id: id)
            tokenMap[id] = nil
            loginNeededId = id
            let next = Status.error(.login, tag(message))
            status = next
            return next
        } catch {
            let next = Status.error(.other, tag(error.localizedDescription))
            status = next
            return next
        }
    }

    // MARK: Live

    var connectedAccountIds: [String] { accounts.map(\.id).filter { tokenMap[$0] != nil } }

    /// Downloads trips for the live ride check: the first page, or with `newest` whatever isn't saved yet,
    /// which finds the latest rides even when Zoox lists the oldest first.
    func fetchTrips(account id: String, newest: Bool = false) async throws -> [JSON] {
        let transport = self.transport
        let known: Set<String> = newest ? Set(account(id)?.settledIds ?? []) : []
        let fetch = try await ZooxClient.fetchAllTrips(
            getToken: { [weak self] force in
                try await ZooxClient.accessToken(
                    load: { TokenVault.load(id: id) },
                    save: { fresh in
                        try TokenVault.save(fresh, id: id)
                        self?.tokenMap[id] = fresh
                    },
                    force: force, transport: transport
                )
            },
            sessionId: sessionId, transport: transport,
            maxPages: known.isEmpty ? 1 : 6,
            known: known
        )
        return fetch.items
    }

    // MARK: Missing distances

    /// Rides where Zoox named a pickup or drop-off but sent no coordinates can't be measured.
    /// This finds those places once, remembers them, and fills them in for every ride.
    func fillMissingCoordinates() async {
        guard !geocoding else { return }
        geocoding = true
        defer { geocoding = false }

        var names: [String] = []
        var seen = Set<String>()
        for a in accounts {
            for r in a.rides where r.miles == nil && (r.path?.count ?? 0) < 2 {
                for p in [r.pickup, r.dropoff] {
                    guard p.coordinate == nil, let n = p.name, !n.isEmpty, geocoder.needsLookup(n), seen.insert(n).inserted else { continue }
                    names.append(n)
                }
            }
        }
        if !names.isEmpty {
            print("[Geocoder] looking up \(names.count) places")
            _ = await geocoder.lookup(names)
        }
        applyKnownCoordinates()
    }

    private func applyKnownCoordinates() {
        func filled(_ p: Place) -> Place {
            guard p.coordinate == nil, let n = p.name, let c = geocoder.coordinate(for: n) else { return p }
            return Place(name: n, lat: c.lat, lng: c.lng)
        }
        var changed = false
        for i in accounts.indices {
            for j in accounts[i].rides.indices {
                let r = accounts[i].rides[j]
                guard r.miles == nil, (r.path?.count ?? 0) < 2 else { continue }
                let pickup = filled(r.pickup), dropoff = filled(r.dropoff)
                guard pickup != r.pickup || dropoff != r.dropoff else { continue }
                // A lookup that landed in the wrong city would make a ride hundreds of miles long. Skip those.
                if let straight = Stats.haversineMiles(pickup, dropoff), straight > 150 { continue }
                accounts[i].rides[j].pickup = pickup
                accounts[i].rides[j].dropoff = dropoff
                changed = true
            }
        }
        if changed {
            persistInBackground()
            rebuild()
        }
    }

    // MARK: Import & clear

    /// Adds rides from a receipt file to the signed-in account with the file's phone number.
    /// Importing the file again replaces the earlier copy, so nothing doubles up.
    private func importReceipts(_ file: ReceiptFile) throws -> Int {
        guard let i = accounts.firstIndex(where: { $0.phoneNumber?.hasSuffix(file.phoneEnding) == true && hasTokens($0.id) }) else {
            throw ImportError(message: "These rides belong to the Zoox account ending in \(file.phoneEnding). Sign in to it first, then import the file again.")
        }
        let fresh = file.newRides(besides: accounts[i].rides)
        accounts[i].importedRides = fresh
        try persist()
        rebuild()
        print("[RideStore] imported \(fresh.count) of \(file.rides.count) receipts")
        return fresh.count
    }

    /// Receipt files join the account they belong to. Other files live in their own "Imported file" account.
    @discardableResult
    func importText(_ text: String) throws -> Int {
        guard !status.isSyncing else { throw ImportError(message: "Wait for sync to finish and try again.") }
        let previous = accounts
        do {
            return try applyImport(text)
        } catch {
            accounts = previous
            throw error
        }
    }

    private func applyImport(_ text: String) throws -> Int {
        if let file = try ReceiptFile.read(text) { return try importReceipts(file) }
        let parsed = try RideImport.parse(text)
        if !accounts.contains(where: { $0.id == Self.importedId }) {
            accounts.append(Account(id: Self.importedId, name: "Imported file", source: .import))
        }
        try store(parsed, source: .import, for: Self.importedId)
        status = .idle
        return parsed.count
    }

    func deleteRide(_ id: String) throws {
        guard !status.isSyncing else { throw ImportError(message: "Wait for sync to finish and try again.") }
        let previous = accounts
        for i in accounts.indices where selectedId == nil || accounts[i].id == selectedId {
            accounts[i].removeRide(id)
        }
        do { try persist() } catch { accounts = previous; throw error }
        resetDiagnostics()
        rebuild()
    }

    /// Delete all saved rides while keeping signed-in accounts.
    func clearData() throws {
        guard !status.isSyncing else { throw ImportError(message: "Wait for sync to finish and try again.") }
        let previous = accounts
        let selection = selectedId
        accounts.removeAll { $0.id == Self.importedId }
        for i in accounts.indices {
            accounts[i].rides = []
            accounts[i].importedRides = nil
            accounts[i].tripNotes = nil
            accounts[i].syncedAt = nil
            accounts[i].settledIds = nil
            accounts[i].fullScanAt = nil
            if accounts[i].source == .import { accounts[i].source = nil }
        }
        if let selectedId, !accounts.contains(where: { $0.id == selectedId }) { self.selectedId = nil }
        do { try persist() } catch {
            accounts = previous
            selectedId = selection
            throw error
        }
        resetDiagnostics()
        rebuild()
        status = .idle
    }
}

extension RideStore {
    func setNote(_ text: String, for id: String) {
        guard let owner = visibleAccounts.first(where: { $0.shownRides.contains { $0.id == id } }),
              let index = accounts.firstIndex(where: { $0.id == owner.id }) else { return }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var saved = owner.tripNotes ?? [:]
        saved[id] = trimmed.isEmpty ? nil : trimmed
        accounts[index].tripNotes = saved.isEmpty ? nil : saved
        notes[id] = saved[id]
        persistInBackground()
    }

    func setNickname(_ name: String?, for key: String) {
        guard !isDemo else { return }
        PlaceNicknames.set(name, for: key)
        nicknames = PlaceNicknames.all
        rebuild()
    }

    func rename(_ id: String, to name: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, let i = accounts.firstIndex(where: { $0.id == id }) else { return }
        accounts[i].name = trimmed
        try? persist()
    }
}

extension RideStore {
    /// The rider's first name from Zoox for the account being shown (or any account), for share cards.
    var riderName: String? {
        (selectedAccount?.profileName) ?? accounts.lazy.compactMap(\.profileName).first
    }

    /// Fills in the account's name from the token or the trips; failing that, asks Zoox once in the background.
    func learnName(_ id: String, trips: [JSON]) {
        guard let i = accounts.firstIndex(where: { $0.id == id }), accounts[i].profileName == nil else { return }
        let token = tokenMap[id]?.accessToken
        if let n = token.flatMap(ZooxProfile.name(fromToken:)) ?? ZooxProfile.name(inTrips: trips) {
            print("[RideStore] rider name found in Zoox data")
            accounts[i].profileName = n
            return
        }
        guard let token, !profileLookupTried.contains(id) else { return }
        profileLookupTried.insert(id)
        Task {
            guard let n = await ZooxProfile.fetchName(token: token, transport: transport),
                  let j = accounts.firstIndex(where: { $0.id == id }) else {
                print("[RideStore] Zoox didn't share a rider name")
                return
            }
            accounts[j].profileName = n
            persistInBackground()
        }
    }

    /// Every ride across all accounts, without duplicates.
    var allRides: [Ride] {
        var seen = Set<String>()
        return accounts.flatMap(\.shownRides).filter { seen.insert($0.id).inserted }
    }

    private func resetDiagnostics() {
        requestLog = []
        lastSync = nil
        schema = []
    }

    /// Syncs every signed-in account, one after another.
    func sync() async {
        guard !status.isSyncing else { return }
        let targets = accounts.filter { tokenMap[$0.id] != nil }
        guard !targets.isEmpty else { return }
        resetDiagnostics()
        var firstError: Status?
        for a in targets {
            let result = await syncOne(a.id, multi: targets.count > 1)
            if case .error = result, firstError == nil { firstError = result }
        }
        status = firstError ?? .idle
    }

    func sync(account id: String) async {
        guard !status.isSyncing, tokenMap[id] != nil else { return }
        resetDiagnostics()
        status = await syncOne(id, multi: accounts.count > 1)
    }

    /// Re-reads every ride from the start instead of only checking for new ones.
    func rescanEverything() async {
        guard !status.isSyncing else { return }
        let targets = accounts.filter { tokenMap[$0.id] != nil }
        resetDiagnostics()
        var firstError: Status?
        for a in targets {
            let result = await syncOne(a.id, multi: targets.count > 1, full: true)
            if case .error = result, firstError == nil { firstError = result }
        }
        status = firstError ?? .idle
    }
}
