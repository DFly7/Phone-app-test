import Foundation
import OSLog

@Observable
@MainActor
final class CallManager {
    enum State: Equatable {
        case idle
        case connecting
        case aiSpeaking
        case userSpeaking
        case processing
        case done
    }

    private(set) var state: State = .idle
    private(set) var turnCount: Int = 0
    private(set) var transcript: [(role: String, text: String)] = []

    private let callKit: CallKitService
    private let webSocket: WebSocketClient
    private let mic: MicCaptureService
    private let audioPlayer: AudioStreamPlayer
    private var accessTokenProvider: (() -> String?)?
    private var silenceTimer: Task<Void, Never>?
    var silenceThresholdSeconds: TimeInterval = 1.5

    init(callKit: CallKitService, webSocket: WebSocketClient, mic: MicCaptureService, audioPlayer: AudioStreamPlayer) {
        self.callKit = callKit
        self.webSocket = webSocket
        self.mic = mic
        self.audioPlayer = audioPlayer
        setupCallbacks()
    }

    func setAccessTokenProvider(_ provider: @escaping () -> String?) {
        self.accessTokenProvider = provider
    }

    func startCall() {
        guard state == .idle || state == .done else { return }
        state = .connecting
        AppLog.call.info("Call starting — connecting WebSocket")

        guard let token = accessTokenProvider?() else {
            AppLog.call.error("No access token for WebSocket")
            state = .done
            return
        }
        webSocket.connect(token: token)
    }

    func endCall() {
        AppLog.call.info("Call ending")
        silenceTimer?.cancel()
        silenceTimer = nil
        mic.stop()
        audioPlayer.stop()
        webSocket.send(.hangup)
        webSocket.disconnect()
        state = .done
        callKit.endCall()
    }

    // MARK: - Private

    private func setupCallbacks() {
        webSocket.onMessage = { [weak self] message in
            self?.handleMessage(message)
        }

        audioPlayer.onFinished = { [weak self] in
            guard let self, self.state == .aiSpeaking else { return }
            self.startListening()
        }

        mic.onAudioChunk = { [weak self] data in
            guard let self, self.state == .userSpeaking else { return }
            let base64 = data.base64EncodedString()
            self.webSocket.send(.userAudio(data: base64))
            self.resetSilenceTimer()
        }

        mic.onInterrupt = { [weak self] in
            guard let self, self.state == .aiSpeaking else { return }
            AppLog.call.info("User interrupted AI")
            self.audioPlayer.clearBuffer()
            self.webSocket.send(.interrupt)
            self.startListening()
        }
    }

    // swiftlint:disable:next cyclomatic_complexity
    private func handleMessage(_ message: CallMessage) {
        switch message {
        case .callStarted:
            state = .aiSpeaking
            mic.startMonitoring()
            AppLog.call.info("Call started — AI speaking")

        case .aiAudio(let data):
            guard state == .aiSpeaking, let audioData = Data(base64Encoded: data) else { return }
            audioPlayer.enqueue(audioData: audioData)

        case .aiText(let text):
            turnCount += 1
            transcript.append((role: "ai", text: text))

        case .aiDone:
            if state == .aiSpeaking {
                startListening()
            }

        case .userTranscript(let text, let isFinal):
            if isFinal && !text.isEmpty {
                transcript.append((role: "user", text: text))
            }

        case .clearBuffer:
            audioPlayer.clearBuffer()

        case .callEnded(let reason):
            AppLog.call.info("Call ended by backend: \(reason, privacy: .public)")
            silenceTimer?.cancel()
            mic.stop()
            audioPlayer.stop()
            webSocket.disconnect()
            state = .done
            callKit.endCall()

        default:
            break
        }
    }

    private func startListening() {
        state = .userSpeaking
        mic.stop()
        mic.startCapture()
        AppLog.call.info("Listening to user")
        resetSilenceTimer()
    }

    private func resetSilenceTimer() {
        silenceTimer?.cancel()
        let threshold = silenceThresholdSeconds
        silenceTimer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(threshold))
            guard !Task.isCancelled, let self, self.state == .userSpeaking else { return }
            AppLog.call.info("Silence detected — sending audio to backend")
            self.mic.stop()
            self.state = .processing
            self.webSocket.send(.userDoneSpeaking)
        }
    }
}
