import Charts
import SwiftUI

struct MileageChart: View {
    let timeline: CarTimeline

    var body: some View {
        Chart {
            ForEach(Array(timeline.line.enumerated()), id: \.offset) { _, point in
                LineMark(
                    x: .value("Date", point.date),
                    y: .value("Miles", point.miles),
                    series: .value("Series", "Logged")
                )
                .foregroundStyle(Color.accentColor)
                .interpolationMethod(.monotone)
            }
            if let projection = timeline.projection {
                ForEach(Array(projection.enumerated()), id: \.offset) { _, point in
                    LineMark(
                        x: .value("Date", point.date),
                        y: .value("Miles", point.miles),
                        series: .value("Series", "Projected")
                    )
                    .foregroundStyle(Color.secondary)
                    .lineStyle(StrokeStyle(lineWidth: 2, dash: [4, 4]))
                }
            }
            ForEach(timeline.events) { event in
                PointMark(
                    x: .value("Date", event.date),
                    y: .value("Miles", event.miles)
                )
                .foregroundStyle(color(for: event))
                .symbolSize(event.estimated ? 20 : 36)
                .accessibilityLabel(event.label)
            }
        }
        .chartXScale(domain: date(timeline.start)...date(lastTime))
        // Starting at zero would flatten a few thousand miles into a straight line.
        .chartYScale(domain: .automatic(includesZero: false))
        .chartPlotStyle { $0.clipped() }
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let miles = value.as(Double.self) {
                        Text(miles, format: .number.notation(.compactName))
                    }
                }
            }
        }
        .frame(height: 180)
        .padding(.vertical, 8)
    }

    // The projection can run past the logged range, so widen the axis to fit it.
    private var lastTime: Double {
        max(timeline.end, timeline.projection?.last?.t ?? timeline.end)
    }

    private func date(_ milliseconds: Double) -> Date {
        Date(timeIntervalSince1970: milliseconds / 1000)
    }

    private func color(for event: TimelineEntry) -> Color {
        switch event.kind {
        case "service": .accentColor
        case "mod": .blue
        case "due": event.overdue == true ? .red : .orange
        default: .secondary
        }
    }
}
