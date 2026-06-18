import Foundation

// MARK: - Streaming Utterance

/// A decoded utterance from a CrispASR JSON-Lines stream.
///
/// Fields use the real CrispASR wire names (`utterance_id`, `t0`, `t1`)
/// converted to Swift conventions. Times are in milliseconds.
public struct StreamingUtterance: Equatable, Sendable {
    /// CrispASR utterance identifier (the wire value is an Int, stored as String).
    public let utteranceId: String
    /// Recognised text for this utterance.
    public let text: String
    /// Start time in milliseconds (converted from `t0` seconds with rounding).
    public let startMs: Int
    /// End time in milliseconds (converted from `t1` seconds with rounding).
    public let endMs: Int
    /// Optional speaker identifier from diarization.
    public let speakerId: String?
    /// Optional language code (e.g. `"en"`, `"vi"`).
    public let language: String?
    /// Optional confidence score (0.0–1.0).
    public let confidence: Double?

    public init(
        utteranceId: String,
        text: String,
        startMs: Int,
        endMs: Int,
        speakerId: String? = nil,
        language: String? = nil,
        confidence: Double? = nil
    ) {
        self.utteranceId = utteranceId
        self.text = text
        self.startMs = startMs
        self.endMs = endMs
        self.speakerId = speakerId
        self.language = language
        self.confidence = confidence
    }
}

// MARK: - Connection Error

/// Concrete `Error` type for streaming connection failures.
public struct StreamingConnectionError: Error, Codable, Sendable, Equatable {
    public let message: String

    public init(message: String) {
        self.message = message
    }

    public var localizedDescription: String { message }
}

// MARK: - Connection State

/// Dynamic connection state of a CrispASR WebSocket stream.
public enum ASRStreamingConnectionState: Sendable {
    case disconnected
    case connecting
    case connected
    case failed(any Error & Sendable)
}

extension ASRStreamingConnectionState: Equatable {
    public static func == (lhs: ASRStreamingConnectionState, rhs: ASRStreamingConnectionState) -> Bool {
        switch (lhs, rhs) {
        case (.disconnected, .disconnected),
             (.connecting, .connecting),
             (.connected, .connected):
            return true
        case (.failed(let l), .failed(let r)):
            return l.localizedDescription == r.localizedDescription
        default:
            return false
        }
    }
}

// MARK: ASRStreamingConnectionState Codable

extension ASRStreamingConnectionState: Codable {
    private enum CodingKeys: String, CodingKey {
        case state
        case error
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try container.decode(String.self, forKey: .state)
        switch raw {
        case "disconnected":
            self = .disconnected
        case "connecting":
            self = .connecting
        case "connected":
            self = .connected
        case "failed":
            let message = try container.decodeIfPresent(String.self, forKey: .error) ?? "Unknown error"
            self = .failed(StreamingConnectionError(message: message))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .state, in: container,
                debugDescription: "Unknown connection state: \(raw)"
            )
        }
    }

    public func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        switch self {
        case .disconnected:
            try container.encode("disconnected", forKey: .state)
        case .connecting:
            try container.encode("connecting", forKey: .state)
        case .connected:
            try container.encode("connected", forKey: .state)
        case .failed(let error):
            try container.encode("failed", forKey: .state)
            try container.encode(error.localizedDescription, forKey: .error)
        }
    }
}



/// Internal wrapper for decoding `connectionState` JSON lines.
struct ASRStreamingConnectionStateWrapper: Decodable {
    let state: ASRStreamingConnectionState

    private enum CodingKeys: String, CodingKey {
        case state
        case error
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let raw = try container.decode(String.self, forKey: .state)
        switch raw {
        case "disconnected":
            self.state = .disconnected
        case "connecting":
            self.state = .connecting
        case "connected":
            self.state = .connected
        case "failed":
            let message = try container.decodeIfPresent(String.self, forKey: .error) ?? "Unknown error"
            self.state = .failed(StreamingConnectionError(message: message))
        default:
            throw DecodingError.dataCorruptedError(
                forKey: .state, in: container,
                debugDescription: "Unknown connection state: \(raw)"
            )
        }
    }
}

// MARK: - Streaming Event

