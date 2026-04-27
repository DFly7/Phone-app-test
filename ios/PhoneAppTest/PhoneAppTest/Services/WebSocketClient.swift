import Foundation
import OSLog

@Observable
@MainActor
final class WebSocketClient {
    enum State: Equatable {
        case disconnected
        case connecting
        case connected
    }

    private(set) var state: State = .disconnected
    var onMessage: ((CallMessage) -> Void)?

    private var session: URLSession?
    private var task: URLSessionWebSocketTask?

    func connect(token: String) {
        guard state == .disconnected else { return }
        state = .connecting

        let urlString = APIConfig.backendURL
            .absoluteString
            .replacingOccurrences(of: "http://", with: "ws://")
            .replacingOccurrences(of: "https://", with: "wss://")
        guard let url = URL(string: "\(urlString)api/v1/call/ws?token=\(token)") else {
            AppLog.call.error("Invalid WebSocket URL")
            state = .disconnected
            return
        }

        session = URLSession(configuration: .default)
        task = session!.webSocketTask(with: url)
        task?.resume()
        state = .connected
        AppLog.call.info("WebSocket connected")
        receiveLoop()
    }

    func send(_ message: CallMessage) {
        guard let task, state == .connected else { return }
        do {
            let data = try JSONEncoder().encode(message)
            let string = String(data: data, encoding: .utf8) ?? ""
            task.send(.string(string)) { error in
                if let error {
                    AppLog.call.error("WS send error: \(error.localizedDescription, privacy: .public)")
                }
            }
        } catch {
            AppLog.call.error("WS encode error: \(error.localizedDescription, privacy: .public)")
        }
    }

    func disconnect() {
        task?.cancel(with: .normalClosure, reason: nil)
        task = nil
        session?.invalidateAndCancel()
        session = nil
        state = .disconnected
        AppLog.call.info("WebSocket disconnected")
    }

    private func receiveLoop() {
        task?.receive { [weak self] result in
            guard let self else { return }
            Task { @MainActor [self] in
                guard self.state == .connected else { return }
                switch result {
                case .success(let message):
                    switch message {
                    case .string(let text):
                        if let data = text.data(using: .utf8),
                           let msg = try? JSONDecoder().decode(CallMessage.self, from: data) {
                            self.onMessage?(msg)
                        }
                    case .data:
                        break
                    @unknown default:
                        break
                    }
                    self.receiveLoop()
                case .failure(let error):
                    AppLog.call.error("WS receive error: \(error.localizedDescription, privacy: .public)")
                    self.state = .disconnected
                }
            }
        }
    }
}

/// Messages sent and received over the call WebSocket.
enum CallMessage: Codable {
    case userAudio(data: String)
    case userDoneSpeaking
    case interrupt
    case hangup
    case callStarted
    case aiAudio(data: String)
    case aiText(text: String)
    case aiDone
    case userTranscript(text: String, isFinal: Bool)
    case clearBuffer
    case callEnded(reason: String)

    enum CodingKeys: String, CodingKey {
        case type, data, text, reason
        case isFinal = "is_final"
    }

    // swiftlint:disable:next cyclomatic_complexity
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let type = try container.decode(String.self, forKey: .type)
        switch type {
        case "user_audio":
            self = .userAudio(data: try container.decode(String.self, forKey: .data))
        case "user_done_speaking":
            self = .userDoneSpeaking
        case "interrupt":
            self = .interrupt
        case "hangup":
            self = .hangup
        case "call_started":
            self = .callStarted
        case "ai_audio":
            self = .aiAudio(data: try container.decode(String.self, forKey: .data))
        case "ai_text":
            self = .aiText(text: try container.decode(String.self, forKey: .text))
        case "ai_done":
            self = .aiDone
        case "user_transcript":
            self = .userTranscript(
                text: try container.decode(String.self, forKey: .text),
                isFinal: try container.decode(Bool.self, forKey: .isFinal)
            )
        case "clear_buffer":
            self = .clearBuffer
        case "call_ended":
            self = .callEnded(reason: try container.decode(String.self, forKey: .reason))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .type, in: container,
                debugDescription: "Unknown message type: \(type)"
            )
        }
    }

    // swiftlint:disable:next cyclomatic_complexity
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .userAudio(let data):
            try container.encode("user_audio", forKey: .type)
            try container.encode(data, forKey: .data)
        case .userDoneSpeaking:
            try container.encode("user_done_speaking", forKey: .type)
        case .interrupt:
            try container.encode("interrupt", forKey: .type)
        case .hangup:
            try container.encode("hangup", forKey: .type)
        case .callStarted:
            try container.encode("call_started", forKey: .type)
        case .aiAudio(let data):
            try container.encode("ai_audio", forKey: .type)
            try container.encode(data, forKey: .data)
        case .aiText(let text):
            try container.encode("ai_text", forKey: .type)
            try container.encode(text, forKey: .text)
        case .aiDone:
            try container.encode("ai_done", forKey: .type)
        case .userTranscript(let text, let isFinal):
            try container.encode("user_transcript", forKey: .type)
            try container.encode(text, forKey: .text)
            try container.encode(isFinal, forKey: .isFinal)
        case .clearBuffer:
            try container.encode("clear_buffer", forKey: .type)
        case .callEnded(let reason):
            try container.encode("call_ended", forKey: .type)
            try container.encode(reason, forKey: .reason)
        }
    }
}
