import Charts
import SwiftUI

// The odometer over time, like the website's graph: tap a marker to see what
// was done there, tap or press and drag the line to read any date, and narrow
// it by time or by kind.
struct MileageSection: View {
    let timeline: CarTimeline
    let onOpen: (TimelineEntry) -> Void

    @State private var range: ChartRange = .all
    @State private var selectedKey: String?
    @State private var readTime: Double?
    @State private var showingList = false
    // Kinds turned off in the legend.
    @State private var hiddenKinds: Set<String> = []
    @State private var plotSize = CGSize(width: 300, height: 200)

    private static let day = 86_400_000.0
    // Markers closer than this merge into one numbered marker, so they can be tapped apart.
    private static let mergePoints: CGFloat = 20
    // A tap this close to a marker selects it, since markers are small for fingers.
    private static let tapPoints: CGFloat = 28

    enum ChartRange: String, CaseIterable, Identifiable {
        case sixMonths = "6M", year = "1Y", all = "All"
        var id: Self { self }
        var days: Double {
            switch self {
            case .sixMonths: 182
            case .year: 365
            case .all: .infinity
            }
        }
    }

    struct Cluster: Identifiable {
        var events: [TimelineEntry]
        var t: Double
        var miles: Double
        var id: String { events[0].key }
    }

    // MARK: Derived view of the timeline

    private var ranges: [ChartRange] {
        let span = (timeline.end - timeline.start) / Self.day
        return ChartRange.allCases.filter { $0 == .all || span > $0.days * 1.2 }
    }

    private var start: Double { max(timeline.start, timeline.end - range.days * Self.day) }
    private var end: Double { timeline.projection?.last?.t ?? timeline.end }

    // Enters from the left edge when the range cuts the line.
    private var line: [TimelinePoint] {
        let kept = timeline.line.filter { $0.t >= start }
        guard start > timeline.start else { return kept }
        return [TimelinePoint(t: start, miles: Self.miles(at: start, on: timeline.line))] + kept
    }

    private var fullLine: [TimelinePoint] { line + (timeline.projection?.dropFirst() ?? []) }

    private var ticks: [Double] {
        let values = (line + (timeline.projection ?? [])).map(\.miles)
        return Self.mileageTicks(min: values.min() ?? 0, max: values.max() ?? 100)
    }

    private var visibleEvents: [TimelineEntry] {
        timeline.events.filter { $0.t >= start && !hiddenKinds.contains($0.kind) }
    }

    // Left-to-right merge, in screen distance, of markers too close to tap apart.
    private var clusters: [Cluster] {
        let lo = ticks.first ?? 0, hi = ticks.last ?? 1
        let xScale = plotSize.width / max(end - start, 1)
        let yScale = plotSize.height / max(hi - lo, 1)
        var result: [Cluster] = []
        var anchor: (x: CGFloat, y: CGFloat)?
        for event in visibleEvents {
            let x = (event.t - start) * xScale, y = (event.miles - lo) * yScale
            if let a = anchor, !result.isEmpty, x - a.x <= Self.mergePoints, abs(y - a.y) <= Self.mergePoints * 1.5 {
                result[result.count - 1].events.append(event)
            } else {
                result.append(Cluster(events: [event], t: event.t, miles: event.miles))
                anchor = (x, y)
            }
        }
        return result.map { cluster in
            var c = cluster
            c.t = c.events.map(\.t).reduce(0, +) / Double(c.events.count)
            c.miles = c.events.map(\.miles).reduce(0, +) / Double(c.events.count)
            return c
        }
    }

    private var active: Cluster? {
        guard let selectedKey else { return nil }
        return clusters.first { $0.events.contains { $0.key == selectedKey } }
    }

    private var kinds: [(kind: String, label: String)] {
        [("service", "Service"), ("mod", "Mods"), ("reading", "Odometer"), ("due", "Upcoming")]
            .filter { kind in timeline.events.contains { $0.kind == kind.0 } }
    }

