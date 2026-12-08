import SwiftUI

struct OverviewView: View {
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        content
            .navigationTitle("Overview")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { SyncButton() } }
            .refreshable { if store.tokens != nil { await store.sync() } }
    }

    @ViewBuilder private var content: some View {
        if !store.ready {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        } else if store.rides.isEmpty {
            List {
                SyncBanner()
                Section {
                    EmptyStateView(
                        symbol: "car.side.fill",
                        title: "Your Zoox rides, all in one place",
                        message: "Connect your Zoox account to pull in your ride history. Everything stays on this phone."
                    ) {
                        VStack(spacing: 10) {
                            Button("Connect Zoox account") { router.showSignIn = true }
                                .buttonStyle(.borderedProminent)
                            Button("Import a ride file") { router.showImporter = true }
                                .buttonStyle(.bordered)
                        }
                    }
                }
                .listRowBackground(Color.clear)
            }
        } else {
            OverviewList()
        }
    }
}

/// Sync progress or the last sync error, with the matching way out.
struct SyncBanner: View {
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        switch store.status {
        case let .syncing(fetched, _):
            Section {
                HStack(spacing: 12) {
                    ProgressView()
                    Text(fetched > 0 ? "Loading your trips… \(Fmt.int(fetched)) so far" : "Contacting Zoox…")
                }
            }
        case let .error(reason, message):
            Section {
                VStack(spacing: 10) {
                    Notice(tone: reason == .blocked ? .warn : .error, text: message)
                    if reason == .login {
                        Button("Reconnect Zoox") { router.showSignIn = true }
                            .buttonStyle(.borderedProminent)
                            .frame(maxWidth: .infinity)
                    }
                    if reason == .blocked {
                        Button("Import a file instead") { router.showImporter = true }
                            .buttonStyle(.bordered)
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())
        case .idle:
            EmptyView()
        }
    }
}

private struct OverviewList: View {
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        let rides = store.rides
        let stats = Stats.compute(rides, year: nil)
        let now = Date()
        let week = Selectors.weekCompare(rides, now: now)
        let series = Selectors.weeklySeries(rides, now: now, weeks: 12)
        let recent = Array(Selectors.newestFirst(rides).prefix(5))
        let places = Array(Selectors.aggregatePlaces(rides).prefix(3))
        let latestYear = Stats.availableYears(rides).first

