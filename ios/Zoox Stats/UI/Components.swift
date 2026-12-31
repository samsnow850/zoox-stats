import Charts
import SwiftUI

// MARK: - Surfaces

/// The app-wide canvas: flat sage, like the Zoox app.
struct AppBackground: View {
    var body: some View { Palette.canvas.ignoresSafeArea() }
}

extension EnvironmentValues {
    /// True inside a card, so quiet buttons can stand out from it.
    @Entry var onCard = false
}

extension View {
    /// Pale mint card on the sage page, charcoal on black in dark mode. Flat and edgeless, like Zoox's.
    func cardSurface(radius: CGFloat = 20) -> some View {
        environment(\.onCard, true).background(Palette.card, in: .rect(cornerRadius: min(radius, 20), style: .continuous))
    }

    func screenBackground() -> some View { background { AppBackground() } }

    /// A List that wears the app canvas instead of the system grouped gray.
    func themedList() -> some View {
        scrollContentBackground(.hidden).screenBackground().listSectionSpacing(.compact)
    }

    /// Fades and lifts a block in, one after another.
    func cardReveal(_ index: Int) -> some View { modifier(CardReveal(index: index)) }
}

private struct CardReveal: ViewModifier {
    let index: Int
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(y: shown ? 0 : 16)
            .onAppear {
                withAnimation(.spring(duration: 0.6, bounce: 0.1).delay(Double(min(index, 8)) * 0.06)) { shown = true }
            }
    }
}

/// Scrolling screen scaffold: canvas, comfortable margins, no indicators.
struct ScreenScroll<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(spacing: 24) { content }
                .padding(.horizontal, 16)
                .padding(.top, 16)
                .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .screenBackground()
    }
}

/// Small tracked caps label above a block, with an optional action on the right.
struct SectionLabel: View {
    let title: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(AppFont.zoox(17, strong: true, relativeTo: .headline))
                .foregroundStyle(Palette.zooxDim)
            Spacer()
            if let actionTitle, let action {
                Button(actionTitle, action: action)
                    .font(AppFont.zoox(15, relativeTo: .subheadline))
                    .foregroundStyle(Palette.accent)
            }
        }
        .padding(.horizontal, 6)
    }
}

/// One padded card holding a stack of rows with hairline dividers between them.
struct GroupCard<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        VStack(spacing: 0) {
            if #available(iOS 18, *) {
                Group(subviews: content) { subviews in
                    ForEach(Array(subviews.enumerated()), id: \.element.id) { i, sub in
                        sub
                            .padding(.horizontal, 16)
                            .padding(.vertical, 13)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if i < subviews.count - 1 {
                            Rectangle().fill(Palette.hairline).frame(height: 1).padding(.leading, 62)
                        }
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 26) { content }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 13)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .cardSurface()
    }
}

/// A titled block of rows: label above, grouped card, optional footnote below.
struct Panel<Content: View>: View {
    var title: String?
    var actionTitle: String?
    var action: (() -> Void)?
    var footer: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let title { SectionLabel(title: title, actionTitle: actionTitle, action: action) }
            GroupCard { content }
            if let footer {
                Text(footer)
                    .font(AppFont.zoox(13.5, relativeTo: .footnote))
                    .foregroundStyle(Palette.zooxDim)
                    .padding(.horizontal, 6)
            }
        }
    }
}

struct ChartCard<Content: View>: View {
    let title: String
    var insight: String?
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text(title).font(.zooxHeading).accessibilityAddTraits(.isHeader)
            content
            if let insight { Text(insight).font(.zooxSmall).foregroundStyle(Palette.zooxDim) }
        }
    }
}

// MARK: - Buttons & rows

struct PillButtonStyle: ButtonStyle {
    var prominent = true
    @Environment(\.isEnabled) private var enabled
    @Environment(\.onCard) private var onCard

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppFont.zoox(16.5, strong: true, relativeTo: .body))
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .padding(.horizontal, 20)
            .frame(minHeight: 52)
            .foregroundStyle(prominent ? Palette.onInk : Color.primary)
            .background(prominent ? Palette.ink : (onCard ? Palette.buttonOnCard : Palette.button), in: .rect(cornerRadius: 17, style: .continuous))
            .opacity(enabled ? (configuration.isPressed ? 0.8 : 1) : 0.45)
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

