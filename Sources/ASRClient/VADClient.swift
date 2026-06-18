import Foundation

public struct VADDecision: Sendable, Equatable {
    public var isSpeechLikely: Bool
    public var probability: Float

    public init(isSpeechLikely: Bool, probability: Float) {
        self.isSpeechLikely = isSpeechLikely
        self.probability = probability
    }
}

public protocol VADClient: Sendable {
    func evaluateChunk(samples: [Float], sampleRate: Double) async throws -> VADDecision
}

public struct PassThroughVADClient: VADClient {
    public init() {}

    public func evaluateChunk(samples: [Float], sampleRate: Double) async throws -> VADDecision {
        _ = samples
        _ = sampleRate
        return VADDecision(isSpeechLikely: true, probability: 1.0)
    }
}