    // MARK: Body

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 12) {
                header
                chart
                legend
            }
            .padding(.vertical, 6)
            if let active {
                ForEach(active.events) { entry in
                    EntryRow(entry: entry, onOpen: onOpen)
                }
            }
            Button(showingList ? "Hide list" : "Show as a list") {
                withAnimation { showingList.toggle() }
            }
            if showingList {
                ForEach(visibleEvents.reversed()) { entry in
                    EntryRow(entry: entry, onOpen: onOpen)
                }
            }
        } header: {
            Text("Mileage")
        }
    }

    private var header: some View {
        let latest = line.last ?? TimelinePoint(t: timeline.end, miles: 0)
        let first = line.first ?? latest
        let shownTime = active?.events[0].t ?? readTime ?? latest.t
        let shownMiles = active.map { $0.miles.rounded() } ?? Self.miles(at: shownTime, on: fullLine)
        let ahead = shownTime > latest.t
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(ahead ? "~" : "")\(Int(shownMiles).formatted())")
                        .font(.system(.title, design: .rounded, weight: .semibold))
                        .monospacedDigit()
                        .contentTransition(.numericText())
                    Text("mi").foregroundStyle(.secondary)
                }
                Text(summary(active: active, ahead: ahead, time: shownTime, first: first, latest: latest))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
            }
            .accessibilityElement(children: .combine)
            Spacer(minLength: 8)
            if ranges.count > 1 {
                Picker("Range", selection: $range) {
                    ForEach(ranges) { Text($0.rawValue).tag($0) }
                }
                .pickerStyle(.segmented)
                .fixedSize()
                .onChange(of: range) { clearSelection() }
            }
        }
        .animation(.snappy, value: shownMiles)
    }

    private func summary(active: Cluster?, ahead: Bool, time: Double, first: TimelinePoint, latest: TimelinePoint) -> String {
        if let active {
            let a = active.events[0].t, b = active.events[active.events.count - 1].t
            return a == b ? Self.date(a) : "\(Self.date(a)) to \(Self.date(b))"
        }
        if readTime != nil {
            return ahead ? "Projected, \(Self.date(time))" : Self.date(time)
        }
        var parts = ["Latest, \(Self.date(latest.t))", "+\(Int(latest.miles - first.miles).formatted()) mi"]
        if let monthly = Self.milesPerMonth(first, latest) {
            parts.append("\(monthly.formatted())/mo")
        }
        return parts.joined(separator: ", ")
    }

    private var chart: some View {
        let lo = ticks.first ?? 0, hi = ticks.last ?? 1
        return Chart {
            ForEach(Array(line.enumerated()), id: \.offset) { _, point in
                AreaMark(
                    x: .value("Date", point.date),
                    yStart: .value("Base", lo),
                    yEnd: .value("Miles", point.miles)
                )
                .foregroundStyle(LinearGradient(
                    colors: [Color.accentColor.opacity(0.25), Color.accentColor.opacity(0)],
                    startPoint: .top, endPoint: .bottom
                ))
                LineMark(x: .value("Date", point.date), y: .value("Miles", point.miles), series: .value("Line", "Logged"))
                    .foregroundStyle(Color.accentColor)
                    .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round, lineJoin: .round))
            }
            if let projection = timeline.projection {
                ForEach(Array(projection.enumerated()), id: \.offset) { _, point in
                    LineMark(x: .value("Date", point.date), y: .value("Miles", point.miles), series: .value("Line", "Projected"))
                        .foregroundStyle(Color.gray)
                        .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 5]))
                }
            }
            if let readTime {
                let miles = Self.miles(at: readTime, on: fullLine)
                RuleMark(x: .value("Read", Self.toDate(readTime)))
                    .foregroundStyle(Color.gray)
                    .lineStyle(StrokeStyle(lineWidth: 1, dash: [3, 3]))
                PointMark(x: .value("Read", Self.toDate(readTime)), y: .value("Miles", miles))
                    .foregroundStyle(Color.primary)
                    .symbolSize(50)
            }
            ForEach(clusters) { cluster in
                PointMark(x: .value("Date", Self.toDate(cluster.t)), y: .value("Miles", cluster.miles))
                    .symbol {
                        Marker(cluster: cluster, active: active?.id == cluster.id)
                    }
                    .accessibilityLabel(cluster.events.map(\.label).joined(separator: ", "))
            }
        }
        // Inset so markers at either end aren't cut off.
        .chartXScale(domain: Self.toDate(start)...Self.toDate(end), range: .plotDimension(padding: 14))
        .chartYScale(domain: lo...hi, range: .plotDimension(padding: 10))
        .chartYAxis {
            AxisMarks(position: .leading, values: ticks) { value in
                AxisGridLine()
                AxisValueLabel {
                    if let miles = value.as(Double.self) {
                        Text(miles >= 1000 ? "\((miles / 1000).formatted())k" : miles.formatted())
                            .monospacedDigit()
                    }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisGridLine()
                AxisValueLabel(format: .dateTime.month(.abbreviated).year(.twoDigits))
            }
        }
        .chartPlotStyle { $0.clipped() }
        .chartOverlay { proxy in
            GeometryReader { geometry in
                Rectangle()
                    .fill(.clear)
                    .contentShape(.rect)
                    .onAppear { updatePlotSize(proxy) }
                    .onChange(of: geometry.size) { updatePlotSize(proxy) }
                    .gesture(SpatialTapGesture().onEnded { tap($0.location, proxy: proxy, geometry: geometry) })
                    // Press and hold, then drag, so a swipe still scrolls the page.
                    .gesture(PressAndDrag { read(at: $0, proxy: proxy, geometry: geometry) })
            }
        }
        .sensoryFeedback(.selection, trigger: selectedKey)
        .frame(height: 220)
        .accessibilityHint("Tap Show as a list for every entry.")
    }

    // Tap a kind to hide its markers, and again to bring them back.
    private var legend: some View {
        HStack(spacing: 4) {
            ForEach(kinds, id: \.kind) { item in
                let shown = !hiddenKinds.contains(item.kind)
                Button {
                    withAnimation(.snappy) {
                        if shown { hiddenKinds.insert(item.kind) } else { hiddenKinds.remove(item.kind) }
                    }
                    clearSelection()
                } label: {
                    HStack(spacing: 5) {
                        MarkerShape(kind: item.kind, overdue: false, active: false)
                            .scaleEffect(0.8)
                        Text(item.label)
                            .font(.caption)
                            .strikethrough(!shown)
                    }
                    // Gray like before, not the button tint.
                    .foregroundStyle(Color.secondary)
                    .opacity(shown ? 1 : 0.4)
                    .padding(.horizontal, 5)
                    .frame(minHeight: 44)
                    .contentShape(.rect)
                }
                // Borderless, or the row treats a tap anywhere as every button at once.
                .buttonStyle(.borderless)
                .accessibilityLabel(item.label)
                .accessibilityValue(shown ? "Shown" : "Hidden")
                .accessibilityHint(shown ? "Hides these on the graph." : "Shows these on the graph.")
            }
        }
        .padding(.horizontal, -5)
        .sensoryFeedback(.selection, trigger: hiddenKinds)
    }

    // MARK: Interaction

    // Merging markers needs the plot's size in points.
    private func updatePlotSize(_ proxy: ChartProxy) {
        plotSize = proxy.plotSize
    }

    private func tap(_ location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) {
        guard let frame = proxy.plotFrame.map({ geometry[$0] }) else { return }
        let point = CGPoint(x: location.x - frame.minX, y: location.y - frame.minY)
        let nearest = clusters
            .compactMap { cluster -> (Cluster, CGFloat)? in
                guard let position = proxy.position(for: (Self.toDate(cluster.t), cluster.miles)) else { return nil }
                let distance = hypot(position.x - point.x, position.y - point.y)
                return distance <= Self.tapPoints ? (cluster, distance) : nil
            }
            .min { $0.1 < $1.1 }
        if let nearest {
            selectedKey = selectedKey == nearest.0.id ? nil : nearest.0.id
            readTime = nil
        } else if readTime != nil || selectedKey != nil {
            clearSelection()
        } else {
            read(at: location, proxy: proxy, geometry: geometry)
        }
    }

    private func read(at location: CGPoint, proxy: ChartProxy, geometry: GeometryProxy) {
        guard let frame = proxy.plotFrame.map({ geometry[$0] }),
              let date: Date = proxy.value(atX: location.x - frame.minX) else { return }
        let t = min(max(date.timeIntervalSince1970 * 1000, start), end)
        selectedKey = nil
        readTime = t
    }

    private func clearSelection() {
        selectedKey = nil
        readTime = nil
    }

    // MARK: Math, from src/lib/mileage-timeline.ts

    static func toDate(_ t: Double) -> Date { Date(timeIntervalSince1970: t / 1000) }
    static func date(_ t: Double) -> String { Format.day(toDate(t)) }

    // Odometer reading on the line at time t, straight between neighbors.
    static func miles(at t: Double, on line: [TimelinePoint]) -> Double {
        guard let next = line.firstIndex(where: { $0.t >= t }) else { return line.last?.miles ?? 0 }
        if next == 0 { return line[0].miles }
        let a = line[next - 1], b = line[next]
        return (a.miles + (b.miles - a.miles) * (t - a.t) / (b.t - a.t)).rounded()
    }

    // Average miles per month between two points, or nil under a month apart.
    static func milesPerMonth(_ a: TimelinePoint, _ b: TimelinePoint) -> Int? {
        let months = (b.t - a.t) / (day * 30.44)
        return months >= 1 ? Int(((b.miles - a.miles) / months).rounded()) : nil
    }

    // Three or four round gridline values covering the mileage range.
    static func mileageTicks(min: Double, max: Double) -> [Double] {
        let span = Swift.max(max - min, 100)
        let raw = span / 3
        let power = pow(10, floor(log10(raw)))
        let step = [1, 2, 2.5, 5, 10].map { $0 * power }.first { $0 >= raw } ?? raw
        let lo = floor(min / step) * step
        let hi = ceil(max / step) * step
        return Array(stride(from: lo, through: hi + step / 2, by: step))
    }
}

