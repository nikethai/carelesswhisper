import Testing
import Foundation
import Core
import ASRClient

@Test func registryAlwaysHasWhisperEngine() async {
    let whisper = StubASRClient()
    let registry = ASREngineRegistry(whisperClient: whisper)

    let available = await registry.availableEngines()
    #expect(available.contains(.whisper))
    #expect(!available.contains(.parakeetV2))
    #expect(!available.contains(.qwen3))
}

@Test func registryReturnsConfiguredEngineClients() async {
    let whisper = StubASRClient()
    let parakeet = StubASRClient()
    let qwen = StubASRClient()

    let registry = ASREngineRegistry(
        whisperClient: whisper,
        parakeetClient: parakeet,
        qwenClient: qwen
    )

    let whisperClient = await registry.client(for: .whisper)
    let parakeetClient = await registry.client(for: .parakeetV2)
    let qwenClient = await registry.client(for: .qwen3)

    #expect(whisperClient != nil)
    #expect(parakeetClient != nil)
    #expect(qwenClient != nil)

    let available = await registry.availableEngines()
    #expect(available == Set([.whisper, .parakeetV2, .qwen3]))
}

@Test func registryOmitsUnavailableOptionalEngines() async {
    let whisper = StubASRClient()

    let registry = ASREngineRegistry(
        whisperClient: whisper,
        parakeetClient: nil,
        qwenClient: nil
    )

    let parakeetClient = await registry.client(for: .parakeetV2)
    let qwenClient = await registry.client(for: .qwen3)
    #expect(parakeetClient == nil)
    #expect(qwenClient == nil)
}

private struct StubASRClient: ASRClient {
    func prepare(model: String) async throws {}

    func transcribeFile(
        meetingId: UUID,
        fileURL: URL,
        options: TranscriptionRequestOptions
    ) async throws -> [TranscriptSegment] {
        []
    }
}

