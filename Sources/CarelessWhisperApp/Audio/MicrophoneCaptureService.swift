@preconcurrency import AVFoundation
import Foundation

final class MicrophoneCaptureService {
    private let engine = AVAudioEngine()

    var onSamples: (@Sendable ([Float], Double) -> Void)?

    func start() throws {
        let inputNode = engine.inputNode
        let format = inputNode.outputFormat(forBus: 0)
        let sampleRate = format.sampleRate

        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 4096, format: format) { [weak self] buffer, _ in
            guard let self else { return }
            let samples = Self.extractMono(buffer: buffer)
            if !samples.isEmpty {
                self.onSamples?(samples, sampleRate)
            }
        }

        engine.prepare()
        try engine.start()
    }

    func stop() {
        engine.inputNode.removeTap(onBus: 0)
        engine.stop()
    }

    private static func extractMono(buffer: AVAudioPCMBuffer) -> [Float] {
        guard let channelData = buffer.floatChannelData else {
            return []
        }

        let frameLength = Int(buffer.frameLength)
        let channelCount = Int(buffer.format.channelCount)
        guard frameLength > 0, channelCount > 0 else {
            return []
        }

        if channelCount == 1 {
            let pointer = channelData[0]
            return Array(UnsafeBufferPointer(start: pointer, count: frameLength))
        }

        var mono: [Float] = []
        mono.reserveCapacity(frameLength)

        for frame in 0..<frameLength {
            var sum: Float = 0
            for channel in 0..<channelCount {
                sum += channelData[channel][frame]
            }
            mono.append(sum / Float(channelCount))
        }

        return mono
    }
}
