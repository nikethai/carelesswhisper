import Foundation

// MARK: - Transport Message

/// A single WebSocket frame, decoupled from URLSessionWebSocketTask.Message
/// so consumers and mocks never depend on Foundation's nested enum.
public enum WebSocketMessage: Sendable {
    case data(Data)
    case string(String)
}

// MARK: - Transport Protocol

/// Abstract WebSocket transport. Implement this to inject a mock in tests.
public protocol ASRStreamingTransport: Sendable {
    /// Open a WebSocket connection to `url` with optional HTTP headers.
    func connect(to url: URL, headers: [String: String]) async throws

    /// Send a binary frame (e.g. raw PCM audio bytes).
    func send(_ data: Data) async throws

    /// Send a text frame (e.g. a JSON control message).
    func send(_ text: String) async throws

    /// Block until the next frame arrives, then return it.
    func receive() async throws -> WebSocketMessage

    /// Tear down the connection. Safe to call more than once.
    func disconnect() async
}

// MARK: - URLSession Implementation

/// Production transport backed by Apple's `URLSessionWebSocketTask`.
///
/// All mutable state is actor-isolated — no locks, no `@unchecked Sendable`.
public actor URLSessionWebSocketTransport: ASRStreamingTransport {

    private let session: URLSession
    private var task: URLSessionWebSocketTask?

    public init(session: URLSession = .shared) {
        self.session = session
    }

    // MARK: ASRStreamingTransport

    public func connect(to url: URL, headers: [String: String]) async throws {
        var request = URLRequest(url: url)
        for (key, value) in headers {
            request.setValue(value, forHTTPHeaderField: key)
        }
        let wsTask = session.webSocketTask(with: request)
        self.task = wsTask
        wsTask.resume()
        // URLSessionWebSocketTask has no explicit "connected" callback.
        // The first receive() call will confirm the connection is live.
    }

    public func send(_ data: Data) async throws {
        let task = try requireTask()
        try await task.send(.data(data))
    }

    public func send(_ text: String) async throws {
        let task = try requireTask()
        try await task.send(.string(text))
    }

    public func receive() async throws -> WebSocketMessage {
        let task = try requireTask()
        let message = try await task.receive()
        switch message {
        case .data(let d):
            return .data(d)
        case .string(let s):
            return .string(s)
        @unknown default:
            return .data(Data())
        }
    }

    public func disconnect() {
        task?.cancel(with: .goingAway, reason: nil)
        task = nil
    }

    // MARK: Private

    private func requireTask() throws -> URLSessionWebSocketTask {
        guard let task else { throw ASRTransportError.notConnected }
        return task
    }
}

// MARK: - Errors

public enum ASRTransportError: Error, Sendable, Equatable {
    case notConnected
}
