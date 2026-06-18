import Foundation

public enum ASREngine: String, Codable, Sendable {
    case whisper
    case parakeetV2
    case qwen3
}

public struct RoutingDecision: Equatable, Sendable {
    public var engine: ASREngine
    public var model: String
    public var reason: String

    public init(engine: ASREngine, model: String, reason: String) {
        self.engine = engine
        self.model = model
        self.reason = reason
    }
}

public struct LanguageRoutingInput: Equatable, Sendable {
    public var languageCode: String?
    public var confidence: Double?
    public var prefersRealtime: Bool

    public init(languageCode: String?, confidence: Double?, prefersRealtime: Bool = true) {
        self.languageCode = languageCode
        self.confidence = confidence
        self.prefersRealtime = prefersRealtime
    }
}

public protocol LanguageRouting: Sendable {
    func decision(for input: LanguageRoutingInput) -> RoutingDecision
}

public struct DefaultLanguageRouter: LanguageRouting {
    public var parakeetEnglishModel: String
    public var qwenMultilingualModel: String
    public var whisperFallbackModel: String
    public var whisperSafetyModel: String
    public var enableParakeetEnglishRoute: Bool
    public var enableQwenMultilingualRoute: Bool

    public init(
        parakeetEnglishModel: String = "parakeet-tdt-0.6b-v3-coreml",
        qwenMultilingualModel: String = "qwen3-asr-1.7b",
        whisperFallbackModel: String = "distil-large-v3.5",
        whisperSafetyModel: String = "medium",
        enableParakeetEnglishRoute: Bool = true,
        enableQwenMultilingualRoute: Bool = false
    ) {
        self.parakeetEnglishModel = parakeetEnglishModel
        self.qwenMultilingualModel = qwenMultilingualModel
        self.whisperFallbackModel = whisperFallbackModel
        self.whisperSafetyModel = whisperSafetyModel
        self.enableParakeetEnglishRoute = enableParakeetEnglishRoute
        self.enableQwenMultilingualRoute = enableQwenMultilingualRoute
    }

    public func decision(for input: LanguageRoutingInput) -> RoutingDecision {
        let language = (input.languageCode ?? "").lowercased()

        if language == "vi" || language == "zh" || language == "zh-cn" || language == "zh-tw" {
            if enableQwenMultilingualRoute {
                return RoutingDecision(
                    engine: .qwen3,
                    model: qwenMultilingualModel,
                    reason: "Vietnamese/Chinese routes to Qwen3 1.7B"
                )
            }

            return RoutingDecision(
                engine: .whisper,
                model: whisperFallbackModel,
                reason: "Vietnamese/Chinese fallback route uses Whisper distil-large-v3.5"
            )
        }

        if language == "en" {
            if enableParakeetEnglishRoute {
                return RoutingDecision(
                    engine: .parakeetV2,
                    model: parakeetEnglishModel,
                    reason: "English routes to Parakeet TDT 0.6B"
                )
            }

            return RoutingDecision(
                engine: .whisper,
                model: whisperFallbackModel,
                reason: "English fallback route uses Whisper distil-large-v3.5"
            )
        }

        return RoutingDecision(
            engine: .whisper,
            model: whisperFallbackModel,
            reason: "Default route uses Whisper distil-large-v3.5"
        )
    }
}
