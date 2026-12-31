import Foundation

/// Rides rebuilt from Zoox's emailed receipts, for an account that no longer exists.
/// The file names the phone number it belongs to, so the rides only ever join that account.
nonisolated struct ReceiptFile: Codable {
    static let format = "zoox-receipts-1"

    var format: String
    /// Last digits of the phone number whose account these rides belong to.
    var phoneEnding: String
    var rides: [Ride]

    /// Nil when the text is some other kind of ride file.
    static func read(_ text: String) throws -> ReceiptFile? {
        struct Header: Decodable { var format: String? }
        let data = Data(text.utf8)
        guard (try? JSONDecoder().decode(Header.self, from: data))?.format == format else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard var file = try? decoder.decode(ReceiptFile.self, from: data), !file.rides.isEmpty, file.phoneEnding.count >= 4 else {
            throw ImportError(message: "That receipt file is damaged.")
        }
        for i in file.rides.indices { file.rides[i].imported = true }
        return file
    }

    /// The receipts that aren't already among `synced`: same pickup and drop-off, started within half an hour.
    func newRides(besides synced: [Ride]) -> [Ride] {
        var seen = Set<String>()
        return rides.filter { r in
            guard seen.insert(r.id).inserted else { return false }
            return !synced.contains { s in
                guard let a = r.startTime, let b = s.startTime, abs(a.timeIntervalSince(b)) < 1800 else { return false }
                return Stats.placeKey(r.pickup) == Stats.placeKey(s.pickup) && Stats.placeKey(r.dropoff) == Stats.placeKey(s.dropoff)
            }
        }
    }
}
