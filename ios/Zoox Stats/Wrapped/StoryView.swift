import SwiftUI

private struct StoryChartFrame: PreferenceKey {
    static let defaultValue = CGRect.zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

extension View {
    func storyChart() -> some View {
        background {
            GeometryReader { geo in
                Color.clear.preference(key: StoryChartFrame.self, value: geo.frame(in: .named("story")))
            }
        }
    }
}

struct SlideContext {
    var restart: () -> Void
    var close: () -> Void
    var width: CGFloat
}

struct Slide: Identifiable {
    let key: String
    let scene: WScene.Key
    /// Seconds before auto-advancing; nil stays until the viewer moves on.
    var duration: Double? = 6.5
    /// True when the slide has its own buttons.
    var interactive = false
    let content: (SlideContext) -> AnyView
    var id: String { key }
}

/// Stories-style player: full-bleed scenes, segmented progress that auto-advances, tap left/right to
/// move, hold to pause, and haptics on every beat.
struct StoryView: View {
    let slides: [Slide]
    let periodLabel: String
    let onClose: () -> Void

    private static let pad: CGFloat = 24

    @State private var index = 0
    @State private var runId = 0
    @State private var progress = 0.0
    @State private var held = false
    @State private var chartFrame = CGRect.zero
    @State private var selection: ChartSelection?
    @State private var pressing = false
    @State private var holdTask: Task<Void, Never>?

    private var slide: Slide { slides[min(index, slides.count - 1)] }
    private var scene: WScene { .of(slide.scene) }

    var body: some View {
        GeometryReader { geo in
            let ctx = SlideContext(restart: restart, close: onClose, width: geo.size.width - Self.pad * 2)
            ZStack(alignment: .top) {
                Backdrop(scene: scene)

                slide.content(ctx)
                    .environment(\.wScene, scene)
                    .environment(\.slideWidth, ctx.width)
                    .padding(.horizontal, Self.pad)
                    .padding(.top, 64)
                    .padding(.bottom, 26)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .id("\(slide.key)-\(runId)")
                    .transition(.opacity)
                    .allowsHitTesting(slide.interactive)

                chrome
            }
            .contentShape(.rect)
            .coordinateSpace(name: "story")
            .onPreferenceChange(StoryChartFrame.self) { chartFrame = $0 }
            .simultaneousGesture(pressGesture(width: geo.size.width))
            .animation(.easeOut(duration: 0.3), value: index)
        }
        .environment(\.inspectChart, $selection)
        .sheet(item: $selection) { ChartDetails(selection: $0) }
        .statusBarHidden(false)
        .task(id: "\(index)-\(runId)") { await runTimer() }
        .onChange(of: index) { _, i in
            if i >= slides.count - 1, slides.count > 1 { Haptic.celebrate() }
        }
        .accessibilityElement(children: .contain)
        .accessibilityHint("Tap the right side for next, left for previous, press and hold to pause.")
        .accessibilityAction(named: "Next") { go(index + 1) }
        .accessibilityAction(named: "Previous") { go(index - 1) }
    }

    private var chrome: some View {
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                ForEach(Array(slides.enumerated()), id: \.element.key) { i, _ in
                    let fill = i < index ? 1 : i == index ? progress : 0
                    GeometryReader { g in
                        ZStack(alignment: .leading) {
                            Capsule().fill(scene.fg.opacity(0.25))
                            Capsule().fill(scene.fg).frame(width: g.size.width * fill)
                        }
                    }
                    .frame(height: 6)
                }
            }
            .allowsHitTesting(false)
            HStack {
                Text("ZOOX WRAPPED · \(periodLabel.uppercased())")
                    .font(AppFont.title(12))
                    .tracking(0.6)
                    .opacity(0.85)
                Spacer()
                Button {
                    Haptic.soft()
                    onClose()
                } label: {
                    Image(systemName: "xmark")
                        .font(.system(size: 13, weight: .heavy))
                        .frame(width: 32, height: 32)
                        .background(scene.fg.opacity(0.16), in: .circle)
                        .contentShape(.circle.inset(by: -14))
                }
                .accessibilityLabel("Close")
            }
            .padding(.leading, 4)
            .foregroundStyle(scene.fg)
        }
        .padding(.horizontal, 16)
        .padding(.top, 10)
        .opacity(held ? 0.35 : 1)
        .animation(.easeOut(duration: 0.2), value: held)
    }

    private func pressGesture(width: CGFloat) -> some Gesture {
        DragGesture(minimumDistance: 0)
            .onChanged { v in
                guard !chartFrame.contains(v.startLocation), !pressing else { return }
                pressing = true
                holdTask = Task {
                    try? await Task.sleep(for: .milliseconds(180))
                    if !Task.isCancelled, slide.duration != nil {
                        held = true
                        Haptic.press()
                    }
                }
            }
            .onEnded { v in
                guard pressing else { return }
                pressing = false
                holdTask?.cancel()
                if held {
                    held = false
                    Haptic.soft()
                } else if abs(v.translation.width) < 30, abs(v.translation.height) < 30 {
                    go(v.location.x < width * 0.3 ? index - 1 : index + 1)
                } else if v.translation.height > 120 {
                    onClose()
                }
            }
    }

    private func go(_ target: Int) {
        let next = max(0, min(slides.count - 1, target))
        if next == index {
            // Tapping back on the first slide restarts it.
            if target < 0 { runId += 1 }
            return
        }
        Haptic.soft()
        index = next
    }

    private func restart() {
        Haptic.soft()
        index = 0
        runId += 1
    }

    private func runTimer() async {
        progress = 0
        guard let duration = slide.duration else {
            progress = 1
            return
        }
        var last = Date()
        while !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(16))
            let now = Date()
            let dt = now.timeIntervalSince(last)
            last = now
            if held || selection != nil { continue }
            progress = min(1, progress + dt / duration)
            if progress >= 1 {
                go(index + 1)
                return
            }
        }
    }
}

/// The full-screen Wrapped story for a year, or all time when `year` is nil.
struct WrappedView: View {
    let year: Int?
    @Environment(RideStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let stats = Stats.compute(store.rides, year: year)
        if stats.rideCount == 0 {
            ZStack {
                Backdrop(scene: .of(.mint))
                VStack(spacing: 14) {
                    Image(systemName: "car.side").font(.system(size: 56, weight: .light))
                    Text("NO RIDES TO SHOW").font(AppFont.display(56)).multilineTextAlignment(.center)
                    Text(stats.year == nil ? "Sync your rides to build your Wrapped." : "There aren't any rides in \(String(stats.year!)) yet.")
                        .font(AppFont.title(17))
                        .multilineTextAlignment(.center)
                    Button {
                        Haptic.soft()
                        dismiss()
                    } label: {
                        Text("Close")
                            .font(AppFont.title(16))
                            .foregroundStyle(Luna.mint)
                            .padding(.horizontal, 36)
                            .padding(.vertical, 14)
                            .background(Luna.ink, in: .capsule)
                    }
                    .padding(.top, 18)
                }
                .foregroundStyle(Luna.ink)
                .padding(.horizontal, 32)
            }
        } else {
            let heatmap = Selectors.heatmap(store.rides, year: year)
            let dayparts = Selectors.dayparts(stats.byHour)
            StoryView(slides: WrappedSlides.build(stats: stats, heatmap: heatmap, dayparts: dayparts), periodLabel: stats.periodLabel) {
                dismiss()
            }
        }
    }
}
