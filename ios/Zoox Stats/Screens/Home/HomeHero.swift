import SwiftUI

struct HomeMetricBlocks: View {
    @Binding var selection: HomeSnapshot.Metric
    let snapshot: HomeSnapshot

    var body: some View {
        HStack(spacing: 10) {
            ForEach(HomeSnapshot.Metric.allCases) { metric in
                let selected = metric == selection
                let total = HomeFormat.short(snapshot.value(metric), metric)
                Button {
                    guard !selected else { return }
                    Haptic.tick()
                    withAnimation(.snappy) { selection = metric }
                } label: {
                    VStack(spacing: 4) {
                        RollingNumberText(metric: .homeBlock(metric), text: total)
                            .font(AppFont.display(34))
                            .foregroundStyle(selected ? Palette.onInk : Color.primary)
                        Text(metric.rawValue)
                            .font(AppFont.zoox(14, strong: true, relativeTo: .subheadline))
                            .foregroundStyle(selected ? Palette.onInk : Palette.zooxDim)
                    }
                    .lineLimit(1)
                    .minimumScaleFactor(0.55)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, minHeight: 88)
                    .background(selected ? Palette.ink : Palette.card, in: .rect(cornerRadius: 18, style: .continuous))
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel(metric.rawValue)
                .accessibilityValue(total)
                .accessibilityAddTraits(selected ? .isSelected : [])
            }
        }
    }
}

/// Colors for each Zoox city, used by the pills, the map and the growth chart.
enum CityColors {
    static func color(_ id: String) -> Color {
        switch id {
        case "sanFrancisco", "fosterCity": Color(light: 0x2F7688, dark: 0x9ED4E2)
        case "lasVegas": Palette.gold
        case "austin": Palette.danger
        case "miami": Color(light: 0x9C4F78, dark: 0xE3A3C3)
        case "atlanta": Palette.zooxDim
        case "losAngeles": Color(light: 0x5E488D, dark: 0xC3B5E3)
        default: Palette.accent
        }
    }
}

/// "All · Las Vegas 69 · San Francisco 95", each with a little colored share bar.
struct CityPills: View {
    @Binding var selection: String?
    let cities: [HomeSnapshot.City]
    let total: Int

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 8) {
                pill(id: nil, title: "All", count: nil, color: .primary, share: 0)
                ForEach(cities) { c in
                    pill(id: c.id, title: c.city, count: c.rides, color: CityColors.color(c.id), share: Double(c.rides) / Double(max(1, total)))
                }
            }
            .padding(.horizontal, 16)
        }
        .scrollIndicators(.hidden)
        .padding(.horizontal, -16)
    }

    private func pill(id: String?, title: String, count: Int?, color: Color, share: Double) -> some View {
        let on = selection == id
        return Button {
            Haptic.tick()
            withAnimation(.snappy) { selection = id }
        } label: {
            HStack(spacing: 6) {
                Text(title).font(.subheadline.weight(on ? .semibold : .medium))
                if let count, let id {
                    RollingNumberText(metric: .city(id), text: Fmt.int(count)).font(AppFont.zoox(13.5, strong: true, relativeTo: .footnote).monospacedDigit()).foregroundStyle(Palette.zooxDim)
                }
            }
            .foregroundStyle(.primary)
            .padding(.horizontal, 14)
            .frame(height: 38)
            .background(on ? Palette.soft : Palette.card, in: .capsule)
            .overlay { Capsule().strokeBorder(on ? Palette.mapTint : .clear, lineWidth: 1.5) }
            .overlay(alignment: .bottomLeading) {
                if count != nil {
                    GeometryReader { g in
                        Capsule().fill(color.opacity(0.8))
                            .frame(width: max(6, (g.size.width - 28) * share), height: 2.5)
                            .offset(x: 14, y: g.size.height - 5)
                    }
                    .allowsHitTesting(false)
                }
            }
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier("home-city-\(id ?? "all")")
    }
}

/// Totals and tappable ride dots for the selected period and city.
struct HeroCard: View {
    let metric: HomeSnapshot.Metric
    let snapshot: HomeSnapshot
    let cityName: String?
    let period: RidePeriod
    var onCities: () -> Void = {}

