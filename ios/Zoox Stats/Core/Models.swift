import Foundation

nonisolated struct Place: Codable, Hashable {
    var name: String?
    var lat: Double?
    var lng: Double?

    static let empty = Place(name: nil, lat: nil, lng: nil)

    var coordinate: Coordinate? {
        guard let lat, let lng else { return nil }
        return Coordinate(lat: lat, lng: lng)
    }
}

nonisolated struct Coordinate: Codable, Hashable {
    var lat: Double
    var lng: Double
}

nonisolated struct Ride: Codable, Hashable, Identifiable {
    var id: String
    /// Trip summary time (request creation) and actual pickup are separate events.
    var startTime: Date?
    var pickupTime: Date?
    /// Older imports sometimes copied the pickup into startTime without a request.
    var hasRequestTime: Bool?
    var endTime: Date?
    var miles: Double?
    var durationMinutes: Double?
    var amountCents: Int?
    var plate: String?
    var vehicleName: String?
    var pickup: Place
    var dropoff: Place
    /// Route points in travel order, when the trip carried coordinates for it.
    var path: [Coordinate]?
    /// True for a ride added from an emailed receipt instead of a sync.
    var imported: Bool?
    /// The city on the receipt, for rides whose places have no coordinates.
    var city: String?

    // Keep the stable fleet identity separate from the name shown to riders.
    var vehicleKey: String? { (vehicleName ?? plate)?.lowercased() }
    var displayPlate: String? {
        guard let value = plate?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else { return nil }
        return value.uppercased()
    }
    var vehicleDisplayName: String { displayPlate ?? "Zoox" }

    var hasMapData: Bool {
        (path?.count ?? 0) >= 2 || pickup.coordinate != nil || dropoff.coordinate != nil
    }

    /// Older caches used the request time for both ends of a ride.
    var displayDropoffTime: Date? {
        guard let startTime, let endTime else { return endTime }
        guard endTime > startTime, endTime >= (pickupTime ?? startTime) else { return nil }
        return endTime
    }

    var isImported: Bool { imported == true }
}

nonisolated struct ZooxTokens: Codable, Equatable {
    /// Firebase ID token, sent as a Bearer token to Zoox's gateway.
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var phoneNumber: String?
}

nonisolated enum RideSource: String, Codable {
    case zoox
    case `import`
}

nonisolated struct RideStoreData: Codable {
    var rides: [Ride]
    var source: RideSource
    var syncedAt: Date
}

/// One Zoox account (or an imported file) and the rides saved for it.
nonisolated struct Account: Codable, Identifiable, Hashable {
    var id: String
    var name: String
    var phoneNumber: String?
    var source: RideSource?
    var syncedAt: Date?
    var rides: [Ride] = []
    /// Ids of trips Zoox has finished with (completed or cancelled). A sync stops at a page made only of these.
    var settledIds: [String]?
    /// When every trip was last downloaded from the start. Syncs in between only fetch what's new.
    var fullScanAt: Date?
    /// The rider's first name, found in their Zoox data (see ZooxProfile). Nil when Zoox didn't share it.
    var profileName: String?
    /// Rides from emailed receipts. Kept apart from `rides` so a sync or rescan never replaces them.
    var importedRides: [Ride]?
    /// True after the rider signs out. Imported rides hide until they sign back in.
    var signedOut: Bool?
    /// Local only. Kept outside Ride so refreshes preserve notes and exports omit them.
    var tripNotes: [String: String]?

    mutating func removeRide(_ id: String) {
        rides.removeAll { $0.id == id }
        if signedOut != true { importedRides?.removeAll { $0.id == id } }
        tripNotes?[id] = nil
    }

    /// Every ride this account shows.
    var shownRides: [Ride] { signedOut == true ? rides : rides + (importedRides ?? []) }
}

/// Everything saved on this phone: every account, and which one the app is showing.
nonisolated struct Library: Codable {
    var accounts: [Account]
    /// nil shows every account together.
    var selectedId: String?
}

// MARK: - Errors

nonisolated enum ZooxError: LocalizedError, Equatable {
    /// The user has no usable Zoox session and must sign in again.
    case loginRequired(String)
    /// Zoox's edge refused the request (HTTP 403 with no API error body).
    case blocked
    /// Anything else that went wrong talking to Zoox.
    case api(String, status: Int?)

    static let blockedMessage =
        "Zoox is refusing requests from this app right now. Nothing is wrong with your account. "
        + "You can import a ride-history file instead, and try syncing again later."

    static let expired = ZooxError.loginRequired("Zoox sign-in expired. Reconnect your Zoox account.")

    var errorDescription: String? {
        switch self {
        case let .loginRequired(message): return message
        case .blocked: return ZooxError.blockedMessage
        case let .api(message, _): return message
        }
    }
}
