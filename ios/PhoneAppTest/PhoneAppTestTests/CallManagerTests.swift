import Testing
@testable import PhoneAppTest

@Suite("CallManager")
@MainActor
struct CallManagerTests {

    @Test("Initial state is idle")
    func initialStateIsIdle() {
        let callKit = CallKitService()
        let ws = WebSocketClient()
        let mic = MicCaptureService()
        let player = AudioStreamPlayer()
        let manager = CallManager(callKit: callKit, webSocket: ws, mic: mic, audioPlayer: player)
        #expect(manager.state == .idle)
    }

    @Test("Turn count starts at zero")
    func turnCountStartsAtZero() {
        let callKit = CallKitService()
        let ws = WebSocketClient()
        let mic = MicCaptureService()
        let player = AudioStreamPlayer()
        let manager = CallManager(callKit: callKit, webSocket: ws, mic: mic, audioPlayer: player)
        #expect(manager.turnCount == 0)
    }

    @Test("Transcript starts empty")
    func transcriptStartsEmpty() {
        let callKit = CallKitService()
        let ws = WebSocketClient()
        let mic = MicCaptureService()
        let player = AudioStreamPlayer()
        let manager = CallManager(callKit: callKit, webSocket: ws, mic: mic, audioPlayer: player)
        #expect(manager.transcript.isEmpty)
    }

    @Test("endCall transitions to done")
    func endCallTransitionsToDone() {
        let callKit = CallKitService()
        let ws = WebSocketClient()
        let mic = MicCaptureService()
        let player = AudioStreamPlayer()
        let manager = CallManager(callKit: callKit, webSocket: ws, mic: mic, audioPlayer: player)
        manager.endCall()
        #expect(manager.state == .done)
    }
}
