import Foundation

enum PCMChunkWriter {
    static func writeMonoWAV(samples: [Float], sampleRate: Double, to url: URL) throws {
        let pcm16: [Int16] = samples.map { sample in
            let clamped = max(-1.0, min(1.0, sample))
            return Int16(clamped * Float(Int16.max))
        }

        var data = Data()
        let byteRate = UInt32(sampleRate) * 2
        let dataByteLength = UInt32(pcm16.count * MemoryLayout<Int16>.size)
        let chunkSize = 36 + dataByteLength

        data.append("RIFF".data(using: .ascii)!)
        data.append(contentsOf: withUnsafeBytes(of: chunkSize.littleEndian, Array.init))
        data.append("WAVE".data(using: .ascii)!)

        data.append("fmt ".data(using: .ascii)!)
        data.append(contentsOf: withUnsafeBytes(of: UInt32(16).littleEndian, Array.init))
        data.append(contentsOf: withUnsafeBytes(of: UInt16(1).littleEndian, Array.init))
        data.append(contentsOf: withUnsafeBytes(of: UInt16(1).littleEndian, Array.init))
        data.append(contentsOf: withUnsafeBytes(of: UInt32(sampleRate).littleEndian, Array.init))
        data.append(contentsOf: withUnsafeBytes(of: byteRate.littleEndian, Array.init))
        data.append(contentsOf: withUnsafeBytes(of: UInt16(2).littleEndian, Array.init))
        data.append(contentsOf: withUnsafeBytes(of: UInt16(16).littleEndian, Array.init))

        data.append("data".data(using: .ascii)!)
        data.append(contentsOf: withUnsafeBytes(of: dataByteLength.littleEndian, Array.init))

        for sample in pcm16 {
            data.append(contentsOf: withUnsafeBytes(of: sample.littleEndian, Array.init))
        }

        try data.write(to: url, options: .atomic)
    }
}
