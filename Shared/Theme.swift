import SwiftUI

// The app is always dark (UIUserInterfaceStyle in the build settings), so there is one value per colour.
extension Color {
    static let ground = Color(hex: 0x0C0C0D)
    static let surface = Color(hex: 0x18181A)
    static let raised = Color(hex: 0x252528)
    static let hairline = Color(hex: 0x2E2E31)
    static let ink = Color(hex: 0xF4F2EC)
    static let dim = Color(hex: 0x9A9893)
    /// The one accent: the yellow of a 35 lb bumper plate.
    static let plate = Color(hex: 0xF4C430)
    static let onPlate = Color(hex: 0x141415)
    /// For deleting, and nothing else.
    static let danger = Color(hex: 0xFF6259)

    private init(hex: UInt32) {
        self.init(red: Double(hex >> 16 & 0xFF) / 255, green: Double(hex >> 8 & 0xFF) / 255, blue: Double(hex & 0xFF) / 255)
    }
}

enum Space {
    static let tight: CGFloat = 4
    static let small: CGFloat = 8
    static let medium: CGFloat = 12
    /// Screen edges and the inside of cards.
    static let edge: CGFloat = 16
    static let section: CGFloat = 28
}

enum Radius {
    static let card: CGFloat = 22
    static let control: CGFloat = 14
    static let plate: CGFloat = 4
}

/// The words. They're built on the iPhone's text styles, so they follow its text size setting.
extension Font {
    static let display = Font.system(.largeTitle, weight: .heavy).width(.compressed).leading(.tight)
    static let heading = Font.system(.title2, weight: .bold).width(.condensed).leading(.tight)
    static let name = Font.system(.title3, weight: .semibold).leading(.tight)
    static let strong = Font.system(.body, weight: .semibold).leading(.tight)
    static let label = Font.system(.footnote, weight: .medium)
}

/// The numbers you read from arm's length: heavy and compressed, like the figures cast into a plate.
enum Numeral: CGFloat { case hero = 56, large = 34, medium = 26, small = 20 }

private struct NumeralFont: ViewModifier {
    let size: Numeral
    @ScaledMetric(relativeTo: .largeTitle) private var scale = 1.0
    func body(content: Content) -> some View {
        // Already large, so they stop growing before they push each other off the row.
        content.font(.system(size: size.rawValue * min(scale, 1.4), weight: .heavy).width(.compressed).monospacedDigit())
    }
}

extension View {
    func numeral(_ size: Numeral) -> some View { modifier(NumeralFont(size: size)) }
}
