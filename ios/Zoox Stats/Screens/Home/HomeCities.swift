import Charts
import SwiftUI

/// A dotted map of the US with a glowing pin on every city you've ridden in.
struct DottedCitiesMap: View {
    let cities: [HomeSnapshot.City]
    let points: [ChartPoint]
    @Environment(\.inspectChart) private var inspect

    var body: some View {
        let top = max(1, cities.map(\.rides).max() ?? 1)
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    let r = size.width / 48 * 0.22
                    for d in USOutline.dots {
                        let c = CGPoint(x: d.x * size.width, y: d.y * size.height)
                        ctx.fill(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(Color.primary.opacity(0.16)))
                    }
                }
                ForEach(Array(cities.enumerated()), id: \.element.id) { i, c in
                    let u = USOutline.unit(lat: c.center.lat, lng: c.center.lng)
                    let color = CityColors.color(c.id)
                    let size = 12 + 8 * CGFloat(c.rides) / CGFloat(top)
                    let point = CGPoint(x: u.x * w, y: u.y * h)
                    // Cities close together (San Francisco and Foster City) stack their labels.
                    let crowded = cities.prefix(i).contains { o in
                        let v = USOutline.unit(lat: o.center.lat, lng: o.center.lng)
                        return abs(v.x - u.x) < 0.08 && abs(v.y - u.y) < 0.08
                    }
                    Circle()
                        .fill(RadialGradient(colors: [color.opacity(0.4), color.opacity(0)], center: .center, startRadius: 0, endRadius: 30))
                        .frame(width: 60, height: 60)
                        .position(point)
                        .allowsHitTesting(false)
                    Button { inspect?.wrappedValue = ChartSelection(points, at: i) } label: {
                        HStack(spacing: 4) {
                            Circle().fill(color).frame(width: size, height: size)
                                .overlay(Circle().stroke(Palette.card, lineWidth: 2))
                            Text(c.city).font(AppFont.zoox(12.5, strong: true, relativeTo: .caption)).foregroundStyle(.primary)
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(Palette.card.opacity(0.8), in: .capsule)
                                .fixedSize()
                                .offset(y: crowded ? 18 : 0)
                        }
                        .frame(minHeight: 32).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(c.city), \(Fmt.rides(c.rides))")
                    .fixedSize()
                    .frame(width: size, alignment: .leading)
                    .position(point)
                }
            }
        }
        .aspectRatio(1.65, contentMode: .fit)
        .accessibilityElement(children: .contain)
    }
}

/// Cumulative rides over time: one bold line for everything, thinner ones per city.
struct RideGrowthCard: View {
    enum Span: String, CaseIterable, Identifiable {
        case all = "All time", year = "1 year", quarter = "90 days"
        var id: String { rawValue }
        var days: Double? {
            switch self {
            case .all: nil
            case .year: 365
            case .quarter: 90
            }
        }
    }

    let lines: [HomeSnapshot.GrowthLine]
    let rides: [Ride]
    @State private var span: Span = .all

