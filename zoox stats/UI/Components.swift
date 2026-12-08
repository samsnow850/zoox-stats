import Charts
import SwiftUI

/// One ride in a list: date badge, "A → B", and a line of details with the fare on the right.
struct RideRow: View {
    let ride: Ride

    var body: some View {
        NavigationLink(value: Route.ride(ride.id)) {
            HStack(spacing: 12) {
                DateBadge(date: ride.startTime)
                VStack(alignment: .leading, spacing: 2) {
                    Text(Selectors.rideTitle(ride))
                        .font(.body.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                    Text(details)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 4)
                if let cents = ride.amountCents {
                    Text(Fmt.money(cents))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 2)
        }
        .accessibilityLabel("Ride \(Selectors.rideTitle(ride))")
    }

    private var details: String {
        var bits: [String] = []
        let t = Fmt.time(ride.startTime)
        if !t.isEmpty { bits.append(t) }
        if let m = Stats.rideMiles(ride) { bits.append(Fmt.miles(m.miles) + (m.estimated ? "*" : "")) }
        if let d = ride.durationMinutes, d >= 0.5 { bits.append(Fmt.duration(d)) }
        return bits.joined(separator: " · ")
    }
}

struct DateBadge: View {
    let date: Date?

    var body: some View {
        let parts = Fmt.dateShort(date).split(separator: " ")
        VStack(spacing: -1) {
            Text(parts.first.map { String($0).uppercased() } ?? "")
                .font(.system(size: 10, weight: .bold))
                .tracking(0.5)
                .foregroundStyle(Palette.tint)
            Text(parts.count > 1 ? String(parts[1]) : "–")
                .font(.system(size: 19, weight: .bold))
                .foregroundStyle(.primary)
        }
        .frame(width: 46, height: 46)
        .background(Palette.fill, in: .rect(cornerRadius: 11, style: .continuous))
    }
}

/// A rounded stat tile: symbol, label, big value and an optional caption.
struct StatTile: View {
    let symbol: String
    let tint: Color
    let label: String
    let value: String
    var caption: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Label {
                Text(label).font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
            } icon: {
                Image(systemName: symbol).foregroundStyle(tint)
            }
            Text(value)
                .font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            if let caption {
                Text(caption).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
        .frame(maxWidth: .infinity, minHeight: 92, alignment: .topLeading)
        .padding(14)
        .background(Palette.card, in: .rect(cornerRadius: 20, style: .continuous))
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

/// Simple bar chart; one bar can be highlighted.
struct BarChartView: View {
    let values: [Int]
    var labels: [String]?
    var color: Color = Palette.tint
    var highlight: Int?
    var height: CGFloat = 120

    var body: some View {
        Chart {
            ForEach(Array(values.enumerated()), id: \.offset) { i, v in
                BarMark(x: .value("Index", i), y: .value("Rides", v), width: .ratio(0.7))
                    .foregroundStyle(v == 0 ? Color.secondary.opacity(0.2) : (highlight == nil || highlight == i ? color : color.opacity(0.4)))
                    .cornerRadius(3)
            }
        }
        .chartYAxis(.hidden)
        .chartXScale(domain: -0.5 ... Double(max(values.count, 1)) - 0.5)
        .chartXAxis {
            if let labels {
                AxisMarks(values: Array(labels.indices)) { v in
                    if let i = v.as(Int.self), labels.indices.contains(i), !labels[i].isEmpty {
                        AxisValueLabel(centered: true) { Text(labels[i]).font(.caption2) }
                    }
                }
            }
        }
        .frame(height: height)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(labels.map { ls in zip(ls, values).map { "\($0): \($1)" }.joined(separator: ", ") } ?? values.map(String.init).joined(separator: ", "))
    }
}

/// Year filter pills ("All", "2026", "2025").
struct YearPills: View {
    @Binding var selection: Int?
    let years: [Int]
    var allLabel = "All"

    var body: some View {
        Picker("Period", selection: $selection) {
            Text(allLabel).tag(Int?.none)
            ForEach(years, id: \.self) { y in Text(String(y)).tag(Int?.some(y)) }
        }
        .pickerStyle(.segmented)
    }
}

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
        Label {
            Text(text).font(.subheadline)
        } icon: {
            Image(systemName: tone == .info ? "info.circle.fill" : "exclamationmark.triangle.fill")
                .foregroundStyle(tone == .error ? .red : tone == .warn ? .orange : Palette.tint)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background((tone == .error ? Color.red : tone == .warn ? Color.orange : Palette.tint).opacity(0.12), in: .rect(cornerRadius: 16, style: .continuous))
    }
}

/// Toolbar button: sync, or connect when no Zoox account is linked.
struct SyncButton: View {
    @Environment(RideStore.self) private var store
    @Environment(Router.self) private var router

    var body: some View {
        if store.status.isSyncing {
            ProgressView()
        } else {
            Button {
                if store.tokens != nil { Task { await store.sync() } } else { router.showSignIn = true }
            } label: {
                Image(systemName: store.tokens != nil ? "arrow.clockwise" : "person.crop.circle.badge.plus")
            }
            .accessibilityLabel(store.tokens != nil ? "Sync rides" : "Connect Zoox")
        }
    }
}

/// A row with an SF Symbol, a title, an optional subtitle and a trailing value.
struct InfoRow: View {
    var symbol: String?
    var tint: Color = Palette.tint
    let title: String
    var subtitle: String?
    var value: String?
    var lines = 1

    var body: some View {
        HStack(spacing: 12) {
            if let symbol {
                Image(systemName: symbol)
                    .font(.system(size: 17))
                    .foregroundStyle(tint)
                    .frame(width: 26)
            }
            VStack(alignment: .leading, spacing: 2) {
                Text(title).lineLimit(lines)
                if let subtitle {
                    Text(subtitle).font(.footnote).foregroundStyle(.secondary).lineLimit(3)
                }
            }
            Spacer(minLength: 8)
            if let value {
                Text(value).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
            }
        }
    }
}
