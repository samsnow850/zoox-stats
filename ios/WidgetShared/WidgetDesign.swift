import Foundation

nonisolated enum WidgetLayout: String, Codable, CaseIterable, Identifiable {
    case numbers, dots, chart, trips, goal
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

nonisolated enum WidgetTheme: String, Codable, CaseIterable, Identifiable {
    case sage, night, mint, lavender, cream
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
}

/// A widget the rider made, or one of the ready-made ones. It has no size: every design draws at every size.
nonisolated struct WidgetDesign: Codable, Hashable, Identifiable {
    var id: String
    var name: String
    var layout: WidgetLayout
    /// In order: the first is the biggest, and the only one the smallest widgets have room for.
    var stats: [WidgetStat]
    var period: WidgetPeriod
    var theme: WidgetTheme = .sage
    /// Off keeps pickup and drop-off names out of trip lists.
    var showsPlaces = true

    static let maxStats = 6

    static let presets: [WidgetDesign] = [
        .init(id: "preset.overview", name: "Overview", layout: .numbers, stats: [.rides, .miles, .hours, .weekStreak], period: .all),
        .init(id: "preset.dots", name: "Ride dots", layout: .dots, stats: [.rides, .miles, .hours], period: .all),
        .init(id: "preset.rides", name: "Total rides", layout: .numbers, stats: [.rides], period: .all),
        .init(id: "preset.miles", name: "Miles", layout: .numbers, stats: [.miles], period: .all, theme: .mint),
        .init(id: "preset.hours", name: "Hours", layout: .numbers, stats: [.hours], period: .all, theme: .lavender),
        .init(id: "preset.trips", name: "Trip history", layout: .trips, stats: [.rides], period: .all),
        .init(id: "preset.year", name: "My year", layout: .chart, stats: [.rides, .miles, .hours], period: .year, theme: .night),
        .init(id: "preset.goal", name: "Monthly goal", layout: .goal, stats: [.miles, .hours, .weekStreak], period: .month),
        .init(id: "preset.week", name: "Last 7 days", layout: .chart, stats: [.miles, .rides], period: .week, theme: .cream)
    ]
    static var fallback: WidgetDesign { presets[0] }
    var isPreset: Bool { id.hasPrefix("preset.") }
}

/// The rider's own designs, in the shared App Group so the app and the widgets both see them.
nonisolated enum WidgetDesigns {
    private static let key = "widget.designs.v1"
    private static var defaults: UserDefaults? { UserDefaults(suiteName: WidgetData.groupId) }

    static func load() -> [WidgetDesign] {
        guard let data = defaults?.data(forKey: key) else { return [] }
        return (try? JSONDecoder().decode([WidgetDesign].self, from: data)) ?? []
    }

    static func save(_ designs: [WidgetDesign]) {
        guard let defaults, let data = try? JSONEncoder().encode(designs) else { return }
        defaults.set(data, forKey: key)
    }

    static func find(_ id: String) -> WidgetDesign? {
        load().first { $0.id == id } ?? WidgetDesign.presets.first { $0.id == id }
    }
}
