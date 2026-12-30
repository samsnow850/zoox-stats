import Foundation
import os

/// Names the rider gave their places ("Home", "Work"), keyed by `Stats.placeKey`.
/// Read from any thread, because stats are worked out off the main thread too.
nonisolated enum PlaceNicknames {
    private static let defaultsKey = "zoox.nicknames.v1"
    private static let state = OSAllocatedUnfairLock<[String: String]>(
        initialState: (UserDefaults.standard.dictionary(forKey: defaultsKey) as? [String: String]) ?? [:]
    )

    static let suggestions = ["Home", "Work", "Gym", "School", "Airport"]

    static var all: [String: String] { state.withLock { $0 } }

    static func name(for key: String) -> String? { state.withLock { $0[key] } }

    static func set(_ name: String?, for key: String) {
        let trimmed = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let next = state.withLock { (map: inout [String: String]) -> [String: String] in
            map[key] = trimmed.isEmpty ? nil : trimmed
            return map
        }
        UserDefaults.standard.set(next, forKey: defaultsKey)
        print("[Places] nickname for \(key) = \(trimmed.isEmpty ? "(removed)" : trimmed)")
    }

    /// SF Symbol for a nickname.
    static func symbol(for name: String) -> String {
        switch name.lowercased() {
        case "home": return "house.fill"
        case "work", "office": return "briefcase.fill"
        case "gym": return "dumbbell.fill"
        case "school", "campus", "university": return "graduationcap.fill"
        case "airport": return "airplane"
        default: return "star.fill"
        }
    }
}
