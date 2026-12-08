import Foundation

struct Place: Codable, Hashable {
    var name: String?
    var lat: Double?
    var lng: Double?

    static let empty = Place(name: nil, lat: nil, lng: nil)

    var coordinate: Coordinate? {
        guard let lat, let lng else { return nil }
        return Coordinate(lat: lat, lng: lng)
    }
}

struct Coordinate: Codable, Hashable {
    var lat: Double
    var lng: Double
}

struct Ride: Codable, Hashable, Identifiable {
    var id: String
    var startTime: Date?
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
}

struct ZooxTokens: Codable, Equatable {
    /// Firebase ID token, sent as a Bearer token to Zoox's gateway.
    var accessToken: String
    var refreshToken: String
    var expiresAt: Date
    var phoneNumber: String?
}

enum RideSource: String, Codable {
    case zoox
    case `import`
}

struct RideStoreData: Codable {
    var rides: [Ride]
    var source: RideSource
    var syncedAt: Date
}

// MARK: - Errors

enum ZooxError: LocalizedError, Equatable {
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
