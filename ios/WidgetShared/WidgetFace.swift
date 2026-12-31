import SwiftUI
import WidgetKit

/// Every size a widget comes in. The app previews all of them, so it can't rely on WidgetKit's environment.
nonisolated enum WidgetSize: String, CaseIterable, Identifiable {
    case small, medium, large, extraLargeTall, extraLarge, circular, rectangular, inline
    var id: String { rawValue }
    var isAccessory: Bool { [.circular, .rectangular, .inline].contains(self) }
}

/// A theme's colors, for light or dark mode.
struct WidgetColors {
    var background: Color
    var ink: Color
    var dim: Color
    var accent: Color
    var track: Color
    var gold: Color

    init(_ theme: WidgetTheme, dark: Bool) {
        switch theme {
        case .sage:
            self = dark ? Self.night : .init(0xCFE8E1, 0x1D1D1D, 0x4D5A57, 0x15735A, 0xB2CDC5, 0x8A6100)
        case .night: self = Self.night
        case .mint: self.init(0x66E9C2, 0x1D1D1D, 0x1F4A3D, 0x0B4A38, 0x4CCBA6, 0x5C4100)
        case .lavender: self.init(0xD7CFE8, 0x1D1D1D, 0x4E4763, 0x5E488D, 0xBDB2D6, 0x7A5600)
        case .cream: self.init(0xFFFEFC, 0x1D1D1D, 0x63605B, 0x15735A, 0xE4E1DC, 0x8A6100)
        }
    }

    private static let night = WidgetColors(0x000000, 0xF5F5F5, 0xA09C96, 0x8BDBC3, 0x2F2E2D, 0xE9B12D)

    /// When iOS tints widgets it keeps only how see-through a color is, so parts are told apart by opacity.
    static let tinted = WidgetColors(
        background: .clear, ink: .primary, dim: .primary.opacity(0.7), accent: .primary, track: .primary.opacity(0.22), gold: .primary
    )

    private init(background: Color, ink: Color, dim: Color, accent: Color, track: Color, gold: Color) {
        self.background = background
        self.ink = ink
        self.dim = dim
        self.accent = accent
        self.track = track
        self.gold = gold
    }

    private init(_ background: UInt32, _ ink: UInt32, _ dim: UInt32, _ accent: UInt32, _ track: UInt32, _ gold: UInt32) {
        func color(_ v: UInt32) -> Color {
            Color(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
        }
        self.init(background: color(background), ink: color(ink), dim: color(dim), accent: color(accent), track: color(track), gold: color(gold))
    }
}

/// Draws a design at one size. The widget and the app's preview both use it, so what you edit is what you get.
struct WidgetFace: View {
    let design: WidgetDesign
    let data: WidgetData
    let size: WidgetSize
    var now = Date()
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var mode

    private var c: WidgetColors {
        size.isAccessory || mode != .fullColor ? .tinted : WidgetColors(design.theme, dark: scheme == .dark)
    }
    private var stats: [WidgetStat] { design.stats.isEmpty ? [.rides] : design.stats }
    private var chartStat: WidgetStat { stats.first(where: \.isChartable) ?? .rides }
    private var goalProgress: Double { Double(data.ridesThisMonth(now: now)) / Double(max(1, data.monthlyGoal)) }

    var body: some View {
        switch size {
        case .circular: circular
        case .rectangular: rectangular
        case .inline: inline
        case .extraLarge:
            HStack(alignment: .top, spacing: 28) {
                home(.large)
                if design.layout != .trips { sideTrips(7) }
            }
        case .extraLargeTall:
            VStack(spacing: 18) {
                home(.large)
                if design.layout != .trips { sideTrips(4) }
            }
        case .small, .medium, .large: home(size)
        }
    }

    // MARK: Home Screen

    private func home(_ size: WidgetSize) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header(headerTitle)
            switch design.layout {
            case .numbers: numbers(size)
            case .dots: dots(size)
            case .chart: chart(size)
            case .trips: trips(size)
            case .goal: goal(size)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
    }

    private var headerTitle: String {
        switch design.layout {
        case .trips: "Latest rides"
        case .goal: now.formatted(.dateTime.month(.wide))
        // Bars and dots always cover the period, whatever the stats beside them do.
        case .chart, .dots: design.period.title
        case .numbers: stats.contains(where: \.usesPeriod) ? design.period.title : ""
        }
    }

    private func header(_ title: String) -> some View {
        HStack(spacing: 6) {
            Text("ZOOX").font(.system(size: 11, weight: .bold)).tracking(1.5).foregroundStyle(c.accent).widgetAccentable()
            Spacer(minLength: 0)
            Text(title).font(.system(size: 11, weight: .semibold)).foregroundStyle(c.dim).lineLimit(1).minimumScaleFactor(0.8)
        }
    }

