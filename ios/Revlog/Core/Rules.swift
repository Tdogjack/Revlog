import Foundation

// Same rules as src/lib/password-rules.ts and src/lib/username-rules.ts, for
// live hints. The server checks again on save.
enum PasswordRules {
    static let all: [(label: String, test: (String) -> Bool)] = [
        ("At least 8 characters", { $0.count >= 8 }),
        ("An uppercase letter", { $0.contains(where: \.isUppercase) }),
        ("A lowercase letter", { $0.contains(where: \.isLowercase) }),
        ("A number", { $0.contains(where: \.isNumber) }),
    ]

    static func passes(_ password: String) -> Bool {
        password.count <= 72 && all.allSatisfy { $0.test(password) }
    }
}

enum UsernameRules {
    static let hint = "3 to 20 characters: letters, numbers, and underscores."

    static func normalize(_ value: String) -> String {
        var name = value.trimmingCharacters(in: .whitespaces)
        if name.hasPrefix("@") { name.removeFirst() }
        return name.lowercased()
    }
}
