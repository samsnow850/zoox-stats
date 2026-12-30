import AppIntents
import SwiftUI
import WidgetKit

/// A design as it appears in the widget's own edit screen.
struct WidgetDesignEntity: AppEntity {
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Widget"
    static let defaultQuery = WidgetDesignQuery()

    var id: String
    var name: String
    var detail: String
    var displayRepresentation: DisplayRepresentation { .init(title: "\(name)", subtitle: "\(detail)") }

    init(_ design: WidgetDesign) {
        id = design.id
        name = design.name
        switch design.layout {
        case .trips: detail = "Latest rides"
        case .goal: detail = "Rides this month"
        case .chart, .numbers, .dots: detail = design.stats.map(\.title).joined(separator: ", ") + " · " + design.period.title
        }
    }
}

struct WidgetDesignQuery: EntityQuery {
    func entities(for identifiers: [String]) async throws -> [WidgetDesignEntity] {
        identifiers.compactMap { WidgetDesigns.find($0) }.map(WidgetDesignEntity.init)
    }

    func suggestedEntities() async throws -> IntentItemCollection<WidgetDesignEntity> {
        let mine = WidgetDesigns.load().map(WidgetDesignEntity.init)
        let ready = WidgetDesign.presets.map(WidgetDesignEntity.init)
        guard !mine.isEmpty else { return .init(items: ready) }
        return .init(sections: [.init("My widgets", items: mine), .init("Ready-made", items: ready)])
    }

    func defaultResult() async -> WidgetDesignEntity? { WidgetDesignEntity(.fallback) }
}

/// Changes a design's time span for one placed widget only.
enum PeriodChoice: String, AppEnum {
    case design, week, month, year, all
    static let typeDisplayRepresentation: TypeDisplayRepresentation = "Time"
    static let caseDisplayRepresentations: [PeriodChoice: DisplayRepresentation] = [
        .design: "Same as the widget", .week: "Last 7 days", .month: "This month", .year: "This year", .all: "All time"
    ]
}

struct ChooseWidgetIntent: WidgetConfigurationIntent {
    static let title: LocalizedStringResource = "Zoox Stats"
    static let description = IntentDescription("Choose which of your Zoox stats to show.")

    @Parameter(title: "Widget") var design: WidgetDesignEntity?
    @Parameter(title: "Time", default: .design) var period: PeriodChoice

    /// Looked up fresh each time, so edits made in the app reach widgets already on the Home Screen.
    var resolved: WidgetDesign {
        var out = design.flatMap { WidgetDesigns.find($0.id) } ?? .fallback
        if let p = WidgetPeriod(rawValue: period.rawValue) { out.period = p }
        return out
    }
}

struct RideEntry: TimelineEntry {
    var date: Date
    var design: WidgetDesign
    /// nil until the app has saved something.
    var data: WidgetData?
}

struct RideProvider: AppIntentTimelineProvider {
    func placeholder(in context: Context) -> RideEntry { RideEntry(date: .now, design: .fallback, data: .sample) }

    func snapshot(for intent: ChooseWidgetIntent, in context: Context) async -> RideEntry {
        let saved = WidgetData.load()
        let useSample = context.isPreview && saved?.rides.isEmpty != false
        return RideEntry(date: .now, design: intent.resolved, data: useSample ? .sample : saved)
    }

    func timeline(for intent: ChooseWidgetIntent, in context: Context) async -> Timeline<RideEntry> {
        let now = Date(), design = intent.resolved, data = WidgetData.load()
        let dates = [now] + (data?.refreshDates(after: now) ?? [])
        return Timeline(entries: dates.map { RideEntry(date: $0, design: design, data: data) }, policy: .atEnd)
    }
}

struct RideWidgetView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.colorScheme) private var scheme
    let entry: RideEntry

    var body: some View {
        let colors = WidgetColors(entry.design.theme, dark: scheme == .dark)
        Group {
            if let data = entry.data {
                WidgetFace(design: entry.design, data: data, size: size, now: entry.date)
            } else if size == .inline || size == .circular {
                Label("Open Zoox Stats", systemImage: "car.side.fill").labelStyle(size: size)
            } else {
                VStack(alignment: .leading, spacing: 6) {
                    Image(systemName: "car.side.fill")
                    Text("Open Zoox Stats to load your rides").font(.caption.weight(.semibold))
                }
                .foregroundStyle(size.isAccessory ? .primary : colors.ink)
            }
        }
        .containerBackground(for: .widget) { colors.background }
        .widgetURL(URL(string: "zooxstats://\(entry.design.layout.rawValue)"))
    }

    private var size: WidgetSize {
        switch family {
        case .systemMedium: return .medium
        case .systemLarge: return .large
        case .systemExtraLarge: return .extraLarge
        case .accessoryCircular: return .circular
        case .accessoryRectangular: return .rectangular
        case .accessoryInline: return .inline
        default:
            if #available(iOS 27.0, *), family == .systemExtraLargePortrait { return .extraLargeTall }
            return .small
        }
    }
}

private extension View {
    @ViewBuilder func labelStyle(size: WidgetSize) -> some View {
        if size == .circular { labelStyle(.iconOnly) } else { labelStyle(.titleAndIcon) }
    }
}

struct ZooxRidesWidget: Widget {
    private var families: [WidgetFamily] {
        var out: [WidgetFamily] = [
            .systemSmall, .systemMedium, .systemLarge, .systemExtraLarge, .accessoryCircular, .accessoryRectangular, .accessoryInline
        ]
        if #available(iOS 27.0, *) { out.append(.systemExtraLargePortrait) }
        return out
    }

    var body: some WidgetConfiguration {
        // Same kind as the first, fixed widget, so ones already on a Home Screen keep working.
        AppIntentConfiguration(kind: "ZooxRidesWidget", intent: ChooseWidgetIntent.self, provider: RideProvider()) { entry in
            RideWidgetView(entry: entry)
        }
        .configurationDisplayName("Zoox Stats")
        .description("Rides, miles, hours, trip history and more. Touch and hold it to choose what it shows.")
        .supportedFamilies(families)
    }
}

@main
struct ZooxWidgetBundle: WidgetBundle {
    var body: some Widget { ZooxRidesWidget() }
}
