import SwiftUI

/// Overview card: this month's ride goal as a ring, plus the weekly streak.
struct GoalCard: View {
    @Environment(RideStore.self) private var store
    @State private var editing = false

    var body: some View {
        let now = Date()
        let goal = Streaks.goal(store.rides, now: now)
        let streak = Streaks.weekStreak(store.rides, now: now)
        let target = store.monthlyGoal
        let progress = Double(goal.ridesThisMonth) / Double(target)
        let done = goal.ridesThisMonth >= target

        Button { editing = true } label: {
            HStack(spacing: 18) {
                ProgressRing(progress: progress, tint: done ? Palette.gold : Palette.accent) {
                    VStack(spacing: -2) {
                        RollingNumberText(metric: .monthlyGoal, text: "\(goal.ridesThisMonth)").font(AppFont.display(34)).foregroundStyle(.primary)
                        Text("of \(target)").font(.caption2.weight(.semibold)).foregroundStyle(Palette.zooxDim)
                    }
                }
                .frame(width: 96, height: 96)

                VStack(alignment: .leading, spacing: 6) {
                    Text("\(goal.monthName) goal")
                        .font(.system(size: 12, weight: .semibold)).tracking(1.1).textCase(.uppercase)
                        .foregroundStyle(Palette.zooxDim)
                    Text(headline(goal: goal, target: target))
                        .font(AppFont.zoox(17, strong: true, relativeTo: .headline)).foregroundStyle(.primary)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                    StreakBadge(weeks: streak.current, ridingThisWeek: streak.ridingThisWeek)
                        .padding(.top, 2)
                }
                Spacer(minLength: 0)
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.faint)
                    .frame(maxHeight: .infinity, alignment: .top)
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(radius: 28)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier("goal-card")
        .sheet(isPresented: $editing) { GoalSheet().brandSheetStyle([.medium]) }
        .sensoryFeedback(.success, trigger: done) { old, new in !old && new }
    }

    private func headline(goal: Streaks.Goal, target: Int) -> String {
        let left = target - goal.ridesThisMonth
        if left <= 0 { return goal.ridesThisMonth > target ? "Goal smashed. \(goal.ridesThisMonth - target) over." : "Goal reached!" }
        let days = goal.daysLeft
        return "\(left) more \(left == 1 ? "ride" : "rides") to go, \(days) \(days == 1 ? "day" : "days") left"
    }
}

struct StreakBadge: View {
    let weeks: Int
    let ridingThisWeek: Bool

    var body: some View {
        let active = weeks > 0
        HStack(spacing: 5) {
            Image(systemName: active ? "flame.fill" : "flame")
                .font(.system(size: 12, weight: .bold))
            Text(label).font(.system(size: 13, weight: .semibold))
        }
        .foregroundStyle(active ? Palette.gold : .secondary)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background((active ? Palette.gold : Color.primary).opacity(active ? 0.15 : 0.06), in: .capsule)
    }

    private var label: String {
        if weeks == 0 { return "Ride this week to start a streak" }
        let base = "\(weeks)-week streak"
        return ridingThisWeek ? base : base + " · ride this week"
    }
}

/// Pick the monthly ride goal.
struct GoalSheet: View {
    @Environment(RideStore.self) private var store

    var body: some View {
        @Bindable var store = store
        let streak = Streaks.weekStreak(store.rides, now: Date())
        let last = Streaks.goal(store.rides, now: Date()).ridesLastMonth
        BrandSheet(title: "Monthly goal", subtitle: "How many rides do you want to take each month?") {
            VStack(spacing: 24) {
                VStack(spacing: 4) {
                    Text("\(store.monthlyGoal)")
                        .font(AppFont.display(88))
                        .contentTransition(.numericText(value: Double(store.monthlyGoal)))
                    Text("RIDES A MONTH").font(AppFont.title(13)).tracking(1).foregroundStyle(Palette.zooxDim)
                }
                HStack(spacing: 14) {
                    stepButton("minus", delta: -1).disabled(store.monthlyGoal <= 1)
                    stepButton("plus", delta: 1).disabled(store.monthlyGoal >= 200)
                }
                HStack(spacing: 10) {
                    ForEach([5, 10, 20, 30], id: \.self) { n in
                        Button("\(n)") { withAnimation(.snappy) { store.monthlyGoal = n } }
                            .buttonStyle(store.monthlyGoal == n ? PillButtonStyle.pill : PillButtonStyle.pillQuiet)
                    }
                }
                Text("You took \(last) \(last == 1 ? "ride" : "rides") last month. Best streak: \(streak.best) \(streak.best == 1 ? "week" : "weeks") in a row.")
                    .font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim).multilineTextAlignment(.center)
                    .padding(.horizontal, 24)
            }
            .frame(maxWidth: .infinity)
        }
    }

    private func stepButton(_ symbol: String, delta: Int) -> some View {
        Button {
            Haptic.tick()
            withAnimation(.snappy) { store.monthlyGoal = min(200, max(1, store.monthlyGoal + delta)) }
        } label: {
            Image(systemName: symbol)
                .font(.system(size: 22, weight: .bold))
                .frame(width: 64, height: 64)
                .background(Palette.fill, in: .circle)
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityIdentifier("goal-\(symbol)")
    }
}
