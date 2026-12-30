import SwiftUI

/// A north-up map uses the route bearing directly. The white light bar leads.
struct TopDownZoox: View {
    let heading: Double?

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(Color(hex: 0x122023))
                .frame(width: 22, height: 38)
            RoundedRectangle(cornerRadius: 6)
                .fill(LinearGradient(colors: [Color(hex: 0x6FA69C), Luna.sage, .white, Color(hex: 0x6FA69C)],
                                     startPoint: .leading, endPoint: .trailing))
                .frame(width: 19, height: 35)
            RoundedRectangle(cornerRadius: 4)
                .fill(Color(hex: 0x172E32))
                .frame(width: 16, height: 27)
            RoundedRectangle(cornerRadius: 3)
                .fill(Color(hex: 0x81AEAA))
                .frame(width: 12, height: 18)
            RoundedRectangle(cornerRadius: 2)
                .fill(Color(hex: 0x244448))
                .frame(width: 9, height: 14)
            VStack(spacing: 0) {
                Capsule().fill(.white).frame(height: 2)
                Spacer()
                Capsule().fill(heading == nil ? Color.white : Luna.coral).frame(height: 2)
            }
            .frame(width: 12, height: 33)
        }
        .rotationEffect(.degrees(heading ?? 0))
        .frame(width: 44, height: 44)
        .accessibilityLabel("Zoox location")
        .allowsHitTesting(false)
    }
}
