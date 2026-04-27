import AVFoundation
import Foundation
import OSLog

@Observable
@MainActor
final class AudioStreamPlayer: NSObject {
    private(set) var isPlaying = false
    var onFinished: (() -> Void)?

    private var player: AVAudioPlayer?
    private var audioQueue: [Data] = []
    private var isProcessingQueue = false

    func enqueue(audioData: Data) {
        audioQueue.append(audioData)
        if !isProcessingQueue {
            playNext()
        }
    }

    func clearBuffer() {
        audioQueue.removeAll()
        player?.stop()
        player = nil
        isPlaying = false
        isProcessingQueue = false
        AppLog.call.info("Audio buffer cleared")
    }

    func stop() {
        clearBuffer()
    }

    private func playNext() {
        guard !audioQueue.isEmpty else {
            isPlaying = false
            isProcessingQueue = false
            onFinished?()
            return
        }

        isProcessingQueue = true
        isPlaying = true
        let data = audioQueue.removeFirst()

        do {
            player = try AVAudioPlayer(data: data, fileTypeHint: "mp3")
            player?.delegate = self
            player?.prepareToPlay()
            player?.play()
        } catch {
            AppLog.call.error("AVAudioPlayer error: \(error.localizedDescription, privacy: .public)")
            playNext()
        }
    }
}

extension AudioStreamPlayer: AVAudioPlayerDelegate {
    func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            self.playNext()
        }
    }

    func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in
            AppLog.call.error("Audio decode error: \(error?.localizedDescription ?? "unknown", privacy: .public)")
            self.playNext()
        }
    }
}
