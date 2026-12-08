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

/// App colors. Zoox teal is the tint; everything else is iOS's own semantic palette.
enum Palette {
    static let tint = Color(light: 0x00968C, dark: 0x2AD2C9)
    static let mapTint = Color(hex: 0x00A89D)
    static let background = Color(uiColor: .systemGroupedBackground)
    static let card = Color(uiColor: .secondarySystemGroupedBackground)
    static let fill = Color(uiColor: .tertiarySystemFill)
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

    /// Registers the bundled fonts once, so no Info.plist entry is needed.
    static func register() {
        for name in ["Anton-Regular", "ArchivoBlack-Regular"] {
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
