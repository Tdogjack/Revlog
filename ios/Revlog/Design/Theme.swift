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
    // Hazard amber in both modes, for marks that always sit on a dark photo.
    // The accent itself darkens in light mode so text on white stays readable.
    static let amber = Color(red: 0xF2 / 255, green: 0xA9 / 255, blue: 0)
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
