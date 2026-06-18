import Foundation
import Core

public actor ASREngineRegistry {
    private let configuredWhisperClient: any ASRClient
    private let configuredParakeetClient: (any ASRClient)?
    private let configuredQwenClient: (any ASRClient)?

    public init(
        whisperClient: any ASRClient,
        parakeetClient: (any ASRClient)? = nil,
        qwenClient: (any ASRClient)? = nil
    ) {
        self.configuredWhisperClient = whisperClient
        self.configuredParakeetClient = parakeetClient
        self.configuredQwenClient = qwenClient
    }

    public func client(for engine: ASREngine) -> (any ASRClient)? {
        switch engine {
        case .whisper:
            return configuredWhisperClient
        case .parakeetV2:
            return configuredParakeetClient
        case .qwen3:
            return configuredQwenClient
        }
    }

    public func availableEngines() -> Set<ASREngine> {
        var engines: Set<ASREngine> = [.whisper]
        if configuredParakeetClient != nil {
            engines.insert(.parakeetV2)
        }
        if configuredQwenClient != nil {
            engines.insert(.qwen3)
        }
        return engines
    }
}

