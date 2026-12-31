import Foundation

// Zoox's mobile apps sign users in with Firebase phone auth and then call a private gateway
// with the resulting ID token. None of this is a documented, supported API, so everything
// here may change or be blocked without notice.

nonisolated enum ZooxConfig {
    static let apiBase = "https://mobile-gateway.prod.zooxapps.com/v1"
    static let tripsPath = "/trips/"
    static let tokenURL = "https://securetoken.googleapis.com/v1/token"
    static let userAgent = "ZooxStats/1.0 (personal ride recap)"
    static let firebaseSDKVersion = "10.14.1"

    // The four Firebase values live in ZooxSecrets.swift, which is not committed.
    static let apiKey = ZooxSecrets.apiKey
    static let authDomain = ZooxSecrets.authDomain
    static let projectId = ZooxSecrets.projectId
    static let messagingSenderId = ZooxSecrets.messagingSenderId

    /// Origin the sign-in page is loaded under, so Firebase accepts the domain.
    static var authOrigin: URL? { authDomain.isEmpty ? nil : URL(string: "https://\(authDomain)") }

    static var isConfigured: Bool { !apiKey.isEmpty && !authDomain.isEmpty && !projectId.isEmpty && !messagingSenderId.isEmpty }
}
