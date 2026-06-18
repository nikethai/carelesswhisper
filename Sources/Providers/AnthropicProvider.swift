import Foundation
import Core

private struct AnthropicRequestBody: Encodable {
    struct InputMessage: Encodable {
        let role: String
        let content: String
    }

    let model: String
    let maxTokens: Int
    let messages: [InputMessage]
    let system: String

    enum CodingKeys: String, CodingKey {
        case model
        case maxTokens = "max_tokens"
        case messages
        case system
    }
}

private struct AnthropicResponseBody: Decodable {
    struct Block: Decodable {
        let type: String
        let text: String?
    }

    let content: [Block]
}

public struct AnthropicProvider: LLMProvider {
    public let id: String = "anthropic"
    public var apiKey: String
    public var modelDefault: String
    public var httpClient: HTTPClient

    public init(apiKey: String, modelDefault: String, httpClient: HTTPClient = URLSessionHTTPClient()) {
        self.apiKey = apiKey
        self.modelDefault = modelDefault
        self.httpClient = httpClient
    }

    public func complete(_ request: LLMCompletionRequest) async throws -> String {
        let endpoint = URL(string: "https://api.anthropic.com/v1/messages")!

        let body = AnthropicRequestBody(
            model: request.model.isEmpty ? modelDefault : request.model,
            maxTokens: 1200,
            messages: [
                .init(role: "user", content: request.user)
            ],
            system: request.system
        )

        let encoded = try JSONEncoder().encode(body)
        let headers = [
            "Content-Type": "application/json",
            "x-api-key": apiKey,
            "anthropic-version": "2023-06-01"
        ]

        let response = try await httpClient.send(
            HTTPRequest(url: endpoint, method: "POST", headers: headers, body: encoded)
        )

        guard (200..<300).contains(response.statusCode) else {
            throw CarelessWhisperError.requestFailed("Anthropic returned \(response.statusCode)")
        }

        let decoded = try JSONDecoder().decode(AnthropicResponseBody.self, from: response.body)
        let text = decoded.content
            .filter { $0.type == "text" }
            .compactMap { $0.text }
            .joined(separator: "\n")

        guard !text.isEmpty else {
            throw CarelessWhisperError.invalidResponse("Anthropic returned empty content")
        }

        return text
    }
}
