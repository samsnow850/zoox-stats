import SwiftUI

// Flat, print-style illustrations for Wrapped, drawn with SwiftUI shapes.

/// Print-style grain laid over a whole area.
struct GrainOverlay: View {
    var opacity = 0.55

    var body: some View {
        // Fills whatever space it is given; the image itself never decides the size.
        Color.clear
            .overlay {
                Image("Grain")
                    .resizable()
                    .scaledToFill()
            }
            .clipped()
            .opacity(opacity)
            .allowsHitTesting(false)
            .accessibilityHidden(true)
    }
}

/// Blend through a list of colors, t in 0...1.
func blend(_ colors: [Color], _ t: Double) -> Color {
    guard colors.count > 1 else { return colors.first ?? .clear }
    let x = min(1, max(0, t)) * Double(colors.count - 1)
    let i = min(colors.count - 2, Int(x))
    let fraction = x - Double(i)
    if #available(iOS 18, *) {
        return colors[i].mix(with: colors[i + 1], by: fraction)
    }
    let environment = EnvironmentValues()
    let a = colors[i].resolve(in: environment)
    let b = colors[i + 1].resolve(in: environment)
    func channel(_ start: Float, _ end: Float) -> Double {
        lerp(Double(start), Double(end), fraction)
    }
    return Color(.sRGB, red: channel(a.red, b.red), green: channel(a.green, b.green),
                 blue: channel(a.blue, b.blue), opacity: channel(a.opacity, b.opacity))
}

private func lerp(_ a: Double, _ b: Double, _ t: Double) -> Double { a + (b - a) * t }

/// A rolling hill/wave filling the bottom of its box.
struct WaveShape: Shape {
    var level = 0.45
    var amplitude: Double = 16
    var cycles = 1.4
    var phase = 0.0

    func path(in rect: CGRect) -> Path {
        let steps = 48
        let base = rect.height * level
        var p = Path()
        p.move(to: CGPoint(x: 0, y: rect.height))
        for i in 0 ... steps {
            let f = Double(i) / Double(steps)
            p.addLine(to: CGPoint(x: f * rect.width, y: base + sin(f * .pi * 2 * cycles + phase) * amplitude))
        }
        p.addLine(to: CGPoint(x: rect.width, y: rect.height))
        p.closeSubpath()
        return p
    }
}

/// Overlapping circles shrinking along a curve, like a trail of steps.
struct CircleTrail: View {
    let colors: [Color]
    var count = 9

    var body: some View {
        // The biggest circles spill past the frame, so draw on a larger canvas around it.
        Color.clear
            .overlay {
                GeometryReader { geo in
                    let w = geo.size.width, h = geo.size.height
                    Canvas { ctx, _ in
                        ctx.translateBy(x: w * 0.5, y: h * 0.5)
                        // Small ones first, so the big ones sit on top.
                        for i in stride(from: count - 1, through: 0, by: -1) {
                            let t = Double(i) / Double(count - 1)
                            let cx = lerp(w * 0.02, w * 0.96, t)
                            let cy = h * (0.82 - 0.7 * t) + sin(t * .pi * 1.3) * h * 0.07
                            let r = lerp(w * 0.34, w * 0.035, pow(t, 0.8))
                            ctx.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(blend(colors, t).opacity(0.97)))
                        }
                    }
                    .frame(width: w * 2, height: h * 2)
                    .offset(x: -w * 0.5, y: -h * 0.5)
                }
            }
            .accessibilityHidden(true)
    }
}

/// A row of rounded blocks, one per day, partly filled for a fractional last day.
struct DayBlocks: View {
    let days: Double
    let color: Color
    let track: Color
    var size: CGFloat = 40

    var body: some View {
        let shown = min(14, max(1, Int(days.rounded(.up))))
        LazyVGrid(columns: [GridItem(.adaptive(minimum: size, maximum: size), spacing: 8, alignment: .leading)], alignment: .leading, spacing: 8) {
            ForEach(0 ..< shown, id: \.self) { i in
                let fill = min(1, max(0, days - Double(i)))
                ZStack(alignment: .bottom) {
                    track
                    color.frame(height: size * 1.25 * fill)
                }
                .frame(width: size, height: size * 1.25)
                .clipShape(.rect(cornerRadius: size * 0.34, style: .continuous))
            }
        }
        .accessibilityHidden(true)
    }
}

