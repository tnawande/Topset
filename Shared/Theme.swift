import SwiftUI
import UIKit

extension Color {
    private static func dynamic(dark: UInt32, light: UInt32) -> Color {
        Color(UIColor { $0.userInterfaceStyle == .light ? UIColor(hex: light) : UIColor(hex: dark) })
    }
    static let ground = dynamic(dark: 0x0C0C0D, light: 0xF3F2EE)
    static let surface = dynamic(dark: 0x18181A, light: 0xFFFFFF)
    static let raised = dynamic(dark: 0x252528, light: 0xE7E5DE)
    static let ink = dynamic(dark: 0xF4F2EC, light: 0x141415)
    static let dim = dynamic(dark: 0x9A9893, light: 0x63615B)
    static let hairline = dynamic(dark: 0x2E2E31, light: 0xD8D5CC)
    /// The one accent: the yellow of a 35 lb bumper plate. Use as a fill with `onPlate` text.
    static let plate = Color(UIColor(hex: 0xF4C430))
    static let onPlate = Color(UIColor(hex: 0x141415))
    /// Accent for text and icons, darkened in light mode so it stays readable.
    static let plateText = dynamic(dark: 0xF4C430, light: 0x7D5F00)
}

private extension UIColor {
    convenience init(hex: UInt32) {
        self.init(red: CGFloat(hex >> 16 & 0xFF) / 255, green: CGFloat(hex >> 8 & 0xFF) / 255,
                  blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
}

extension Font {
    /// Numbers you read from arm's length: heavy, compressed, like the figures cast into a plate.
    static func numeral(_ size: CGFloat) -> Font {
        .system(size: size, weight: .heavy).width(.compressed).monospacedDigit()
    }
    static let title1 = Font.system(size: 34, weight: .heavy).width(.compressed)
    static let title2 = Font.system(size: 24, weight: .bold).width(.condensed)
    static let cardTitle = Font.system(size: 19, weight: .semibold)
    static let label = Font.system(size: 13, weight: .medium)
}

private struct PressEffect: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isPressed: Bool
    func body(content: Content) -> some View {
        content
            .scaleEffect(isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.15), value: isPressed)
    }
}

extension View {
    /// A button that gives a little under the thumb.
    func pressEffect(_ isPressed: Bool) -> some View { modifier(PressEffect(isPressed: isPressed)) }
}

struct PlateButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 19, weight: .bold).width(.condensed))
            .foregroundStyle(Color.onPlate)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(Color.plate, in: .rect(cornerRadius: 14))
            .opacity(!isEnabled ? 0.35 : configuration.isPressed ? 0.75 : 1)
            .pressEffect(configuration.isPressed)
            .contentShape(.rect)
    }
}

struct QuietButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 16, weight: .semibold))
            .foregroundStyle(Color.ink)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Color.raised, in: .rect(cornerRadius: 12))
            .opacity(configuration.isPressed ? 0.7 : 1)
            .pressEffect(configuration.isPressed)
            .contentShape(.rect)
    }
}

/// A selectable pill used for filters and quick choices.
struct Chip: View {
    let text: String
    var selected = false
    var body: some View {
        Text(text)
            .font(.system(size: 15, weight: .semibold))
            .lineLimit(1)
            .foregroundStyle(selected ? Color.onPlate : Color.ink)
            .padding(.horizontal, 14)
            .frame(minHeight: 44)
            .background(selected ? Color.plate : Color.raised, in: .capsule)
            .contentShape(.capsule)
    }
}
