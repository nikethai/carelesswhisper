import Foundation

public struct ASREngineCapabilities: Sendable, Equatable {
    public var supportsRealtimeStreaming: Bool
    public var supportsBuiltInVAD: Bool
    public var supportsAdvancedDiarization: Bool
    public var supportsModelDownloadProgress: Bool

    public init(
        supportsRealtimeStreaming: Bool,
        supportsBuiltInVAD: Bool,
        supportsAdvancedDiarization: Bool,
        supportsModelDownloadProgress: Bool
    ) {
        self.supportsRealtimeStreaming = supportsRealtimeStreaming
        self.supportsBuiltInVAD = supportsBuiltInVAD
        self.supportsAdvancedDiarization = supportsAdvancedDiarization
        self.supportsModelDownloadProgress = supportsModelDownloadProgress
    }
}

public extension ASREngine {
    var capabilities: ASREngineCapabilities {
        switch self {
        case .whisper:
            return ASREngineCapabilities(
                supportsRealtimeStreaming: false,
                supportsBuiltInVAD: false,
                supportsAdvancedDiarization: false,
                supportsModelDownloadProgress: false
            )

        case .parakeetV2:
            return ASREngineCapabilities(
                supportsRealtimeStreaming: true,
                supportsBuiltInVAD: true,
                supportsAdvancedDiarization: true,
                supportsModelDownloadProgress: true
            )

        case .qwen3:
            return ASREngineCapabilities(
                supportsRealtimeStreaming: false,
                supportsBuiltInVAD: false,
                supportsAdvancedDiarization: false,
                supportsModelDownloadProgress: false
            )
        }
    }
}

