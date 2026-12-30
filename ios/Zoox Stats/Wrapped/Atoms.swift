import SwiftUI
import UIKit

// MARK: - Scenes

/// One Wrapped color scene: background, text color, softer text.
struct WScene: Equatable {
    var bg: Color
    var fg: Color
    var soft: Color { fg.opacity(0.68) }
    var isInk: Bool

    enum Key { case mint, coral, lavender, ink, sage, amber, violet }

    static func of(_ key: Key) -> WScene {
        switch key {
        case .mint: return WScene(bg: Luna.mint, fg: Luna.ink, isInk: false)
        case .coral: return WScene(bg: Luna.coral, fg: Luna.cream, isInk: false)
        case .lavender: return WScene(bg: Luna.lavender, fg: Luna.ink, isInk: false)
        case .ink: return WScene(bg: Luna.ink, fg: Luna.mint, isInk: true)
        case .sage: return WScene(bg: Luna.sage, fg: Luna.ink, isInk: false)
        case .amber: return WScene(bg: Luna.amber, fg: Luna.ink, isInk: false)
        case .violet: return WScene(bg: Luna.violet, fg: Luna.cream, isInk: false)
        }
    }
}

extension EnvironmentValues {
    @Entry var wScene: WScene = .of(.mint)
}

/// Flat color that cross-fades between scenes, with print grain on top.
struct Backdrop: View {
    let scene: WScene

    var body: some View {
        ZStack {
            scene.bg
            GrainOverlay(opacity: scene.isInk ? 0.35 : 0.5)
        }
        .animation(.easeOut(duration: 0.38), value: scene)
        .ignoresSafeArea()
    }
}

// MARK: - Motion

/// Rises into place on appear. Stagger with `delay` (seconds).
struct Reveal: ViewModifier {
    enum From { case bottom, scale, left }
    var delay: Double = 0
    var from: From = .bottom
    @State private var shown = false

    func body(content: Content) -> some View {
        content
            .opacity(shown ? 1 : 0)
            .offset(x: !shown && from == .left ? -40 : 0, y: !shown && from == .bottom ? 34 : 0)
            .scaleEffect(!shown && from == .scale ? 0.8 : 1)
            .onAppear {
                withAnimation(.spring(duration: 0.56, bounce: 0.25).delay(delay)) { shown = true }
            }
    }
}

extension View {
    func reveal(_ delay: Double = 0, from: Reveal.From = .bottom) -> some View {
        modifier(Reveal(delay: delay, from: from))
    }
}

// MARK: - Type

/// Anton runs about half an em per character; a little extra keeps wide letters from breaking a word.
private let charEm = 0.55

/// Largest font size (≤ `size`) at which `text` wraps into at most `lines` lines of `width`.
func fitSize(_ text: String, size: CGFloat, lines: Int, width: CGFloat) -> CGFloat {
    var s = size
    while s >= 18 {
        let perLine = Int(width / (charEm * s))
        var used = 0
        var ok = perLine > 0
        for para in text.split(separator: "\n", omittingEmptySubsequences: false) {
            var line = 0
            var n = 1
            for word in para.split(whereSeparator: \.isWhitespace) {
                if word.count > perLine { ok = false }
                if line == 0 { line = word.count } else if line + 1 + word.count <= perLine { line += 1 + word.count } else {
                    n += 1
                    line = word.count
                }
            }
            used += n
        }
        if ok, used <= lines { return s }
        s -= 2
    }
    return 18
}

private extension View {
    @ViewBuilder func posterLineHeight(_ size: CGFloat) -> some View {
        if #available(iOS 26, *) {
            lineHeight(.exact(points: size * 1.02))
        } else {
            let natural = UIFont(name: AppFont.displayName, size: size)?.lineHeight ?? size
            lineSpacing(size * 1.02 - natural)
        }
    }
}

/// Giant condensed poster type, uppercased. Shrinks until it fits.
struct Display: View {
    let text: String
    var size: CGFloat = 120
    var lines = 1
    @Environment(\.wScene) private var scene
    @Environment(\.slideWidth) private var width

    init(_ text: String, size: CGFloat = 120, lines: Int = 1) {
        self.text = text
        self.size = size
        self.lines = lines
    }

