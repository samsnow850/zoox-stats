import SwiftUI

/// Poster layout: copy at the top, art pinned to the bottom.
private struct Page<Top: View, Bottom: View>: View {
    var gap: CGFloat = 6
    @ViewBuilder var top: Top
    @ViewBuilder var bottom: Bottom

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            VStack(alignment: .leading, spacing: gap) { top }
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 12)
            bottom.frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

private extension View {
    /// Lets art run past the page padding and off the bottom edge.
    func bleed() -> some View { padding(.horizontal, -24).padding(.bottom, -60) }
    func erased() -> AnyView { AnyView(self) }
}

private struct DaypartUI {
    let symbol: String
    let title: String
    let scene: WScene.Key
    let moon: Bool

    static func of(_ kind: Selectors.Daypart.Kind) -> DaypartUI {
        switch kind {
        case .morning: return DaypartUI(symbol: "sunrise.fill", title: "an early bird", scene: .amber, moon: false)
        case .afternoon: return DaypartUI(symbol: "sun.max.fill", title: "an afternoon cruiser", scene: .sage, moon: false)
        case .evening: return DaypartUI(symbol: "sunset.fill", title: "a golden-hour rider", scene: .coral, moon: true)
        case .night: return DaypartUI(symbol: "moon.stars.fill", title: "a night owl", scene: .ink, moon: true)
        }
    }
}

