import Foundation

actor SampleAccumulator {
    private var samples: [Float] = []
    private var canonicalSampleRate: Double?

    func append(samples newSamples: [Float], sampleRate: Double) {
        guard !newSamples.isEmpty else { return }

        if let canonicalSampleRate {
            if abs(canonicalSampleRate - sampleRate) < 0.01 {
                samples.append(contentsOf: newSamples)
            } else {
                let converted = SampleAccumulator.resample(samples: newSamples, from: sampleRate, to: canonicalSampleRate)
                samples.append(contentsOf: converted)
            }
        } else {
            canonicalSampleRate = sampleRate
            samples.append(contentsOf: newSamples)
        }
    }

    func takeAll() -> (samples: [Float], sampleRate: Double)? {
        guard let sampleRate = canonicalSampleRate, !samples.isEmpty else {
            return nil
        }

        let output = samples
        samples = []
        return (output, sampleRate)
    }

    func clear() {
        samples = []
    }

    private static func resample(samples: [Float], from inputRate: Double, to outputRate: Double) -> [Float] {
        guard !samples.isEmpty, inputRate > 0, outputRate > 0 else {
            return samples
        }

        let ratio = outputRate / inputRate
        let outputCount = max(1, Int(Double(samples.count) * ratio))
        var output: [Float] = []
        output.reserveCapacity(outputCount)

        for i in 0..<outputCount {
            let sourceIndex = Double(i) / ratio
            let low = Int(sourceIndex.rounded(.down))
            let high = min(low + 1, samples.count - 1)
            let fraction = Float(sourceIndex - Double(low))

            let sample = samples[low] + (samples[high] - samples[low]) * fraction
            output.append(sample)
        }

        return output
    }
}
