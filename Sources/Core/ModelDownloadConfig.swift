import Foundation

public struct ModelDownloadConfig: Sendable, Equatable {
    public var registryURL: String
    public var modelRegistryURL: String
    public var httpsProxy: String

    public init(
        registryURL: String = "",
        modelRegistryURL: String = "",
        httpsProxy: String = ""
    ) {
        self.registryURL = registryURL
        self.modelRegistryURL = modelRegistryURL
        self.httpsProxy = httpsProxy
    }

    public var effectiveRegistryURL: String {
        let modelRegistry = modelRegistryURL.trimmingCharacters(in: .whitespacesAndNewlines)
        if !modelRegistry.isEmpty {
            return modelRegistry
        }

        return registryURL.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    public var hasProxy: Bool {
        !httpsProxy.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    public var hasCustomRegistry: Bool {
        !effectiveRegistryURL.isEmpty
    }
}

