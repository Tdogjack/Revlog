import SwiftUI

@Observable
final class ReminderSettingsModel {
    private(set) var settings: EmailSettings?
    private(set) var loadError: String?
    private(set) var isSaving = false
    private(set) var isTesting = false
    var notice: String?
    var errorMessage: String?

    var reminderEmails = true
    var percent = ""
    var pushReminders = true
    private(set) var isTestingPush = false

    func load() async {
        do {
            let loaded: EmailSettings = try await APIClient.shared.request("me/email-settings")
            settings = loaded
            reminderEmails = loaded.reminderEmails
            percent = loaded.reminderPercent.map(String.init) ?? ""
            pushReminders = loaded.pushReminders
        } catch is CancellationError {
            return
        } catch {
            loadError = error.localizedDescription
        }
    }

    func save() async {
        struct Body: Encodable {
            let reminderEmails: Bool
            let reminderPercent: String
            let pushReminders: Bool
        }
        isSaving = true
        notice = nil
        errorMessage = nil
        defer { isSaving = false }
        do {
            let _: Empty = try await APIClient.shared.request(
                "me/email-settings",
                method: "PUT",
                body: Body(reminderEmails: reminderEmails, reminderPercent: percent, pushReminders: pushReminders)
            )
            notice = "Saved."
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    // Turning push on asks for permission first if the phone hasn't allowed it.
    func setPush(_ on: Bool) async {
        pushReminders = on
        notice = nil
        errorMessage = nil
        guard on else { return }
        if !(await PushNotifications.shared.enable()), PushNotifications.shared.permission == .allowed {
            errorMessage = "This phone couldn't be registered for notifications. Try again."
        }
    }

    func sendTestPush() async {
        isTestingPush = true
        notice = nil
        errorMessage = nil
        defer { isTestingPush = false }
        do {
            let result: Notice = try await APIClient.shared.request("me/push-token/test", method: "POST", body: Empty())
            notice = result.message
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func sendTest() async {
        isTesting = true
        notice = nil
        errorMessage = nil
        defer { isTesting = false }
        do {
            let result: Notice = try await APIClient.shared.request("me/email-settings/test", method: "POST", body: Empty())
            notice = result.message
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}

struct ReminderSettingsView: View {
    @State private var model = ReminderSettingsModel()
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.openURL) private var openURL
    private let push = PushNotifications.shared

    var body: some View {
        ThemedForm {
            if model.settings == nil {
                if let error = model.loadError {
                    ContentUnavailableView {
                        Label("Can't load your settings", systemImage: "wifi.exclamationmark")
                    } description: {
                        Text(error)
                    } actions: {
                        Button("Try again") { Task { await model.load() } }
                    }
                } else {
                    ProgressView().frame(maxWidth: .infinity)
                }
            } else {
                pushSection
                Section {
                    Toggle("Reminder emails", isOn: $model.reminderEmails)
                } footer: {
                    Text("Get an email when a service is due soon, and again weekly while it's overdue.")
                }
                Section {
                    LabeledContent("Due soon at") {
                        HStack(spacing: 2) {
                            TextField("Percent", text: $model.percent, prompt: Text("80"))
                                .keyboardType(.numberPad)
                                .multilineTextAlignment(.trailing)
                            Text("%").foregroundStyle(.secondary)
                        }
                    }
                } footer: {
                    Text("The percent of the interval driven. With 80%, a 5,000 mi oil change turns due soon at 4,000 mi. Leave blank for the default: 500 mi or 14 days before it's due.")
                }
                Section {
                    Button {
                        Task { await model.sendTest() }
                    } label: {
                        HStack {
                            Text("Send me a test email")
                            if model.isTesting {
                                Spacer()
                                ProgressView()
                            }
                        }
                    }
                    .disabled(model.isTesting)
                } footer: {
                    if let notice = model.notice {
                        Text(notice)
                    } else if let error = model.errorMessage {
                        Text(error).foregroundStyle(.red)
                    }
                }
            }
        }
        .navigationTitle("Reminders")
        .themedScreen()
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if model.isSaving {
                    ProgressView()
                } else if model.settings != nil {
                    Button("Save", role: .confirm) { Task { await model.save() } }
                }
            }
        }
        .task {
            await push.refreshPermission()
            await model.load()
        }
        // Coming back from the Settings app, the answer may have changed.
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { Task { await push.refreshPermission() } }
        }
    }

    private var pushOn: Bool { model.pushReminders && push.permission == .allowed }

    private var pushSection: some View {
        Section {
            Toggle("Push notifications", isOn: Binding(
                get: { pushOn },
                set: { on in Task { await model.setPush(on) } }
            ))
            if model.pushReminders, push.permission == .denied {
                Button("Turn on notifications in Settings") {
                    if let url = URL(string: UIApplication.openNotificationSettingsURLString) { openURL(url) }
                }
            }
            if pushOn {
                Button {
                    Task { await model.sendTestPush() }
                } label: {
                    HStack {
                        Text("Send me a test notification")
                        if model.isTestingPush {
                            Spacer()
                            ProgressView()
                        }
                    }
                }
                .disabled(model.isTestingPush)
            }
        } footer: {
            if model.pushReminders, push.permission == .denied {
                Text("Notifications are off for Revlog in your phone's settings.")
            } else {
                Text("A notification on this phone when a service is due soon, and weekly while it's overdue. Save to keep your choice.")
            }
        }
    }
}
