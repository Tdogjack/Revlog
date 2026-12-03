import SwiftUI

// A ten-segment bar like the website's gauge: lit segments show how far along
// something is. `used` past 1 lights every segment; nil draws it empty.
struct SegmentGauge: View {
    let used: Double?
    var color: Color = .green
    var height: CGFloat = 8
    var label: String?

    private static let segments = 10

    private var lit: Int {
        guard let used else { return 0 }
        return min(Self.segments, max(0, Int((used * Double(Self.segments)).rounded(.up))))
    }

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<Self.segments, id: \.self) { index in
                RoundedRectangle(cornerRadius: 2)
                    .fill(index < lit ? AnyShapeStyle(color) : AnyShapeStyle(.quaternary))
            }
        }
        .frame(height: height)
        .accessibilityElement()
        .accessibilityLabel(label ?? defaultLabel)
    }

    private var defaultLabel: String {
        guard let used else { return "Not tracked yet" }
        return "\(Int((used * 100).rounded()))% of the interval used"
    }
}

extension SegmentGauge {
    // A reminder's interval, colored by how urgent it is.
    init(reminder: CarReminder) {
        self.init(used: reminder.used, color: reminder.status.color)
    }
}