// UIKit's long press rather than SwiftUI's long press then drag: SwiftUI's
// claims every touch on the graph, so swiping over it didn't scroll the page.
// This one only starts after a still hold, and a swipe goes to the page.
private struct PressAndDrag: UIGestureRecognizerRepresentable {
    let onChange: (CGPoint) -> Void

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let recognizer = UILongPressGestureRecognizer()
        recognizer.minimumPressDuration = 0.25
        return recognizer
    }

    func handleUIGestureRecognizerAction(_ recognizer: UILongPressGestureRecognizer, context: Context) {
        switch recognizer.state {
        case .began, .changed: onChange(context.converter.localLocation)
        default: break
        }
    }
}

// A shape as well as a color, so the kinds don't rely on color alone.
private struct Marker: View {
    let cluster: MileageSection.Cluster
    let active: Bool

    var body: some View {
        if cluster.events.count > 1 {
            RoundedRectangle(cornerRadius: 4)
                .fill(.background)
                .strokeBorder(active ? Color.primary : Color.secondary, lineWidth: 2)
                .frame(width: 20, height: 20)
                .overlay {
                    Text("\(cluster.events.count)")
                        .font(.caption2.weight(.bold).monospacedDigit())
                        .foregroundStyle(Color.primary)
                }
                .scaleEffect(active ? 1.2 : 1)
        } else {
            let event = cluster.events[0]
            MarkerShape(kind: event.kind, overdue: event.overdue == true, active: active)
                .scaleEffect(active ? 1.35 : 1)
        }
    }
}

