import SwiftUI

extension View {
    /// Every map with zooxStyle needs this button in place of the SDK's credits sheet.
    func mapCredits(bottom: CGFloat = 12, trailing: CGFloat = 16) -> some View {
        overlay(alignment: .bottomTrailing) {
            MapCreditsButton()
                .padding(.trailing, max(0, trailing - MapCreditsButton.inset))
                .padding(.bottom, max(0, bottom - MapCreditsButton.inset))
        }
    }
}

private struct MapCreditsButton: View {
    /// Keep a 44-point tap target around the 20-point glyph.
    static let inset: CGFloat = 12
    @State private var open = false

    var body: some View {
        Button {
            Haptic.tick()
            open = true
        } label: {
            RiderGlyph(kind: .info)
                .frame(width: 20, height: 20)
                .foregroundStyle(Palette.ink.opacity(0.48))
                .padding(Self.inset)
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel("About this map")
        .accessibilityIdentifier("map-credits")
        .bottomPanel(isPresented: $open, style: .mapCredits) { MapCreditsView() }
    }
}

private struct MapCreditsView: View {
    @Environment(\.closePanel) private var close
    @Environment(\.openURL) private var openURL
    @State private var showingTelemetry = false
    @AppStorage("MGLMapboxMetricsEnabled") private var sharesUsage = false

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Text(showingTelemetry ? "Mapbox telemetry" : "Powered by Mapbox")
                    .font(.rider(24)).tracking(0.15).accessibilityAddTraits(.isHeader)
                Spacer(minLength: 0)
                Button { close() } label: {
                    RiderGlyph(kind: .close).frame(width: 22, height: 22)
                        .frame(width: 44, height: 44).contentShape(.rect)
                }
                .padding(.trailing, -6)
                .accessibilityLabel("Close")
                .accessibilityIdentifier("map-credits-close")
            }
            .frame(minHeight: 64)
            .padding(.top, 8)
            if showingTelemetry { telemetry } else { credits }
        }
        .font(.rider(18))
        .tracking(0.45)
        .foregroundStyle(Palette.ink)
        .buttonStyle(.plain)
        .multilineTextAlignment(.leading)
        .padding(.horizontal, 20)
        .padding(.bottom, 12)
        .background {
            GeometryReader { geo in
                Color.clear.preference(key: PanelSummaryHeight.self, value: geo.size.height)
            }
        }
    }

    @ViewBuilder private var credits: some View {
        link("© Mapbox", "https://www.mapbox.com/about/maps/")
        ZooxRule()
        link("© OpenStreetMap", "https://www.openstreetmap.org/copyright")
        ZooxRule()
        link("Mapbox privacy policy", "https://www.mapbox.com/legal/privacy#product-privacy-policy")
        ZooxRule()
        link("Improve this map", "https://apps.mapbox.com/feedback/")
        ZooxRule()
        Button {
            showingTelemetry = true
        } label: {
            row("Mapbox telemetry", icon: .back)
        }
        .accessibilityIdentifier("map-credits-telemetry")
    }

    @ViewBuilder private var telemetry: some View {
        Text("You can help to make OpenStreetMap and Mapbox maps better by contributing anonymous usage data.")
            .font(.rider(14)).tracking(0).foregroundStyle(Palette.zooxDim)
            .lineSpacing(2).fixedSize(horizontal: false, vertical: true)
            .padding(.top, -3).padding(.bottom, 13)
        link("Tell me more", "https://www.mapbox.com/telemetry/")
        ZooxRule()
        Toggle("Participate", isOn: $sharesUsage)
            .toggleStyle(ParticipationSwitch())
            .frame(minHeight: 64)
            .accessibilityIdentifier("map-credits-usage")
    }

    private func link(_ title: String, _ address: String) -> some View {
        Button {
            if let url = URL(string: address) { openURL(url) }
        } label: {
            row(title, icon: .externalLink)
        }
        .accessibilityAddTraits(.isLink)
    }

    private func row(_ title: String, icon: RiderGlyph.Kind) -> some View {
        HStack(spacing: 12) {
            Text(title)
            Spacer(minLength: 0)
            RiderGlyph(kind: icon)
                .rotationEffect(.degrees(icon == .back ? 180 : 0))
                .frame(width: 20, height: 20)
                .foregroundStyle(Palette.zooxDim)
                .padding(.trailing, 2)
        }
        .frame(minHeight: 64)
        .contentShape(.rect)
    }
}

/// Keep the round thumb and compact track across iOS versions.
private struct ParticipationSwitch: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            configuration.isOn.toggle()
        } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 0)
                Capsule()
                    .fill(Palette.ink.opacity(configuration.isOn ? 1 : 0.22))
                    .frame(width: 51, height: 31)
                    .overlay(alignment: configuration.isOn ? .trailing : .leading) {
                        Circle().fill(.white).frame(width: 27, height: 27)
                            .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
                            .padding(2)
                    }
                    .animation(.snappy, value: configuration.isOn)
            }
            .frame(minHeight: 44)
            .contentShape(.rect)
        }
        .accessibilityRepresentation {
            Toggle(isOn: configuration.$isOn) { configuration.label }
                .toggleStyle(.switch)
        }
    }
}
