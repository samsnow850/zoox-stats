import SwiftUI
import UIKit

// MARK: - Pill switcher

/// The app's own segmented control: a sliding mint pill on a soft track, in the title font.
struct PillSegments<Value: Hashable>: View {
    struct Option: Identifiable {
        var value: Value
        var title: String
        var symbol: String?
        var id: String { title }
    }

    @Binding var selection: Value
    let options: [Option]
    var compact = false
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options) { option in
                let on = option.value == selection
                Button {
                    guard !on else { return }
                    Haptic.tick()
                    withAnimation(.spring(duration: 0.35, bounce: 0.18)) { selection = option.value }
                } label: {
                    HStack(spacing: 6) {
                        if let symbol = option.symbol { Image(systemName: symbol).font(.system(size: 12, weight: .bold)) }
                        Text(option.title).font(AppFont.zoox(compact ? 13 : 14.5, strong: true, relativeTo: .subheadline)).lineLimit(1).minimumScaleFactor(0.7)
                    }
                    .foregroundStyle(on ? Palette.onInk : Palette.zooxDim)
                    .frame(maxWidth: .infinity)
                    .frame(height: compact ? 32 : 38)
                    .background {
                        if on { RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Palette.ink).matchedGeometryEffect(id: "pill", in: ns) }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(4)
        .background(Palette.card, in: .rect(cornerRadius: 17, style: .continuous))
    }
}

// MARK: - Bottom sheets

/// The app's bottom sheet: big condensed title, a round close button and the canvas glow behind.
struct BrandSheet<Content: View>: View {
    let title: String
    var subtitle: String?
    var closeLabel = "Done"
    @ViewBuilder var content: Content
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 20) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 6) {
                    Text(title.uppercased())
                        .font(AppFont.display(34))
                        .foregroundStyle(.primary)
                        .lineLimit(2)
                        .minimumScaleFactor(0.6)
                    if let subtitle {
                        Text(subtitle).font(AppFont.zoox(15, relativeTo: .subheadline)).foregroundStyle(Palette.zooxDim).lineLimit(3)
                    }
                }
                Spacer(minLength: 12)
                Button { dismiss() } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .heavy))
                        .foregroundStyle(Palette.zooxDim)
                        .frame(width: 34, height: 34)
                        .background(Palette.fill, in: .circle)
                }
                .buttonStyle(PressScaleStyle())
                .accessibilityLabel(closeLabel)
                .accessibilityIdentifier("sheet-close")
            }
            content
        }
        .padding(.horizontal, 22)
        .padding(.top, 26)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background { SheetGlow() }
    }
}

private struct SheetGlow: View {
    var body: some View {
        ZStack(alignment: .top) {
            Palette.canvas
            RadialGradient(colors: [Palette.card.opacity(0.7), .clear], center: .topLeading, startRadius: 0, endRadius: 320)
                .frame(height: 360)
        }
        .ignoresSafeArea()
    }
}

extension View {
    /// Presents content as the app's custom sheet: canvas background, grabber.
    /// Corner radius is left to the system so the floating sheet's bottom corners
    /// follow the display's own rounded corners.
    func brandSheetStyle(_ detents: Set<PresentationDetent> = [.medium, .large]) -> some View {
        presentationDetents(detents)
            .presentationDragIndicator(.visible)
            .presentationBackground(Palette.canvas)
    }
}

// MARK: - Navigation bar fonts

enum BrandChrome {
    /// Screen titles in the app's own fonts, everywhere a navigation bar shows.
    static func apply() {
        let nav = UINavigationBar.appearance()
        if let title = UIFont(name: AppFont.titleName, size: 16) {
            nav.titleTextAttributes = [.font: title, .kern: 0.4]
        }
        if let large = UIFont(name: AppFont.displayName, size: 38) {
            nav.largeTitleTextAttributes = [.font: large]
        }
    }
}