private func bigMiles(_ n: Double) -> String { n >= 100 ? Fmt.int(n) : Fmt.fixed(n, 1) }
private func hoursText(_ minutes: Double) -> String { minutes >= 600 ? Fmt.int(minutes / 60) : Fmt.fixed(minutes / 60, 1) }
private func noCents(_ s: String) -> String { s.replacingOccurrences(of: #"\.\d\d$"#, with: "", options: .regularExpression) }

enum WrappedSlides {
    static func build(stats s: WrappedStats, heatmap: Selectors.Heatmap, dayparts: [Selectors.Daypart]) -> [Slide] {
        var slides: [Slide] = []
        let yearly = s.year != nil
        let topDaypart = dayparts.enumerated().max { a, b in a.element.count != b.element.count ? a.element.count < b.element.count : a.offset > b.offset }?.element
        let spanDays = s.firstRide.flatMap { f in s.lastRide.map { $0.timeIntervalSince(f) / 86400 } } ?? 0
        let perWeek: Double? = spanDays >= 7 ? Double(s.rideCount) / (spanDays / 7) : nil

        // 1. Intro
        slides.append(Slide(key: "intro", scene: .mint) { ctx in
            Page {
                Display(yearly ? "MY\n\(String(s.year!))\nIN ZOOX" : "MY ZOOX\nLIFE SO\nFAR", size: yearly ? 170 : 130, lines: 3).reveal()
                Caption("\(Fmt.int(s.rideCount)) \(s.rideCount == 1 ? "ride" : "rides")\(s.totalMiles > 0 ? ". \(bigMiles(s.totalMiles)) miles" : ""). Zero drivers.").reveal(0.35)
                Fine("Tap to keep going. Hold to pause.").reveal(0.6)
            } bottom: {
                CircleTrail(colors: [Luna.coral, Luna.amber, Luna.lavender, Luna.violet])
                    .frame(width: ctx.width + 48, height: 310)
                    .reveal(0.2, from: .scale)
                    .bleed()
            }.erased()
        })

        // 2. Rides
        slides.append(Slide(key: "rides", scene: .coral) { ctx in
            Page {
                Lead(yearly ? "This year you took" : "So far you’ve taken").reveal()
                CountUp(metric: .wrapped(.rides), value: Double(s.rideCount), size: 200)
                Display(s.rideCount == 1 ? "ride" : "rides", size: 64).reveal(0.6)
                Caption(perWeek != nil && s.rideCount >= 4
                    ? "That’s about \(Fmt.fixed(perWeek!, 1)) a week. Not one of them had a driver."
                    : "And not one of them had a driver.").reveal(0.85)
            } bottom: {
                CircleTrail(colors: [Luna.mint, Luna.lavender, Luna.amber])
                    .frame(width: ctx.width + 48, height: 290)
                    .reveal(0.4, from: .scale)
                    .bleed()
            }.erased()
        })

        // 3. Time
        if s.totalMinutes > 0 {
            let hours = s.totalMinutes / 60
            let days = hours / 24
            let inDays = hours >= 24
            let big = inDays ? days : hours >= 1 ? hours : s.totalMinutes
            let unit = inDays ? ((days * 10).rounded() == 10 ? "DAY" : "DAYS") : hours >= 1 ? "HOURS" : "MINUTES"
            let comparison = Selectors.timeComparison(s.totalMinutes)
            let format: (Double) -> String = { n in
                if inDays, days < 10 { return abs(days - days.rounded()) < 0.05 ? String(Int(n.rounded())) : Fmt.fixed(n, 1) }
                return Fmt.int(n)
            }
            slides.append(Slide(key: "time", scene: .ink) { _ in
                Page {
                    Lead("You’ve spent").reveal()
                    CountUp(metric: .wrapped(.hours), value: big, format: format, size: 190)
                    Display(unit, size: 64).reveal(0.6)
                    Caption(inDays ? "of your life in a Zoox. That’s \(Fmt.int(hours)) hours, if you’re counting." : "of your life in a Zoox. Worth it.").reveal(0.8)
                } bottom: {
                    VStack(alignment: .leading, spacing: 12) {
                        DayBlocks(days: inDays ? days : max(0.05, hours), color: Luna.mint, track: Luna.graphite)
                        Text(inDays ? "Each block is a full day." : "Each block is an hour.")
                            .font(AppFont.title(13))
                            .foregroundStyle(Luna.outline)
                        if let comparison, !inDays { Caption(comparison, soft: true, size: 15) }
                        if let avg = s.avgMinutes { Caption("The average ride: \(Fmt.duration(avg)).", soft: true, size: 15) }
                    }
                    .reveal(0.9)
                }.erased()
            })
        }

        // 4. Distance
        if s.totalMiles > 0 {
            let m = Selectors.milesMilestone(s.totalMiles)
            slides.append(Slide(key: "distance", scene: .lavender) { _ in
                Page {
                    Lead("You’ve gone").reveal()
                    CountUp(metric: .wrapped(.miles), value: s.totalMiles, format: { s.totalMiles >= 100 ? Fmt.int($0) : Fmt.fixed($0, 1) }, size: 190)
                    Display("miles", size: 64).reveal(0.6)
                    Caption(m.passed.map { "That’s past \($0). Without touching a steering wheel." } ?? "Without touching a steering wheel.").reveal(0.8)
                    if s.estimatedMilesRides > 0 {
                        Fine("\(s.estimatedMilesRides) \(s.estimatedMilesRides == 1 ? "ride is" : "rides are") estimated from pickup and drop-off points.").reveal(1)
                    }
                } bottom: {
                    VStack(alignment: .leading, spacing: 12) {
                        RoadPath(progress: m.progress, road: Luna.ink, dot: Luna.coral, dash: Luna.cream)
                            .frame(height: 170)
                            .reveal(0.5, from: .scale)
                        if let next = m.next {
                            Sticker(label: "\(Fmt.int((next.miles - s.totalMiles).rounded(.up))) mi to \(next.label)", symbol: "flag.checkered", bg: Luna.ink, fg: Luna.lavender)
                                .reveal(1.1)
                        }
                    }
                }.erased()
            })
        }

        // 5. Spend
        if let total = s.totalSpendCents {
            let free = total == 0
            slides.append(Slide(key: "spend", scene: .amber) { _ in
                Page {
                    Lead("You’ve spent").reveal()
                    if free {
                        Display("$0", size: 200).reveal(0.3)
                    } else {
                        CountUp(metric: .spending, value: Double(total), format: { noCents(Fmt.money($0)) }, size: 150)
                    }
                    Display(free ? "not a cent" : "on robotaxis", size: 56).reveal(0.6)
                    Caption(free
                        ? "Every single ride was on the house. It would have been about \(noCents(Fmt.money(s.freeValueCents)))."
                        : "That works out to \(noCents(Fmt.money(Double(total) / Double(max(1, s.paidRides))))) a ride.").reveal(0.85)
                    if !free, s.freeRides > 0 {
                        Fine("Another \(Fmt.int(s.freeRides)) \(s.freeRides == 1 ? "ride was" : "rides were") free. That's about \(noCents(Fmt.money(s.freeValueCents))) you kept.").reveal(1)
                    } else if s.spendKnownRides < s.rideCount {
                        Fine("Counting the \(Fmt.rides(s.spendKnownRides)) with a fare on record.").reveal(1)
                    }
                } bottom: {
                    Group {
                        if free {
                            Sticker(label: "ON THE HOUSE", symbol: "gift.fill", bg: Luna.ink, fg: Luna.amber, tilt: -4)
                                .padding(.bottom, 20)
                        } else {
                            CoinStacks(colors: [Luna.coral, Luna.ink, Luna.cream], counts: [3, 6, 4, 7, 5, 2])
                                .frame(height: 190)
                        }
                    }
                    .reveal(0.5, from: .scale)
                }.erased()
            })
        }

        // 6. Top place
        if !s.topPickups.isEmpty {
            let top = Array(s.topPickups.prefix(3))
            let rowBg = [Luna.mint, Luna.lavender, Luna.cream]
            slides.append(Slide(key: "place", scene: .sage) { _ in
                Page {
                    Lead("You couldn’t stay away from").reveal()
                    Display(top[0].label, size: 78, lines: 3).reveal(0.25)
                    Caption("\(top[0].count) \(top[0].count == 1 ? "pickup" : "pickups") from right here.").reveal(0.5)
                } bottom: {
                    VStack(spacing: 10) {
                        ForEach(Array(top.enumerated()), id: \.offset) { i, p in
                            HStack(spacing: 14) {
                                Text("\(i + 1)").font(AppFont.display(34)).frame(width: 26, alignment: .leading)
                                Text(p.label).font(AppFont.title(17)).lineLimit(1)
                                Spacer(minLength: 4)
                                Text("\(p.count)").font(AppFont.display(34))
                            }
                            .foregroundStyle(Luna.ink)
                            .padding(.horizontal, 18)
                            .padding(.vertical, 10)
                            .background(rowBg[i], in: .rect(cornerRadius: 24, style: .continuous))
                            .reveal(0.7 + Double(i) * 0.15, from: .left)
                        }
                    }
                }.erased()
            })
        }

        // 7. Signature route
        if let r = s.topRoutes.first, r.count >= 2 {
            slides.append(Slide(key: "route", scene: .violet) { _ in
                Page {
                    Lead("Your signature route. You took it").reveal()
                    CountUp(metric: .repeatRoute, value: Double(r.count), format: { "\(Int($0.rounded()))×" }, size: 200)
                    Caption("Some people have a type. You have a route.").reveal(0.7)
                } bottom: {
                    HStack(alignment: .top, spacing: 18) {
                        VStack(spacing: 6) {
                            Circle().fill(Luna.coral).frame(width: 22, height: 22)
                            Rectangle()
                                .stroke(Luna.ink, style: StrokeStyle(lineWidth: 4, lineCap: .round, dash: [0.1, 8]))
                                .frame(width: 0)
                                .frame(minHeight: 50)
                            Circle().fill(Luna.violet).frame(width: 22, height: 22)
                        }
                        .padding(.vertical, 6)
                        VStack(alignment: .leading, spacing: 22) {
                            routeStop("FROM", r.from)
                            Spacer(minLength: 0)
                            routeStop("TO", r.to)
                        }
                    }
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(22)
                    .background(Luna.cream, in: .rect(cornerRadius: 30, style: .continuous))
                    .reveal(0.9, from: .scale)
                }.erased()
            })
        }

        // 8. Time of day
        if s.peakHour != nil, let part = topDaypart, part.count > 0 {
            let ui = DaypartUI.of(part.kind)
            let scene = WScene.of(ui.scene)
            let labels = s.byHour.indices.map { h in h == 0 ? "12a" : h == 6 ? "6a" : h == 12 ? "12p" : h == 18 ? "6p" : "" }
            slides.append(Slide(key: "daypart", scene: ui.scene, interactive: true) { _ in
                Page {
                    Lead("When it comes to riding, you’re").reveal()
                    Display(ui.title, size: 96, lines: 3).reveal(0.25)
                    Caption("\(Int((part.share * 100).rounded()))% of your rides happen in the \(part.label.lowercased()) (\(part.hours)).").reveal(0.55)
                } bottom: {
                    VStack(alignment: .leading, spacing: 18) {
                        Image(systemName: ui.symbol)
                            .font(.system(size: 30, weight: .bold))
                            .foregroundStyle(scene.bg)
                            .symbolEffect(.pulse, options: .repeating.speed(0.5))
                            .frame(width: 64, height: 64)
                            .background(scene.fg, in: .circle)
                            .reveal(0.6, from: .scale)
                        BarBlocks(values: s.byHour, labels: labels, highlight: s.peakHour, height: 120, on: scene.fg, off: scene.fg.opacity(0.22), labelColor: scene.soft)
                            .chartColumns(s.hourIDs.indices.map { ChartPoint(title: Fmt.hour($0), ids: s.hourIDs[$0]) })
                            .storyChart()
                            .reveal(0.8)
                    }
                }.erased()
            })
        }

        // 9. Day of week
        if let day = s.peakWeekday {
            let weekendShare = s.rideCount > 0 ? Int((Double(s.weekendRides) / Double(s.rideCount) * 100).rounded()) : 0
            slides.append(Slide(key: "weekday", scene: .mint, interactive: true) { _ in
                Page {
                    Lead("Your day is").reveal()
                    Display(Fmt.weekdays[day], size: 150).reveal(0.25)
                    Caption("\(Fmt.rides(s.byWeekday[day])) on a \(Fmt.weekdays[day]). \(weekendShare)% of everything you ride is on a weekend.").reveal(0.55)
                } bottom: {
                    BarBlocks(values: s.byWeekday, labels: Fmt.weekdaysShort, highlight: day, height: 190, on: Luna.ink, off: Luna.ink.opacity(0.18), labelColor: Luna.ink.opacity(0.7))
                        .chartColumns(s.weekdayIDs.indices.map { ChartPoint(title: Fmt.weekdays[$0], ids: s.weekdayIDs[$0]) })
                        .storyChart()
                        .reveal(0.75)
                }.erased()
            })
        }

        // 10. Heatmap
        if heatmap.activeDays >= 2 {
            slides.append(Slide(key: "year", scene: .ink, duration: 8, interactive: true) { _ in
                Page(gap: 4) {
                    Lead("You rode on").reveal()
                    Display("\(heatmap.activeDays) days", size: 120).reveal(0.2)
                    Caption(s.peakMonth.map { "\(Fmt.months[$0]) was your month: \(Fmt.rides(s.byMonth[$0]))." } ?? "\(heatmap.rangeLabel), day by day.").reveal(0.45)
                } bottom: {
                    HeatmapView(data: heatmap).storyChart()
                }.erased()
            })
        }

        // 11. Busiest day
        if let b = s.busiestDay {
            slides.append(Slide(key: "busiest", scene: .amber) { _ in
                Page {
                    Lead("Your biggest day was").reveal()
                    Display(Fmt.day(b.date), size: 130).reveal(0.25)
                    Caption("\(b.count) \(b.count == 1 ? "ride" : "rides")\(b.miles > 0 ? ", \(Fmt.miles(b.miles))" : "") in a single day. Did you even go home?").reveal(0.55)
                } bottom: {
                    if s.longestStreakDays >= 2 {
                        HStack(spacing: 16) {
                            Image(systemName: "flame.fill")
                                .font(.system(size: 34))
                                .foregroundStyle(Luna.amber)
                                .symbolEffect(.pulse, options: .repeating.speed(0.5))
                                .frame(width: 64, height: 64)
                                .background(Luna.amber.opacity(0.18), in: .circle)
                            VStack(alignment: .leading, spacing: 0) {
                                Text("\(s.longestStreakDays) DAYS").font(AppFont.display(44)).foregroundStyle(Luna.amber)
                                Text("longest streak, back to back").font(AppFont.title(14)).foregroundStyle(Luna.fog)
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(20)
                        .background(Luna.ink, in: .rect(cornerRadius: 30, style: .continuous))
                        .reveal(0.8, from: .scale)
                    }
                }.erased()
            })
        }

        // 12. Longest ride
        if let l = s.longestByMiles {
            slides.append(Slide(key: "longest", scene: .mint) { _ in
                Page {
                    Lead("Your longest ride").reveal()
                    CountUp(metric: .longestRide, value: l.miles, format: { Fmt.fixed($0, 1) }, size: 190)
                    Display("miles in one go", size: 56).reveal(0.6)
                    Caption("\(l.from) → \(l.to)\(l.date.map { ", \(Fmt.day($0))" } ?? "").").reveal(0.85)
                } bottom: {
                    if let t = s.longestByMinutes, t.minutes >= 1 {
                        Sticker(label: "Longest by time: \(Fmt.duration(t.minutes))", symbol: "hourglass", bg: Luna.ink, fg: Luna.mint, tilt: -2)
                            .reveal(1.1)
                    }
                }.erased()
            })
        }

        // 13. Lucky car
        if let v = s.topVehicle, s.uniqueVehicles >= 2 {
            slides.append(Slide(key: "car", scene: .lavender) { ctx in
                Page {
                    Lead("Your lucky car’s plate").reveal()
                    Display(v.label, size: 120, lines: 2).reveal(0.25)
                    Caption("You rode it \(v.count) \(v.count == 1 ? "time" : "times"), out of \(s.uniqueVehicles) different cars. You two have something.").reveal(0.55)
                } bottom: {
                    ZooxVehicleImage()
                        .frame(width: ctx.width, height: ctx.width / 2)
                        .reveal(0.7, from: .scale)
                }.erased()
            })
        }

        // 14. Rider type
        if let p = s.personality {
            let night = s.rideCount > 0 ? Int((Double(s.nightRides) / Double(s.rideCount) * 100).rounded()) : 0
            let weekend = s.rideCount > 0 ? Int((Double(s.weekendRides) / Double(s.rideCount) * 100).rounded()) : 0
            let moon = topDaypart.map { DaypartUI.of($0.kind).moon } ?? false
            slides.append(Slide(key: "type", scene: .sage, duration: 8) { ctx in
                let badge = min(ctx.width * 0.66, 250)
                return Page {
                    Lead("Officially, you’re").reveal()
                    PersonaBadge(
                        size: badge, variant: moon ? .moon : .sun,
                        colors: moon ? [Luna.violet, Luna.cream, Luna.mint, Luna.ink] : [Luna.mint, Luna.amber, Luna.violet, Luna.ink],
                        title: p.title, textColor: Luna.mint
                    )
                    .frame(maxWidth: .infinity)
                    .padding(.top, 6)
                    .reveal(0.2, from: .scale)
                    Caption(p.blurb).reveal(0.6)
                } bottom: {
                    HStack(spacing: 10) {
                        PosterTile(bg: Luna.ink, fg: Luna.mint, value: "\(night)%", label: "after dark", height: 96)
                        PosterTile(bg: Luna.coral, fg: Luna.cream, value: "\(weekend)%", label: "weekends", height: 96)
                        PosterTile(bg: Luna.lavender, fg: Luna.ink, value: Fmt.int(s.uniquePlaces), label: "places", height: 96)
                    }
                    .reveal(0.9)
                }.erased()
            })
        }

        // 15. Summary poster
        slides.append(Slide(key: "summary", scene: .mint, duration: nil, interactive: true) { ctx in
            SummarySlide(stats: s, ctx: ctx).erased()
        })

        return slides
    }

    private static func routeStop(_ tag: String, _ name: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(tag).font(AppFont.title(12)).tracking(1.5).foregroundStyle(Luna.outline)
            Text(name.uppercased()).font(AppFont.display(32)).foregroundStyle(Luna.ink).lineLimit(2).minimumScaleFactor(0.6)
        }
    }
}

private struct SummarySlide: View {
    let stats: WrappedStats
    let ctx: SlideContext

    var body: some View {
        let s = stats
        let showSpend = s.paidRides > 0
        let showSaved = !showSpend && s.freeRides > 0
        VStack(alignment: .leading, spacing: 14) {
            Display(s.year == nil ? "MY ZOOX LIFE" : "MY \(String(s.year!)) IN ZOOX", size: 60).reveal(from: .left)
            Spacer(minLength: 0)
            Grid(horizontalSpacing: 12, verticalSpacing: 12) {
                GridRow {
                    PosterTile(bg: Luna.coral, fg: Luna.cream, value: Fmt.int(s.rideCount), label: "rides") {
                        WaveShape(level: 0.55, amplitude: 13).fill(Luna.cream.opacity(0.3))
                    }
                    PosterTile(bg: Luna.lavender, fg: Luna.ink, value: s.totalMiles > 0 ? bigMiles(s.totalMiles) : "0", label: "miles") {
                        BarBlocks(values: [3, 5, 2, 6, 4], height: 42, on: Luna.violet, off: Luna.violet)
                            .frame(width: 70)
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                            .padding(14)
                    }
                }
                GridRow {
                    PosterTile(bg: Luna.ink, fg: Luna.mint, value: s.totalMinutes > 0 ? hoursText(s.totalMinutes) : "0", label: "hours") {
                        WaveShape(level: 0.6, amplitude: 13).fill(Luna.mint.opacity(0.22))
                    }
                    PosterTile(
                        bg: Luna.amber, fg: Luna.ink,
                        value: showSpend ? noCents(Fmt.money(s.totalSpendCents ?? 0)) : showSaved ? "≈\(noCents(Fmt.money(s.freeValueCents)))" : Fmt.int(s.uniquePlaces),
                        label: showSpend ? "spent" : showSaved ? "in free rides" : "places"
                    ) {
                        WaveShape(level: 0.62, amplitude: 13).fill(Luna.coral.opacity(0.45))
                    }
                }
                GridRow {
                    PosterTile(bg: Luna.sage, fg: Luna.ink, value: s.topPickups.first?.label ?? "—", label: "top spot", height: 110)
                    PosterTile(
                        bg: Luna.violet, fg: Luna.cream,
                        value: (s.personality?.title ?? "Rider").replacingOccurrences(of: #"^the\s+"#, with: "", options: [.regularExpression, .caseInsensitive]),
                        label: "rider type", height: 110
                    )
                }
            }
            .reveal(0.15, from: .scale)
            HStack(spacing: 10) {
                ShareLink(item: Stats.shareText(s)) {
                    pill(Label("Share", systemImage: "square.and.arrow.up"), bg: Luna.ink, fg: Luna.mint)
                }
                .simultaneousGesture(TapGesture().onEnded { Haptic.soft() })
                Button(action: ctx.restart) {
                    pill(Image(systemName: "arrow.counterclockwise"), bg: Luna.ink.opacity(0.12), fg: Luna.ink).frame(width: 56)
                }
                .accessibilityLabel("Replay")
                Button {
                    Haptic.soft()
                    ctx.close()
                } label: {
                    pill(Image(systemName: "checkmark"), bg: Luna.ink.opacity(0.12), fg: Luna.ink).frame(width: 56)
                }
                .accessibilityLabel("Done")
            }
            .buttonStyle(PressScaleStyle())
            .reveal(0.45)
        }
    }

    private func pill(_ content: some View, bg: Color, fg: Color) -> some View {
        content
            .font(AppFont.title(17))
            .labelStyle(.titleAndIcon)
            .foregroundStyle(fg)
            .frame(maxWidth: .infinity)
            .frame(height: 56)
            .background(bg, in: .capsule)
    }
}
