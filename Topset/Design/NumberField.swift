import SwiftUI

/// A number you can type over straight away: focusing clears it, leaving it empty keeps the old value.
/// Updates on every key press, so nothing is lost if you tap a button while still typing.
struct NumberField: View {
    @Binding var value: Double
    let label: String
    var allowsDecimals = true
    /// Opens the keypad as soon as the field appears.
    var startsFocused = false
    /// Shows a dash instead of 0, for numbers that haven't been entered yet.
    var zeroIsBlank = false
    /// Opens the keypad whenever this changes.
    var focusRequest = 0
    @State private var text = ""
    @State private var before = 0.0
    @FocusState private var focused: Bool

    private var isBlank: Bool { zeroIsBlank && value == 0 }
    private var shown: String { isBlank ? "" : Format.number(value) }

    var body: some View {
        TextField(label, text: $text, prompt: Text(isBlank ? "–" : Format.number(value)))
            .keyboardType(allowsDecimals ? .decimalPad : .numberPad)
            .focused($focused)
            .onAppear {
                text = shown
                if startsFocused { focused = true }
            }
            .onChange(of: focusRequest) { focused = true }
            .onChange(of: focused) {
                if focused { before = value }
                text = focused ? "" : shown
            }
            // Also while typing, when a button next to the field changes the number.
            .onChange(of: value) { if !focused || (!text.isEmpty && Self.parse(text) != value) { text = shown } }
            .onChange(of: text) {
                guard focused else { return }
                if let typed = Self.parse(text) { value = typed } else if text.isEmpty { value = before }
            }
            .toolbar {
                if focused {
                    ToolbarItemGroup(placement: .keyboard) {
                        Spacer()
                        // Its own font, or it would take the size of the number.
                        Button("Done") { focused = false }.font(.body.weight(.semibold))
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
