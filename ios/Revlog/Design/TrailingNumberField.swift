import SwiftUI

/// A right-aligned number field for form rows.
///
/// A plain trailing-aligned TextField stretches across the row, so most taps
/// land in the empty space left of the number and put the cursor before it.
/// Here the field is only as wide as its text, and taps on the empty space
/// focus it without placing the cursor, so it lands at the end.
struct TrailingNumberField: View {
    let title: String
    @Binding var text: String
    var prompt: String?
    var keyboard: UIKeyboardType

    @FocusState private var focused: Bool

    init(_ title: String, text: Binding<String>, prompt: String? = nil, keyboard: UIKeyboardType = .numberPad) {
        self.title = title
        _text = text
        self.prompt = prompt
        self.keyboard = keyboard
    }

    var body: some View {
        HStack(spacing: 0) {
            Spacer(minLength: 0)
            TextField(title, text: $text, prompt: prompt.map { Text($0) })
                .keyboardType(keyboard)
                .multilineTextAlignment(.trailing)
                .fixedSize()
                .focused($focused)
        }
        .contentShape(Rectangle())
        .onTapGesture { focused = true }
    }
}