/// A winding road with a dot part of the way along it.
struct RoadPath: View {
    let progress: Double
    let road: Color
    let dot: Color
    let dash: Color

    var body: some View {
        Canvas { ctx, size in
            let n = 64
            let pts = (0 ..< n).map { i -> CGPoint in
                let t = Double(i) / Double(n - 1)
                return CGPoint(x: lerp(14, size.width - 14, t), y: size.height * (0.5 + 0.34 * sin(t * .pi * 2.2 + 0.4) * (1 - t * 0.25)))
            }
            var path = Path()
            path.addLines(pts)
            ctx.stroke(path, with: .color(road), style: StrokeStyle(lineWidth: 34, lineCap: .round, lineJoin: .round))
            ctx.stroke(path, with: .color(dash), style: StrokeStyle(lineWidth: 3, lineCap: .round, dash: [2, 12]))
            let at = pts[Int((min(1, max(0, progress)) * Double(n - 1)).rounded())]
            ctx.fill(Path(ellipseIn: CGRect(x: at.x - 17, y: at.y - 17, width: 34, height: 34)), with: .color(dot))
            ctx.fill(Path(ellipseIn: CGRect(x: at.x - 6, y: at.y - 6, width: 12, height: 12)), with: .color(road))
        }
        .accessibilityHidden(true)
    }
}

/// Stacks of coins, for money.
struct CoinStacks: View {
    let colors: [Color]
    let counts: [Int]

    var body: some View {
        GeometryReader { geo in
            let gap: CGFloat = 10
            let w = (geo.size.width - gap * CGFloat(counts.count - 1)) / CGFloat(counts.count)
            let coinH = min(26, (geo.size.height - 8) / CGFloat(max(1, counts.max() ?? 1)) - 4)
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(Array(counts.enumerated()), id: \.offset) { i, n in
                    VStack(spacing: 4) {
                        ForEach(0 ..< n, id: \.self) { k in
                            Capsule().fill(colors[(i + k) % colors.count]).frame(width: w, height: coinH)
                        }
                    }
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
        }
        .accessibilityHidden(true)
    }
}

/// The Zoox pod: a rounded box that looks the same from both ends.
struct ZooxPod: View {
    let bodyColor: Color
    let glass: Color
    let wheel: Color
    let light: Color

    var body: some View {
        Canvas { ctx, size in
            let s = size.width / 240
            ctx.scaleBy(x: s, y: s)
            func rect(_ x: Double, _ y: Double, _ w: Double, _ h: Double, _ r: Double, _ c: Color) {
                ctx.fill(Path(roundedRect: CGRect(x: x, y: y, width: w, height: h), cornerRadius: r), with: .color(c))
            }
            func circle(_ x: Double, _ y: Double, _ r: Double, _ c: Color) {
                ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(c))
            }
            rect(8, 16, 224, 72, 34, bodyColor)
            rect(26, 30, 188, 34, 16, glass)
            rect(118, 30, 4, 34, 0, bodyColor)
            circle(20, 46, 5, light)
            circle(220, 46, 5, light)
            for x in [66.0, 174.0] {
                circle(x, 90, 19, wheel)
                circle(x, 90, 7, bodyColor)
            }
        }
        .aspectRatio(2, contentMode: .fit)
        .accessibilityHidden(true)
    }
}

/// Chunky rounded bars; one can be highlighted.
struct BarBlocks: View {
    let values: [Int]
    var labels: [String]?
    var highlight: Int?
    let height: CGFloat
    let on: Color
    let off: Color
    var labelColor: Color = .clear

