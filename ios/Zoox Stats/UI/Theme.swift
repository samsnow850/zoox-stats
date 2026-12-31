import CoreText
import SwiftUI
import UIKit

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255, blue: Double(hex & 0xFF) / 255, opacity: opacity)
    }

    /// One color for light mode and another for dark.
    init(light: UInt32, dark: UInt32) {
        self.init(uiColor: UIColor { traits in
            let v = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: 1)
        })
    }
}

/// App colors, matched to the Zoox app: a sage canvas with pale mint cards, or in dark mode true black with
/// warm charcoal cards, gray text and soft mint.
/// The Zoox mint and its Luna companions are reserved for data (numbers, charts, icon chips).
/// Every color has a light and a dark version; data colors deepen in light mode so they stay readable on sage.
enum Palette {
    static let canvas = Color(light: 0xCFE8E1, dark: 0x000000)
    static let card = Color(light: 0xEEF7F4, dark: 0x22211F)
    static let hairline = Color(light: 0xADBEBA, dark: 0x4D4D4D).opacity(0.7)
    static let fill = Color.primary.opacity(0.07)
    /// Selected and secondary cards, like the "Coming soon" cities.
    static let soft = Color(light: 0xC0E3D9, dark: 0x2F2E2D)
    /// Zoox's muted gray-green buttons.
    static let button = Color(light: 0xBED5CF, dark: 0x1E2120)
    /// White pieces that float on maps and pages: map buttons, labels, fields.
    static let float = Color(light: 0xFFFEFC, dark: 0x000000)
    static var floating: some ShapeStyle { float.shadow(.drop(color: .black.opacity(0.18), radius: 6, y: 2)) }
    /// The quiet button where it sits on a card, which in dark mode is almost its own color.
    static let buttonOnCard = Color(light: 0xBED5CF, dark: 0x3A3937)
    /// Strong fill for primary buttons (white in dark mode, near-black in light) and the text on it.
    static let ink = Color(light: 0x1D1D1D, dark: 0xF5F5F5)
    static let onInk = Color(light: 0xFFFEFC, dark: 0x000000)
    /// Zoox's zone green, a touch deeper so small text stays readable on sage.
    static let accent = Color(light: 0x15735A, dark: 0x8BDBC3)
    /// The exact green Zoox outlines its service zones with.
    static let mapTint = Color(light: 0x1C8566, dark: 0x8BDBC3)
    /// The trip line and stop dots on a map: black, or white in dark mode, like Zoox draws them.
    static let route = Color(light: 0x1D1D1D, dark: 0xF5F5F5)
    static let danger = Color(light: 0xA7332F, dark: 0xFF7A75)
    /// Chart colors, kept to the quiet greens, blue and gray of the Zoox app and its maps.
    static let distance = accent
    static let time = Color(light: 0x4D5A57, dark: 0xA09C96)
    static let money = Color(light: 0x2F7688, dark: 0x9ED4E2)
    static let place = Color(light: 0x1D1D1D, dark: 0xF5F5F5)
    /// Streaks, goals reached and warnings.
    static let gold = Color(light: 0x8A6100, dark: 0xE9B12D)
    static let zooxPage = canvas
    static let zooxHeader = card
    /// Zoox's gray-green for dates, labels and icons, a lighter one for small print, and its divider.
    static let zooxDim = Color(light: 0x4D5A57, dark: 0xA09C96)
    static let faint = Color(light: 0x63716D, dark: 0x8A8680)
    static let zooxRule = Color(light: 0xADBEBA, dark: 0x4D4D4D)
}

/// The rider's light/dark choice, saved under `key`.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark
    static let key = "zoox.appearance"
    var id: String { rawValue }
    var title: String { rawValue.capitalized }
    var symbol: String {
        switch self {
        case .system: "circle.lefthalf.filled"
        case .light: "sun.max.fill"
        case .dark: "moon.fill"
        }
    }
    var scheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

/// Zoox's own "Luna" design-system colors, taken from the real app's color resources.
enum Luna {
    static let black = Color(hex: 0x000000)
    static let ink = Color(hex: 0x1D1D1D)
    static let charcoal = Color(hex: 0x22211F)
    static let graphite = Color(hex: 0x2F2E2D)
    static let cream = Color(hex: 0xFFFEFC)
    static let fog = Color(hex: 0xF5F5F5)
    static let mint = Color(hex: 0x66E9C2)
    /// The "11 min" pickup badge.
    static let leaf = Color(hex: 0x9DD9C4)
    static let mintSoft = Color(hex: 0x8BDBC3)
    static let sage = Color(hex: 0xCFE8E1)
    static let amber = Color(hex: 0xE9B12D)
    static let coral = Color(hex: 0xFF5F5A)
    static let lavender = Color(hex: 0xD7CFE8)
    static let violet = Color(hex: 0x5E488D)
    static let green = Color(hex: 0x009A6C)
    static let outline = Color(hex: 0x7D7A76)
}

enum AppFont {
    /// Heavy condensed: giant numbers and short headlines.
    static let displayName = "Anton-Regular"
    /// Black grotesque: lead-ins, captions, buttons.
    static let titleName = "ArchivoBlack-Regular"

    static func display(_ size: CGFloat) -> Font { .custom(displayName, fixedSize: size) }
    static func title(_ size: CGFloat) -> Font { .custom(titleName, fixedSize: size) }

    /// Instrument Sans, the closest free match to the Zoox app's own lettering. Grows with the phone's text size.
    static func zoox(_ size: CGFloat, strong: Bool = false, relativeTo style: Font.TextStyle) -> Font {
        .custom(strong ? "InstrumentSansTrip-SemiBold" : "InstrumentSansTrip-Regular", size: size, relativeTo: style)
    }

    /// Registers the bundled fonts once, so no Info.plist entry is needed.
    static func register() {
        for name in ["Anton-Regular", "ArchivoBlack-Regular", "InstrumentSansTrip-Regular", "InstrumentSansTrip-SemiBold", "RiderSans-Regular", "RiderSans-SemiBold"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "ttf") else { continue }
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

/// A light tap of haptic feedback, used throughout Wrapped.
enum Haptic {
    static func soft() { UIImpactFeedbackGenerator(style: .light).impactOccurred() }
    static func press() { UIImpactFeedbackGenerator(style: .medium).impactOccurred() }
    static func tick() { UISelectionFeedbackGenerator().selectionChanged() }
    static func land() { UIImpactFeedbackGenerator(style: .rigid).impactOccurred() }
    static func celebrate() { UINotificationFeedbackGenerator().notificationOccurred(.success) }
}

extension Font {
    static func rider(_ size: CGFloat, _ bold: Bool = false) -> Font {
        .custom(bold ? "RiderSans-SemiBold" : "RiderSans-Regular", size: size, relativeTo: .body)
    }
}
