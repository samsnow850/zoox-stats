import SwiftUI

struct StatsPatterns: View {
    let data: StatsSnapshot

    var body: some View {
        let s = data.stats
        let buckets = Selectors.distanceBuckets(data.rides)
        let heatmap = data.heatmap
        if s.peakMonth == nil && !buckets.contains(where: { !$0.ids.isEmpty }) {
            Text("Charts appear when rides have dates or distances.").font(.zooxBody).foregroundStyle(Palette.zooxDim)
        }
        if let range = data.period.range {
            let days = data.days
            if !days.isEmpty {
                let step = Int(ceil(Double(days.count) / 6))
                let labels = days.indices.map { i in
                    i % step == 0 ? Fmt.dateShort(Stats.calendar.date(byAdding: .day, value: i, to: range.lowerBound)) : ""
                }
                ChartCard(title: "Rides by day", insight: "Tap a bar for that day’s rides.") {
                    BarChartView(values: days.map { $0.ids.count }, labels: labels, titles: days.map(\.title), ids: days.map(\.ids))
                }
            } else if data.months.count > 1 {
                let months = Array(data.months.reversed())
                let step = Int(ceil(Double(months.count) / 6))
                let labels = months.indices.map { $0 % step == 0 ? String(months[$0].title.prefix(3)) : "" }
                ChartCard(title: "Rides by month", insight: "Months with rides. Tap a bar for details.") {
                    BarChartView(values: months.map { $0.rides.count }, labels: labels, titles: months.map(\.title), ids: months.map { $0.rides.map(\.id) })
                }
            }
        } else if let month = s.peakMonth {
            ChartCard(title: "Rides by month", insight: "\(Fmt.months[month]) was busiest with \(Fmt.rides(s.byMonth[month])). Tap a bar for details.") {
                BarChartView(values: s.byMonth, labels: Fmt.monthsShort, titles: Fmt.months.map { name in s.year.map { "\(name) \($0)" } ?? "\(name) · All years" }, highlight: month, ids: s.monthIDs)
            }
        }
        if let hour = s.peakHour {
            let hours = s.byHour.indices.map(Fmt.hour)
            let labels = s.byHour.indices.map { $0 % 6 == 0 ? hours[$0].replacingOccurrences(of: " ", with: "") : "" }
            ZooxRule()
            ChartCard(title: "Time of day", insight: "Most pickups were around \(Fmt.hour(hour)) local time. \(Fmt.rides(s.nightRides)) between 9 pm and 5 am.") {
                BarChartView(values: s.byHour, labels: labels, titles: hours, highlight: hour, ids: s.hourIDs)
            }
        }
        if let day = s.peakWeekday {
            ZooxRule()
            ChartCard(title: "Day of week", insight: "\(Fmt.weekdays[day]) was busiest. \(Fmt.rides(s.weekendRides)) on weekends.") {
                BarChartView(values: s.byWeekday, labels: Fmt.weekdaysShort, titles: Fmt.weekdays, highlight: day, ids: s.weekdayIDs)
            }
        }
        if buckets.contains(where: { !$0.ids.isEmpty }) {
            ZooxRule()
            ChartCard(title: "Ride length") {
                BarChartView(values: buckets.map { $0.ids.count }, labels: buckets.map(\.label), titles: buckets.map(\.title), ids: buckets.map(\.ids))
            }
        }
        if heatmap.activeDays >= 2 {
            ZooxRule()
            ChartCard(title: "Activity", insight: "\(heatmap.activeDays) active days. Tap a square for a day or a month name for all its rides.") {
                ActivityCalendar(data: heatmap, months: data.months)
            }
        }
        if data.period == .allTime {
            ZooxRule()
            DisclosureGroup("Compare periods") { CompareCard().padding(.top, 12) }.font(.zooxBody)
            if s.rideCount > 1 {
                DisclosureGroup("Ride growth") {
                    VStack(spacing: 16) {
                        HStack(spacing: 12) {
                            RecentBarsCard(days: Array(data.home.recentDays.suffix(14)))
                            GrowthMiniCard(series: data.home.growth90, days: data.home.recentDays)
                        }.buttonStyle(.plain).fixedSize(horizontal: false, vertical: true)
                        RideGrowthCard(lines: data.home.growthLines, rides: data.rides)
                    }.padding(.top, 12)
                }.font(.zooxBody)
            }
        }
    }

}

#Preview("Ride patterns") {
    NavigationStack {
        ChartCard(title: "Day of week", insight: "Tap a bar for details.") {
            BarChartView(values: [0, 4, 1, 0, 7, 6, 2], labels: Fmt.weekdaysShort, titles: Fmt.weekdays, highlight: 4, ids: Array(repeating: [], count: 7))
        }
        .padding(20)
        .zooxPage("Stats")
    }
}
