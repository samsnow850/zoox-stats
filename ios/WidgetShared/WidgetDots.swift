import SwiftUI
import WidgetKit

/// How a number of rides turns into dots that fit a space: as few rides per dot, and as big a dot, as there's room for.
nonisolated struct DotPlan: Equatable {
    var perDot: Int
    var columns: Int
    var rows: Int
    /// From one dot's center to the next.
    var step: CGFloat
    var dots: Int

    init(rides: Int, in size: CGSize, minStep: CGFloat, maxStep: CGFloat = 22) {
        func columns(_ step: CGFloat) -> Int { max(1, Int((size.width / step + 0.001).rounded(.down))) }
        func rows(_ step: CGFloat) -> Int { max(1, Int((size.height / step + 0.001).rounded(.down))) }

        let most = columns(minStep) * rows(minStep)
        perDot = max(1, Int((Double(rides) / Double(most)).rounded(.up)))
        dots = Int((Double(rides) / Double(perDot)).rounded(.up))

        // Fewer columns make bigger dots, so take the fewest that still hold them all.
        let widest = columns(minStep)
        var cols = min(widest, max(1, Int((size.width / maxStep).rounded(.up))))
        while cols < widest, cols * rows(size.width / CGFloat(cols)) < dots { cols += 1 }
        self.columns = cols
        // A space shorter than one dot would otherwise be overdrawn.
        var step = min(size.width / CGFloat(cols), max(size.height, 1))
        // Stretching the dots to the full width can cost the last row they need.
        if cols * rows(step) < dots { step = min(minStep, step) }
        self.step = step
        // Empty dots finish the last row, and give a new rider something to fill.
        let needed = Int((Double(dots) / Double(cols)).rounded(.up))
        self.rows = min(rows(step), max(needed, 4))
    }

    var legend: String { perDot == 1 ? "1 dot = 1 ride" : "1 dot = \(perDot) rides" }
}

/// The Overview's ride dots, sized to whatever space a widget has, with what one dot stands for underneath.
struct WidgetDots: View {
    let rides: Int
    let colors: WidgetColors
    var minStep: CGFloat = 10
    var legendSize: CGFloat = 11

    var body: some View {
        GeometryReader { geo in
            let gap: CGFloat = 5, line = legendSize + 3
            let plan = DotPlan(rides: rides, in: CGSize(width: geo.size.width, height: max(1, geo.size.height - line - gap)), minStep: minStep)
            VStack(alignment: .leading, spacing: gap) {
                Canvas { context, _ in
                    let r = plan.step * 0.36
                    for i in 0 ..< plan.rows * plan.columns {
                        let x = plan.step * (CGFloat(i % plan.columns) + 0.5), y = plan.step * (CGFloat(i / plan.columns) + 0.5)
                        let dot = Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2))
                        context.fill(dot, with: .color(i < plan.dots ? colors.accent : colors.track))
                    }
                }
                .frame(width: plan.step * CGFloat(plan.columns), height: plan.step * CGFloat(plan.rows))
                .widgetAccentable()
                .anchorPreference(key: WidgetPlot.self, value: .bounds) { (.dots(plan), $0) }
                Text(plan.legend).font(.system(size: legendSize, weight: .semibold)).foregroundStyle(colors.dim)
                    .lineLimit(1).minimumScaleFactor(0.7).frame(height: line)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(rides) rides, \(plan.legend)")
        }
    }
}