    var body: some View {
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text(cityName.map { "\(metric.rawValue) in \($0)" } ?? metric.rawValue)
                        .font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Palette.zooxDim)
                    let recent = snapshot.last30(metric)
                    if period == .allTime, recent > 0 {
                        HStack(spacing: 3) {
                            Image(systemName: "arrowtriangle.up.fill").font(.system(size: 8))
                            Text("\(HomeFormat.short(recent, metric)) in 30d").font(AppFont.zoox(12.5, strong: true, relativeTo: .caption).monospacedDigit())
                        }
                        .foregroundStyle(Palette.accent)
                        .padding(.horizontal, 8).padding(.vertical, 3)
                        .background(Palette.accent.opacity(0.14), in: .capsule)
                    }
                }
                RollingNumberText(metric: .total(metric), text: HomeFormat.big(snapshot.value(metric), metric))
                    .font(AppFont.display(76))
                    .foregroundStyle(Palette.accent)
                    .lineLimit(1).minimumScaleFactor(0.5)
                    .padding(.top, 2)
                Text(subtitle).font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Palette.zooxDim)

                VStack(alignment: .leading, spacing: 8) {
                    RideDotGrid(ids: snapshot.rideIDs, columns: 24, maxDots: 192)
                    HStack(spacing: 5) {
                        Circle().fill(Palette.accent).frame(width: 7, height: 7)
                        Text(dotLegend).font(AppFont.zoox(12.5, relativeTo: .caption)).foregroundStyle(Palette.zooxDim)
                    }
                }
                .padding(.top, 14)
            }
            .padding(18)

            Rectangle().fill(Palette.hairline).frame(height: 1)

            HStack(spacing: 0) {
                Button(action: onCities) {
                    StripCell(title: "Cities", chevron: true, value: "\(snapshot.cities.count)", caption: snapshot.cities.count == 1 ? "service area" : "service areas")
                }
                .buttonStyle(.plain)
                divider
                if period == .allTime {
                    StripCell(title: "Last 7 days", value: Fmt.int(snapshot.last7), caption: snapshot.last7 == 1 ? "ride" : "rides")
                } else {
                    StripCell(title: "Active days", value: Fmt.int(snapshot.activeDays), caption: snapshot.activeDays == 1 ? "day" : "days")
                }
                divider
                if period == .allTime {
                    NavigationLink(value: Route.garage) {
                        StripCell(title: "Zooxes", chevron: true, value: Fmt.int(snapshot.vehicles), caption: snapshot.vehicles == 1 ? "vehicle" : "vehicles")
                    }
                    .buttonStyle(.plain)
                } else {
                    StripCell(title: "Zooxes", value: Fmt.int(snapshot.vehicles), caption: snapshot.vehicles == 1 ? "vehicle" : "vehicles")
                }
            }
        }
        .background(Palette.card, in: .rect(cornerRadius: 26, style: .continuous))
        .animation(.snappy, value: metric)
    }

    private var divider: some View { Rectangle().fill(Palette.hairline).frame(width: 1) }

    private var subtitle: String {
        switch metric {
        case .rides: (snapshot.rides == 1 ? "ride with Zoox" : "rides with Zoox") + (period == .allTime ? snapshot.firstRide.map { " since \(Fmt.dateMedium($0))" } ?? "" : "")
        case .miles: "miles ridden · \(Fmt.fixed(snapshot.miles / Double(max(1, snapshot.rides)), 1)) mi per ride"
        case .hours: "hours on board · \(Fmt.duration(snapshot.hours * 60 / Double(max(1, snapshot.rides)))) per ride"
        }
    }

    private var dotLegend: String {
        let per = RideDotGrid.perDot(count: snapshot.rides, maxDots: 192)
        return per == 1 ? "1 dot = 1 ride · \(Fmt.int(snapshot.rides))" : "1 dot = \(per) rides · \(Fmt.int(snapshot.rides))"
    }
}

struct StripCell: View {
    let title: String
    var chevron = false
    let value: String
    let caption: String
    var countsUp = true

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 4) {
                Text(title).font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                if chevron { Image(systemName: "chevron.right").font(.system(size: 9, weight: .bold)).foregroundStyle(Palette.faint) }
            }
            Group {
                if countsUp {
                    RollingNumberText(metric: .strip(title), text: value)
                } else {
                    Text(value)
                }
            }
            .font(AppFont.zoox(24, strong: true, relativeTo: .title).monospacedDigit())
            .foregroundStyle(.primary)
            .lineLimit(1).minimumScaleFactor(0.6)
            Text(caption).font(AppFont.zoox(12.5, relativeTo: .caption)).foregroundStyle(Palette.zooxDim).lineLimit(1)
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(.rect)
    }
}

/// A grid of dots, one per ride (or per few rides once there are lots).
struct RideDotGrid: View {
    let ids: [String]
    private var count: Int { ids.count }
    var columns = 16
    var maxDots = 192

    static func perDot(count: Int, maxDots: Int) -> Int { max(1, Int((Double(count) / Double(maxDots)).rounded(.up))) }

    var body: some View {
        let per = Self.perDot(count: count, maxDots: maxDots)
        let dots = Int((Double(count) / Double(per)).rounded(.up))
        let rows = max(1, Int((Double(max(dots, columns * 4)) / Double(columns)).rounded(.up)))
        Canvas { ctx, size in
            let step = size.width / CGFloat(columns)
            let r = step * 0.36
            for i in 0 ..< rows * columns {
                let c = i % columns, row = i / columns
                let center = CGPoint(x: step * (CGFloat(c) + 0.5), y: step * (CGFloat(row) + 0.5))
                let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                ctx.fill(Path(ellipseIn: rect), with: .color(i < dots ? Palette.accent : Color.primary.opacity(0.08)))
            }
        }
        .aspectRatio(CGFloat(columns) / CGFloat(rows), contentMode: .fit)
        .overlay {
            RideDotTargets(ids: ids, per: per, rows: rows, columns: columns)
        }
    }
}

enum HomeFormat {
    static func short(_ v: Double, _ m: HomeSnapshot.Metric) -> String {
        switch m {
        case .rides: Fmt.int(Int(v))
        case .miles, .hours: v >= 100 ? Fmt.int(v) : Fmt.fixed(v, 1)
        }
    }

    static func big(_ v: Double, _ m: HomeSnapshot.Metric) -> String {
        switch m {
        case .rides: Fmt.int(Int(v))
        case .miles: v >= 1000 ? Fmt.int(v) : Fmt.fixed(v, 1)
        case .hours: v >= 100 ? Fmt.int(v) : Fmt.fixed(v, 1)
        }
    }

    static func ago(_ d: Date, now: Date = Date()) -> String {
        let s = now.timeIntervalSince(d)
        if s < 3_600 { return "\(max(1, Int(s / 60)))m ago" }
        if s < 86_400 { return "\(Int(s / 3_600))h ago" }
        if s < 86_400 * 14 { return "\(Int(s / 86_400))d ago" }
        return Fmt.dateShort(d)
    }
}
