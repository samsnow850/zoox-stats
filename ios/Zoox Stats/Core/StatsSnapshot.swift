import Foundation

nonisolated struct StatsSnapshot {
    let period: RidePeriod
    let rides: [Ride]
    let stats: WrappedStats
    let home: HomeSnapshot
    let heatmap: Selectors.Heatmap
    let days: [ChartPoint]
    let months: [Selectors.MonthSection]
    let places: [Selectors.PlaceAgg]

    @concurrent
    static func make(_ all: [Ride], period: RidePeriod) async -> Self {
        let rides = period.filter(all)
        var stats = Stats.compute(rides, year: nil)
        stats.year = period.year
        stats.periodLabel = period.title
        let home = await HomeData.build(rides, city: nil, now: Date(), includeTrends: period == .allTime)
        var days: [ChartPoint] = []
        if let range = period.range {
            let count = (Stats.calendar.dateComponents([.day], from: range.lowerBound, to: range.upperBound).day ?? 0) + 1
            if (2 ... 60).contains(count) {
                days = ChartPoint.days(rides, starting: range.lowerBound, count: count)
            }
        }
        return Self(period: period, rides: rides, stats: stats, home: home,
                    heatmap: Selectors.heatmap(rides, year: period.year, range: period.range),
                    days: days, months: Selectors.groupByMonth(rides), places: Selectors.aggregatePlaces(rides))
    }
}
