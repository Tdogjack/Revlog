import SwiftUI

struct ModerationView: View {
    @State private var queue: ModerationQueue?
    @State private var loadError: String?
    @State private var problem: String?

    var body: some View {
        Group {
            if let queue {
                ThemedList {
                    Section("Open reports") {
                        if queue.reports.isEmpty {
                            Text("Nothing to review.").foregroundStyle(.secondary)
                        }
                        ForEach(queue.reports) { report in
                            ReportRow(report: report) { action in
                                Task { await resolve(report, action) }
                            }
                        }
                    }
                    Section("Suspended accounts") {
                        if queue.suspended.isEmpty {
                            Text("No one is suspended.").foregroundStyle(.secondary)
                        }
                        ForEach(queue.suspended) { user in
                            LabeledContent("@\(user.username)") {
                                Button("Restore") {
                                    Task {
                                        do {
                                            try await CommunityActions.setSuspended(user.userId, false)
                                            await load()
                                        } catch {
                                            problem = error.localizedDescription
                                        }
                                    }
                                }
                                .buttonStyle(.bordered)
                            }
                        }
                    }
                }
                .communityDestinations()
            } else if let loadError {
                ContentUnavailableView {
                    Label("Can't load the queue", systemImage: "wifi.exclamationmark")
                } description: {
                    Text(loadError)
                } actions: {
                    Button("Try again") { Task { await load() } }
                }
            } else {
                SkeletonList(sections: 2, rows: 3)
            }
        }
        .navigationTitle("Moderation")
        .themedScreen()
        .navigationBarTitleDisplayMode(.inline)
        .task { await load() }
        .refreshable { await load() }
        .alert("That didn't work", isPresented: Binding(get: { problem != nil }, set: { if !$0 { problem = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(problem ?? "")
        }
    }

    private func resolve(_ report: OpenReport, _ action: String) async {
        do {
            try await CommunityActions.resolveReport(report.id, action: action)
            await load()
        } catch {
            problem = error.localizedDescription
        }
    }

    private func load() async {
        do {
            queue = try await APIClient.shared.request("moderation")
            loadError = nil
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
    }
}

private struct ReportRow: View {
    let report: OpenReport
    let onAction: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("\(report.targetType.capitalized) by @\(report.reportedUsername)").font(.headline)
                Spacer()
                if let date = try? Date(report.createdAt, strategy: .iso8601) {
                    Text(date, format: .relative(presentation: .named)).font(.caption).foregroundStyle(.secondary)
                }
            }
            Text(report.reason).font(.subheadline.weight(.semibold))
            if let snapshot = report.contentSnapshot {
                Text(snapshot).font(.subheadline).foregroundStyle(.secondary).lineLimit(4)
            }
            if let details = report.details {
                Text("“\(details)”").font(.subheadline)
            }
            if let reporter = report.reporter {
                Text("Reported by @\(reporter)").font(.caption).foregroundStyle(.secondary)
            }
            if report.gone {
                Text("Already removed.").font(.caption).foregroundStyle(.secondary)
            }
            if report.targetType == "post", !report.gone {
                NavigationLink("Open post", value: PostRoute.post(report.targetId))
                    .font(.subheadline)
            }
            HStack {
                Button("Dismiss") { onAction("dismiss") }
                if !report.gone, report.targetType != "user" {
                    Button("Remove", role: .destructive) { onAction("remove") }
                }
                if report.reportedUserId != nil {
                    Button("Suspend", role: .destructive) { onAction("suspend") }
                }
            }
            .buttonStyle(.bordered)
            .font(.subheadline)
        }
        .padding(.vertical, 4)
    }
}
