import Foundation
import CoreMedia
import AudioToolbox
@preconcurrency import ScreenCaptureKit

@available(macOS 14.0, *)
final class SystemAudioCaptureService: NSObject, SCStreamOutput {
    private let queue = DispatchQueue(label: "carelesswhisper.system.capture")
    private var stream: SCStream?

    var onSamples: (@Sendable ([Float], Double) -> Void)?

    @MainActor
    func start() async throws {
        let shareableContent = try await SCShareableContent.current
        guard let display = shareableContent.displays.first else {
            throw NSError(domain: "CarelessWhisper", code: 1, userInfo: [NSLocalizedDescriptionKey: "No display available for system audio capture"])
        }

        let excludedApps = shareableContent.applications.filter { $0.bundleIdentifier == Bundle.main.bundleIdentifier }
        let filter = SCContentFilter(display: display, excludingApplications: excludedApps, exceptingWindows: [])

        let config = SCStreamConfiguration()
        config.capturesAudio = true
        config.sampleRate = 48_000
        config.channelCount = 2
        config.queueDepth = 4

        let stream = SCStream(filter: filter, configuration: config, delegate: nil)
        try stream.addStreamOutput(self, type: .audio, sampleHandlerQueue: queue)
        try await stream.startCapture()

        self.stream = stream
    }

    @MainActor
    func stop() async {
        guard let stream else { return }
        do {
            try await stream.stopCapture()
        } catch {
            // Ignore shutdown errors.
        }
        self.stream = nil
    }

    func stream(_ stream: SCStream, didOutputSampleBuffer sampleBuffer: CMSampleBuffer, of outputType: SCStreamOutputType) {
        guard outputType == .audio else { return }

        if let (samples, sampleRate) = Self.extractAudio(sampleBuffer: sampleBuffer), !samples.isEmpty {
            onSamples?(samples, sampleRate)
        }
    }

    private static func extractAudio(sampleBuffer: CMSampleBuffer) -> ([Float], Double)? {
        guard let formatDesc = CMSampleBufferGetFormatDescription(sampleBuffer),
              let asbd = CMAudioFormatDescriptionGetStreamBasicDescription(formatDesc)?.pointee else {
            return nil
        }

        var requiredBufferListSize = 0
        _ = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: &requiredBufferListSize,
            bufferListOut: nil,
            bufferListSize: 0,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: 0,
            blockBufferOut: nil
        )

        guard requiredBufferListSize > 0 else {
            return nil
        }

        let rawBufferList = UnsafeMutableRawPointer.allocate(
            byteCount: requiredBufferListSize,
            alignment: MemoryLayout<AudioBufferList>.alignment
        )
        defer {
            rawBufferList.deallocate()
        }

        let audioBufferList = rawBufferList.bindMemory(to: AudioBufferList.self, capacity: 1)

        var blockBuffer: CMBlockBuffer?
        let status = CMSampleBufferGetAudioBufferListWithRetainedBlockBuffer(
            sampleBuffer,
            bufferListSizeNeededOut: nil,
            bufferListOut: audioBufferList,
            bufferListSize: requiredBufferListSize,
            blockBufferAllocator: nil,
            blockBufferMemoryAllocator: nil,
            flags: UInt32(kCMSampleBufferFlag_AudioBufferList_Assure16ByteAlignment),
            blockBufferOut: &blockBuffer
        )

        guard status == noErr else {
            return nil
        }

        let buffers = UnsafeMutableAudioBufferListPointer(audioBufferList)
        let channelCount = Int(asbd.mChannelsPerFrame)
        let sampleRate = asbd.mSampleRate
        let isFloat = (asbd.mFormatFlags & kAudioFormatFlagIsFloat) != 0
        let bitsPerChannel = Int(asbd.mBitsPerChannel)

        func decodeInterleaved(_ buffer: AudioBuffer) -> [Float]? {
            guard let data = buffer.mData else {
                return nil
            }

            if isFloat {
                let totalFloats = Int(buffer.mDataByteSize) / MemoryLayout<Float>.size
                let pointer = data.assumingMemoryBound(to: Float.self)

                if channelCount <= 1 {
                    return Array(UnsafeBufferPointer(start: pointer, count: totalFloats))
                }

                let frameCount = totalFloats / channelCount
                var mono: [Float] = []
                mono.reserveCapacity(frameCount)

                for frame in 0..<frameCount {
                    var sum: Float = 0
                    for channel in 0..<channelCount {
                        sum += pointer[frame * channelCount + channel]
                    }
                    mono.append(sum / Float(channelCount))
                }

                return mono
            }

            guard bitsPerChannel == 16 else {
                return nil
            }

            let totalSamples = Int(buffer.mDataByteSize) / MemoryLayout<Int16>.size
            let pointer = data.assumingMemoryBound(to: Int16.self)

            if channelCount <= 1 {
                return Array(UnsafeBufferPointer(start: pointer, count: totalSamples)).map {
                    Float($0) / Float(Int16.max)
                }
            }

            let frameCount = totalSamples / channelCount
            var mono: [Float] = []
            mono.reserveCapacity(frameCount)

            for frame in 0..<frameCount {
                var sum: Float = 0
                for channel in 0..<channelCount {
                    sum += Float(pointer[frame * channelCount + channel]) / Float(Int16.max)
                }
                mono.append(sum / Float(channelCount))
            }

            return mono
        }

        if buffers.count == 1 {
            let buffer = buffers[0]
            guard let mono = decodeInterleaved(buffer) else {
                return nil
            }
            return (mono, sampleRate)
        }

        // Non-interleaved channels.
        let bytesPerSample = isFloat ? MemoryLayout<Float>.size : (bitsPerChannel == 16 ? MemoryLayout<Int16>.size : 0)
        guard bytesPerSample > 0 else {
            return nil
        }

        let frameCount = Int(buffers[0].mDataByteSize) / bytesPerSample
        var mono: [Float] = []
        mono.reserveCapacity(frameCount)

        for frame in 0..<frameCount {
            var sum: Float = 0
            var channelSamples = 0
            for channelIndex in 0..<buffers.count {
                guard let data = buffers[channelIndex].mData else { continue }

                if isFloat {
                    let ptr = data.assumingMemoryBound(to: Float.self)
                    sum += ptr[frame]
                    channelSamples += 1
                } else {
                    let ptr = data.assumingMemoryBound(to: Int16.self)
                    sum += Float(ptr[frame]) / Float(Int16.max)
                    channelSamples += 1
                }
            }
            mono.append(sum / Float(max(1, channelSamples)))
        }

        return (mono, sampleRate)
    }
}
