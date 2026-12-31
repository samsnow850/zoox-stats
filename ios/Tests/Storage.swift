import Foundation

@main struct Storage {
    static func main() async throws {
        let root = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
        let documents = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        guard documents.resolvingSymlinksInPath().path == root.appendingPathComponent("Documents").resolvingSymlinksInPath().path else {
            fatalError("Test documents folder is not isolated")
        }
        switch CommandLine.arguments[2] {
        case "create":
            precondition(LibraryFile.load() == nil)
            let ride = Ride(id: "local", pickupTime: Date(timeIntervalSince1970: 1700000000),
                            pickup: Place(name: "Museum"), dropoff: Place(name: "Library"))
            let account = Account(id: "demo", name: "Test", source: .import, rides: [ride], tripNotes: ["local":"Meeting"])
            try LibraryFile.save(Library(accounts: [account], selectedId: account.id), order: 1)
        case "delete":
            guard let before = LibraryFile.load() else { fatalError("Missing saved history") }
            precondition(before.selectedId == "demo" && before.accounts[0].tripNotes?["local"] == "Meeting")
            precondition(before.accounts[0].rides.first?.pickupTime == Date(timeIntervalSince1970: 1700000000))
            var after = before
            after.accounts[0].removeRide("local")
            try await withThrowingTaskGroup(of: Void.self) { group in
                for n in 1...24 { group.addTask { await LibraryFile.saveInBackground(before, order: n) } }
                try LibraryFile.save(after, order: 25)
                try await group.waitForAll()
            }
            await LibraryFile.saveInBackground(before, order: 2)
        case "verify":
            guard let saved = LibraryFile.load() else { fatalError("Library missing after relaunch") }
            precondition(saved.accounts.count == 1 && saved.accounts[0].shownRides.isEmpty)
            precondition(saved.accounts[0].tripNotes?["local"] == nil)
            let url = documents.appendingPathComponent("zoox-library.json")
            try Data("{invalid".utf8).write(to: url)
            precondition(LibraryFile.load() == nil)
            print("Restart, concurrent writes, deletion and corrupt library checks passed")
        default: fatalError("Unexpected storage phase")
        }
    }
}
