import Foundation

/// Membership travels with the plotted value, including empty buckets.
nonisolated struct ChartPoint: Hashable {
    let title: String
    let ids: [String]
    var context: String? = nil
    var comparison: Compare.Period? = nil

    static func day(_ date: Date, ids: [String], context: String? = nil) -> Self {
        Self(title: Fmt.dateLong(date), ids: ids, context: context)
    }

    static func days(_ rides: [Ride], starting start: Date, count: Int) -> [Self] {
        let cal = Stats.calendar
        let first = cal.startOfDay(for: start)
        var groups = Array(repeating: [String](), count: count)
        for ride in rides {
            guard let day = Stats.localDay(ride),
                  let offset = cal.dateComponents([.day], from: first, to: day).day,
                  groups.indices.contains(offset) else { continue }
            groups[offset].append(ride.id)
        }
        return groups.indices.map { i in
            .day(cal.date(byAdding: .day, value: i, to: first) ?? first, ids: groups[i])
        }
    }
}

nonisolated extension Compare.Result {
    var stepCount: Int { max(elapsedSteps, previousSeries.count) }

    /// A shorter month has no counterpart for some dates. Neither series should
    /// spill into the following month or invent values past today's step.
    func readings(at index: Int) -> [ChartPoint] {
        let cal = Stats.calendar
        func point(_ first: Date, _ ids: [String], _ total: Int) -> ChartPoint {
            let unit: Calendar.Component = period == .year ? .month : .day
            let date = cal.date(byAdding: unit, value: index, to: first) ?? first
            let label = unit == .month ? date.formatted(.dateTime.month(.wide).year()) : Fmt.dateMedium(date)
            return ChartPoint(title: label, ids: ids, context: "\(Fmt.rides(total)) \(period.rawValue.lowercased()) to date", comparison: period)
        }
        var points: [ChartPoint] = []
        if index < elapsedSteps, currentSeries.indices.contains(index) {
            points.append(point(currentStart, currentIDs[index], currentSeries[index]))
        }
        if previousSeries.indices.contains(index) {
            points.append(point(previousStart, previousIDs[index], previousSeries[index]))
        }
        return points
    }
}