        List {
            SyncBanner()

            Section { totalCard(stats: stats, week: week, series: series) }

            Section {
                TileGrid {
                    StatTile(
                        symbol: "speedometer", tint: .blue, label: "Distance",
                        value: stats.totalMiles >= 100 ? Fmt.int(stats.totalMiles) : Fmt.fixed(stats.totalMiles, 1),
                        caption: stats.milesComparison ?? "miles"
                    )
                    StatTile(
                        symbol: "clock.fill", tint: .orange, label: "Time",
                        value: stats.totalMinutes > 0 ? compactDuration(stats.totalMinutes) : "–",
                        caption: stats.avgMinutes.map { "\(Fmt.duration($0)) per ride" }
                    )
                    StatTile(
                        symbol: "creditcard.fill", tint: .green, label: "Spent",
                        value: stats.totalSpendCents.map { Fmt.money($0) } ?? "–",
                        caption: stats.totalSpendCents.flatMap { c in stats.spendKnownRides > 0 ? "\(Fmt.money(Double(c) / Double(stats.spendKnownRides))) per ride" : nil } ?? "no fares on record"
                    )
                    StatTile(
                        symbol: "mappin.and.ellipse", tint: .pink, label: "Places",
                        value: Fmt.int(stats.uniquePlaces), caption: "different pickup and drop-off spots"
                    )
                }
            }
            .listRowBackground(Color.clear)
            .listRowInsets(EdgeInsets())

            if let latestYear {
                Section {
                    WrappedPoster(year: latestYear) { router.wrapped = WrappedRequest(year: latestYear) }
                }
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
            }

            Section("This week") {
                Button { router.showRecap = true } label: {
                    InfoRow(symbol: "calendar.badge.clock", tint: .indigo, title: "Weekly recap", subtitle: "Last 7 days compared with the week before")
                        .foregroundStyle(.primary)
                }
                .buttonStyle(ChevronRowStyle())
            }

            Section("Highlights") {
                if let p = stats.personality {
                    InfoRow(symbol: "person.fill", tint: .purple, title: "Rider type", subtitle: p.blurb, value: p.title.replacingOccurrences(of: "The ", with: ""))
                }
                if let b = stats.busiestDay {
                    InfoRow(symbol: "flame.fill", tint: .orange, title: "Busiest day", subtitle: Fmt.day(b.date), value: "\(b.count) rides")
                }
                if let l = stats.longestByMiles {
                    InfoRow(symbol: "ruler.fill", tint: .blue, title: "Longest ride", subtitle: "\(l.from) → \(l.to)", value: Fmt.miles(l.miles))
                }
                if stats.longestStreakDays >= 2 {
                    InfoRow(symbol: "calendar", tint: .green, title: "Longest streak", subtitle: "Consecutive days with a ride", value: "\(stats.longestStreakDays) days")
                }
            }

            Section {
                ForEach(recent) { RideRow(ride: $0) }
            } header: {
                HStack {
                    Text("Recent rides")
                    Spacer()
                    Button("See all") { router.tab = .rides }
                        .font(.subheadline)
                        .textCase(nil)
                }
            }

            if !places.isEmpty {
                Section("Top places") {
                    ForEach(Array(places.enumerated()), id: \.element.key) { i, p in
                        NavigationLink(value: Route.place(p.key)) {
                            InfoRow(
                                symbol: i == 0 ? "star.fill" : "mappin", tint: i == 0 ? .yellow : .pink,
                                title: p.label, subtitle: "\(p.pickups) pickups · \(p.dropoffs) drop-offs", value: "\(p.count)"
                            )
                        }
                    }
                }
            }

            Section {
                Text(footer)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)
            }
            .listRowBackground(Color.clear)
        }
        .listSectionSpacing(.compact)
    }

    private func totalCard(stats: WrappedStats, week: (current: Selectors.WindowTotals, previous: Selectors.WindowTotals), series: [Int]) -> some View {
        let delta = Fmt.delta(week.current.rides, week.previous.rides)
        let color: Color = delta.direction == .up ? .green : delta.direction == .down ? .orange : .secondary
        let symbol = delta.direction == .down ? "arrow.down.right" : delta.direction == .up ? "arrow.up.right" : "equal"
        return VStack(alignment: .leading, spacing: 10) {
            Text("TOTAL RIDES")
                .font(.footnote.weight(.semibold))
                .tracking(0.4)
                .foregroundStyle(.secondary)
            Text(Fmt.int(stats.rideCount))
                .font(.system(size: 54, weight: .heavy).monospacedDigit())
            if let first = stats.firstRide {
                Text("since \(Fmt.dateMedium(first))").font(.footnote).foregroundStyle(.secondary)
            }
            BarChartView(values: series, color: Palette.tint, height: 64)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Image(systemName: symbol).font(.system(size: 15, weight: .semibold)).foregroundStyle(color)
                Text("\(Text(delta.text).foregroundStyle(color).fontWeight(.semibold)) rides in the last 7 days (\(week.current.rides)) vs the 7 before (\(week.previous.rides)). Chart: last 12 weeks.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 6)
    }

    private func compactDuration(_ minutes: Double) -> String {
        Fmt.duration(minutes).replacingOccurrences(of: " min", with: "m").replacingOccurrences(of: " h ", with: "h ")
    }

    private var footer: String {
        var lines: [String] = []
        var first = ""
        if let source = store.source { first = source == .zoox ? "Synced from Zoox" : "Imported from a file" }
        if let syncedAt = store.syncedAt { first += " · " + syncedAt.formatted(date: .abbreviated, time: .shortened) }
        if !first.isEmpty { lines.append(first) }
        if let s = store.lastSync { lines.append("Zoox returned \(s.returned) trips; \(s.kept) completed rides kept.") }
        if store.tokens == nil, store.source == .zoox { lines.append("Signed out of Zoox. Reconnect in Settings to refresh.") }
        return lines.joined(separator: "\n")
    }
}

/// A plain button row that looks like a navigation row.
struct ChevronRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack {
            configuration.label
            Image(systemName: "chevron.right")
                .font(.footnote.weight(.semibold))
                .foregroundStyle(.tertiary)
        }
        .contentShape(.rect)
        .opacity(configuration.isPressed ? 0.6 : 1)
    }
}

/// The mint "YOUR WRAPPED" card on the Overview tab.
struct WrappedPoster: View {
    let year: Int
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .topLeading) {
                Luna.mint
                GrainOverlay(opacity: 0.45)
                CircleTrail(colors: [Luna.coral, Luna.amber, Luna.lavender, Luna.violet], count: 7)
                    .frame(width: 190, height: 190)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .offset(x: 34, y: 14)
                WaveShape(level: 0.3, amplitude: 9)
                    .fill(Luna.ink.opacity(0.1))
                    .frame(height: 70)
                    .frame(maxHeight: .infinity, alignment: .bottom)
                VStack(alignment: .leading, spacing: 0) {
                    Text("YOUR WRAPPED").font(AppFont.title(13)).tracking(1)
                    Text(String(year)).font(AppFont.display(96)).padding(.top, -4).padding(.bottom, -8)
                    Text("Your year in Zoox is ready.").font(AppFont.title(15)).padding(.bottom, 14)
                    HStack(spacing: 8) {
                        Image(systemName: "play.fill").font(.system(size: 14, weight: .bold))
                        Text("Play").font(AppFont.title(16))
                    }
                    .foregroundStyle(Luna.mint)
                    .padding(.horizontal, 20)
                    .frame(height: 44)
                    .background(Luna.ink, in: .capsule)
                }
                .foregroundStyle(Luna.ink)
                .padding(22)
            }
            .frame(minHeight: 230)
            .clipShape(.rect(cornerRadius: 30, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
        .accessibilityLabel("Play your \(String(year)) Wrapped")
    }
}

struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}
