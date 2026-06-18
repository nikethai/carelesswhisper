import Foundation

public enum CarelessWhisperError: Error, LocalizedError, Sendable {
    case invalidConfiguration(String)
    case invalidResponse(String)
    case requestFailed(String)
    case parsingFailed(String)

    public var errorDescription: String? {
        switch self {
        case .invalidConfiguration(let message):
            return "Invalid configuration: \(message)"
        case .invalidResponse(let message):
            return "Invalid response: \(message)"
        case .requestFailed(let message):
            return "Request failed: \(message)"
        case .parsingFailed(let message):
            return "Parsing failed: \(message)"
        }
    }
}
