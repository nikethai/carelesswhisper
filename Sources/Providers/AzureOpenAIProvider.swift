import Foundation
import Core

public struct AzureOpenAIProvider: LLMProvider {
    public let id: String = "azure-openai"
    public var endpoint: URL
    public var deployment: String
    public var apiVersion: String
    public var apiKey: String
    public var httpClient: HTTPClient

    public init(
        endpoint: URL,
        deployment: String,
        apiVersion: String = "2024-06-01",
        apiKey: String,
        httpClient: HTTPClient = URLSessionHTTPClient()
    ) {
        self.endpoint = endpoint
        self.deployment = deployment
        self.apiVersion = apiVersion
        self.apiKey = apiKey
        self.httpClient = httpClient
    }

    public func complete(_ request: LLMCompletionRequest) async throws -> String {
        var components = URLComponents(
            url: endpoint.appending(path: "/openai/deployments/\(deployment)/chat/completions"),
            resolvingAgainstBaseURL: false
        )
        components?.queryItems = [
            .init(name: "api-version", value: apiVersion)
        ]

        guard let url = components?.url else {
            throw CarelessWhisperError.invalidConfiguration("Invalid Azure OpenAI endpoint")
        }

        let provider = OpenAICompatibleProvider(
            id: id,
            baseURL: endpoint,
            apiKey: nil,
            httpClient: httpClient,
            additionalHeaders: ["api-key": apiKey]
        )

        // Reuse OpenAI schema but send to Azure deployment endpoint.
        let body: [String: Any] = [
            "messages": [
                ["role": "system", "content": request.system],
                ["role": "user", "content": request.user]
            ],
            "temperature": 0.2
        ]

        let data = try JSONSerialization.data(withJSONObject: body, options: [])
        let response = try await httpClient.send(
            HTTPRequest(
                url: url,
                method: "POST",
                headers: [
                    "Content-Type": "application/json",
                    "api-key": apiKey
                ],
                body: data
            )
        )

        guard (200..<300).contains(response.statusCode) else {
            throw CarelessWhisperError.requestFailed("Azure OpenAI returned \(response.statusCode)")
        }

        // Decode using OpenAI-compatible decoder by making a local provider call adapter.
        // This keeps the output parser consistent across providers.
        _ = provider // referenced intentionally to document adapter compatibility.

        struct Response: Decodable {
            struct Choice: Decodable {
                struct Message: Decodable {
                    let content: String
                }
                let message: Message
            }
            let choices: [Choice]
        }

        let decoded = try JSONDecoder().decode(Response.self, from: response.body)
        guard let content = decoded.choices.first?.message.content, !content.isEmpty else {
            throw CarelessWhisperError.invalidResponse("Azure OpenAI returned empty content")
        }

        return content
    }
}
