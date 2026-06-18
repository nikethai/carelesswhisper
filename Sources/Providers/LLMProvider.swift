import Foundation
import Core

public struct LLMCompletionRequest: Sendable {
    public var system: String
    public var user: String
    public var model: String

    public init(system: String, user: String, model: String) {
        self.system = system
        self.user = user
        self.model = model
    }
}

public protocol LLMProvider: Sendable {
    var id: String { get }
    func complete(_ request: LLMCompletionRequest) async throws -> String
}
