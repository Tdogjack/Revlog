import SwiftUI
import UIKit

// Dark mode is the website's Shop floor palette: warm asphalt panels and hazard
// amber. Light mode keeps the stock iOS colors.
enum Appearance: String, CaseIterable, Identifiable {
    case system, light, dark

    static let storageKey = "appearance"

    var id: Self { self }

    var label: String {
        switch self {
        case .system: "Automatic"
        case .light: "Light"
        case .dark: "Dark"
        }
    }

    var colorScheme: ColorScheme? {
        switch self {
        case .system: nil
        case .light: .light
        case .dark: .dark
        }
    }
}

extension Color {
    // The page behind lists and forms.
    static let page = Color(light: .systemGroupedBackground, dark: 0x1C1C1E)
    // A list row or card sitting on the page.
    static let panel = Color(light: .secondarySystemGroupedBackground, dark: 0x252527)
    // Amber is the accent in the dark, so "due" moves to rust orange like the site.
    static let due = Color(light: .systemOrange, dark: 0xFF9A5C)
    static let overdue = Color(light: .systemRed, dark: 0xFF7377)

    private init(light: UIColor, dark: UInt32) {
        let darkColor = UIColor(
            red: CGFloat((dark >> 16) & 0xFF) / 255,
            green: CGFloat((dark >> 8) & 0xFF) / 255,
            blue: CGFloat(dark & 0xFF) / 255,
            alpha: 1
        )
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? darkColor : light })
    }
}

// A row background set on the List itself never reaches the rows, so these
// wrap the content and set it there. Use them in place of List and Form.
// A plain list passes `rows: .page`, so its rows sit flat on the page.
struct ThemedList<Content: View>: View {
    var rows = Color.panel
    @ViewBuilder var content: Content

    var body: some View {
        List { Group { content }.listRowBackground(rows) }
            .themedPage()
    }
}

struct ThemedForm<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Form { Group { content }.listRowBackground(Color.panel) }
            .themedPage()
    }
}

extension View {
    // The Shop floor page behind a list or form, in place of the system's black.
    func themedPage() -> some View {
        scrollContentBackground(.hidden).background(Color.page)
    }

    // The page behind a whole navigation screen, so loading and empty states
    // match the lists. Goes with each navigationTitle.
    func themedScreen() -> some View {
        containerBackground(Color.page, for: .navigation)
    }
}
