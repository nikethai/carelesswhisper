import Foundation
import Core

private struct OpenAIMessage: Encodable {
    let role: String
    let content: String
}

private struct OpenAIRequestBody: Encodable {
    let model: String
    let messages: [OpenAIMessage]
    let temperature: Double
}

private struct OpenAIChoice: Decodable {
    struct Message: Decodable {
        struct ContentChunk: Decodable {
            let type: String?
            let text: String?
        }

        let content: ContentValue

        enum ContentValue: Decodable {
            case string(String)
            case chunks([ContentChunk])

            init(from decoder: Decoder) throws {
                let container = try decoder.singleValueContainer()
                if let stringValue = try? container.decode(String.self) {
                    self = .string(stringValue)
                    return
                }
                self = .chunks(try container.decode([ContentChunk].self))
            }
        }
    }

    let message: Message
}

private struct OpenAIResponseBody: Decodable {
    let choices: [OpenAIChoice]
}

public struct OpenAICompatibleProvider: LLMProvider {
    public var id: String
    public var baseURL: URL
    public var apiKey: String?
    public var httpClient: HTTPClient
    public var additionalHeaders: [String: String]
    public var temperature: Double

    public init(
        id: String,
        baseURL: URL,
        apiKey: String? = nil,
        httpClient: HTTPClient = URLSessionHTTPClient(),
        additionalHeaders: [String: String] = [:],
        temperature: Double = 0.2
    ) {
        self.id = id
        self.baseURL = baseURL
        self.apiKey = apiKey
        self.httpClient = httpClient
        self.additionalHeaders = additionalHeaders
        self.temperature = temperature
    }

    public func complete(_ request: LLMCompletionRequest) async throws -> String {
        let endpoint = try completionEndpoint()
        let body = OpenAIRequestBody(
            model: request.model,
            messages: [
                OpenAIMessage(role: "system", content: request.system),
                OpenAIMessage(role: "user", content: request.user)
            ],
            temperature: temperature
        )

        let encodedBody = try JSONEncoder().encode(body)
        var headers = additionalHeaders
        headers["Content-Type"] = "application/json"
        if let apiKey, !apiKey.isEmpty {
            headers["Authorization"] = "Bearer \(apiKey)"
        }

        let response = try await httpClient.send(
            HTTPRequest(url: endpoint, method: "POST", headers: headers, body: encodedBody)
        )

        guard (200..<300).contains(response.statusCode) else {
            throw CarelessWhisperError.requestFailed("\(id) returned \(response.statusCode)")
        }

        let decoded = try JSONDecoder().decode(OpenAIResponseBody.self, from: response.body)
        guard let first = decoded.choices.first else {
            throw CarelessWhisperError.invalidResponse("No choices in \(id) response")
        }

        switch first.message.content {
        case .string(let string):
            return string
        case .chunks(let chunks):
            return chunks
                .compactMap { $0.text }
                .joined(separator: "\n")
        }
    }

    private func completionEndpoint() throws -> URL {
        guard var components = URLComponents(url: baseURL, resolvingAgainstBaseURL: false) else {
            throw CarelessWhisperError.invalidConfiguration("Invalid OpenAI-compatible base URL")
        }

        var path = components.path
        if path.hasSuffix("/") {
            path.removeLast()
        }

        if path.isEmpty {
            path = "/v1/chat/completions"
        } else if path.hasSuffix("/v1") {
            path += "/chat/completions"
        } else {
            path += "/v1/chat/completions"
        }

        components.path = path

        guard let url = components.url else {
            throw CarelessWhisperError.invalidConfiguration("Invalid OpenAI-compatible completion endpoint")
        }
        return url
    }
}
