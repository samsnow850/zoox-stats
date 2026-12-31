import SwiftUI

/// Rides per day, one row per month. Brighter means more rides that day.
struct ActivityCalendar: View {
    let data: Selectors.Heatmap
    let months: [Selectors.MonthSection]

    private let gap: CGFloat = 2.5
    private let labelWidth: CGFloat = 30

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            GeometryReader { geo in
                let cell = max(5, min(11, ((geo.size.width - labelWidth - 30 * gap) / 31).rounded(.down)))
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(data.months.enumerated()), id: \.offset) { _, month in
                        let key = String(month.cells.first?.date.prefix(7) ?? "")
                        HStack(spacing: 0) {
                            let label = Text(month.label)
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(Palette.zooxDim)
                                .frame(width: labelWidth, height: 20, alignment: .leading)
                                .contentShape(.rect)
                            if let section = months.first(where: { $0.id == key }) {
                                NavigationLink(value: Route.trips(title: section.title, ids: section.rides.map(\.id))) { label }
                                    .buttonStyle(.plain)
                                    .accessibilityLabel("\(section.title), \(Fmt.rides(section.rides.count))")
                            } else {
                                label
                            }
                            HStack(spacing: gap) {
                                ForEach(month.cells, id: \.date) { c in
                                    RoundedRectangle(cornerRadius: max(1.5, cell / 3), style: .continuous)
                                        .fill(fill(level(c.count)))
                                        .frame(width: cell, height: cell)
                                }
                            }
                            .frame(height: 20)
                            .overlay { ChartColumns(points: data.points, range: month.range) }
                        }
                    }
                }
            }
            .frame(height: CGFloat(data.months.count) * 20)
            HStack(spacing: 4) {
                Text("Less").font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.zooxDim)
                ForEach(0 ..< 5, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 3, style: .continuous).fill(fill(i)).frame(width: 10, height: 10)
                }
                Text("More").font(.system(size: 10, weight: .medium)).foregroundStyle(Palette.zooxDim)
            }
        }
    }

    private func level(_ count: Int) -> Int {
        count == 0 ? 0 : max(1, Int((Double(count) / Double(max(1, data.max)) * 4).rounded(.up)))
    }

    private func fill(_ level: Int) -> Color {
        level == 0 ? Color.primary.opacity(0.08) : Palette.accent.opacity([0.0, 0.35, 0.55, 0.78, 1.0][min(4, level)])
    }
}
