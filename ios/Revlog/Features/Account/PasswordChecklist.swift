import SwiftUI

struct PasswordChecklist: View {
    let password: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(PasswordRules.all, id: \.label) { rule in
                let met = rule.test(password)
                Label(rule.label, systemImage: met ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(met ? Color.green : Color.secondary)
                    .accessibilityLabel("\(rule.label), \(met ? "done" : "not yet")")
            }
        }
        .font(.footnote)
    }
}
