import SwiftUI
import UIKit

// Shared with the widgets. In the dark, amber is the accent (the website's
// Shop floor palette), so "due" moves to rust orange and "overdue" softens.
nonisolated extension Color {
    static let due = Color(light: .systemOrange, dark: 0xFF9A5C)
    static let overdue = Color(light: .systemRed, dark: 0xFF7377)

    // The system color in light mode, a Shop floor hex color in dark mode.
    init(light: UIColor, dark: UInt32) {
        let darkColor = UIColor(
            red: CGFloat((dark >> 16) & 0xFF) / 255,
            green: CGFloat((dark >> 8) & 0xFF) / 255,
            blue: CGFloat(dark & 0xFF) / 255,
            alpha: 1
        )
        self.init(uiColor: UIColor { $0.userInterfaceStyle == .dark ? darkColor : light })
    }
}
