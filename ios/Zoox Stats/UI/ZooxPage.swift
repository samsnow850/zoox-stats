import SwiftUI

// The look of the trip screens in the Zoox app: a pale header with round bottom corners,
// a flat sage page, big quiet type and thin dividers instead of cards.

extension Font {
    static let zooxTitle = AppFont.zoox(27, relativeTo: .title)
    static let zooxHeading = AppFont.zoox(20, strong: true, relativeTo: .title3)
    static let zooxRow = AppFont.zoox(20, relativeTo: .title3)
    static let zooxBody = AppFont.zoox(17, relativeTo: .body)
    static let zooxSmall = AppFont.zoox(15.5, relativeTo: .subheadline)
}

extension View {
    @ViewBuilder func hideTopScrollEffect() -> some View {
        if #available(iOS 26, *) {
            scrollEdgeEffectHidden(true, for: .top)
        } else {
            self
        }
    }

    /// Sage page under Zoox's rounded header.
    func zooxPage(_ title: String, showsTitle: Bool = true) -> some View {
        background(Palette.zooxPage.ignoresSafeArea())
            .safeAreaInset(edge: .top, spacing: 0) {
                Color.clear
                    .frame(maxWidth: .infinity)
                    .frame(height: 10)
                    .background {
                        UnevenRoundedRectangle(bottomLeadingRadius: 32, bottomTrailingRadius: 32, style: .continuous)
                            .fill(Palette.zooxHeader)
                            .ignoresSafeArea(edges: .top)
                    }
                    .allowsHitTesting(false)
            }
            .hideTopScrollEffect()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.hidden, for: .navigationBar)
            .toolbar {
                if showsTitle {
                    ToolbarItem(placement: .principal) {
                        Text(title).font(AppFont.zoox(20, relativeTo: .headline)).lineLimit(1).accessibilityAddTraits(.isHeader)
                    }
                }
            }
    }
}

/// The same header for sheets, with a close button.
struct ZooxSheetHeader: View {
    let title: String
    let closeId: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        HStack(spacing: 14) {
            Button { dismiss() } label: {
                Image(systemName: "xmark").font(.system(size: 18, weight: .medium)).frame(width: 44, height: 44).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Close")
            .accessibilityIdentifier(closeId)
            Text(title).font(.zooxRow).accessibilityAddTraits(.isHeader)
            Spacer()
        }
        .padding(.horizontal, 12).padding(.top, 18).padding(.bottom, 12)
        .background(Palette.zooxHeader, in: .rect(bottomLeadingRadius: 28, bottomTrailingRadius: 28, style: .continuous))
    }
}

struct ZooxRule: View {
    var body: some View { Rectangle().fill(Palette.zooxRule).frame(height: 1) }
}

/// A heading with lines under it, split by thin dividers.
struct ZooxSection<Content: View>: View {
    let title: String
    @Environment(\.countSection) private var section
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(title).font(.zooxHeading).padding(.bottom, 6).accessibilityAddTraits(.isHeader)
            if #available(iOS 18, *) {
                Group(subviews: content) { subviews in
                    ForEach(Array(subviews.enumerated()), id: \.element.id) { i, sub in
                        if i > 0 { ZooxRule() }
                        sub.padding(.vertical, 14).frame(maxWidth: .infinity, alignment: .leading)
                    }
                }
            } else {
                VStack(alignment: .leading, spacing: 28) { content }
                    .padding(.vertical, 14)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.countSection, section.map { "\($0).\(title)" })
    }
}

/// "Vehicle ............ ZX-104"
struct ZooxLine: View {
    let label: String
    var note: String?
    let value: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label).font(.zooxBody).foregroundStyle(.primary)
                if let note { Text(note).font(.zooxSmall).foregroundStyle(Palette.zooxDim) }
            }
            Spacer(minLength: 0)
            StatValueText(label: label, value: value).font(.zooxBody.monospacedDigit()).foregroundStyle(Palette.zooxDim).multilineTextAlignment(.trailing)
        }
        .accessibilityElement(children: .combine)
    }
}

struct ZooxChevron: View {
    var body: some View {
        Image(systemName: "chevron.right").font(.system(size: 17, weight: .medium)).foregroundStyle(Palette.zooxDim).accessibilityHidden(true)
    }
}

/// "4.32 mi" with the squiggle and "25 min" with the clock.
struct ZooxTripFacts: View {
    let miles: String?
    let minutes: String?

