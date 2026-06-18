import Foundation
import Testing
import Core
import Providers

actor MockHTTPClient: HTTPClient {
    private(set) var requests: [HTTPRequest] = []

    func send(_ request: HTTPRequest) async throws -> HTTPResponse {
        requests.append(request)

        let body = """
        {
          "choices": [
            { "message": { "content": "ok" } }
          ]
        }
        """.data(using: .utf8)!

        return HTTPResponse(statusCode: 200, headers: [:], body: body)
    }

    func firstURL() -> URL? {
        requests.first?.url
    }
}

@Test func appendsV1WhenBasePathHasNoVersion() async throws {
    let client = MockHTTPClient()
    let provider = OpenAICompatibleProvider(
        id: "openai",
        baseURL: URL(string: "https://api.openai.com")!,
        httpClient: client
    )

    _ = try await provider.complete(
        LLMCompletionRequest(system: "s", user: "u", model: "gpt-4o")
    )

    let url = try #require(await client.firstURL())
    #expect(url.absoluteString == "https://api.openai.com/v1/chat/completions")
}

@Test func doesNotDuplicateV1WhenProvidedInBaseURL() async throws {
    let client = MockHTTPClient()
    let provider = OpenAICompatibleProvider(
        id: "groq",
        baseURL: URL(string: "https://api.groq.com/openai/v1")!,
        httpClient: client
    )

    _ = try await provider.complete(
        LLMCompletionRequest(system: "s", user: "u", model: "llama-3.3-70b-versatile")
    )

    let url = try #require(await client.firstURL())
    #expect(url.absoluteString == "https://api.groq.com/openai/v1/chat/completions")
}

@Test func handlesTrailingSlashBaseURL() async throws {
    let client = MockHTTPClient()
    let provider = OpenAICompatibleProvider(
        id: "ollama",
        baseURL: URL(string: "http://127.0.0.1:11434/v1/")!,
        httpClient: client
    )

    _ = try await provider.complete(
        LLMCompletionRequest(system: "s", user: "u", model: "llama3.1")
    )

    let url = try #require(await client.firstURL())
    #expect(url.absoluteString == "http://127.0.0.1:11434/v1/chat/completions")
}
