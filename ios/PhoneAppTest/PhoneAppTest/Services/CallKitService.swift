import AVFoundation
import CallKit
import OSLog

@Observable
@MainActor
final class CallKitService: NSObject {
    var onCallAnswered: ((UUID) -> Void)?
    var onCallEnded: ((UUID) -> Void)?

    private let provider: CXProvider
    private let controller = CXCallController()
    private(set) var activeCallUUID: UUID?

    override init() {
        let config = CXProviderConfiguration(localizedName: "AI Call Test")
        config.supportsVideo = false
        config.maximumCallsPerCallGroup = 1
        config.supportedHandleTypes = [.generic]
        provider = CXProvider(configuration: config)
        super.init()
        provider.setDelegate(self, queue: nil)
    }

    func reportIncomingCall(callerName: String = "AI Call Test") {
        let uuid = UUID()
        activeCallUUID = uuid
        let handle = CXHandle(type: .generic, value: callerName)
        let update = CXCallUpdate()
        update.remoteHandle = handle
        update.localizedCallerName = callerName
        update.hasVideo = false

        provider.reportNewIncomingCall(with: uuid, update: update) { error in
            if let error {
                AppLog.call.error("reportNewIncomingCall failed: \(error.localizedDescription, privacy: .public)")
            } else {
                AppLog.call.info("Incoming call reported: \(uuid.uuidString.prefix(8), privacy: .public)")
            }
        }
    }

    func endCall() {
        guard let uuid = activeCallUUID else { return }
        let action = CXEndCallAction(call: uuid)
        controller.request(CXTransaction(action: action)) { error in
            if let error {
                AppLog.call.error("endCall failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }
}

extension CallKitService: CXProviderDelegate {
    func providerDidReset(_ provider: CXProvider) {
        AppLog.call.info("CXProvider reset")
        if let uuid = activeCallUUID {
            onCallEnded?(uuid)
            activeCallUUID = nil
        }
    }

    func provider(_ provider: CXProvider, perform action: CXAnswerCallAction) {
        AppLog.call.info("User answered call")
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: .voiceChat, options: [.defaultToSpeaker, .allowBluetoothHFP])
        try? session.setActive(true)
        action.fulfill()
        if let uuid = activeCallUUID {
            onCallAnswered?(uuid)
        }
    }

    func provider(_ provider: CXProvider, perform action: CXEndCallAction) {
        AppLog.call.info("Call ended")
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
        action.fulfill()
        if let uuid = activeCallUUID {
            onCallEnded?(uuid)
            activeCallUUID = nil
        }
    }

    func provider(_ provider: CXProvider, didActivate audioSession: AVAudioSession) {
        AppLog.call.info("CallKit audio session activated")
    }

    func provider(_ provider: CXProvider, didDeactivate audioSession: AVAudioSession) {
        AppLog.call.info("CallKit audio session deactivated")
    }
}