    var body: some View {
        let upper = text.uppercased()
        let fit = fitSize(upper, size: size, lines: lines, width: width)
        Text(upper)
            .font(AppFont.display(fit))
            .posterLineHeight(fit)
            .foregroundStyle(scene.fg)
            .lineLimit(lines)
            .minimumScaleFactor(0.4)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// "This year you took": the lead-in above the giant number.
struct Lead: View {
    let text: String
    var size: CGFloat = 30
    @Environment(\.wScene) private var scene
    init(_ text: String, size: CGFloat = 30) { self.text = text; self.size = size }

    var body: some View {
        Text(text).font(AppFont.title(size)).tracking(-0.6).foregroundStyle(scene.fg)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct Caption: View {
    let text: String
    var soft = false
    var size: CGFloat = 17
    @Environment(\.wScene) private var scene
    init(_ text: String, soft: Bool = false, size: CGFloat = 17) { self.text = text; self.soft = soft; self.size = size }

    var body: some View {
        Text(text).font(AppFont.title(size)).tracking(-0.2).lineSpacing(size * 0.25)
            .foregroundStyle(soft ? scene.soft : scene.fg)
            .fixedSize(horizontal: false, vertical: true)
    }
}

struct Fine: View {
    let text: String
    @Environment(\.wScene) private var scene
    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).font(.system(size: 13, weight: .semibold)).foregroundStyle(scene.soft)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// A number that counts up, with a haptic detent for every step and a click when it lands.
struct CountUp: View {
    let metric: CountMetric
    let value: Double
    var format: (Double) -> String = { Fmt.int($0) }
    var size: CGFloat = 190
    var duration: Double = 1.4
    var delay: Double = 0.3
    var steps = 10
    @Environment(\.wScene) private var scene
    @Environment(\.slideWidth) private var width

    var body: some View {
        let fit = measuredFit(format(value))
        LaunchCountText(metric: metric, value: value, format: format, duration: duration,
                        delay: delay, hapticSteps: steps)
            .font(AppFont.display(fit).monospacedDigit())
            .posterLineHeight(fit)
            .foregroundStyle(scene.fg)
            .lineLimit(1)
            .minimumScaleFactor(0.3)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension CountUp {
    /// The largest size at which the final number, measured with the real font, fits the slide with room to spare.
    /// Measuring "8" for every digit covers the widest digits seen while counting.
    func measuredFit(_ final: String) -> CGFloat {
        let widest = String(final.map { $0.isNumber ? "8" : $0 })
        guard let font = UIFont(name: AppFont.displayName, size: size) else {
            return fitSize(final, size: size, lines: 1, width: width) * 0.9
        }
        let measured = (widest as NSString).size(withAttributes: [.font: font]).width
        guard measured > 0 else { return size }
        return min(size, floor(size * (width * 0.94) / measured))
    }
}

extension EnvironmentValues {
    /// Width a slide's content has to work with.
    @Entry var slideWidth: CGFloat = 345
}

// MARK: - Surfaces

/// A small rounded label, optionally tilted like a sticker.
struct Sticker: View {
    let label: String
    var symbol: String?
    let bg: Color
    let fg: Color
    var tilt: Double = 0

    var body: some View {
        HStack(spacing: 8) {
            if let symbol { Image(systemName: symbol).font(.system(size: 16, weight: .bold)) }
            Text(label).font(AppFont.title(15)).tracking(-0.2)
        }
        .foregroundStyle(fg)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
        .background(bg, in: .capsule)
        .rotationEffect(.degrees(tilt))
    }
}

/// A rounded stat tile: big number, small label, optional art behind.
struct PosterTile<Art: View>: View {
    let bg: Color
    let fg: Color
    let value: String
    let label: String
    var height: CGFloat = 128
    @ViewBuilder var art: Art

    var body: some View {
        ZStack {
            bg
            art
            VStack(alignment: .leading) {
                Text(label).font(AppFont.title(14)).tracking(-0.2).opacity(0.9)
                Spacer(minLength: 0)
                Text(value)
                    .font(AppFont.display(52))
                    .lineLimit(1)
                    .minimumScaleFactor(0.4)
            }
            .foregroundStyle(fg)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .padding(16)
        }
        .frame(height: height)
        .clipShape(.rect(cornerRadius: 28, style: .continuous))
    }
}

extension PosterTile where Art == EmptyView {
    init(bg: Color, fg: Color, value: String, label: String, height: CGFloat = 128) {
        self.init(bg: bg, fg: fg, value: value, label: label, height: height) { EmptyView() }
    }
}

// MARK: - Heatmap

/// Rides per day: one row per month, one rounded cell per day. Brighter means more rides.
struct HeatmapView: View {
    let data: Selectors.Heatmap
    @Environment(\.wScene) private var scene
    @Environment(\.slideWidth) private var width

    var body: some View {
        let gap: CGFloat = 3
        let labelW: CGFloat = 34
        let cell = max(6, min(11, ((width - labelW - 30 * gap) / 31).rounded(.down)))
        let fills = [scene.fg.opacity(0.14), scene.fg.opacity(0.4), scene.fg.opacity(0.62), scene.fg.opacity(0.82), scene.fg]

        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 5) {
                ForEach(Array(data.months.enumerated()), id: \.offset) { row, m in
                    HStack(spacing: 0) {
                        Text(m.label).font(AppFont.title(11)).foregroundStyle(scene.soft).frame(width: labelW, alignment: .leading)
                        HStack(spacing: gap) {
                            ForEach(m.cells, id: \.date) { c in
                                RoundedRectangle(cornerRadius: max(2, cell / 2.6))
                                    .fill(fills[min(4, level(c.count))])
                                    .frame(width: cell, height: cell)
                            }
                        }
                        .overlay { ChartColumns(points: data.points, range: m.range) }
                    }
                    .reveal(min(0.9, Double(row) * 0.06), from: .left)
                }
            }
            HStack(spacing: 5) {
                Text("Less").font(AppFont.title(11)).foregroundStyle(scene.soft).padding(.trailing, 3)
                ForEach(0 ..< 5, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 4).fill(fills[i]).frame(width: 11, height: 11)
                }
                Text("More").font(AppFont.title(11)).foregroundStyle(scene.soft).padding(.leading, 3)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Rides per day, \(data.activeDays) active days")
    }

    private func level(_ count: Int) -> Int {
        count == 0 ? 0 : max(1, Int((Double(count) / Double(max(1, data.max)) * 4).rounded(.up)))
    }
}
