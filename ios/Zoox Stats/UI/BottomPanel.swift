import SwiftUI

enum BottomPanelStyle {
    case standard, compact, confirmation, mapCredits

    func background(in scheme: ColorScheme) -> Color {
        switch self {
        case .standard: Palette.card
        case .mapCredits where scheme == .dark: Palette.zooxHeader
        default: Palette.canvas
        }
    }

    var dimming: Double {
        switch self {
        case .standard: 0.45
        case .compact: 0.20
        case .confirmation, .mapCredits: 0.40
        }
    }
}

extension View {
    /// Zoox's own kind of bottom sheet: edge to edge, as tall as what's in it, over a dimmed screen.
    /// The system sheet floats with gaps around it, so this one is drawn by the app.
    func bottomPanel<Content: View>(isPresented: Binding<Bool>, style: BottomPanelStyle = .standard, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(BottomPanelCover(isPresented: isPresented, style: style, panel: content))
    }
}

/// Puts the panel over everything, tab bar included. The cover itself comes and goes at once; the panel inside does the sliding.
private struct BottomPanelCover<Panel: View>: ViewModifier {
    @Binding var isPresented: Bool
    let style: BottomPanelStyle
    @ViewBuilder var panel: () -> Panel
    @State private var covering = false

    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $covering) {
                BottomPanel(style: style, content: panel) {
                    set(false)
                    isPresented = false
                }
                .presentationBackground(.clear)
            }
            .onChange(of: isPresented) { if isPresented { set(true) } }
    }

    private func set(_ on: Bool) {
        var quiet = Transaction()
        quiet.disablesAnimations = true
        withTransaction(quiet) { covering = on }
    }
}

struct ClosePanelAction {
    let action: @MainActor () -> Void

    @MainActor func callAsFunction() { action() }
}

extension EnvironmentValues {
    /// Slides the panel away. Does nothing outside a panel.
    @Entry var closePanel = ClosePanelAction(action: {})
}

struct PanelSummaryHeight: PreferenceKey {
    static let defaultValue: CGFloat = 0
    static func reduce(value: inout CGFloat, nextValue: () -> CGFloat) {
        value = max(value, nextValue())
    }
}

private struct BottomPanel<Content: View>: View {
    let style: BottomPanelStyle
    @ViewBuilder var content: () -> Content
    let onClosed: @MainActor () -> Void
    @Environment(\.colorScheme) private var scheme
    @State private var shown = false
    @State private var drag: CGFloat = 0
    @State private var contentHeight: CGFloat = 0

    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                Color.black.opacity(shown ? style.dimming : 0)
                    .ignoresSafeArea()
                    .onTapGesture { close() }
                    .accessibilityHidden(true)
                // Always drawn, just below the screen until it's time, so its height is known before it slides in.
                panel(maxHeight: geo.size.height * 0.88)
                    .offset(y: shown ? drag : geo.size.height + 120)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .environment(\.closePanel, ClosePanelAction { close() })
        .accessibilityAction(.escape) { close() }
        .onAppear { withAnimation(.spring(duration: 0.4, bounce: 0)) { shown = true } }
    }

    private func panel(maxHeight: CGFloat) -> some View {
        let radius: CGFloat = style == .compact ? 14 : 36
        return ScrollView {
            content()
                .frame(maxWidth: .infinity)
        }
        .onPreferenceChange(PanelSummaryHeight.self) { height in
            guard height > 0 else { return }
            if style == .mapCredits && contentHeight > 0 {
                withAnimation(.snappy) { contentHeight = height }
            } else {
                contentHeight = height
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .frame(height: min(contentHeight, maxHeight))
        .frame(maxWidth: 560)
        .clipShape(UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous))
        .background {
            UnevenRoundedRectangle(topLeadingRadius: radius, topTrailingRadius: radius, style: .continuous)
                .fill(style.background(in: scheme))
                .ignoresSafeArea(edges: .bottom)
                // Keeps the bottom covered while the panel is pulled up a little.
                .padding(.bottom, -40)
        }
        .overlay(alignment: .top) { if style == .standard || style == .mapCredits { handle } }
        .accessibilityAddTraits(.isModal)
    }

    /// Pull down anywhere along the top to close. The close button sits to the right of it.
    private var handle: some View {
        Color.clear
            .frame(height: 64)
            .contentShape(.rect)
            .padding(.trailing, 72)
            .gesture(
                DragGesture(coordinateSpace: .global)
                    .onChanged { drag = max(-12, $0.translation.height) }
                    .onEnded { end in
                        if end.translation.height > 110 || end.predictedEndTranslation.height > 260 { close() } else {
                            withAnimation(.spring(duration: 0.3, bounce: 0.1)) { drag = 0 }
                        }
                    }
            )
            .accessibilityHidden(true)
    }

    private func close() {
        guard shown else { return }
        withAnimation(.easeIn(duration: 0.24)) { shown = false } completion: { onClosed() }
    }
}
