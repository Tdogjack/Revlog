import Charts
import SwiftUI

struct CostsView: View {
    @State private var costs: Costs?
    @State private var loadError: String?
    // The headline total grows with the reader's text size.
    @ScaledMetric(relativeTo: .largeTitle) private var totalSize: CGFloat = 44

    var body: some View {
        content
            .navigationTitle("Costs")
            .themedScreen()
            .task { await load() }
            .refreshable { await load() }
    }

    @ViewBuilder
    private var content: some View {
        if let costs {
            if costs.total == 0 {
                ContentUnavailableView(
                    "Nothing to add up yet",
                    systemImage: "dollarsign.circle",
                    description: Text("Costs appear here as you log service and installed mods with a price.")
                )
            } else {
                ThemedList {
                    summary(costs)
                    Section("Spending by month") {
                        MonthlyCostChart(months: costs.months)
                            .frame(height: 200)
                            .padding(.vertical, 8)
                    }
                    Section("By car") {
                        ForEach(costs.perCar) { car in
                            NavigationLink(value: CarRoute(id: car.id, title: car.name)) {
                                VStack(alignment: .leading, spacing: 2) {
                                    LabeledContent(car.name, value: dollars(car.service + car.mods))
                                        .monospacedDigit()
                                    Text("\(dollars(car.service)) service, \(dollars(car.mods)) mods")
                                        .font(.subheadline)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    Section("Biggest categories") {
                        ForEach(costs.topCategories, id: \.label) { category in
                            LabeledContent(category.label, value: dollars(category.amount))
                                .monospacedDigit()
                        }
                    }
                }
                .navigationDestination(for: CarRoute.self) { route in
                    CarDetailView(route: route)
                }
            }
        } else if let loadError {
            ContentUnavailableView {
                Label("Can't load your costs", systemImage: "wifi.exclamationmark")
            } description: {
                Text(loadError)
            } actions: {
                Button("Try again") { Task { await load() } }
            }
        } else {
            CostsSkeleton()
        }
    }

    private func summary(_ costs: Costs) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 4) {
                Text(dollars(costs.total))
                    .font(.system(size: totalSize, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.tint)
                    .minimumScaleFactor(0.5)
                    .lineLimit(1)
                Text("Spent on service and installed mods, all time")
                    .foregroundStyle(.secondary)
            }
            .padding(.vertical, 4)
            HStack {
                stat(dollars(costs.lastYear), "Last 12 months")
                stat(dollars(costs.serviceTotal), "Service")
                stat(dollars(costs.modsTotal), "Mods")
            }
        }
    }

    private func stat(_ value: String, _ label: String) -> some View {
        VStack(spacing: 2) {
            Text(value).font(.headline.monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.caption).foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }

    private func dollars(_ value: Double) -> String {
        Format.dollars(Decimal(value))
    }

    private func load() async {
        do {
            costs = try await APIClient.shared.request("costs")
        } catch is CancellationError {
            return
        } catch {
            if costs == nil { loadError = error.localizedDescription }
        }
    }
}

private struct MonthlyCostChart: View {
    let months: [Costs.Month]

    private struct Bar: Identifiable {
        let id: String
        let label: String
        let kind: String
        let amount: Double
    }

    private var bars: [Bar] {
        months.flatMap { month in
            [
                Bar(id: month.month + "s", label: month.label, kind: "Service", amount: month.service),
                Bar(id: month.month + "m", label: month.label, kind: "Mods", amount: month.mods),
            ]
        }
    }

    var body: some View {
        Chart(bars) { bar in
            BarMark(x: .value("Month", bar.label), y: .value("Spent", bar.amount))
                .foregroundStyle(by: .value("Kind", bar.kind))
        }
        .chartForegroundStyleScale(["Service": Color.accentColor, "Mods": Color.blue])
        .chartYAxis {
            AxisMarks { value in
                AxisGridLine()
                AxisValueLabel {
                    if let amount = value.as(Double.self) {
                        Text(amount, format: .currency(code: "USD").notation(.compactName))
                    }
                }
            }
        }
    }
}

// The chart and per-car totals in outline while costs load.
private struct CostsSkeleton: View {
    var body: some View {
        ThemedList {
            Section {
                HStack(alignment: .bottom, spacing: 10) {
                    ForEach([0.4, 0.7, 0.5, 0.9, 0.6, 0.8], id: \.self) { share in
                        SkeletonBlock(height: 160 * share, cornerRadius: 4)
                    }
                }
                .frame(height: 180, alignment: .bottom)
                .padding(.vertical, 8)
                .skeleton()
            } header: {
                SkeletonBlock(width: 120, height: 10).skeleton()
            }
            Section {
                ForEach(0..<3, id: \.self) { _ in SkeletonField(labelWidth: 120) }
            } header: {
                SkeletonBlock(width: 60, height: 10).skeleton()
            }
        }
        .scrollDisabled(true)
    }
}
