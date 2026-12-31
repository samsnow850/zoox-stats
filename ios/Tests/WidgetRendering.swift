import SwiftUI

@main
struct WidgetRendering {
    static func size(_ kind: WidgetSize) -> CGSize {
        switch kind {
        case .small: CGSize(width: 158, height: 158)
        case .medium: CGSize(width: 338, height: 158)
        case .large: CGSize(width: 338, height: 354)
        case .extraLarge: CGSize(width: 720, height: 338)
        case .extraLargeTall: CGSize(width: 338, height: 720)
        case .circular: CGSize(width: 62, height: 62)
        case .rectangular: CGSize(width: 160, height: 72)
        case .inline: CGSize(width: 200, height: 24)
        }
    }

    @MainActor static func main() throws {
        var count = 0
        let empty = WidgetData(rides: [], monthlyGoal: 10, updatedAt: .now)
        for design in WidgetDesign.presets {
            for kind in WidgetSize.allCases {
                for scheme in [ColorScheme.light, .dark] {
                    for data in [empty, WidgetData.sample] {
                        let bounds = size(kind)
                        let face = WidgetFace(design: design, data: data, size: kind)
                            .padding(kind.isAccessory ? 0 : 15)
                            .frame(width: bounds.width, height: bounds.height)
                            .background(WidgetColors(design.theme, dark: scheme == .dark).background)
                            .environment(\.colorScheme, scheme)
                        guard let image = ImageRenderer(content: face).cgImage,
                              image.width == Int(bounds.width), image.height == Int(bounds.height)
                        else { fatalError("Failed to render \(design.name) \(kind)") }
                        count += 1
                        if let path = CommandLine.arguments.dropFirst().first, kind == .medium, !data.rides.isEmpty {
                            let png = NSBitmapImageRep(cgImage: image).representation(using: .png, properties: [:])!
                            try png.write(to: URL(fileURLWithPath: path).appendingPathComponent("\(design.id)-\(scheme == .dark ? "dark" : "light").png"))
                        }
                    }
                }
            }
        }
        print("Rendered \(count) widget previews")
    }
}
