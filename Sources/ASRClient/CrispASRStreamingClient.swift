import Foundation
import Core

// MARK: - Client Protocol

/// A streaming ASR client that emits typed events over an `AsyncThrowingStream`.
///
/// Lifecycle:
/// 1. Call `startStream()` to get the event stream.
/// 2. Feed audio via `sendAudio(_:)` as PCM chunks arrive.
/// 3. Iterate the stream to receive `.partial`, `.final`, `.silence`, and `.connectionState` events.
/// 4. Call `stopStream()` or cancel the stream's `Task` to tear down.
public protocol ASRStreamingEventClient: Sendable {
    /// Begin a streaming session. Returns immediately; events arrive on the stream.
    /// The stream terminates when `stopStream()` is called, the consumer cancels,
    /// or a transport error occurs.
    func startStream() -> AsyncThrowingStream<ASRStreamingEvent, Error>

    /// Send raw audio bytes to the ASR server.
    /// Expected format: 16-bit signed little-endian PCM, 16 kHz, mono.
    func sendAudio(_ data: Data) async throws

    /// Gracefully close the streaming session.
    func stopStream() async
}

// MARK: - CrispASR Streaming Client

/// Consumes a CrispASR JSON-Lines WebSocket stream and re-emits typed
/// `ASRStreamingEvent` values.
///
/// Handles two real-world buffer shapes:
/// - **Split buffers** — one JSON line arrives across multiple WebSocket text frames.
///   The client accumulates fragments until a `\n` delimiter completes the line.
/// - **Batched buffers** — multiple JSON lines arrive in a single text frame.
///   The client splits on `\n` and decodes each line independently.
public final class CrispASRStreamingClient: ASRStreamingEventClient {

    private let transport: ASRStreamingTransport
    private let serverURL: URL
    private let headers: [String: String]

    public init(transport: ASRStreamingTransport, serverURL: URL, headers: [String: String] = [:]) {
        self.transport = transport
        self.serverURL = serverURL
        self.headers = headers
    }

    // MARK: ASRStreamingEventClient

    public func startStream() -> AsyncThrowingStream<ASRStreamingEvent, Error> {
        let transport = self.transport
        let serverURL = self.serverURL
        let headers = self.headers

        return AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    // --- connection handshake ---
                    continuation.yield(.connectionState(.connecting))
                    try await transport.connect(to: serverURL, headers: headers)
                    continuation.yield(.connectionState(.connected))

                    // --- receive loop ---
                    var lineBuffer = ""

                    while !Task.isCancelled {
                        let message: WebSocketMessage
                        do {
                            message = try await transport.receive()
                        } catch {
                            // Transport-level error (connection dropped, cancelled, etc.)
                            Self.flushBuffer(&lineBuffer, into: continuation)
                            if error is CancellationError {
                                continuation.finish()
                            } else {
                                continuation.yield(.connectionState(.failed(error)))
                                continuation.finish(throwing: error)
                            }
                            return
                        }

                        guard case .string(let text) = message else {
                            // Binary frames are not part of the JSON-Lines protocol;
                            // ignore them (audio goes the other direction).
                            continue
                        }

                        let lines = Self.extractLines(from: text, buffer: &lineBuffer)
                        for line in lines {
                            do {
                                if let event = try CrispASRStreamingParser.parseLine(line) {
                                    continuation.yield(event)
                                }
                                // nil return = empty/whitespace-only line, skip silently
                            } catch {
                                // Surface parser errors to the stream consumer
                                continuation.yield(.connectionState(.failed(error)))
                            }
                        }
                    }

                    // Task cancelled without error — clean shutdown
                    Self.flushBuffer(&lineBuffer, into: continuation)
                    continuation.finish()
                } catch is CancellationError {
                    continuation.finish()
                } catch {
                    // connect() threw
                    continuation.yield(.connectionState(.failed(error)))
                    continuation.finish(throwing: error)
                }
            }

            // When the consumer cancels the stream, tear down the transport.
            continuation.onTermination = { @Sendable _ in
                task.cancel()
                Task { await transport.disconnect() }
            }
        }
    }

    public func sendAudio(_ data: Data) async throws {
        try await transport.send(data)
    }

    public func stopStream() async {
        await transport.disconnect()
    }

    // MARK: - JSON-Lines Buffer Management

    /// Append `text` to `buffer`, then extract and return every complete line
    /// (terminated by `\n`). Incomplete trailing content stays in `buffer`.
    ///
    /// This single method handles both split and batched scenarios:
    /// - Split: `"hel"` then `lo\n"` → first call returns `[]`, second returns `["hello"]`
    /// - Batched: `"a\nb\n"` → returns `["a", "b"]` in one call
    /// - Mixed: `"a\nb"` then `"\nc\n"` → first returns `["a"]`, second returns `["b", "c"]`
    static func extractLines(from text: String, buffer: inout String) -> [String] {
        buffer.append(text)

        var lines: [String] = []
        while let newlineIndex = buffer.firstIndex(of: "\n") {
            let line = String(buffer[buffer.startIndex..<newlineIndex])
            buffer = String(buffer[buffer.index(after: newlineIndex)...])
            if !line.isEmpty {
                lines.append(line)
            }
        }
        return lines
    }

    /// Flush any remaining non-whitespace content in `buffer` as a final line.
    /// Called on stream end to avoid losing the last message if the server
    /// omits a trailing newline.
    private static func flushBuffer(
        _ buffer: inout String,
        into continuation: AsyncThrowingStream<ASRStreamingEvent, Error>.Continuation
    ) {
        let remaining = buffer.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !remaining.isEmpty else {
            buffer = ""
            return
        }
        do {
            if let event = try CrispASRStreamingParser.parseLine(remaining) {
                continuation.yield(event)
            }
        } catch {
            continuation.yield(.connectionState(.failed(error)))
        }
        buffer = ""
    }
}
