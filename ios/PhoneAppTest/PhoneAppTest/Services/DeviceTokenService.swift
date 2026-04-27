import OSLog
import UIKit
import UserNotifications

@Observable
@MainActor
final class DeviceTokenService: NSObject {
    private(set) var apnsToken: String?
    private(set) var voipToken: String?

    func registerForPushNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
            if let error {
                AppLog.call.error("Push auth error: \(error.localizedDescription, privacy: .public)")
                return
            }
            guard granted else {
                AppLog.call.info("Push notifications permission denied")
                return
            }
            Task { @MainActor in
                UIApplication.shared.registerForRemoteNotifications()
            }
        }
    }

    func didRegisterForRemoteNotifications(deviceToken: Data) {
        let hex = deviceToken.map { String(format: "%02x", $0) }.joined()
        apnsToken = hex
        AppLog.call.info("APNs device token: \(hex.prefix(8), privacy: .public)…")
    }

    func setVoIPToken(_ hex: String) {
        voipToken = hex
    }

    func uploadTokens(accessToken: String?) async {
        do {
            try await BackendAPIService.uploadDeviceTokens(
                apnsToken: apnsToken,
                voipToken: voipToken,
                accessToken: accessToken
            )
            AppLog.call.info("Device tokens uploaded")
        } catch {
            AppLog.call.error("Token upload failed: \(error.localizedDescription, privacy: .public)")
        }
    }
}
