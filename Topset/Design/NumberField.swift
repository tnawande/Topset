import SwiftUI

/// A number you can type over straight away: focusing clears it, leaving it empty keeps the old value.
/// Updates on every key press, so nothing is lost if you tap a button while still typing.
struct NumberField: View {
    @Binding var value: Double
    let label: String
    var allowsDecimals = true
    /// Opens the keypad as soon as the field appears.
    var startsFocused = false
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(Format.number(value), text: $text, prompt: Text(Format.number(value)))
            .keyboardType(allowsDecimals ? .decimalPad : .numberPad)
            .focused($focused)
            .onAppear {
                text = Format.number(value)
                if startsFocused { focused = true }
            }
            .onChange(of: focused) { text = focused ? "" : Format.number(value) }
            .onChange(of: value) { if !focused { text = Format.number(value) } }
            .onChange(of: text) {
                if focused, let typed = Self.parse(text) { value = typed }
            }
            .toolbar {
                if focused {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        Button("Done") { focused = false }.fontWeight(.semibold)
                    }
                }
            }
            .accessibilityLabel(label)
    }

    /// Accepts 2.5, 2,5 and ٢٫٥, because the keypad follows your region and keyboard.
    static func parse(_ text: String) -> Double? {
        let clean = text.compactMap { character -> String? in
            if let digit = character.wholeNumberValue { return String(digit) }
            return [",", ".", "٫"].contains(character) ? "." : nil
        }.joined()
        guard let number = Double(clean), number.isFinite, number >= 0, number <= 9999 else { return nil }
        return number
    }
}