struct MarkerShape: View {
    let kind: String
    let overdue: Bool
    let active: Bool

    private var ring: Color { active ? .primary : Color.panel }

    var body: some View {
        switch kind {
        case "service":
            RoundedRectangle(cornerRadius: 2)
                .fill(Color.accentColor)
                .strokeBorder(ring, lineWidth: 2)
                .frame(width: 13, height: 13)
        case "mod":
            Circle()
                .fill(Color.blue)
                .strokeBorder(ring, lineWidth: 2)
                .frame(width: 14, height: 14)
        case "due":
            Diamond()
                .fill(overdue ? Color.overdue : Color.due)
                .stroke(ring, lineWidth: 2)
                .frame(width: 15, height: 15)
        default:
            Circle()
                .fill(Color.panel)
                .strokeBorder(active ? Color.accentColor : Color.primary, lineWidth: 2)
                .frame(width: 10, height: 10)
        }
    }
}

private struct EntryRow: View {
    let entry: TimelineEntry
    let onOpen: (TimelineEntry) -> Void

    private var kindName: String {
        if entry.overdue == true { return "Overdue" }
        return ["service": "Service", "mod": "Mod", "reading": "Reading", "due": "Due"][entry.kind] ?? entry.kind
    }

    private var detail: String {
        "\(kindName), \(MileageSection.date(entry.t)), \(entry.estimated ? "about " : "")\(Int(entry.miles).formatted()) mi"
    }

    var body: some View {
        let content = HStack(spacing: 12) {
            MarkerShape(kind: entry.kind, overdue: entry.overdue == true, active: false)
                .frame(width: 16)
            VStack(alignment: .leading, spacing: 2) {
                Text(entry.label)
                Text(detail).font(.subheadline).foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
            if entry.target != nil {
                Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary)
            }
        }
        if entry.target != nil {
            Button { onOpen(entry) } label: { content.contentShape(.rect) }
                .foregroundStyle(.primary)
        } else {
            content
        }
    }
}

// Drawn as a shape rather than a rotated square, so it stays put when the chart redraws.
private nonisolated struct Diamond: Shape {
    func path(in rect: CGRect) -> Path {
        Path { path in
            path.move(to: CGPoint(x: rect.midX, y: rect.minY))
            path.addLine(to: CGPoint(x: rect.maxX, y: rect.midY))
            path.addLine(to: CGPoint(x: rect.midX, y: rect.maxY))
            path.addLine(to: CGPoint(x: rect.minX, y: rect.midY))
            path.closeSubpath()
        }
    }
}