    var body: some View {
        let maxValue = max(1, values.max() ?? 1)
        let dense = values.count > 12
        let gap: CGFloat = dense ? 3 : 8
        VStack(spacing: 8) {
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(Array(values.enumerated()), id: \.offset) { i, n in
                    RoundedRectangle(cornerRadius: dense ? 5 : 14, style: .continuous)
                        .fill(highlight == nil ? (n > 0 ? on : off) : (highlight == i ? on : off))
                        .frame(height: max(n > 0 ? 10 : 6, CGFloat(n) / CGFloat(maxValue) * height))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: height, alignment: .bottom)
            if let labels {
                HStack(spacing: gap) {
                    ForEach(Array(labels.enumerated()), id: \.offset) { _, l in
                        Text(l)
                            .font(AppFont.title(12))
                            .foregroundStyle(labelColor)
                            .lineLimit(1)
                            .fixedSize()
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
        .accessibilityHidden(true)
    }
}

/// A round persona badge: sky, sun or moon, a wave, and the name on a dark band.
struct PersonaBadge: View {
    enum Variant { case sun, moon }
    let size: CGFloat
    let variant: Variant
    /// sky, rays/sun, wave, band
    let colors: [Color]
    let title: String
    let textColor: Color

    var body: some View {
        let words = title.replacingOccurrences(of: #"^the\s+"#, with: "", options: [.regularExpression, .caseInsensitive]).split(separator: " ").map(String.init)
        let half = (words.count + 1) / 2
        let lines = words.count > 2 ? [words[..<half].joined(separator: " "), words[half...].joined(separator: " ")] : words
        let longest = max(1, lines.map(\.count).max() ?? 1)
        let fontSize = size * (longest > 10 ? 0.082 : longest > 7 ? 0.1 : 0.115)

        ZStack(alignment: .top) {
            Canvas { ctx, sz in
                let s = sz.width / 300
                ctx.scaleBy(x: s, y: s)
                let sky = colors[0], sun = colors[1], wave = colors[2], band = colors[3]
                func circle(_ x: Double, _ y: Double, _ r: Double) -> Path { Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)) }
                ctx.fill(circle(150, 150, 148), with: .color(Luna.cream))
                ctx.clip(to: circle(150, 150, 134))
                ctx.fill(Path(CGRect(x: 0, y: 0, width: 300, height: 300)), with: .color(sky))
                if variant == .sun {
                    for i in 0 ..< 9 {
                        let a = .pi + Double(i) / 8 * .pi
                        let cx = 150.0, cy = 178.0, a1 = a - 0.1, a2 = a + 0.1, r1 = 62.0, r2 = 150.0
                        var p = Path()
                        p.move(to: CGPoint(x: cx + cos(a1) * r1, y: cy + sin(a1) * r1))
                        p.addLine(to: CGPoint(x: cx + cos(a1) * r2, y: cy + sin(a1) * r2))
                        p.addLine(to: CGPoint(x: cx + cos(a2) * r2, y: cy + sin(a2) * r2))
                        p.addLine(to: CGPoint(x: cx + cos(a2) * r1, y: cy + sin(a2) * r1))
                        p.closeSubpath()
                        ctx.fill(p, with: .color(sun.opacity(0.9)))
                    }
                    ctx.fill(circle(150, 190, 56), with: .color(Luna.coral))
                } else {
                    ctx.fill(circle(150, 160, 50), with: .color(Luna.cream))
                    ctx.fill(circle(172, 146, 44), with: .color(sky))
                    for (x, y, r) in [(70.0, 90.0, 9.0), (236, 70, 7), (92, 150, 6), (214, 150, 6), (128, 60, 6)] {
                        var p = Path()
                        p.addLines([
                            CGPoint(x: x, y: y - r * 1.6), CGPoint(x: x + r * 0.5, y: y - r * 0.5), CGPoint(x: x + r * 1.6, y: y),
                            CGPoint(x: x + r * 0.5, y: y + r * 0.5), CGPoint(x: x, y: y + r * 1.6), CGPoint(x: x - r * 0.5, y: y + r * 0.5),
                            CGPoint(x: x - r * 1.6, y: y), CGPoint(x: x - r * 0.5, y: y - r * 0.5),
                        ])
                        p.closeSubpath()
                        ctx.fill(p, with: .color(Luna.cream))
                    }
                }
                var w = Path()
                w.move(to: CGPoint(x: 0, y: 300))
                w.addLine(to: CGPoint(x: 0, y: 206))
                for i in 0 ... 40 {
                    let f = Double(i) / 40
                    w.addLine(to: CGPoint(x: f * 300, y: 206 + sin(f * .pi * 2 * 1.5 + 0.6) * 12))
                }
                w.addLine(to: CGPoint(x: 300, y: 300))
                w.closeSubpath()
                ctx.fill(w, with: .color(wave))
                ctx.fill(Path(CGRect(x: 0, y: 218, width: 300, height: 90)), with: .color(band))
            }
            VStack(spacing: 0) {
                ForEach(lines, id: \.self) { l in
                    Text(l.uppercased())
                        .font(AppFont.title(fontSize))
                        .tracking(-0.3)
                        .foregroundStyle(textColor)
                        .lineLimit(1)
                }
            }
            .padding(.top, size * 0.715)
        }
        .frame(width: size, height: size)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
    }
}
