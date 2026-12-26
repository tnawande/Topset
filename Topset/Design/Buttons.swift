import SwiftUI

private struct PressEffect: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let isPressed: Bool
    func body(content: Content) -> some View {
        content
            .opacity(isPressed ? 0.7 : 1)
            .scaleEffect(isPressed && !reduceMotion ? 0.97 : 1)
            .animation(reduceMotion ? nil : .snappy(duration: 0.15), value: isPressed)
            .contentShape(.rect)
    }
}

/// The one thing to do next on a screen.
struct PlateButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.name.width(.condensed).weight(.bold))
            .foregroundStyle(Color.onPlate)
            .padding(.horizontal, Space.medium).padding(.vertical, Space.small)
            .frame(maxWidth: .infinity, minHeight: 58)
            .background(Color.plate, in: .rect(cornerRadius: Radius.control))
            .opacity(isEnabled ? 1 : 0.35)
            .modifier(PressEffect(isPressed: configuration.isPressed))
    }
}

struct QuietButtonStyle: ButtonStyle {
    var height: CGFloat = 50
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.strong)
            .foregroundStyle(configuration.role == .destructive ? Color.danger : Color.ink)
            .multilineTextAlignment(.center)
            .padding(.horizontal, Space.small).padding(.vertical, Space.tight)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(Color.raised, in: .rect(cornerRadius: Radius.control))
            .modifier(PressEffect(isPressed: configuration.isPressed))
    }
}

/// Yellow or red words with a full-size tap area, for links and for deleting.
struct TextButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.strong)
            .foregroundStyle(configuration.role == .destructive ? Color.danger : Color.plate)
            .frame(minWidth: 44, minHeight: 44)
            .modifier(PressEffect(isPressed: configuration.isPressed))
    }
}

/// A small key: steppers, plate sizes, reps left, filters. Turns yellow when it's the one chosen.
struct TileButtonStyle: ButtonStyle {
    var isOn = false
    var height: CGFloat = 48
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .lineLimit(1).minimumScaleFactor(0.6)
            .padding(.horizontal, Space.tight)
            .foregroundStyle(isOn ? Color.onPlate : Color.ink)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(isOn ? Color.plate : Color.raised, in: .rect(cornerRadius: Radius.control))
            .modifier(PressEffect(isPressed: configuration.isPressed))
    }
}

extension ButtonStyle where Self == PlateButtonStyle { static var plate: PlateButtonStyle { .init() } }
extension ButtonStyle where Self == QuietButtonStyle { static var quiet: QuietButtonStyle { .init() } }
extension ButtonStyle where Self == QuietButtonStyle { static func quiet(height: CGFloat) -> QuietButtonStyle { .init(height: height) } }
extension ButtonStyle where Self == TextButtonStyle { static var text: TextButtonStyle { .init() } }
extension ButtonStyle where Self == TileButtonStyle {
    static func tile(isOn: Bool = false, height: CGFloat = 48) -> TileButtonStyle { .init(isOn: isOn, height: height) }
}