    var body: some View {
        HStack(spacing: 28) {
            if let miles { fact("point.topleft.down.to.point.bottomright.curvepath", miles) }
            if let minutes { fact("clock.fill", minutes) }
        }
        .foregroundStyle(Palette.zooxDim)
    }

    private func fact(_ symbol: String, _ text: String) -> some View {
        HStack(spacing: 8) {
            Image(systemName: symbol).font(.system(size: 20)).accessibilityHidden(true)
            Text(text).font(.rider(16).monospacedDigit())
        }
    }
}

/// Pickup and drop-off joined by a black line, each with its time.
struct ZooxStops<Pickup: View, Dropoff: View>: View {
    @ViewBuilder var pickup: Pickup
    @ViewBuilder var dropoff: Dropoff

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            stop("Pickup", pickup)
            stop("Drop-off", dropoff)
        }
        .overlayPreferenceValue(StopDots.self, alignment: .topLeading) { dots in
            GeometryReader { geo in
                let ys = dots.map { geo[$0].y }
                if let top = ys.first, let bottom = ys.last {
                    Rectangle().fill(Color.primary).frame(width: 3, height: max(0, bottom - top)).offset(x: 8.5, y: top)
                    ForEach(Array(ys.enumerated()), id: \.offset) { _, y in
                        Circle().fill(Color.primary)
                            .frame(width: 12, height: 12).offset(x: 4, y: y - 6)
                    }
                }
            }
            .foregroundStyle(.primary)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
        }
    }

    private func stop(_ label: String, _ content: some View) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.rider(14)).foregroundStyle(Palette.zooxDim)
            content.anchorPreference(key: StopDots.self, value: .leading) { [$0] }
        }
        .padding(.leading, 40)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Where the middle of each stop's name is, so its dot lines up even when the address wraps.
private struct StopDots: PreferenceKey {
    static let defaultValue: [Anchor<CGPoint>] = []
    static func reduce(value: inout [Anchor<CGPoint>], nextValue: () -> [Anchor<CGPoint>]) { value += nextValue() }
}

struct ZooxStopRow: View {
    let name: String
    var note: String?
    let time: String

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(.rider(18)).foregroundStyle(.primary).multilineTextAlignment(.leading)
                if let note { Text(note).font(.zooxSmall).foregroundStyle(Palette.zooxDim).multilineTextAlignment(.leading) }
            }
            Spacer(minLength: 0)
            Text(time).font(.rider(14).monospacedDigit()).foregroundStyle(Palette.zooxDim).fixedSize()
        }
        .contentShape(.rect)
    }
}

/// A trip in the history list: where it went, when, and the details under it.
struct ZooxTripRow: View {
    let ride: Ride

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(Stats.placeLabel(ride.dropoff)).font(.zooxRow).foregroundStyle(.primary).lineLimit(2)
                if Stats.rideDate(ride) != nil {
                    Text(Stats.localDateTime(ride)).font(.zooxSmall).foregroundStyle(Palette.zooxDim)
                }
                let summary = details
                if !summary.isEmpty {
                    Text(summary).font(.zooxSmall).foregroundStyle(Palette.zooxDim).lineLimit(1)
                }
                if ride.isImported { ImportedBadge() }
            }
            Spacer(minLength: 0)
            FareLabel(ride: ride, font: .zooxSmall)
            ZooxChevron()
        }
        .padding(.vertical, 8)
    }

    private var details: String {
        var bits: [String] = []
        if let m = Stats.rideMiles(ride) { bits.append(Fmt.miles(m.miles) + (m.estimated ? "*" : "")) }
        if let d = Stats.rideMinutes(ride) { bits.append(Fmt.duration(d.minutes) + (d.estimated ? "*" : "")) }
        return bits.joined(separator: " · ")
    }
}

/// Marks a ride that was added from an emailed receipt instead of a sync.
struct ImportedBadge: View {
    var body: some View {
        // Not a Label: a list lines its divider up with a label's text.
        HStack(spacing: 5) {
            Image(systemName: "envelope.fill").imageScale(.small).accessibilityHidden(true)
            Text("Manually imported")
        }
            .font(AppFont.zoox(12.5, strong: true, relativeTo: .caption))
            .foregroundStyle(Palette.accent)
            .padding(.horizontal, 9).padding(.vertical, 4)
            .background(Palette.accent.opacity(0.14), in: .capsule)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("imported-badge")
    }
}
