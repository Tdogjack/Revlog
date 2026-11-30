import Observation
import SwiftUI
import UIKit
import UserNotifications

private nonisolated struct TokenBody: Encodable {
    let token: String
    let platform: String
    // Apple keeps development and App Store tokens apart, so the server needs to know which.
    let environment: String?
}

// Reminder notifications: asks permission, hands Apple's device token to the
// server, and opens what a tapped notification is about.
@Observable
final class PushNotifications {
    static let shared = PushNotifications()

    enum Permission {
        case unknown, notAsked, allowed, denied
    }

    private(set) var permission: Permission = .unknown
    // Set when a notification is tapped: a car's id, or "" for the garage.
    var openCar: String?

    private var token: String?
    private var waitingForToken: CheckedContinuation<Bool, Never>?

    private static var environment: String {
        #if DEBUG
        "sandbox"
        #else
        "production"
        #endif
    }

    func refreshPermission() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        switch settings.authorizationStatus {
        case .authorized, .provisional, .ephemeral: permission = .allowed
        case .denied: permission = .denied
        case .notDetermined: permission = .notAsked
        @unknown default: permission = .unknown
        }
    }

    /// Asks the first time; afterwards uses the answer the phone already has.
    /// Returns true once this phone is registered with the server.
    @discardableResult
    func enable() async -> Bool {
        await refreshPermission()
        if permission == .notAsked {
            let granted = (try? await UNUserNotificationCenter.current()
                .requestAuthorization(options: [.alert, .sound, .badge])) ?? false
            permission = granted ? .allowed : .denied
        }
        guard permission == .allowed else { return false }
        return await register()
    }

    /// Re-sends the token at launch when notifications are allowed, since Apple can change it.
    func refreshIfAllowed() async {
        await refreshPermission()
        if permission == .allowed { _ = await register() }
    }

    private func register() async -> Bool {
        if let token { return await upload(token) }
        return await withCheckedContinuation { continuation in
            waitingForToken?.resume(returning: false)
            waitingForToken = continuation
            UIApplication.shared.registerForRemoteNotifications()
        }
    }

    func received(deviceToken: Data) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        token = hex
        Task {
            let ok = await upload(hex)
            waitingForToken?.resume(returning: ok)
            waitingForToken = nil
        }
    }

    func failedToRegister(_ error: Error) {
        print("Push registration failed:", error.localizedDescription)
        waitingForToken?.resume(returning: false)
        waitingForToken = nil
    }

    private func upload(_ token: String) async -> Bool {
        guard APIClient.shared.isSignedIn else { return false }
        do {
            let _: Empty = try await APIClient.shared.request(
                "me/push-token",
                method: "PUT",
                body: TokenBody(token: token, platform: "ios", environment: Self.environment)
            )
            return true
        } catch {
            return false
        }
    }

    /// Stops this phone getting the account's reminders. Call before signing out.
    func unregister() async {
        guard let token else { return }
        struct Body: Encodable { let token: String }
        let _: Empty? = try? await APIClient.shared.request("me/push-token", method: "DELETE", body: Body(token: token))
    }

    // The server sends "/car/<id>" for one car, or "/" for several.
    func open(url: String) {
        let parts = url.split(separator: "/")
        openCar = parts.count == 2 && parts[0] == "car" ? String(parts[1]) : ""
    }

    // A tapped widget opens revlog://car/<id>, which reads as "/car/<id>" here.
    func open(deepLink url: URL) {
        guard url.scheme == "revlog" else { return }
        open(url: "/" + [url.host() ?? "", url.path()].joined(separator: "/"))
    }
}

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(
        _ application: UIApplication,
        didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil
    ) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        PushNotifications.shared.received(deviceToken: deviceToken)
    }

    func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: Error) {
        PushNotifications.shared.failedToRegister(error)
    }

    // Shows a reminder even while the app is open.
    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        willPresent notification: UNNotification
    ) async -> UNNotificationPresentationOptions {
        [.banner, .list, .sound]
    }

    nonisolated func userNotificationCenter(
        _ center: UNUserNotificationCenter,
        didReceive response: UNNotificationResponse
    ) async {
        let url = response.notification.request.content.userInfo["url"] as? String ?? "/"
        await MainActor.run { PushNotifications.shared.open(url: url) }
    }
}