    private func big(_ size: CGFloat) -> Font { .system(size: size, weight: .heavy).width(.compressed) }

    private func number(_ stat: WidgetStat, _ size: CGFloat) -> some View {
        let r = data.reading(stat, design.period, now: now)
        return VStack(alignment: .leading, spacing: 0) {
            Text(r.value).font(big(size)).foregroundStyle(c.ink).lineLimit(1).minimumScaleFactor(0.45).widgetAccentable()
            Text(r.label).font(.system(size: size >= 60 ? 15 : 12, weight: .semibold)).foregroundStyle(c.dim).lineLimit(1).minimumScaleFactor(0.7)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(r.value) \(r.label)")
    }

    private func grid(_ list: [WidgetStat], columns: Int, _ size: CGFloat, spacing: CGFloat) -> some View {
        Grid(horizontalSpacing: 14, verticalSpacing: spacing) {
            ForEach(Array(stride(from: 0, to: list.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(start ..< start + columns, id: \.self) { i in
                        if i < list.count { number(list[i], size) } else { Color.clear.frame(height: 1) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func numbers(_ size: WidgetSize) -> some View {
        let n = stats.count
        switch size {
        case .small:
            Spacer(minLength: 4)
            switch n {
            case 1: number(stats[0], 64)
            case 2:
                number(stats[0], 40)
                Spacer(minLength: 2)
                number(stats[1], 30)
            default: grid(Array(stats.prefix(4)), columns: 2, 32, spacing: 8)
            }
        case .medium:
            Spacer(minLength: 6)
            if n == 1 {
                HStack(alignment: .bottom, spacing: 18) {
                    number(stats[0], 68)
                    bars(labels: false)
                }
            } else if n <= 3 {
                grid(stats, columns: n, 48, spacing: 0)
                Spacer(minLength: 0)
            } else {
                grid(stats, columns: n == 4 ? 2 : 3, 34, spacing: 8)
            }
        default:
            if n == 1 {
                number(stats[0], 104).padding(.top, 10)
            } else {
                grid(stats, columns: 2, n > 4 ? 40 : 52, spacing: n > 4 ? 6 : 12).padding(.top, 14)
            }
            bars(labels: true).padding(.top, 16)
        }
    }

    @ViewBuilder private func chart(_ size: WidgetSize) -> some View {
        switch size {
        case .small:
            number(chartStat, 38).padding(.top, 6)
            bars(labels: design.period == .week).padding(.top, 8)
        case .medium:
            HStack(alignment: .bottom, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(stats.prefix(2)) { number($0, stats.count == 1 ? 56 : 34) }
                }
                .frame(width: 92)
                bars(labels: true)
            }
            .padding(.top, 10)
        default:
            grid(Array(stats.prefix(3)), columns: min(3, stats.count), 46, spacing: 0).padding(.top, 14)
            bars(labels: true).padding(.top, 18)
            if stats.count > 3 {
                grid(Array(stats.dropFirst(3)), columns: 3, 30, spacing: 0).padding(.top, 16)
            }
        }
    }

    private func bars(labels: Bool) -> some View {
        let list = data.bars(chartStat, design.period, now: now)
        let top = max(list.map(\.value).max() ?? 0, 0.001)
        let dense = list.count > 14
        return HStack(alignment: .bottom, spacing: dense ? 2 : 5) {
            ForEach(list) { bar in
                VStack(spacing: 4) {
                    GeometryReader { geo in
                        let height = bar.value > 0 ? max(5, geo.size.height * bar.value / top) : 3
                        RoundedRectangle(cornerRadius: dense ? 2 : 4, style: .continuous)
                            .fill(bar.value > 0 ? c.accent : c.track)
                            .frame(height: height)
                            .frame(maxHeight: .infinity, alignment: .bottom)
                    }
                    if labels {
                        // Laid over a fixed line, so a two-digit day doesn't widen its thin bar.
                        Color.clear.frame(height: 11).overlay {
                            Text(bar.label).font(.system(size: 10, weight: .semibold)).foregroundStyle(c.dim).fixedSize()
                        }
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(chartStat.title) chart, \(design.period.title)")
        .anchorPreference(key: WidgetPlot.self, value: .bounds) { (.bars(list), $0) }
    }

    // MARK: Dots

    private var rideDots: WidgetDots { WidgetDots(rides: data.rides(in: design.period, now: now).count, colors: c) }

    @ViewBuilder private func dots(_ size: WidgetSize) -> some View {
        switch size {
        case .small:
            number(stats[0], 34).padding(.top, 4)
            rideDots.padding(.top, 4)
        case .medium:
            HStack(alignment: .bottom, spacing: 18) {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(stats.prefix(2)) { number($0, stats.count == 1 ? 56 : 34) }
                }
                .frame(width: 92)
                rideDots
            }
            .padding(.top, 10)
        default:
            grid(Array(stats.prefix(3)), columns: min(3, stats.count), 46, spacing: 0).padding(.top, 14)
            rideDots.padding(.top, 14)
            if stats.count > 3 {
                grid(Array(stats.dropFirst(3)), columns: 3, 30, spacing: 0).padding(.top, 14)
            }
        }
    }

    // MARK: Trips

    @ViewBuilder private func trips(_ size: WidgetSize) -> some View {
        if data.rides.isEmpty {
            Spacer()
            Text("No rides yet").font(.system(size: 15, weight: .semibold)).foregroundStyle(c.dim)
        } else if size == .small {
            latestTrip(data.rides[0])
        } else if size == .medium {
            tripRows(0 ..< 3)
        } else if self.size == .extraLarge {
            HStack(alignment: .top, spacing: 28) {
                VStack(spacing: 0) { tripRows(0 ..< 7) }
                VStack(spacing: 0) { tripRows(7 ..< 14) }
            }
        } else {
            tripRows(0 ..< (self.size == .extraLargeTall ? 12 : 7))
        }
    }

    private func latestTrip(_ r: WidgetRide) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Spacer(minLength: 0)
            Text(day(r)).font(big(34)).foregroundStyle(c.ink).lineLimit(1).minimumScaleFactor(0.6).widgetAccentable()
            if design.showsPlaces {
                Text("\(r.from) → \(r.to)").font(.system(size: 13, weight: .semibold)).foregroundStyle(c.ink).lineLimit(2).privacySensitive()
            }
            Text(facts(r)).font(.system(size: 12, weight: .medium)).foregroundStyle(c.dim).lineLimit(1).minimumScaleFactor(0.7)
        }
    }

    private func tripRows(_ range: Range<Int>) -> some View {
        ForEach(Array(range), id: \.self) { i in
            // Empty slots keep their height, so a short history still lines up at the top.
            Group {
                if i < data.rides.count { tripRow(data.rides[i]) } else { Color.clear }
            }
            .frame(maxHeight: .infinity)
        }
    }

    private func tripRow(_ r: WidgetRide) -> some View {
        HStack(spacing: 10) {
            RoundedRectangle(cornerRadius: 2).fill(c.accent).frame(width: 3).frame(maxHeight: 28).widgetAccentable()
            VStack(alignment: .leading, spacing: 1) {
                if design.showsPlaces {
                    Text("\(r.from) → \(r.to)").font(.system(size: 13, weight: .semibold)).foregroundStyle(c.ink).lineLimit(1).privacySensitive()
                    Text(facts(r)).font(.system(size: 11, weight: .medium)).foregroundStyle(c.dim).lineLimit(1)
                } else {
                    Text(facts(r)).font(.system(size: 13, weight: .semibold)).foregroundStyle(c.ink).lineLimit(1)
                }
            }
            Spacer(minLength: 4)
            Text(day(r)).font(.system(size: 12, weight: .semibold)).foregroundStyle(c.dim).fixedSize()
        }
    }

    private func sideTrips(_ count: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            header("Latest rides")
            if data.rides.isEmpty {
                Text("No rides yet").font(.system(size: 15, weight: .semibold)).foregroundStyle(c.dim).frame(maxHeight: .infinity)
            } else {
                tripRows(0 ..< count)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: size == .extraLargeTall ? 190 : .infinity, alignment: .topLeading)
    }

    private func day(_ r: WidgetRide) -> String {
        r.localDay?.formatted(.dateTime.month(.abbreviated).day()) ?? "No date"
    }

    private func facts(_ r: WidgetRide) -> String {
        var bits: [String] = []
        if let m = r.miles { bits.append("\(WidgetData.decimal(m)) mi") }
        if let m = r.minutes { bits.append("\(Int(m.rounded())) min") }
        return bits.isEmpty ? "Zoox ride" : bits.joined(separator: " · ")
    }

    // MARK: Goal

    @ViewBuilder private func goal(_ size: WidgetSize) -> some View {
        switch size {
        case .small:
            ring(line: 11, 38).padding(.top, 10).frame(maxWidth: .infinity, maxHeight: .infinity)
        case .medium:
            HStack(spacing: 22) {
                ring(line: 11, 36).frame(width: 104)
                grid(Array(stats.prefix(4)), columns: 2, 34, spacing: 6)
            }
            .frame(maxHeight: .infinity)
            .padding(.top, 6)
        default:
            VStack(spacing: 14) {
                ring(line: 18, 64)
                grid(Array(stats.prefix(6)), columns: 3, 38, spacing: 6)
            }
            .padding(.top, 14)
        }
    }

    private func ring(line: CGFloat, _ text: CGFloat) -> some View {
        let done = goalProgress >= 1
        return ZStack {
            Circle().stroke(c.track, lineWidth: line)
            Circle().trim(from: 0, to: min(1, max(0.001, goalProgress)))
                .stroke(done ? c.gold : c.accent, style: StrokeStyle(lineWidth: line, lineCap: .round))
                .rotationEffect(.degrees(-90))
                .widgetAccentable()
            VStack(spacing: -2) {
                Text("\(data.ridesThisMonth(now: now))").font(big(text)).foregroundStyle(c.ink)
                Text("of \(data.monthlyGoal)").font(.system(size: text > 50 ? 15 : 11, weight: .semibold)).foregroundStyle(c.dim)
            }
        }
        .padding(line / 2)
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(data.ridesThisMonth(now: now)) of \(data.monthlyGoal) rides this month")
    }

    // MARK: Lock Screen

    @ViewBuilder private var circular: some View {
        if design.layout == .goal {
            ring(line: 6, 24)
        } else {
            let stat = design.layout == .trips ? .rides : stats[0]
            let r = data.reading(stat, design.layout == .trips ? .all : design.period, now: now)
            ZStack {
                Circle().fill(.primary.opacity(0.14))
                VStack(spacing: -1) {
                    Image(systemName: stat.symbol).font(.system(size: 11, weight: .bold))
                    Text(r.value).font(big(24)).lineLimit(1).minimumScaleFactor(0.5).widgetAccentable()
                    Text(r.label.split(separator: " ").first.map(String.init) ?? "").font(.system(size: 9, weight: .semibold)).lineLimit(1)
                }
                .padding(.horizontal, 7)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(r.value) \(r.label)")
        }
    }

    @ViewBuilder private var rectangular: some View {
        VStack(alignment: .leading, spacing: 1) {
            switch design.layout {
            case .trips:
                Text("Latest ride").font(.system(size: 12, weight: .bold)).widgetAccentable()
                if let r = data.rides.first {
                    Text(design.showsPlaces ? "\(r.from) → \(r.to)" : day(r)).font(.headline).lineLimit(1).privacySensitive(design.showsPlaces)
                    Text(design.showsPlaces ? "\(day(r)) · \(facts(r))" : facts(r)).font(.caption).foregroundStyle(c.dim).lineLimit(1)
                } else {
                    Text("No rides yet").font(.headline)
                }
            case .chart:
                HStack(spacing: 10) {
                    number(chartStat, 28).frame(width: 58)
                    bars(labels: false)
                }
            case .dots:
                HStack(spacing: 10) {
                    number(stats[0], 28).frame(width: 52)
                    WidgetDots(rides: data.rides(in: design.period, now: now).count, colors: c, minStep: 7, legendSize: 10)
                }
            case .goal, .numbers:
                let list = design.layout == .goal ? [.monthGoal] + stats.filter { $0 != .monthGoal } : stats
                Text(design.layout == .goal || !headerTitle.isEmpty ? headerTitle : "Zoox").font(.system(size: 12, weight: .bold)).widgetAccentable()
                HStack(spacing: 10) { ForEach(list.prefix(3)) { number($0, 28) } }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
    }

    private var inline: some View {
        let text: String = switch design.layout {
        case .trips: data.rides.first.map { "Last ride \(day($0)) · \(facts($0))" } ?? "No rides yet"
        case .goal: "\(data.ridesThisMonth(now: now)) of \(data.monthlyGoal) rides"
        case .numbers, .chart, .dots:
            stats.prefix(2).map { stat in
                let r = data.reading(stat, design.period, now: now)
                return "\(r.value) \(r.label)"
            }.joined(separator: " · ")
        }
        return Label(text, systemImage: "car.side.fill")
    }
}

/// The editor overlays controls at the plotted bounds. WidgetKit keeps the
/// normal widget tap behavior and the same rendered design.
enum WidgetPlot: PreferenceKey {
    case bars([WidgetBar])
    case dots(DotPlan)

    typealias Value = (WidgetPlot, Anchor<CGRect>)?
    static var defaultValue: Value { nil }
    static func reduce(value: inout Value, nextValue: () -> Value) {
        if let next = nextValue() { value = next }
    }
}
