import SwiftUI

/// Big section heading with an optional subtitle and a blue-style link on the right.
struct HomeSectionHeader: View {
    let title: String
    var subtitle: String?
    var action: (title: String, run: () -> Void)?
    var link: (title: String, route: Route)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(AppFont.zoox(22, strong: true, relativeTo: .title2)).foregroundStyle(.primary)
                if let subtitle { Text(subtitle).font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Palette.zooxDim) }
            }
            Spacer()
            if let action {
                Button(action.title, action: action.run)
                    .font(AppFont.zoox(17, relativeTo: .body))
                    .foregroundStyle(Palette.accent)
            }
            if let link {
                NavigationLink(link.title, value: link.route)
                    .font(AppFont.zoox(17, relativeTo: .body))
                    .foregroundStyle(Palette.accent)
            }
        }
        .padding(.horizontal, 4)
        .padding(.bottom, -12)
    }
}

/// "Last 14 days · 3 today" with a bar per day.
struct RecentBarsCard: View {
    let days: [ChartPoint]
    private var daily: [Int] { days.map { $0.ids.count } }

    var body: some View {
        let total = daily.reduce(0, +)
        let today = daily.last ?? 0
        VStack(alignment: .leading, spacing: 4) {
            NavigationLink(value: Route.trips(title: "Last 14 days", ids: days.flatMap(\.ids))) {
                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Last 14 days").font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                        Spacer()
                        if today > 0 {
                            HStack(spacing: 4) {
                                Circle().fill(Palette.accent).frame(width: 6, height: 6)
                                Text("\(today) today").font(AppFont.zoox(13.5, strong: true, relativeTo: .footnote)).foregroundStyle(Palette.accent)
                            }
                        }
                    }
                    RollingNumberText(metric: .last14Days, text: Fmt.int(total)).font(AppFont.zoox(34, strong: true, relativeTo: .title).monospacedDigit())
                    Text(total == 1 ? "ride" : "rides").font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Palette.zooxDim)
                }
            }
            Spacer(minLength: 8)
            HStack(alignment: .bottom, spacing: 3) {
                let top = max(1, daily.max() ?? 1)
                ForEach(Array(daily.enumerated()), id: \.offset) { _, v in
                    if v == 0 {
                        Capsule().fill(Color.primary.opacity(0.12)).frame(height: 2).frame(maxWidth: .infinity)
                    } else {
                        RoundedRectangle(cornerRadius: 2, style: .continuous)
                            .fill(Palette.accent)
                            .frame(maxWidth: .infinity)
                            .frame(height: max(5, 44 * CGFloat(v) / CGFloat(top)))
                    }
                }
            }
            .frame(height: 44, alignment: .bottom)
            .chartColumns(days)
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .cardSurface(radius: 22)
    }
}

/// "+89 · from 300 to 389 rides" with a stepped line over 90 days.
struct GrowthMiniCard: View {
    let series: [Int]
    let days: [ChartPoint]

    var body: some View {
        let first = series.first ?? 0, last = series.last ?? 0
        VStack(alignment: .leading, spacing: 4) {
            NavigationLink(value: Route.trips(title: "Last 90 days", ids: days.flatMap(\.ids))) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Ride growth · 90 days").font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                    RollingNumberText(metric: .growth90Days, text: "+\(Fmt.int(last - first))")
                        .font(AppFont.zoox(34, strong: true, relativeTo: .title).monospacedDigit())
                        .foregroundStyle(Palette.accent)
                    Text("from \(Fmt.int(first)) to \(Fmt.rides(last))").font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Palette.zooxDim)
                        .lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Spacer(minLength: 8)
            StepSpark(values: series).frame(height: 44)
                .chartColumns(zip(days, series.dropFirst()).map { day, total in
                    ChartPoint(title: day.title, ids: day.ids, context: "\(Fmt.rides(total)) to date")
                })
        }
        .padding(14)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .cardSurface(radius: 22)
    }
}

