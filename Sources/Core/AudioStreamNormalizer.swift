import Foundation

/// Stateless Float PCM → 16 kHz mono Int16 LE normalizer.
///
/// Thread-safe (no mutable state) — callers can use from any isolation domain.
public enum AudioStreamNormalizer {
    /// Target sample rate expected by CrispASR.
    public static let targetSampleRate: Double = 16_000

    // MARK: - Public API

    /// Normalize raw Float PCM samples to 16 kHz mono Int16 LE bytes.
    ///
    /// - Parameters:
    ///   - samples: Interleaved Float PCM (−1.0 … 1.0 typical, values outside are clamped).
    ///   - sampleRate: Source sample rate in Hz.
    ///   - channelCount: Number of interleaved channels (1 = mono, 2 = stereo, …).
    /// - Returns: Raw PCM bytes in 16-bit signed little-endian format at 16 kHz mono.
    public static func normalize(
        samples: [Float],
        sampleRate: Double,
        channelCount: Int = 1
    ) -> Data {
        guard !samples.isEmpty, sampleRate > 0, channelCount >= 1 else {
            return Data()
        }

        // Step 1: Down-mix to mono (averages channels in-place).
        let mono = downmixToMono(samples, channelCount: channelCount)

        // Step 2: Resample to 16 kHz via linear interpolation.
        let resampled = resampleLinear(mono, fromRate: sampleRate)

        // Step 3: Convert Float → Int16 LE.
        return encodeInt16LE(resampled)
    }

    // MARK: - Down-mix

    /// Average interleaved channels into a mono signal.
    private static func downmixToMono(_ samples: [Float], channelCount: Int) -> [Float] {
        guard channelCount > 1 else { return samples }

        let frameCount = samples.count / channelCount
        guard frameCount > 0 else { return [] }

        var mono = [Float]()
        mono.reserveCapacity(frameCount)

        let chFloat = Float(channelCount)
        for frame in 0..<frameCount {
            let base = frame * channelCount
            var sum: Float = 0
            for ch in 0..<channelCount {
                sum += samples[base + ch]
            }
            mono.append(sum / chFloat)
        }
        return mono
    }

    // MARK: - Resample (linear interpolation)

    /// Resample to `targetSampleRate` using linear interpolation.
    private static func resampleLinear(_ samples: [Float], fromRate: Double) -> [Float] {
        guard abs(fromRate - targetSampleRate) > 0.01 else { return samples }

        let ratio = targetSampleRate / fromRate
        let outputCount = max(1, Int((Double(samples.count) * ratio).rounded(.toNearestOrAwayFromZero)))
        var output = [Float]()
        output.reserveCapacity(outputCount)

        let last = samples.count - 1
        for i in 0..<outputCount {
            let srcPos = Double(i) / ratio
            let lo = Int(srcPos)
            let hi = min(lo + 1, last)
            let frac = Float(srcPos - Double(lo))
            output.append(samples[lo] + (samples[hi] - samples[lo]) * frac)
        }
        return output
    }

    // MARK: - Int16 LE encoding

    /// Convert Float (−1.0 … 1.0) samples to Int16 little-endian PCM `Data`.
    private static func encodeInt16LE(_ samples: [Float]) -> Data {
        let byteCount = samples.count * MemoryLayout<Int16>.size
        var data = Data(count: byteCount)
        data.withUnsafeMutableBytes { rawBuffer in
            guard let baseAddr = rawBuffer.baseAddress else { return }
            let out = baseAddr.assumingMemoryBound(to: Int16.self)
            for (i, s) in samples.enumerated() {
                // Clamp to [−1, 1], scale to [−32768, 32767].
                let clamped = min(max(s, -1.0), 1.0)
                let scaled = clamped < 0 ? clamped * 32_768.0 : clamped * 32_767.0
                out[i] = Int16(scaled)
            }
        }
        return data
    }
}
