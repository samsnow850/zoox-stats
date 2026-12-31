import SwiftUI

extension EnvironmentValues {
    /// Only stat screens opt in. A receipt, vehicle ID or live reading stays static.
    @Entry var homeCounts = false
    @Entry var countSection: String?
}

struct StatValueText: View {
    let label: String
    let value: String
    @Environment(\.countSection) private var section

    var body: some View {
        if let section {
            RollingNumberText(metric: .row(section: section, label: label), text: value)
        } else {
            Text(value)
        }
    }
}

struct RollingNumberText: View {
    let metric: CountMetric
    let text: String
    @Environment(\.homeCounts) private var homeCounts

    var body: some View {
        if homeCounts, let token = NumberToken.parse(text) {
            LaunchCountText(metric: metric, value: token.value, format: token.text(for:),
                            duration: min(1.1, 0.75 + log10(max(1, token.value)) * 0.1), delay: 0.14)
                .monospacedDigit()
                .accessibilityLabel(text)
        } else {
            Text(text)
        }
    }
}

/// Only the first visible instance renders intermediate frames. All other
/// instances read the current value directly, including after an interrupted count.
struct LaunchCountText: View {
    let metric: CountMetric
    let value: Double
    let format: (Double) -> String
    let duration: Double
    var delay: Double = 0
    var hapticSteps: Int = 0

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var phase
    @State private var visible: Bool?
    @State private var frame: Double?

    private struct Target: Equatable {
        let metric: CountMetric
        let value: Double
        let ready: Bool
    }

    var body: some View {
        let ready = visible == true && phase == .active && !reduceMotion
        let pending = metric.canPlay(value: value, reduceMotion: reduceMotion)
        let initial = pending && visible != false ? 0 : value
        Text(format(ready ? frame ?? initial : initial))
            .accessibilityLabel(format(value))
            .onGeometryChange(for: Bool.self) { geometry in
                guard let viewport = geometry.bounds(of: .scrollView) else { return true }
                let bounds = CGRect(origin: .zero, size: geometry.size)
                let overlap = bounds.intersection(viewport)
                return !overlap.isEmpty && overlap.height >= bounds.height * 0.5
            } action: { visible = $0 }
            .task(id: Target(metric: metric, value: value, ready: ready)) {
                frame = nil
                guard ready, pending else { return }
                frame = 0
                // Let navigation and the card entrance settle. A cancelled appearance
                // shouldn't spend the one count before the user can see it.
                if delay > 0 { try? await Task.sleep(for: .seconds(delay)) }
                guard !Task.isCancelled else { return }
                guard metric.claim(value: value, reduceMotion: reduceMotion) else {
                    frame = nil
                    return
                }
                let start = ContinuousClock.now
                var lastStep = 0
                while !Task.isCancelled {
                    let elapsed = start.duration(to: .now) / Duration.seconds(duration)
                    if elapsed >= 1 {
                        frame = nil
                        if hapticSteps > 0 { Haptic.land() }
                        return
                    }
                    let progress = 1 - pow(1 - elapsed, 3)
                    frame = value * progress
                    let step = Int(progress * Double(hapticSteps))
                    if step > lastStep {
                        lastStep = step
                        if step < hapticSteps { Haptic.tick() }
                    }
                    try? await Task.sleep(for: .milliseconds(16))
                }
            }
            .onDisappear { frame = nil }
    }
}