/// A stepped line with a soft fill under it.
struct StepSpark: View {
    let values: [Int]
    var color: Color = Palette.accent

    var body: some View {
        GeometryReader { g in
            let lo = Double(values.min() ?? 0), hi = Double(max((values.max() ?? 1), Int(lo) + 1))
            let pts: [CGPoint] = values.enumerated().map { i, v in
                CGPoint(
                    x: g.size.width * CGFloat(i) / CGFloat(max(1, values.count - 1)),
                    y: g.size.height * (1 - CGFloat((Double(v) - lo) / (hi - lo))) * 0.9 + g.size.height * 0.05
                )
            }
            let line = Path { p in
                guard let f = pts.first else { return }
                p.move(to: f)
                for pt in pts.dropFirst() {
                    p.addLine(to: CGPoint(x: pt.x, y: p.currentPoint?.y ?? pt.y))
                    p.addLine(to: pt)
                }
            }
            ZStack {
                Path { p in
                    p.addPath(line)
                    p.addLine(to: CGPoint(x: g.size.width, y: g.size.height))
                    p.addLine(to: CGPoint(x: 0, y: g.size.height))
                    p.closeSubpath()
                }
                .fill(LinearGradient(colors: [color.opacity(0.25), color.opacity(0)], startPoint: .top, endPoint: .bottom))
                line.stroke(color, style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
            }
        }
        .accessibilityHidden(true)
    }
}

/// The mint "Your week so far" banner.
struct WeekSoFarCard: View {
    let week: HomeSnapshot.Week

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            NavigationLink(value: Route.shareWeek) {
                VStack(alignment: .leading, spacing: 4) {
                    Label("Your week so far", systemImage: "sparkles")
                        .font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                    Text(range).font(AppFont.zoox(28, strong: true, relativeTo: .title)).foregroundStyle(.primary)
                        .lineLimit(1).minimumScaleFactor(0.7)
                    Text(detail).font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Color.primary.opacity(0.8)).lineLimit(1).minimumScaleFactor(0.8)
                    Text(week.isBest ? "Your biggest week yet" : week.rides == 0 ? "No rides yet this week" : "Keep it rolling")
                        .font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Palette.zooxDim)
                }
            }
            .buttonStyle(PressScaleStyle())
            .accessibilityIdentifier("home-week")
            Spacer(minLength: 0)
            HStack(alignment: .bottom, spacing: 3) {
                let top = max(1, week.perDay.max() ?? 1)
                ForEach(Array(week.perDay.enumerated()), id: \.offset) { _, v in
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(v == 0 ? Color.primary.opacity(0.12) : Palette.accent)
                        .frame(width: 7, height: v == 0 ? 3 : max(6, 26 * CGFloat(v) / CGFloat(top)))
                }
            }
            .frame(height: 26, alignment: .bottom)
            .padding(.vertical, 6)
            .chartColumns(week.days)
            NavigationLink(value: Route.shareWeek) { RowChevron().frame(minHeight: 44) }
                .accessibilityLabel("Share week")
        }
        .padding(16)
        .background {
            LinearGradient(
                colors: [Palette.soft, Palette.soft, Palette.card],
                startPoint: .topLeading, endPoint: .bottomTrailing
            )
            .background(Palette.card)
        }
        .clipShape(.rect(cornerRadius: 22, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.clear, lineWidth: 0) }
    }

    private var range: String {
        let cal = Stats.calendar
        let sameMonth = cal.component(.month, from: week.start) == cal.component(.month, from: week.end)
        let end = sameMonth ? "\(cal.component(.day, from: week.end))" : Fmt.dateShort(week.end)
        return "\(Fmt.dateShort(week.start)) – \(end)"
    }

    private var detail: String {
        var parts = ["\(week.rides) \(week.rides == 1 ? "ride" : "rides")", Fmt.miles(week.miles)]
        if let c = week.mainCity { parts.append(c) }
        return parts.joined(separator: " · ")
    }
}