extension ButtonStyle where Self == PillButtonStyle {
    static var pill: PillButtonStyle { PillButtonStyle(prominent: true) }
    static var pillQuiet: PillButtonStyle { PillButtonStyle(prominent: false) }
}

struct RowPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.5 : 1)
            .animation(.snappy(duration: 0.12), value: configuration.isPressed)
    }
}

struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .animation(.snappy(duration: 0.15), value: configuration.isPressed)
    }
}

struct RowChevron: View {
    var body: some View {
        Image(systemName: "chevron.right")
            .font(.system(size: 12, weight: .bold))
            .foregroundStyle(Palette.faint)
    }
}

/// A row inside a card that pushes a route.
struct NavRow<Label: View>: View {
    let route: Route
    @ViewBuilder var label: Label

    var body: some View {
        NavigationLink(value: route) {
            HStack(spacing: 8) { label; RowChevron() }.contentShape(.rect)
        }
        .buttonStyle(RowPressStyle())
    }
}

/// A row inside a card that runs an action.
struct ActionRow<Label: View>: View {
    var showsChevron = true
    let action: () -> Void
    @ViewBuilder var label: Label

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) { label; if showsChevron { RowChevron() } }.contentShape(.rect)
        }
        .buttonStyle(RowPressStyle())
    }
}

/// A tinted rounded-square icon, or with `plain` just the gray-green glyph Zoox uses. Red stays red.
struct IconChip: View {
    let symbol: String
    var tint: Color = Palette.accent
    var size: CGFloat = 34
    var plain = false

    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * (plain ? 0.6 : 0.46), weight: .medium))
            .foregroundStyle(plain && tint != Palette.danger ? Palette.zooxDim : tint)
            .frame(width: size, height: size)
            .background(plain ? .clear : tint.opacity(0.15), in: .rect(cornerRadius: size * 0.31, style: .continuous))
    }
}

/// A row with an icon chip, a title, an optional subtitle and a trailing value.
struct InfoRow: View {
    var symbol: String?
    var tint: Color = Palette.accent
    let title: String
    var subtitle: String?
    var value: String?
    var lines = 1

    var body: some View {
        HStack(spacing: 14) {
            if let symbol { IconChip(symbol: symbol, tint: tint, plain: true) }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(AppFont.zoox(17, relativeTo: .body)).foregroundStyle(tint == Palette.danger ? Palette.danger : .primary).lineLimit(lines)
                if let subtitle {
                    Text(subtitle).font(AppFont.zoox(13.5, relativeTo: .footnote)).foregroundStyle(Palette.zooxDim).lineLimit(3)
                }
            }
            Spacer(minLength: 8)
            if let value {
                Text(value)
                    .font(AppFont.zoox(15, relativeTo: .subheadline).monospacedDigit())
                    .foregroundStyle(Palette.zooxDim)
                    .multilineTextAlignment(.trailing)
            }
        }
    }
}

// MARK: - Rides

/// The inside of a ride row: date badge, "A → B", details, fare.
struct RideRowContent: View {
    let ride: Ride

    var body: some View {
        HStack(spacing: 14) {
            DateBadge(date: Stats.localDay(ride))
            VStack(alignment: .leading, spacing: 3) {
                Text(Selectors.rideTitle(ride))
                    .font(AppFont.zoox(17, relativeTo: .body))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                Text(details)
                    .font(AppFont.zoox(13.5, relativeTo: .footnote))
                    .foregroundStyle(Palette.zooxDim)
                    .lineLimit(1)
                if ride.isImported { ImportedBadge() }
            }
            Spacer(minLength: 4)
            FareLabel(ride: ride)
        }
    }

    private var details: String {
        var bits: [String] = []
        let t = Fmt.time(Stats.rideDate(ride), in: Stats.rideCalendar(ride).timeZone)
        if !t.isEmpty { bits.append(t) }
        if let m = Stats.rideMiles(ride) { bits.append(Fmt.miles(m.miles) + (m.estimated ? "*" : "")) }
        if let d = Stats.rideMinutes(ride) { bits.append(Fmt.duration(d.minutes) + (d.estimated ? "*" : "")) }
        return bits.joined(separator: " · ")
    }
}

/// A ride row for the trip history List.
struct RideRow: View {
    let ride: Ride

