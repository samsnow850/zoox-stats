import SwiftUI

extension Milestone.Kind {
    var tint: Color {
        switch self {
        case .rides: Palette.accent
        case .miles: Palette.distance
        case .hours: Palette.time
        case .places: Palette.place
        case .special: Palette.money
        }
    }
    var title: String {
        switch self {
        case .rides: "Rides"
        case .miles: "Distance"
        case .hours: "Time"
        case .places: "Places"
        case .special: "Special"
        }
    }
}

/// Every milestone, unlocked ones lit up with the date they happened.
struct MilestonesView: View {
    @Environment(RideStore.self) private var store

    var body: some View {
        let all = Milestones.compute(store.rides)
        let unlocked = all.filter(\.achieved).count
        let next = all.filter { !$0.achieved }.max { $0.progress < $1.progress }
        ScreenScroll {
            VStack(alignment: .leading, spacing: 6) {
                Text("Unlocked").font(.system(size: 12, weight: .semibold)).tracking(1.1).textCase(.uppercase).foregroundStyle(Palette.zooxDim)
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    RollingNumberText(metric: .milestones, text: Fmt.int(unlocked)).font(AppFont.display(72))
                    Text("of \(all.count)").font(.title3.weight(.semibold)).foregroundStyle(Palette.zooxDim)
                }
                ProgressView(value: Double(unlocked), total: Double(max(1, all.count))).tint(Palette.accent)
                if let next {
                    Text("Closest next: \(next.title), \(Int(next.progress * 100))% there").font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim).padding(.top, 4)
                }
            }
            .padding(20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .cardSurface(radius: 28)

            ForEach([Milestone.Kind.rides, .miles, .hours, .places, .special], id: \.self) { kind in
                let items = all.filter { $0.kind == kind }
                VStack(alignment: .leading, spacing: 8) {
                    SectionLabel(title: kind.title)
                    LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
                        ForEach(items) { MilestoneBadge(milestone: $0) }
                    }
                }
            }
        }
        .zooxPage("Milestones")
    }
}

struct MilestoneBadge: View {
    let milestone: Milestone

    var body: some View {
        let tint = milestone.kind.tint
        let on = milestone.achieved
        VStack(alignment: .leading, spacing: 10) {
            ZStack {
                Circle().fill(on ? tint.opacity(0.18) : Palette.fill)
                Image(systemName: on ? milestone.symbol : "lock.fill")
                    .font(.system(size: on ? 20 : 15, weight: .bold))
                    .foregroundStyle(on ? tint : Color.secondary)
            }
            .frame(width: 46, height: 46)
            VStack(alignment: .leading, spacing: 3) {
                Text(milestone.title).font(AppFont.zoox(17, strong: true, relativeTo: .headline)).foregroundStyle(on ? .primary : .secondary).lineLimit(1).minimumScaleFactor(0.8)
                Text(on ? (milestone.achievedAt.map { Fmt.dateMedium($0) } ?? "Unlocked") : milestone.detail)
                    .font(AppFont.zoox(12.5, relativeTo: .caption)).foregroundStyle(Palette.faint).lineLimit(2)
            }
            if !on {
                ProgressView(value: milestone.progress).tint(tint.opacity(0.8))
            }
        }
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .padding(14)
        .cardSurface(radius: 22)
        .overlay {
            if on {
                RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(tint.opacity(0.35), lineWidth: 1)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Overview panel: newest unlocked milestone and the next one in reach. Celebrates new unlocks once.
struct MilestonePanel: View {
    @Environment(RideStore.self) private var store
    @AppStorage("zoox.milestones.seen") private var seenRaw = ""
    @State private var fresh: Milestone?

    var body: some View {
        let all = Milestones.compute(store.rides)
        let latest = all.filter(\.achieved).max { ($0.achievedAt ?? .distantPast) < ($1.achievedAt ?? .distantPast) }
        let next = all.filter { !$0.achieved }.max { $0.progress < $1.progress }
        Panel(title: "Milestones") {
            if let fresh {
                HStack(spacing: 14) {
                    IconChip(symbol: fresh.symbol, tint: Palette.gold)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("New milestone!").font(AppFont.zoox(12.5, strong: true, relativeTo: .caption)).foregroundStyle(Palette.gold)
                        Text(fresh.title).font(AppFont.zoox(17, strong: true, relativeTo: .body))
                        Text(fresh.detail).font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim)
                    }
                    Spacer()
                    Button { withAnimation { self.fresh = nil } } label: {
                        Image(systemName: "xmark").font(.system(size: 12, weight: .bold)).foregroundStyle(Palette.zooxDim)
                    }
                    .accessibilityLabel("Dismiss")
                }
                .transition(.scale.combined(with: .opacity))
            }
            NavRow(route: .milestones) {
                InfoRow(
                    symbol: latest?.symbol ?? "trophy.fill", tint: latest?.kind.tint ?? Palette.time,
                    title: latest.map { "Latest: \($0.title)" } ?? "Milestones",
                    subtitle: next.map { "Next: \($0.title) · \(Int($0.progress * 100))%" },
                    value: "\(all.filter(\.achieved).count)/\(all.count)"
                )
            }
        }
        .task(id: store.version) { check(all) }
    }

    private func check(_ all: [Milestone]) {
        let achieved = Set(all.filter(\.achieved).map(\.id))
        guard !achieved.isEmpty else { return }
        if seenRaw.isEmpty {
            seenRaw = achieved.sorted().joined(separator: ",")
            return
        }
        let seen = Set(seenRaw.split(separator: ",").map(String.init))
        let new = all.filter { $0.achieved && !seen.contains($0.id) }
        seenRaw = seen.union(achieved).sorted().joined(separator: ",")
        if let top = new.max(by: { ($0.achievedAt ?? .distantPast) < ($1.achievedAt ?? .distantPast) }) {
            print("[Milestones] new unlock: \(top.id)")
            withAnimation(.spring) { fresh = top }
            Haptic.celebrate()
        }
    }
}
