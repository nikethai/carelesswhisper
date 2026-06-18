import Testing
import Core

@Test func routesVietnameseToQwenWhenEnabled() {
    let router = DefaultLanguageRouter(enableQwenMultilingualRoute: true)
    let decision = router.decision(for: .init(languageCode: "vi", confidence: 0.92, prefersRealtime: true))

    #expect(decision.engine == .qwen3)
    #expect(decision.model == "qwen3-asr-1.7b")
}

@Test func routesChineseToQwenWhenEnabled() {
    let router = DefaultLanguageRouter(enableQwenMultilingualRoute: true)
    let decision = router.decision(for: .init(languageCode: "zh", confidence: 0.95, prefersRealtime: true))

    #expect(decision.engine == .qwen3)
    #expect(decision.model == "qwen3-asr-1.7b")
}

@Test func routesUnknownLanguageToWhisperDistilFallback() {
    let router = DefaultLanguageRouter()
    let decision = router.decision(for: .init(languageCode: "ms", confidence: 0.90, prefersRealtime: true))

    // Malay is not explicitly routed — falls to distil-large-v3.5 fallback
    #expect(decision.engine == .whisper)
    #expect(decision.model == "distil-large-v3.5")
}

@Test func routesEnglishToParakeetWhenEnabled() {
    let router = DefaultLanguageRouter()
    let decision = router.decision(for: .init(languageCode: "en", confidence: 0.95, prefersRealtime: true))

    #expect(decision.engine == .parakeetV2)
    #expect(decision.model == "parakeet-tdt-0.6b-v3-coreml")
}

@Test func routesEnglishToWhisperFallbackWhenParakeetDisabled() {
    let router = DefaultLanguageRouter(enableParakeetEnglishRoute: false)
    let decision = router.decision(for: .init(languageCode: "en", confidence: 0.73, prefersRealtime: true))

    #expect(decision.engine == .whisper)
    #expect(decision.model == "distil-large-v3.5")
}

@Test func routesChineseToWhisperFallbackWhenQwenDisabled() {
    let router = DefaultLanguageRouter(enableQwenMultilingualRoute: false)
    let decision = router.decision(for: .init(languageCode: "zh-cn", confidence: 0.91, prefersRealtime: true))

    #expect(decision.engine == .whisper)
    #expect(decision.model == "distil-large-v3.5")
}

@Test func defaultsToWhisperForVietnameseWhenQwenNotExplicitlyEnabled() {
    let router = DefaultLanguageRouter()
    let decision = router.decision(for: .init(languageCode: "vi", confidence: 0.90, prefersRealtime: true))

    #expect(decision.engine == .whisper)
    #expect(decision.model == "distil-large-v3.5")
}