/// A single decoded event from a CrispASR JSON-Lines WebSocket stream.
///
/// Parsed via `CrispASRStreamingParser.parseLine(_:)` — **not** direct `Codable`.
public enum ASRStreamingEvent: Sendable, Equatable {
    /// In-progress recognition — text may change as more audio arrives.
    case partial(StreamingUtterance)
    /// Confirmed recognition — text is final for this segment.
    case final(StreamingUtterance)
    /// Silence detected at the given timestamp.
    case silence(timestampMs: Int)
    /// WebSocket connection state changed.
    case connectionState(ASRStreamingConnectionState)
}


// MARK: - Connection State Decoding


// MARK: - CrispASR Wire DTO

/// Internal DTO matching the exact CrispASR JSON wire format.
///
/// ```json
/// {"type":"partial","utterance_id":1,"text":"is that they can be tuned","t0":10.20,"t1":13.20}
/// {"type":"final","utterance_id":1,"text":"is that they can be tuned and adjusted.","t0":10.20,"t1":17.80}
/// {"type":"silence","t":18.60}
/// ```
private struct CrispASRStreamingEventDTO: Decodable {
    let type: String
    let utteranceId: Int?
    let text: String?
    let t0: Double?
    let t1: Double?
    let t: Double?
    let speakerId: String?
    let language: String?
    let confidence: Double?

    private enum CodingKeys: String, CodingKey {
        case type
        case utteranceId = "utterance_id"
        case text
        case t0
        case t1
        case t
        case speakerId = "speaker_id"
        case language
        case confidence
    }
}

// MARK: - Parser

/// Parses individual CrispASR JSON-Lines into `ASRStreamingEvent` values.
public enum CrispASRStreamingParser {

    /// Parse a single JSON-Lines text into an `ASRStreamingEvent`.
    ///
    /// Returns `nil` for empty/whitespace-only lines.
    /// Throws on malformed JSON or unknown event types.
    public static func parseLine(_ line: String) throws -> ASRStreamingEvent? {
        let trimmed = line.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }

        guard let data = trimmed.data(using: .utf8) else {
            throw CrispASRParserError.invalidUTF8
        }

        let dto: CrispASRStreamingEventDTO
        do {
            dto = try JSONDecoder().decode(CrispASRStreamingEventDTO.self, from: data)
        } catch {
            throw CrispASRParserError.invalidJSON(error.localizedDescription)
        }

        switch dto.type {
        case "partial":
            guard let utterance = buildUtterance(from: dto) else {
                throw CrispASRParserError.missingFields(type: "partial")
            }
            return .partial(utterance)

        case "final":
            guard let utterance = buildUtterance(from: dto) else {
                throw CrispASRParserError.missingFields(type: "final")
            }
            return .final(utterance)

        case "silence":
            guard let t = dto.t else {
                throw CrispASRParserError.missingFields(type: "silence")
            }
            return .silence(timestampMs: secondsToMs(t))

        case "connectionState":
            let state = try JSONDecoder().decode(ASRStreamingConnectionState.self, from: data)
            return .connectionState(state)

        default:
            throw CrispASRParserError.unknownType(dto.type)
        }
    }

    // MARK: - Helpers

    private static func buildUtterance(from dto: CrispASRStreamingEventDTO) -> StreamingUtterance? {
        guard let utteranceId = dto.utteranceId,
              let text = dto.text,
              let t0 = dto.t0,
              let t1 = dto.t1 else {
            return nil
        }
        return StreamingUtterance(
            utteranceId: String(utteranceId),
            text: text,
            startMs: secondsToMs(t0),
            endMs: secondsToMs(t1),
            speakerId: dto.speakerId,
            language: dto.language,
            confidence: dto.confidence
        )
    }

    /// Convert seconds (Double) to milliseconds (Int) with correct rounding.
    package static func secondsToMs(_ seconds: Double) -> Int {
        Int((seconds * 1000.0).rounded())
    }
}

// MARK: - Parser Errors

public enum CrispASRParserError: Error, Equatable, Sendable {
    case invalidUTF8
    case invalidJSON(String)
    case missingFields(type: String)
    case unknownType(String)
}