    var body: some View {
        let total = lines.first
        let cal = Stats.calendar
        let cutoff = span.days.flatMap { cal.date(byAdding: .day, value: 1 - Int($0), to: cal.startOfDay(for: Date())) }
        let visibleRides = rides.filter { ride in Stats.localDay(ride).map { $0 >= (cutoff ?? .distantPast) } ?? false }
        let startTotal = cutoff.flatMap { c in total?.points.last { $0.date < c }?.total } ?? 0
        let endTotal = total?.points.last?.total ?? 0
        let since = cutoff ?? total?.points.first?.date

        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Rides, ever").font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                    RollingNumberText(metric: .growthTotal, text: Fmt.int(endTotal)).font(AppFont.zoox(34, strong: true, relativeTo: .title).monospacedDigit())
                    if let since {
                        Text("+\(Fmt.int(endTotal - startTotal)) since \(Fmt.dateMedium(since))")
                            .font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Palette.accent)
                    }
                }
                Spacer()
                Menu {
                    Picker("Range", selection: $span) {
                        ForEach(Span.allCases) { Text($0.rawValue).tag($0) }
                    }
                } label: {
                    HStack(spacing: 5) {
                        Text(span.rawValue).font(AppFont.zoox(15, relativeTo: .subheadline))
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                    }
                    .foregroundStyle(.primary)
                    .padding(.horizontal, 14).frame(height: 36)
                    .background(Palette.card, in: .capsule)
                    .overlay { Capsule().strokeBorder(Palette.hairline, lineWidth: 1) }
                }
                .accessibilityIdentifier("home-growth-range")
            }
            if let since {
                chart(start: since).frame(height: 190).padding(.top, 14)
                NavigationLink("View rides in range", value: Route.trips(title: span.rawValue, ids: visibleRides.map(\.id)))
                    .font(.zooxSmall)
            }
            if lines.count > 1 {
                HStack(spacing: 14) {
                    ForEach(lines.dropFirst()) { l in
                        HStack(spacing: 5) {
                            Circle().fill(CityColors.color(l.id)).frame(width: 7, height: 7)
                            Text(l.label).font(AppFont.zoox(12.5, relativeTo: .caption)).foregroundStyle(Palette.zooxDim)
                            Text(Fmt.int(l.points.last?.total ?? 0)).font(AppFont.zoox(12.5, strong: true, relativeTo: .caption))
                        }
                    }
                }
                .padding(.top, 8)
            }
        }
        .padding(16)
        .cardSurface(radius: 22)
    }

    private func visible(_ line: HomeSnapshot.GrowthLine, start: Date, end: Date) -> [(date: Date, total: Int)] {
        var points = line.points.filter { $0.date >= start && $0.date <= end }
        if points.first?.date != start {
            points.insert((start, line.points.last { $0.date < start }?.total ?? 0), at: 0)
        }
        if let last = points.last, last.date < end { points.append((end, last.total)) }
        return points
    }

    private func selection(date: Date, start: Date, end: Date) -> ChartSelection {
        let cal = Stats.calendar
        let count = (cal.dateComponents([.day], from: start, to: end).day ?? 0) + 1
        let day = cal.startOfDay(for: date)
        let next = cal.date(byAdding: .day, value: 1, to: day) ?? day
        let nearest = date.timeIntervalSince(day) < next.timeIntervalSince(date) ? day : next
        let offset = cal.dateComponents([.day], from: start, to: nearest).day ?? 0
        let groups = Dictionary(grouping: rides, by: Stats.localDay)
        return ChartSelection(count: count, start: min(count - 1, max(0, offset))) { i in
            let selected = cal.date(byAdding: .day, value: i, to: start) ?? start
            let totals = lines.map { line in
                let n = line.points.last { $0.date <= selected }?.total ?? 0
                return line.id == "all" ? "\(Fmt.rides(n)) to date" : "\(line.label) \(n)"
            }
            return [.day(selected, ids: groups[selected]?.map(\.id) ?? [], context: totals.joined(separator: " · "))]
        }
    }

    private func chart(start: Date) -> some View {
        let today = Stats.calendar.startOfDay(for: Date())
        let end = max(today, lines.first?.points.last?.date ?? start, start)
        return Chart {
            ForEach(lines) { l in
                let pts = visible(l, start: start, end: end)
                let isTotal = l.id == "all"
                ForEach(Array(pts.enumerated()), id: \.offset) { _, p in
                    if isTotal {
                        AreaMark(x: .value("Date", p.date), y: .value("Rides", p.total))
                            .foregroundStyle(LinearGradient(colors: [Palette.accent.opacity(0.22), Palette.accent.opacity(0)], startPoint: .top, endPoint: .bottom))
                            .interpolationMethod(.stepEnd)
                    }
                    LineMark(x: .value("Date", p.date), y: .value("Rides", p.total), series: .value("City", l.id))
                        .foregroundStyle(isTotal ? Palette.accent : CityColors.color(l.id))
                        .lineStyle(StrokeStyle(lineWidth: isTotal ? 3 : 1.5, lineCap: .round, lineJoin: .round))
                        .interpolationMethod(.stepEnd)
                }
            }
        }
        .chartOverlay { proxy in
            PlotTapArea(plot: proxy.plotFrame, label: "Explore daily ride growth") { x in
                guard let date = proxy.value(atX: x, as: Date.self) else { return nil }
                return selection(date: date, start: start, end: end)
            }
        }
        .chartLegend(.hidden)
        .chartYAxis {
            AxisMarks(position: .trailing) { _ in
                AxisGridLine(stroke: StrokeStyle(lineWidth: 1, dash: [3, 4])).foregroundStyle(Palette.hairline)
                AxisValueLabel().font(.caption2).foregroundStyle(Palette.zooxDim)
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).year(.twoDigits)).font(.caption2).foregroundStyle(Palette.zooxDim)
            }
        }
        .animation(.snappy, value: span)
    }
}
