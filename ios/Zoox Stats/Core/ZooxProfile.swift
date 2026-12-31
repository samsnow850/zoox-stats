import Foundation

/// Finds the rider's first name from what Zoox already gives us, so share cards can say
/// "Alex's week" without typing. Zoox has no documented profile API, so this tries, in order:
/// the sign-in token's claims, the trip data itself, then a few likely profile endpoints.
nonisolated enum ZooxProfile {
    /// Keys that hold a person's name.
    private static let nameKeys: Set<String> = [
        "firstname", "first_name", "givenname", "given_name", "preferredname", "preferred_name",
        "displayname", "display_name", "fullname", "full_name", "ridername", "rider_name",
        "passengername", "passenger_name", "customername", "customer_name", "username",
    ]

    /// Parent objects where a plain "name" means the person, not a place.
    private static let personParents = ["user", "rider", "passenger", "customer", "profile", "account", "me", "member", "guest"]

    /// The first word of a name, tidied: "alex  smith" → "Alex".
    static func tidy(_ raw: String) -> String? {
        let t = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard t.count >= 2, t.count <= 40, !t.contains("@"), t.rangeOfCharacter(from: .decimalDigits) == nil,
              let first = t.split(separator: " ").first else { return nil }
        let word = String(first)
        return word.prefix(1).uppercased() + word.dropFirst()
    }

    /// The "name" claim in a Firebase ID token, when Zoox set one.
    static func name(fromToken jwt: String) -> String? {
        let parts = jwt.split(separator: ".")
        guard parts.count >= 2 else { return nil }
        var b64 = String(parts[1]).replacingOccurrences(of: "-", with: "+").replacingOccurrences(of: "_", with: "/")
        while b64.count % 4 != 0 { b64 += "=" }
        guard let data = Data(base64Encoded: b64), let json = try? JSON.parse(data: data) else { return nil }
        for key in ["name", "given_name", "displayName"] {
            if let s = json[key]?.stringValue, let n = tidy(s) { return n }
        }
        return nil
    }

    /// Looks through JSON (a trip, or a profile response) for the rider's name.
    static func name(in json: JSON, parent: String = "", depth: Int = 0) -> String? {
        guard depth < 6 else { return nil }
        if let entries = json.objectEntries {
            for (key, value) in entries {
                let k = key.lowercased()
                if let s = value.stringValue {
                    if nameKeys.contains(k), let n = tidy(s) { return n }
                    if k == "name", personParents.contains(where: { parent.contains($0) }), let n = tidy(s) { return n }
                }
            }
            for (key, value) in entries where value.isObject || value.arrayValue != nil {
                if let n = name(in: value, parent: key.lowercased(), depth: depth + 1) { return n }
            }
        } else if let items = json.arrayValue {
            for item in items.prefix(5) {
                if let n = name(in: item, parent: parent, depth: depth + 1) { return n }
            }
        }
        return nil
    }

    static func name(inTrips trips: [JSON]) -> String? {
        for t in trips.prefix(10) {
            if let n = name(in: t) { return n }
        }
        return nil
    }

    /// Asks a few likely profile endpoints. Any failure just means "not found".
    @concurrent
    static func fetchName(token: String, transport: HTTPTransport = ZooxClient.urlSessionTransport) async -> String? {
        for path in ["/users/me", "/riders/me", "/me", "/profile", "/account"] {
            guard let url = URL(string: ZooxConfig.apiBase + path) else { continue }
            let req = HTTPRequest(
                url: url, method: "GET",
                headers: ["accept": "application/json", "authorization": "Bearer \(token)", "user-agent": ZooxConfig.userAgent],
                body: nil
            )
            guard let res = try? await transport(req), res.status == 200,
                  let json = try? JSON.parse(data: res.body) else { continue }
            if let n = name(in: json, parent: "profile") {
                print("[ZooxProfile] found name at \(path)")
                return n
            }
        }
        return nil
    }
}
