import AVFoundation
import Foundation
import OSLog

@Observable
@MainActor
final class MicCaptureService {
    private(set) var isCapturing = false
    var onAudioChunk: ((Data) -> Void)?
    var onInterrupt: (() -> Void)?

    var interruptionThreshold: Float = 0.015

    private let engine = AVAudioEngine()
    private var isMonitoringOnly = false

    func startCapture() {
        guard !isCapturing else { return }
        isCapturing = true
        isMonitoringOnly = false
        installTap()
    }

    func startMonitoring() {
        guard !isCapturing else { return }
        isCapturing = true
        isMonitoringOnly = true
        installTap()
    }

    func stop() {
        guard isCapturing else { return }
        engine.stop()
        engine.inputNode.removeTap(onBus: 0)
        isCapturing = false
        AppLog.call.info("Mic capture stopped")
    }

    private func installTap() {
        let inputNode = engine.inputNode
        let recordingFormat = AVAudioFormat(
            commonFormat: .pcmFormatInt16, sampleRate: 16000, channels: 1, interleaved: true
        )!
        let outputFormat = inputNode.outputFormat(forBus: 0)

        guard let converter = AVAudioConverter(from: outputFormat, to: recordingFormat) else {
            AppLog.call.error("Failed to create audio converter")
            isCapturing = false
            return
        }

        // Capture actor-isolated values before entering the non-isolated tap closure
        let isMonitoring = isMonitoringOnly
        let threshold = interruptionThreshold

        inputNode.installTap(onBus: 0, bufferSize: 1600, format: outputFormat) { [weak self] buffer, _ in
            guard let self else { return }

            let rms = Self.rms(buffer: buffer)

            if isMonitoring {
                if rms > threshold {
                    Task { @MainActor in self.onInterrupt?() }
                }
                return
            }

            let frameCount = AVAudioFrameCount(recordingFormat.sampleRate * 0.1)
            guard let convertedBuffer = AVAudioPCMBuffer(
                pcmFormat: recordingFormat, frameCapacity: frameCount
            ) else { return }
            var error: NSError?
            converter.convert(to: convertedBuffer, error: &error) { _, outStatus in
                outStatus.pointee = .haveData
                return buffer
            }
            if let error {
                AppLog.call.error("Audio conversion error: \(error.localizedDescription, privacy: .public)")
                return
            }

            if let channelData = convertedBuffer.int16ChannelData {
                let data = Data(bytes: channelData[0], count: Int(convertedBuffer.frameLength) * 2)
                Task { @MainActor in self.onAudioChunk?(data) }
            }
        }

        engine.prepare()
        do {
            try engine.start()
            AppLog.call.info("Mic capture started (monitoring=\(self.isMonitoringOnly, privacy: .public))")
        } catch {
            AppLog.call.error("Mic engine start failed: \(error.localizedDescription, privacy: .public)")
            isCapturing = false
        }
    }

    private static func rms(buffer: AVAudioPCMBuffer) -> Float {
        guard let data = buffer.floatChannelData else { return 0 }
        let frameCount = Int(buffer.frameLength)
        guard frameCount > 0 else { return 0 }
        let ptr = data[0]
        var sum: Float = 0
        for idx in 0 ..< frameCount {
            sum += ptr[idx] * ptr[idx]
        }
        return sqrt(sum / Float(frameCount))
    }
}