    var body: some View {
        NavigationLink(value: Route.ride(ride.id)) { ZooxTripRow(ride: ride) }
            .navigationLinkIndicatorVisibility(.hidden)
            .listRowBackground(Color.clear)
            .listRowSeparatorTint(Palette.zooxRule)
            .listRowInsets(EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8))
            .accessibilityLabel("Ride to \(Stats.placeLabel(ride.dropoff)), \(Stats.localDateTime(ride))\(ride.isImported ? ", manually imported" : "")")
    }
}

/// A ride row for a card.
struct RideLinkRow: View {
    let ride: Ride

    var body: some View {
        NavRow(route: .ride(ride.id)) { RideRowContent(ride: ride) }
    }
}

struct DateBadge: View {
    let date: Date?

    var body: some View {
        let parts = Fmt.dateShort(date).split(separator: " ")
        VStack(spacing: 0) {
            Text(parts.first.map { String($0).uppercased() } ?? "")
                .font(.system(size: 10, weight: .semibold))
                .tracking(0.8)
                .foregroundStyle(Palette.zooxDim)
            Text(parts.count > 1 ? String(parts[1]) : "–")
                .font(AppFont.display(22))
                .foregroundStyle(.primary)
        }
        .frame(width: 48, height: 48)
        .background(Palette.fill, in: .rect(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Stats

/// A stat tile: icon chip, big condensed number, label and caption.
struct StatTile: View {
    /// Every tile is this tall, so a grid of them lines up whatever their captions say.
    static let height: CGFloat = 150
    let symbol: String
    let tint: Color
    let label: String
    let value: String
    var caption: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            IconChip(symbol: symbol, tint: tint, size: 30, plain: true)
            VStack(alignment: .leading, spacing: 4) {
                StatValueText(label: label, value: value)
                    .font(AppFont.display(40))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(label)
                    .font(AppFont.zoox(14, strong: true, relativeTo: .subheadline))
                    .foregroundStyle(Palette.zooxDim)
                Text(caption ?? " ")
                    .font(AppFont.zoox(12.5, relativeTo: .caption)).foregroundStyle(Palette.faint)
                    .lineLimit(2, reservesSpace: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .frame(height: StatTile.height, alignment: .topLeading)
        .padding(16)
        .cardSurface(radius: 22)
        .accessibilityElement(children: .combine)
    }
}

struct TileGrid<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)], spacing: 12) {
            content
        }
    }
}

/// A single-line change indicator shared by comparison and weekly summaries.
struct DeltaPill: View {
    let delta: (text: String, direction: Fmt.Direction)
    var minimumWidth: CGFloat = 0

    var body: some View {
        let color: Color = delta.direction == .up ? Palette.accent : delta.direction == .down ? Palette.danger : .secondary
        let symbol = delta.direction == .down ? "arrow.down.right" : delta.direction == .up ? "arrow.up.right" : "equal"
        HStack(spacing: 5) {
            Image(systemName: symbol).font(.system(size: 11, weight: .bold))
            Text(delta.text).font(.system(size: 13, weight: .semibold).monospacedDigit())
        }
        .lineLimit(1)
        .foregroundStyle(color)
        .padding(.horizontal, 9)
        .padding(.vertical, 6)
        .frame(minWidth: minimumWidth)
        .fixedSize(horizontal: true, vertical: false)
        .background(color.opacity(0.14), in: .capsule)
    }
}

struct BarChartView: View {
    let values: [Int]
    let labels: [String]
    let titles: [String]
    var highlight: Int?
    let ids: [[String]]

    var body: some View {
        let top = max(1, values.max() ?? 1)
        HStack(alignment: .bottom, spacing: 0) {
            ForEach(values.indices, id: \.self) { i in
                column(i, top: top).accessibilityHidden(true)
            }
        }
        .chartColumns(zip(titles, ids).map { ChartPoint(title: $0, ids: $1) })
    }

    private func column(_ i: Int, top: Int) -> some View {
        let n = values[i]
        let color = n == 0 ? Color.primary.opacity(0.1) : Palette.accent.opacity(highlight == nil || highlight == i ? 1 : 0.45)
        return VStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 3)
                .fill(color)
                .frame(height: max(4, 106 * CGFloat(n) / CGFloat(top)))
                .padding(.horizontal, values.count > 16 ? 1 : 3)
                .frame(height: 106, alignment: .bottom)
            Text(labels[i].isEmpty ? " " : labels[i])
                .font(.caption2).foregroundStyle(Palette.zooxDim)
                .lineLimit(1).fixedSize().frame(width: 0)
        }
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }
}

