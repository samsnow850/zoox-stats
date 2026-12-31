import Foundation
import PDFKit

// Store dependencies isolated from the real Keychain, app group, geocoder and filesystem.
@MainActor enum TokenVault {
    static var values = [String: ZooxTokens]()
    static func load(id: String) -> ZooxTokens? { values[id] }
    static func save(_ tokens: ZooxTokens, id: String) throws { values[id] = tokens }
    static func clear(id: String) { values[id] = nil }
}
@MainActor enum LibraryFile {
    static var snapshot: Library?
    static var fail = false
    static var order = -1
    static func load() -> Library? { snapshot }
    static func save(_ value: Library, order: Int) throws {
        if fail { throw CocoaError(.fileWriteOutOfSpace) }
        guard order > self.order else { return }
        self.order = order
        snapshot = value
    }
    static func saveInBackground(_ value: Library, order: Int) async { try? save(value, order: order) }
}
enum RideFile {
    static func load() -> RideStoreData? { nil }
    static func clear() {}
}
enum WidgetBridge {
    static var last = [Ride]()
    static func update(rides: [Ride], goal: Int) { last = rides }
}
struct PlaceGeocoder {
    func coordinate(for name: String) -> Coordinate? { nil }
    func needsLookup(_ name: String) -> Bool { false }
    func lookup(_ names: [String]) async -> Bool { false }
}

