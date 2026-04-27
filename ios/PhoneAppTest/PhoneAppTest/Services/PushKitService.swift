import OSLog
import PushKit

final class PushKitService: NSObject, PKPushRegistryDelegate {
    private let registry = PKPushRegistry(queue: .main)
    private let callKit: CallKitService
    private let deviceTokenService: DeviceTokenService
    private var accessTokenProvider: (() -> String?)?

    init(callKit: CallKitService, deviceTokenService: DeviceTokenService) {
        self.callKit = callKit
        self.deviceTokenService = deviceTokenService
        super.init()
        registry.delegate = self
        registry.desiredPushTypes = [.voIP]
    }

    func setAccessTokenProvider(_ provider: @escaping () -> String?) {
        self.accessTokenProvider = provider
    }

    // MARK: - PKPushRegistryDelegate

    func pushRegistry(_ registry: PKPushRegistry, didUpdate credentials: PKPushCredentials, for type: PKPushType) {
        guard type == .voIP else { return }
        let hex = credentials.token.map { String(format: "%02x", $0) }.joined()
        AppLog.call.info("VoIP token: \(hex.prefix(8), privacy: .public)…")

        Task { @MainActor in
            deviceTokenService.setVoIPToken(hex)
            await deviceTokenService.uploadTokens(accessToken: accessTokenProvider?())
        }
    }

    func pushRegistry(
        _ registry: PKPushRegistry,
        didReceiveIncomingPushWith payload: PKPushPayload,
        for type: PKPushType,
        completion: @escaping () -> Void
    ) {
        guard type == .voIP else {
            completion()
            return
        }
        AppLog.call.info("VoIP push received")
        MainActor.assumeIsolated {
            callKit.reportIncomingCall()
        }
        completion()
    }

    func pushRegistry(_ registry: PKPushRegistry, didInvalidatePushTokenFor type: PKPushType) {
        AppLog.call.warning("VoIP push token invalidated")
    }
}