/// Year filter ("All", "2026", "2025").
struct YearPills: View {
    @Binding var selection: Int?
    let years: [Int]
    var allLabel = "All"

    var body: some View {
        PillSegments(
            selection: $selection,
            options: [.init(value: nil, title: allLabel)] + years.prefix(4).map { .init(value: Int?.some($0), title: String($0)) }
        )
    }
}

// MARK: - States

struct EmptyStateView<Actions: View>: View {
    let symbol: String
    let title: String
    let message: String
    @ViewBuilder var actions: Actions

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: symbol)
        } description: {
            Text(message)
        } actions: {
            actions
        }
    }
}

extension EmptyStateView where Actions == EmptyView {
    init(symbol: String, title: String, message: String) {
        self.init(symbol: symbol, title: title, message: message) { EmptyView() }
    }
}

struct Notice: View {
    enum Tone { case info, warn, error }
    let tone: Tone
    let text: String

    var body: some View {
        let color: Color = tone == .error ? Palette.danger : tone == .warn ? Palette.gold : Palette.accent
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: tone == .info ? "info.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(color)
            Text(text).font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(color.opacity(0.13), in: .rect(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(color.opacity(0.25), lineWidth: 1) }
    }
}

/// Toolbar button: sync, or connect when no Zoox account is linked. Plain native white.
struct SyncButton: View {
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        if store.isDemo {
            Menu("Demo") {
                Button("Sign out of demo") { router.exitDemo = true }
            }
        } else if store.status.isSyncing {
            ProgressView()
        } else {
            Button {
                if store.isConnected { Task { await store.sync() } } else { router.signInTarget = nil; router.showSignIn = true }
            } label: {
                Image(systemName: store.isConnected ? "arrow.clockwise" : "person.crop.circle.badge.plus")
                    .foregroundStyle(.primary)
            }
            .accessibilityLabel(store.isConnected ? "Sync rides" : "Connect Zoox")
        }
    }
}

// MARK: - Accounts

/// Picks which account the app shows: all together, or one. Hidden with a single account.
struct AccountMenu: View {
    @Environment(RideStore.self) private var store

    var body: some View {
        Menu {
            Picker("Account", selection: Binding(get: { store.selectedId }, set: { store.select($0) })) {
                Label("All accounts", systemImage: "person.2.fill").tag(String?.none)
                ForEach(store.accounts) { a in
                    Text(a.name).tag(String?.some(a.id))
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: store.selectedId == nil ? "person.2.fill" : "person.fill")
                Text(store.selectedAccount?.name ?? "All accounts")
                    .font(AppFont.zoox(15, strong: true, relativeTo: .subheadline))
                    .lineLimit(1)
            }
            .foregroundStyle(.primary)
        }
        .accessibilityLabel("Account: \(store.selectedAccount?.name ?? "All accounts")")
    }
}

private struct AccountToolbar: ViewModifier {
    @Environment(RideStore.self) private var store

    func body(content: Content) -> some View {
        content.toolbar {
            if store.accounts.count > 1 {
                ToolbarItem(placement: .topBarLeading) { AccountMenu() }
            }
        }
    }
}

extension View {
    /// Adds the account picker to the navigation bar when there is more than one account.
    func accountMenuToolbar() -> some View { modifier(AccountToolbar()) }
}

/// One-tap account switching: every account is a row, the one being shown has a check. Nobody is signed out.
struct AccountSwitcher: View {
    @Environment(RideStore.self) private var store

    var body: some View {
        VStack(spacing: 0) {
            row(id: nil, title: "All accounts", symbol: "person.2.fill")
            ForEach(store.accounts) { a in row(id: a.id, title: a.name, symbol: "person.fill") }
        }
    }

    private func row(id: String?, title: String, symbol: String) -> some View {
        let on = store.selectedId == id
        return Button {
            Haptic.tick()
            withAnimation(.snappy) { store.select(id) }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: symbol).frame(width: 24).foregroundStyle(on ? Palette.accent : Palette.zooxDim)
                Text(title).font(.body.weight(on ? .semibold : .regular))
                Spacer()
                if on { Image(systemName: "checkmark.circle.fill").foregroundStyle(Palette.accent) }
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .contentShape(.rect)
        }
        .buttonStyle(RowPressStyle())
        .accessibilityIdentifier("switch-account-\(id ?? "all")")
    }
}