@main
struct Integration {
    @MainActor static func main() async throws {
        let transport: HTTPTransport = { request in
            precondition(request.method == "GET")
            let id = request.headers["authorization"] == "Bearer first" ? "one" : "two"
            let body = #"[{"id":"\#(id)","pickup":"Hotel","dropoff":"Park","pickupTime":"2026-05-10T09:00:00Z","dropoffTime":"2026-05-10T09:10:00Z","miles":3,"status":"COMPLETED","rider":{"firstName":"Test"}}]"#
            return HTTPResponse(status: 200, body: Data(body.utf8))
        }
        let store = RideStore(transport: transport)
        precondition(store.ready && store.accounts.isEmpty)
        for (token, number) in [("first", "5550101"), ("second","5550102")] {
            await store.connect(ZooxTokens(accessToken: token, refreshToken: "fixture", expiresAt: .distantFuture, phoneNumber: number))
        }
        precondition(store.accounts.count == 2 && store.rides.count == 2)
        let libraryOrder = LibraryFile.order
        let widgets = WidgetBridge.last
        let tokenIDs = Set(TokenVault.values.keys)
        precondition(DemoAccount.signIn(phone: "2025550147", password: "wrong") == nil)
        precondition(DemoAccount.signIn(phone: "2025550199", password: "RideDemo120") == nil)
        let sampleAccount = DemoAccount.signIn(phone: "+1 (202) 555-0147", password: "RideDemo120")!
        let demo = RideStore(demoAccount: sampleAccount)
        precondition(demo.isDemo && !demo.isConnected && demo.rides.count == 120)
        precondition(Set(demo.rides.map(\.id)).count == 120 && Set(demo.rides.compactMap(\.city)).count == 2)
        precondition(demo.rides.allSatisfy { $0.path?.first == $0.pickup.coordinate && $0.path?.last == $0.dropoff.coordinate })
        demo.setNote("Demo only", for: "demo-1")
        try demo.deleteRide("demo-0")
        await demo.connect(ZooxTokens(accessToken: "demo", refreshToken: "demo", expiresAt: .distantFuture))
        precondition(!demo.isConnected && demo.rides.count == 119)
        precondition(LibraryFile.order == libraryOrder && WidgetBridge.last == widgets && Set(TokenVault.values.keys) == tokenIDs)
        let fresh = RideStore(demoAccount: DemoAccount.signIn(phone: "2025550147", password: "RideDemo120")!)
        precondition(fresh.rides.count == 120 && fresh.notes.isEmpty && store.rides.count == 2)
        print("Demo login, route data, isolation and reset passed")
        let first = store.accounts[0].id
        store.select(first)
        precondition(store.rides.map(\.id) == ["one"] && WidgetBridge.last == store.rides)
        await store.sync()
        precondition(store.requestLog.count == 2 && store.allRides.count == 2)
        await store.rescanEverything()
        precondition(store.requestLog.count == 2 && store.accounts.allSatisfy { $0.fullScanAt != nil })
        store.setNote("private note", for: "one")
        LibraryFile.fail = true
        do { try store.deleteRide("one"); preconditionFailure("Expected failed save") } catch {}
        LibraryFile.fail = false
        precondition(store.notes["one"] == "private note" && store.rides.count == 1)
        try store.deleteRide("one")
        precondition(store.rides.isEmpty && store.notes.isEmpty && store.allRides.count == 1)
        await store.rescanEverything()
        precondition(store.rides.count == 1)
        store.disconnect(first)
        precondition(store.tokens == nil && store.rides.count == 1)
        store.select(nil)
        precondition(store.rides.count == 2)
        print("Multi-account connection, sync, rescan, rollback, deletion and disconnect passed")

        var ride = store.rides[0]
        ride.amountCents = 1234
        ride.pickup.name = "Hotel, \"North\""
        ride.vehicleName = "Blue"
        ride.city = "Las Vegas"
        let empty = await MapLayerBuilder.build(rides: [], year: nil)
        precondition(empty.routes.isEmpty && empty.places.isEmpty && empty.routeRegion == nil)
        var road = ride
        road.pickup = Place(name: "Hotel", lat: 36.111, lng: -115.171)
        road.dropoff = Place(name: "Park", lat: 36.121, lng: -115.175)
        let repeated = (0..<500).map { i in
            var sample = road
            sample.id = String(i)
            return sample
        }
        let mapped = await MapLayerBuilder.build(rides: repeated, year: 2026)
        precondition(mapped.count == 500 && mapped.routes.count == 1 && mapped.routes[0].rides == 500)
        precondition(mapped.places.count == 2 && mapped.places.allSatisfy { $0.count == 500 })
        precondition(mapped.miles == 1500 && mapped.routeRegion != nil && mapped.placeRegion != nil)
        precondition(!ZoneGeometry.all.isEmpty && ZoneGeometry.all.allSatisfy { $0.border.count >= 3 && $0.area.squareMiles > 0 })
        var receipt = road
        receipt.imported = true
        let receiptMap = await MapLayerBuilder.build(rides: [receipt], year: nil)
        precondition(receiptMap.routes.isEmpty && receiptMap.places.count == 2)
        print("Map aggregation, service areas, places and receipt handling passed")
        let csv = try Exporter.csv([ride])
        let csvText = try String(contentsOf: csv, encoding: .utf8)
        let sample = try RideImport.parse(String(contentsOfFile: "../../examples/rides.csv", encoding: .utf8))
        precondition(sample.count == 2 && sample.allSatisfy { $0.pickup.coordinate != nil && $0.dropoff.coordinate != nil && $0.pickupTime != nil })
        let imported = try RideImport.parse(csvText)[0]
        precondition(imported.id == ride.id && imported.pickup == ride.pickup && imported.dropoff == ride.dropoff)
        precondition(imported.pickupTime == ride.pickupTime && imported.endTime == ride.endTime)
        precondition(imported.amountCents == ride.amountCents && imported.vehicleName == ride.vehicleName && imported.city == ride.city)
        let legacy = try RideImport.parse("Date,Start time,End time,Pickup,Drop-off,Fare (USD),Trip ID\r\n2026-04-05,8:15 AM,8:45 AM,Hotel,Airport,12.75,legacy")[0]
        precondition(legacy.durationMinutes == 30 && legacy.amountCents == 1275)
        print("CSV round trip and legacy import passed")
        let now = DateParsing.parse("2026-12-01T12:00:00Z")!
        for (status, phase) in [("REQUESTED", LivePhase.finding), ("DRIVING_TO_PICKUP", .toPickup), ("ARRIVED", .atPickup), ("RIDING", .riding)] {
            let raw = try JSON.parse(#"{"id":"sample","status":"\#(status)","pickupTime":"2026-12-01T11:50:00Z"}"#)
            let trip = LiveTripParser.liveTrip(raw, accountId: "a", now: now)
            precondition(trip?.phase == phase)
            if phase == .riding { precondition(trip?.pickedUpAt == now.addingTimeInterval(-600)) }
        }
        for status in ["INACTIVE", "CANCELLED", "FINISHED", "COMPLETED", "NOT_ACTIVE", "UNKNOWN"] {
            precondition(!LiveTripParser.isActive(status: status))
        }
        print("Trip phases and riding duration passed")
        let many = (0..<45).map { i in
            var r = ride
            r.id = String(i)
            r.dropoff.name = "Destination \(i)"
            return r
        }
        let pdf = try Exporter.pdf(many, title: "Sample history")
        let document = PDFDocument(url: pdf)!
        precondition(document.pageCount == 4 && document.string?.contains("Destination 44") == true)
        print("PDF export passed")
        for malformed in ["", "{bad", "[]", "not a file", "id,pickup\n", "{}", "null"] {
            do { try store.importText(malformed); preconditionFailure("Invalid data accepted") }
            catch is ImportError {}
        }
        LibraryFile.fail = true
        do { try store.importText(csvText); preconditionFailure("Expected disk failure") } catch {}
        LibraryFile.fail = false
        precondition(store.accounts.count == 2 && store.account(RideStore.importedId) == nil)
        let initialCount = store.allRides.count
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        receipt.id = "receipt"
        receipt.startTime = now
        let receipts = ReceiptFile(format: ReceiptFile.format, phoneEnding: "0102", rides: [receipt, receipt])
        let data = try encoder.encode(receipts)
        let receiptText = String(decoding: data, as: UTF8.self)
        try store.importText(receiptText)
        try store.importText(receiptText)
        precondition(store.allRides.count == initialCount + 1)
        let other = receiptText.replacingOccurrences(of: "0102", with: "9999")
        do { try store.importText(other); preconditionFailure("Wrong account") }
        catch is ImportError {}
        let failedSync = RideStore(transport: { _ in HTTPResponse(status: 403, body: Data()) })
        await failedSync.sync()
        if case .error(.blocked, _) = failedSync.status {} else { preconditionFailure("Missing blocked state") }
        precondition(failedSync.allRides.count == store.allRides.count)
        print("Malformed imports, receipt ownership, deduplication and offline history passed")
        try store.clearData()
        precondition(store.allRides.isEmpty && WidgetBridge.last.isEmpty)
        precondition(store.accounts.count == 2)
        let info = NSDictionary(contentsOfFile: "../Info.plist")!
        let routes = info["CFBundleURLTypes"] as? [[String: Any]]
        let schemes = routes?.first?["CFBundleURLSchemes"] as? [String]
        precondition(schemes?.contains("zooxstats") == true)
        for file in ["../Zoox Stats.entitlements", "../ZooxWidget.entitlements"] {
            let config = NSDictionary(contentsOfFile: file)!
            let groups = config["com.apple.security.application-groups"] as? [String]
            precondition(groups?.contains(WidgetData.groupId) == true)
        }
        let presets = WidgetDesign.presets
        let saved = try JSONEncoder().encode(presets)
        let restored = try JSONDecoder().decode([WidgetDesign].self, from: saved)
        precondition(restored == presets && Set(presets.map(\.layout)) == Set(WidgetLayout.allCases))
        for layout in WidgetLayout.allCases {
            let host = URL(string: "zooxstats://\(layout.rawValue)")?.host()
            precondition(host.flatMap(WidgetLayout.init(rawValue:)) == layout)
        }
        for s in WidgetStat.allCases {
            for p in WidgetPeriod.allCases {
                let reading = WidgetData.sample.reading(s, p, now: .now)
                precondition(!reading.value.isEmpty)
                _ = WidgetData.sample.bars(s, p, now: .now)
            }
        }
        try await checkLiveTracking()
        print("Widget readings passed in \(TimeZone.current.identifier)")
    }
}
