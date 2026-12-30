import Charts
import SwiftUI

/// This week / month / year against the last one, measured up to the same point.
struct CompareCard: View {
    @Environment(RideStore.self) private var store
    @State private var period: Compare.Period = .month

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionLabel(title: "Compare")
            VStack(alignment: .leading, spacing: 16) {
                PillSegments(selection: $period, options: Compare.Period.allCases.map { .init(value: $0, title: $0.rawValue) }, compact: true)
                .accessibilityIdentifier("compare-period")

                let now = Date()
                if let r = Compare.result(store.rides, period: period, now: now) {
                    chart(r)
                    NavigationLink("View both periods", value: comparisonTrips(now: now))
                        .font(.zooxSmall)
                    VStack(spacing: 0) {
                        row("Rides", now: Double(r.current.rides), before: Double(r.previousToDate.rides), full: Double(r.previousFull.rides)) { Fmt.int($0) }
                        divider
                        row("Distance", now: r.current.miles, before: r.previousToDate.miles, full: r.previousFull.miles) { Fmt.miles($0) }
                        divider
                        row("Time", now: r.current.minutes, before: r.previousToDate.minutes, full: r.previousFull.minutes) { Fmt.duration($0) }
                        divider
                        row("Places", now: Double(r.current.places), before: Double(r.previousToDate.places), full: Double(r.previousFull.places)) { Fmt.int($0) }
                    }
                    Text("\(period.thisLabel) so far vs \(period.lastLabel.lowercased()) up to the same point. Full \(period.lastLabel.lowercased()) in gray.")
                        .font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                }
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface()
            .animation(.snappy, value: period)
        }
    }

    private func comparisonTrips(now: Date) -> Route {
        let cal = Stats.calendar
        let start = cal.dateInterval(of: period.component, for: now)?.start ?? now
        let previous = cal.date(byAdding: period.component, value: -1, to: start) ?? start
        let ids = store.rides.filter { ride in
            guard let day = Stats.localDay(ride) else { return false }
            return day >= previous && day <= now
        }.map(\.id)
        return .trips(title: "This and last \(period.rawValue.lowercased())", ids: ids)
    }

    private var divider: some View { Rectangle().fill(Palette.hairline).frame(height: 1) }

    private func row(_ label: String, now: Double, before: Double, full: Double, fmt: (Double) -> String) -> some View {
        let current = VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(AppFont.zoox(14, relativeTo: .subheadline))
                .foregroundStyle(Palette.zooxDim)
            RollingNumberText(metric: .comparison(label), text: fmt(now))
                .font(AppFont.zoox(18, strong: true, relativeTo: .body).monospacedDigit())
        }
        let badge = DeltaPill(delta: Compare.change(now, before), minimumWidth: 84)

        return ViewThatFits(in: .horizontal) {
            HStack(spacing: 12) {
                current
                Spacer(minLength: 0)
                VStack(alignment: .trailing, spacing: 3) {
                    Text("vs \(fmt(before))").font(.footnote.monospacedDigit()).foregroundStyle(Palette.zooxDim)
                    Text("of \(fmt(full))").font(.caption.monospacedDigit()).foregroundStyle(Palette.faint)
                }
                badge
            }
            // Preserve both comparison values at accessibility sizes and on narrow screens.
            VStack(alignment: .leading, spacing: 6) {
                HStack {
                    current
                    Spacer(minLength: 8)
                    badge
                }
                Text("vs \(fmt(before)) of \(fmt(full))")
                    .font(.footnote.monospacedDigit()).foregroundStyle(Palette.zooxDim)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.vertical, 12)
        .accessibilityElement(children: .combine)
    }

    private func chart(_ r: Compare.Result) -> some View {
        let current = Array(r.currentSeries.prefix(r.elapsedSteps))
        return Chart {
            ForEach(Array(r.previousSeries.enumerated()), id: \.offset) { i, v in
                LineMark(x: .value("Step", i + 1), y: .value("Rides", v), series: .value("Period", "last"))
                    .foregroundStyle(Color.primary.opacity(0.28))
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 4]))
                    .interpolationMethod(.monotone)
            }
            ForEach(Array(current.enumerated()), id: \.offset) { i, v in
                AreaMark(x: .value("Step", i + 1), y: .value("Rides", v))
                    .foregroundStyle(LinearGradient(colors: [Palette.accent.opacity(0.3), .clear], startPoint: .top, endPoint: .bottom))
                    .interpolationMethod(.monotone)
                LineMark(x: .value("Step", i + 1), y: .value("Rides", v), series: .value("Period", "this"))
                    .foregroundStyle(Palette.accent)
                    .lineStyle(StrokeStyle(lineWidth: 3, lineCap: .round))
                    .interpolationMethod(.monotone)
            }
            if let lastValue = current.last {
                PointMark(x: .value("Step", current.count), y: .value("Rides", lastValue))
                    .foregroundStyle(Palette.accent)
                    .symbolSize(60)
            }
        }
        .chartOverlay { proxy in
            PlotTapArea(plot: proxy.plotFrame, label: "Explore comparison") { x in
                guard let step = proxy.value(atX: x, as: Double.self) else { return nil }
                let index = min(r.stepCount - 1, max(0, Int(step.rounded()) - 1))
                return ChartSelection(count: r.stepCount, start: index, readings: r.readings)
            }
        }
        .chartYAxis {
            AxisMarks(position: .leading) { _ in
                AxisGridLine().foregroundStyle(Palette.hairline)
                AxisValueLabel().font(.caption2).foregroundStyle(Palette.zooxDim)
            }
        }
        .chartXAxis {
            AxisMarks { v in
                AxisValueLabel {
                    if let i = v.as(Int.self) {
                        Text(xLabel(i, period: r.period)).font(.caption2).foregroundStyle(Palette.zooxDim)
                    }
                }
            }
        }
        .chartLegend(.hidden)
        .frame(height: 150)
        .overlay(alignment: .topLeading) {
            HStack(spacing: 12) {
                legend(Palette.accent, r.period.thisLabel)
                legend(Color.primary.opacity(0.35), r.period.lastLabel)
            }
            .offset(x: 28, y: -2).allowsHitTesting(false)
        }
        .accessibilityLabel("\(r.period.thisLabel): \(Fmt.rides(r.current.rides)). \(r.period.lastLabel) by now: \(r.previousToDate.rides).")
    }

    private func legend(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            Capsule().fill(color).frame(width: 12, height: 3)
            Text(text).font(.caption2.weight(.semibold)).foregroundStyle(Palette.zooxDim)
        }
    }

    private func xLabel(_ i: Int, period: Compare.Period) -> String {
        switch period {
        case .week:
            // Axis marks can land outside 1...7 (e.g. 0); a negative index used to crash here.
            guard (1 ... 7).contains(i), Fmt.weekdaysShort.count == 7 else { return "" }
            let idx = ((i - 1 + Stats.calendar.firstWeekday - 1) % 7 + 7) % 7
            return Fmt.weekdaysShort[idx]
        case .month: return i >= 1 ? "\(i)" : ""
        case .year: return (1 ... 12).contains(i) ? Fmt.monthsShort[i - 1] : ""
        }
    }
}
