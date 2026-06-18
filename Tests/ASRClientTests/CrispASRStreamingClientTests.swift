import Testing
import Foundation
import os
import Core
import ASRClient

// MARK: - Mock Transport

/// A controllable `ASRStreamingTransport` backed by an `AsyncStream`.
/// Call `feed(_:)` to enqueue messages; `receive()` delivers them in order.
/// After the queue drains, `receive()` throws `ASRTransportError.notConnected`.
final class MockWebSocketTransport: ASRStreamingTransport, Sendable {

    private let continuation: AsyncStream<WebSocketMessage>.Continuation
    let stream: AsyncStream<WebSocketMessage>

    private let _sentData = OSAllocatedUnfairLock<[Data]>(initialState: [])
    private let _sentText = OSAllocatedUnfairLock<[String]>(initialState: [])
    private let _disconnected = OSAllocatedUnfairLock<Bool>(initialState: false)
    private let _connectedHeaders = OSAllocatedUnfairLock<[String: String]>(initialState: [:])
    private let _connectedURL = OSAllocatedUnfairLock<URL?>(initialState: nil)

    var sentData: [Data] { _sentData.withLock { $0 } }
    var sentText: [String] { _sentText.withLock { $0 } }
    var disconnected: Bool { _disconnected.withLock { $0 } }
    var connectedHeaders: [String: String] { _connectedHeaders.withLock { $0 } }
    var connectedURL: URL? { _connectedURL.withLock { $0 } }

    init() {
        let (stream, continuation) = AsyncStream<WebSocketMessage>.makeStream()
        self.stream = stream
        self.continuation = continuation
    }

    func feed(_ message: WebSocketMessage) {
        continuation.yield(message)
    }

    func feedString(_ text: String) {
        continuation.yield(.string(text))
    }

    func feedData(_ data: Data) {
        continuation.yield(.data(data))
    }

    func finish() {
        continuation.finish()
    }

    // MARK: ASRStreamingTransport

    func connect(to url: URL, headers: [String: String]) async throws {
        _connectedURL.withLock { $0 = url }
        _connectedHeaders.withLock { $0 = headers }
    }

    func send(_ data: Data) async throws {
        _sentData.withLock { $0.append(data) }
    }

    func send(_ text: String) async throws {
        _sentText.withLock { $0.append(text) }
    }

    func receive() async throws -> WebSocketMessage {
        var iterator = stream.makeAsyncIterator()
        guard let message = await iterator.next() else {
            throw ASRTransportError.notConnected
        }
        return message
    }

    func disconnect() async {
        _disconnected.withLock { $0 = true }
        continuation.finish()
    }
}

// MARK: - Parser Tests (CrispASR real wire format → ASRStreamingEvent)

/// Exact upstream sample from CrispASR docs.
@Test func parserDecodesRealPartialUtterance() throws {
    let json = """
    {"type":"partial","utterance_id":1,"text":"is that they can be tuned","t0":10.20,"t1":13.20}
    """
    let event = try CrispASRStreamingParser.parseLine(json)
    guard let event, case .partial(let utt) = event else {
        Issue.record("Expected .partial, got \(String(describing: event))")
        return
    }
    #expect(utt.utteranceId == "1")
    #expect(utt.text == "is that they can be tuned")
    #expect(utt.startMs == 10200)
    #expect(utt.endMs == 13200)
}

/// Exact upstream sample from CrispASR docs.
@Test func parserDecodesRealFinalUtterance() throws {
    let json = """
    {"type":"final","utterance_id":1,"text":"is that they can be tuned and adjusted.","t0":10.20,"t1":17.80}
    """
    let event = try CrispASRStreamingParser.parseLine(json)
    guard let event, case .final(let utt) = event else {
        Issue.record("Expected .final, got \(String(describing: event))")
        return
    }
    #expect(utt.utteranceId == "1")
    #expect(utt.text == "is that they can be tuned and adjusted.")
    #expect(utt.startMs == 10200)
    #expect(utt.endMs == 17800)
}

/// Exact upstream silence sample from CrispASR docs.
@Test func parserDecodesRealSilence() throws {
    let json = """
    {"type":"silence","t":18.60}
    """
    let event = try CrispASRStreamingParser.parseLine(json)
    guard let event, case .silence(let timestampMs) = event else {
        Issue.record("Expected .silence, got \(String(describing: event))")
        return
    }
    #expect(timestampMs == 18600)
}

@Test func parserDecodesPartialWithOptionalFields() throws {
    let json = """
    {"type":"partial","utterance_id":5,"text":"hello","t0":0.0,"t1":0.5,"speaker_id":"spk_0","confidence":0.85,"language":"en"}
    """
    let event = try CrispASRStreamingParser.parseLine(json)
    guard let event, case .partial(let utt) = event else {
        Issue.record("Expected .partial, got \(String(describing: event))")
        return
    }
    #expect(utt.utteranceId == "5")
    #expect(utt.text == "hello")
    #expect(utt.startMs == 0)
    #expect(utt.endMs == 500)
    #expect(utt.speakerId == "spk_0")
    #expect(utt.confidence == 0.85)
    #expect(utt.language == "en")
}

@Test func parserDecodesFinalWithMinimalFields() throws {
    let json = """
    {"type":"final","utterance_id":0,"text":"hello world","t0":0.0,"t1":1.2}
    """
    let event = try CrispASRStreamingParser.parseLine(json)
    guard let event, case .final(let utt) = event else {
        Issue.record("Expected .final, got \(String(describing: event))")
        return
    }
    #expect(utt.utteranceId == "0")
    #expect(utt.text == "hello world")
    #expect(utt.startMs == 0)
    #expect(utt.endMs == 1200)
    #expect(utt.speakerId == nil)
    #expect(utt.confidence == nil)
}

@Test func parserDecodesConnectionStateEvents() throws {
    let connected = """
    {"type":"connectionState","state":"connected"}
    """
    let ev1 = try CrispASRStreamingParser.parseLine(connected)
    guard let ev1, case .connectionState(.connected) = ev1 else {
        Issue.record("Expected .connectionState(.connected), got \(String(describing: ev1))")
        return
    }

    let failed = """
    {"type":"connectionState","state":"failed","error":"server timeout"}
    """
    let ev2 = try CrispASRStreamingParser.parseLine(failed)
    guard let ev2, case .connectionState(.failed(let err)) = ev2,
          let connErr = err as? StreamingConnectionError else {
        Issue.record("Expected .connectionState(.failed), got \(String(describing: ev2))")
        return
    }
    #expect(connErr.message == "server timeout")
}

@Test func parserReturnsNilForEmptyLines() throws {
    #expect(try CrispASRStreamingParser.parseLine("") == nil)
    #expect(try CrispASRStreamingParser.parseLine("   ") == nil)
    #expect(try CrispASRStreamingParser.parseLine("\n") == nil)
}

@Test func parserThrowsOnMalformedJSON() {
    #expect(throws: CrispASRParserError.self) {
        try CrispASRStreamingParser.parseLine("NOT VALID JSON")
    }
}

@Test func parserThrowsOnUnknownEventType() {
    #expect(throws: CrispASRParserError.self) {
        try CrispASRStreamingParser.parseLine(#"{"type":"heartbeat","ts":123}"#)
    }
}

@Test func parserThrowsOnMissingUtteranceId() {
    #expect(throws: CrispASRParserError.self) {
        try CrispASRStreamingParser.parseLine(#"{"type":"partial","text":"hi","t0":0,"t1":1}"#)
    }
}

@Test func parserThrowsOnMissingText() {
    #expect(throws: CrispASRParserError.self) {
        try CrispASRStreamingParser.parseLine(#"{"type":"final","utterance_id":1,"t0":0,"t1":1}"#)
    }
}

@Test func parserThrowsOnMissingT0() {
    #expect(throws: CrispASRParserError.self) {
        try CrispASRStreamingParser.parseLine(#"{"type":"partial","utterance_id":1,"text":"hi","t1":1}"#)
    }
}

@Test func parserThrowsOnMissingSilenceTimestamp() {
    #expect(throws: CrispASRParserError.self) {
        try CrispASRStreamingParser.parseLine(#"{"type":"silence"}"#)
    }
}

// MARK: - Millisecond Rounding Tests

@Test func parserRoundsT0T1Correctly() throws {
    // 10.205 → 10205 ms (banker's rounding should round to 10205)
    let json = #"{"type":"partial","utterance_id":1,"text":"x","t0":10.205,"t1":10.206}"#
    let event = try CrispASRStreamingParser.parseLine(json)
    guard let event, case .partial(let utt) = event else {
        Issue.record("Expected .partial")
        return
    }
    #expect(utt.startMs == 10205)
    #expect(utt.endMs == 10206)
}

@Test func parserHandlesZeroTimestamps() throws {
    let json = #"{"type":"partial","utterance_id":0,"text":"start","t0":0.0,"t1":0.0}"#
    let event = try CrispASRStreamingParser.parseLine(json)
    guard let event, case .partial(let utt) = event else {
        Issue.record("Expected .partial")
        return
    }
    #expect(utt.startMs == 0)
    #expect(utt.endMs == 0)
}

// MARK: - Fragmented JSON Stream Tests

/// Simulates buffering partial JSON across multiple `receive()` calls,
/// then decoding once a full line is available.
@Test func parserHandlesFragmentedJsonLines() throws {
    // Fragment 1: incomplete JSON (no closing brace)
    let fragment1 = #"{"type":"partial","utterance_id":1,"text":"hel"#
    // Fragment 2: rest of the line + newline terminator
    let fragment2 = #"lo","t0":0.0,"t1":0.3}"#

    var buffer = ""
    buffer += fragment1
    #expect(!buffer.contains("\n"))

    buffer += fragment2 + "\n"
    let lines = buffer.split(separator: "\n", omittingEmptySubsequences: true)
    #expect(lines.count == 1)

    let event = try CrispASRStreamingParser.parseLine(String(lines[0]))
    guard let event, case .partial(let utt) = event else {
        Issue.record("Expected .partial from fragmented input, got \(String(describing: event))")
        return
    }
    #expect(utt.text == "hello")
    #expect(utt.endMs == 300)
}

// MARK: - Batched JSON Frames Tests

/// Validates that multiple JSON-Lines in a single WebSocket text message
/// are correctly split and each decoded independently.
@Test func parserHandlesMultipleEventsInSingleMessage() throws {
    let batched = """
    {"type":"partial","utterance_id":1,"text":"hi","t0":0.0,"t1":0.3}
    {"type":"partial","utterance_id":1,"text":"hi there","t0":0.0,"t1":0.6}
    {"type":"final","utterance_id":1,"text":"hi there.","t0":0.0,"t1":0.9}
    """

    let lines = batched.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
    #expect(lines.count == 3)

    let events = try lines.map { try CrispASRStreamingParser.parseLine($0) }

    guard let p1 = events[0], case .partial(let utt1) = p1,
          let p2 = events[1], case .partial(let utt2) = p2,
          let f1 = events[2], case .final(let utt3) = f1 else {
        Issue.record("Unexpected event types in batch")
        return
    }

    #expect(utt1.text == "hi")
    #expect(utt2.text == "hi there")
    #expect(utt3.text == "hi there.")
}

/// Silence heartbeats mixed into a batch with recognition events.
@Test func parserHandlesMixedEventTypesInBatch() throws {
    let batched = """
    {"type":"partial","utterance_id":1,"text":"one","t0":0.0,"t1":0.3}
    {"type":"silence","t":1.5}
    {"type":"final","utterance_id":1,"text":"one two","t0":0.0,"t1":0.8}
    """

    let lines = batched.split(separator: "\n", omittingEmptySubsequences: true).map(String.init)
    let events = try lines.map { try CrispASRStreamingParser.parseLine($0) }

    guard case .partial? = events[0],
          let silenceEvent = events[1], case .silence(let tsMs) = silenceEvent,
          case .final? = events[2] else {
        Issue.record("Unexpected event types: \(events.map { String(describing: $0) })")
        return
    }
    #expect(tsMs == 1500)
}

// MARK: - Connection State via Mock Transport

/// Feed connection-state events through the mock transport
/// and verify they round-trip through the event stream.
@Test func mockTransportDeliversConnectionStateEvents() async throws {
    let transport = MockWebSocketTransport()

    transport.feedString("""
    {"type":"connectionState","state":"connecting"}
    """)
    transport.feedString("""
    {"type":"connectionState","state":"connected"}
    """)

    let msg1 = try await transport.receive()
    let msg2 = try await transport.receive()

    if case .string(let s1) = msg1 {
        let ev1 = try CrispASRStreamingParser.parseLine(s1)
        guard let ev1, case .connectionState(.connecting) = ev1 else {
            Issue.record("Expected .connecting, got \(String(describing: ev1))")
            return
        }
    } else {
        Issue.record("Expected .string message")
    }

    if case .string(let s2) = msg2 {
        let ev2 = try CrispASRStreamingParser.parseLine(s2)
        guard let ev2, case .connectionState(.connected) = ev2 else {
            Issue.record("Expected .connected, got \(String(describing: ev2))")
            return
        }
    } else {
        Issue.record("Expected .string message")
    }
}

/// Error state from the server, streamed through mock transport.
@Test func mockTransportDeliversErrorState() async throws {
    let transport = MockWebSocketTransport()

    transport.feedString("""
    {"type":"connectionState","state":"failed","error":"model not loaded"}
    """)

    let msg = try await transport.receive()
    guard case .string(let s) = msg else {
        Issue.record("Expected .string")
        return
    }

    let event = try CrispASRStreamingParser.parseLine(s)
    guard let event, case .connectionState(.failed(let err)) = event,
          let connErr = err as? StreamingConnectionError else {
        Issue.record("Expected .connectionState(.failed), got \(String(describing: event))")
        return
    }
    #expect(connErr.message == "model not loaded")
}

// MARK: - Full Streaming Flow via Mock Transport

/// End-to-end: connect → partials → final → silence → disconnect.
/// Uses real CrispASR wire format throughout.
@Test func mockTransportFullStreamingSession() async throws {
    let transport = MockWebSocketTransport()

    let messages = [
        """
        {"type":"connectionState","state":"connected"}
        """,
        """
        {"type":"partial","utterance_id":1,"text":"xin","t0":0.1,"t1":0.4,"confidence":0.7}
        """,
        """
        {"type":"partial","utterance_id":1,"text":"xin chào","t0":0.1,"t1":0.8,"confidence":0.82}
        """,
        """
        {"type":"silence","t":2.0}
        """,
        """
        {"type":"final","utterance_id":1,"text":"xin chào","t0":0.1,"t1":0.8,"confidence":0.9,"language":"vi"}
        """,
    ]

    for msg in messages {
        transport.feedString(msg)
    }
    transport.finish()

    var events: [ASRStreamingEvent] = []

    while let msg = try? await transport.receive() {
        if case .string(let s) = msg {
            if let ev = try CrispASRStreamingParser.parseLine(s) {
                events.append(ev)
            }
        }
    }

    #expect(events.count == 5)

    guard case .connectionState(.connected) = events[0] else {
        Issue.record("events[0] should be .connectionState(.connected)")
        return
    }
    guard case .partial(let p1) = events[1] else {
        Issue.record("events[1] should be .partial")
        return
    }
    #expect(p1.text == "xin")
    #expect(p1.startMs == 100)
    #expect(p1.endMs == 400)
    #expect(p1.confidence == 0.7)

    guard case .partial(let p2) = events[2] else {
        Issue.record("events[2] should be .partial")
        return
    }
    #expect(p2.text == "xin chào")
    #expect(p2.confidence == 0.82)

    guard case .silence(let tsMs) = events[3] else {
        Issue.record("events[3] should be .silence")
        return
    }
    #expect(tsMs == 2000)

    guard case .final(let fin) = events[4] else {
        Issue.record("events[4] should be .final")
        return
    }
    #expect(fin.text == "xin chào")
    #expect(fin.language == "vi")
    #expect(fin.confidence == 0.9)
}

// MARK: - Mock Transport Infrastructure Tests

@Test func mockTransportQueuesAndDeliversInOrder() async throws {
    let transport = MockWebSocketTransport()

    transport.feed(.string("first"))
    transport.feed(.string("second"))
    transport.feed(.data(Data([0xDE, 0xAD])))

    let m1 = try await transport.receive()
    let m2 = try await transport.receive()
    let m3 = try await transport.receive()

    guard case .string(let s1) = m1, case .string(let s2) = m2, case .data(let d3) = m3 else {
        Issue.record("Message type mismatch")
        return
    }
    #expect(s1 == "first")
    #expect(s2 == "second")
    #expect(d3 == Data([0xDE, 0xAD]))
}

@Test func mockTransportRecordsSentData() async throws {
    let transport = MockWebSocketTransport()

    try await transport.send(Data([0x01, 0x02]))
    try await transport.send(Data([0x03]))
    try await transport.send("hello")

    #expect(transport.sentData.count == 2)
    #expect(transport.sentData[0] == Data([0x01, 0x02]))
    #expect(transport.sentText == ["hello"])
}

@Test func mockTransportDisconnectSetsFlag() async {
    let transport = MockWebSocketTransport()
    #expect(transport.disconnected == false)
    await transport.disconnect()
    #expect(transport.disconnected == true)
}

@Test func mockTransportThrowsAfterStreamEnds() async {
    let transport = MockWebSocketTransport()
    transport.finish()

    do {
        _ = try await transport.receive()
        Issue.record("Expected ASRTransportError.notConnected")
    } catch let error as ASRTransportError {
        #expect(error == .notConnected)
    } catch {
        Issue.record("Unexpected error type: \(error)")
    }
}

// MARK: - Auth Headers Tests

@Test func transportRecordsConnectedHeaders() async throws {
    let transport = MockWebSocketTransport()
    let url = URL(string: "ws://localhost:8080")!
    let headers = ["Authorization": "Bearer test-token-123"]

    try await transport.connect(to: url, headers: headers)

    #expect(transport.connectedURL == url)
    #expect(transport.connectedHeaders == headers)
}

@Test func emptyAuthSendsNoAuthorizationHeader() async throws {
    let transport = MockWebSocketTransport()
    let url = URL(string: "ws://localhost:8080")!

    try await transport.connect(to: url, headers: [:])

    #expect(transport.connectedHeaders.isEmpty)
    #expect(transport.connectedHeaders["Authorization"] == nil)
}

@Test func nonEmptyAuthSendsBearerHeader() async throws {
    let transport = MockWebSocketTransport()
    let url = URL(string: "ws://localhost:8080")!
    let headers = ["Authorization": "Bearer my-secret-token"]

    try await transport.connect(to: url, headers: headers)

    #expect(transport.connectedHeaders["Authorization"] == "Bearer my-secret-token")
}

// MARK: - AudioStreamNormalizer Tests

@Test func normalizerEmptyInputReturnsEmptyData() {
    let result = AudioStreamNormalizer.normalize(samples: [], sampleRate: 16_000)
    #expect(result.isEmpty)
}

@Test func normalizerInvalidSampleRateReturnsEmptyData() {
    let result = AudioStreamNormalizer.normalize(samples: [0.5], sampleRate: 0)
    #expect(result.isEmpty)
}

@Test func normalizerSilenceProducesZeros() {
    let silence = [Float](repeating: 0.0, count: 16)
    let data = AudioStreamNormalizer.normalize(samples: silence, sampleRate: 16_000)
    #expect(data.count == 32)
    for byte in data {
        #expect(byte == 0)
    }
}

@Test func normalizerFullScalePositiveMapsToMaxInt16() {
    let samples: [Float] = [1.0]
    let data = AudioStreamNormalizer.normalize(samples: samples, sampleRate: 16_000)
    #expect(data.count == 2)

    let value = data.withUnsafeBytes { $0.load(as: Int16.self) }
    #expect(value == 32767)
}

@Test func normalizerFullScaleNegativeMapsToMinInt16() {
    let samples: [Float] = [-1.0]
    let data = AudioStreamNormalizer.normalize(samples: samples, sampleRate: 16_000)
    #expect(data.count == 2)

    let value = data.withUnsafeBytes { $0.load(as: Int16.self) }
    #expect(value == -32768)
}

@Test func normalizerSameSampleRatePassesThrough() {
    let samples = stride(from: -1.0, through: 1.0, by: 0.25).map { Float($0) }
    let data = AudioStreamNormalizer.normalize(samples: samples, sampleRate: 16_000)
    #expect(data.count == 18)
}

@Test func normalizerResamples48kHzTo16kHz() {
    let samples = [Float](repeating: 0.5, count: 48_000)
    let data = AudioStreamNormalizer.normalize(samples: samples, sampleRate: 48_000)
    #expect(data.count == 32_000)
}

@Test func normalizerStereoDownmixToMono() {
    let stereo: [Float] = [1.0, -1.0, 1.0, -1.0]
    let data = AudioStreamNormalizer.normalize(
        samples: stereo, sampleRate: 16_000, channelCount: 2
    )
    #expect(data.count == 4)
    for byte in data {
        #expect(byte == 0)
    }
}

@Test func normalizerStereoAveragingCorrectness() {
    let stereo: [Float] = [0.5, 0.5]
    let data = AudioStreamNormalizer.normalize(
        samples: stereo, sampleRate: 16_000, channelCount: 2
    )
    #expect(data.count == 2)

    let value = data.withUnsafeBytes { $0.load(as: Int16.self) }
    #expect(value == 16383)
}

@Test func normalizerByteCountIsTwiceSampleCount() {
    for rate in [8_000.0, 16_000.0, 22_050.0, 44_100.0, 48_000.0] {
        let count = 100
        let samples = [Float](repeating: 0.1, count: count)
        let data = AudioStreamNormalizer.normalize(samples: samples, sampleRate: rate)

        let expectedResampled = rate == AudioStreamNormalizer.targetSampleRate
            ? count
            : max(1, Int((Double(count) * (AudioStreamNormalizer.targetSampleRate / rate)).rounded(.toNearestOrAwayFromZero)))
        #expect(data.count == expectedResampled * 2,
                "sampleRate=\(rate): expected \(expectedResampled * 2) bytes, got \(data.count)")
    }
}

@Test func normalizerClampsOutOfBoundSamples() {
    let samples: [Float] = [2.0, -2.0]
    let data = AudioStreamNormalizer.normalize(samples: samples, sampleRate: 16_000)
    #expect(data.count == 4)

    let values = data.withUnsafeBytes {
        Array($0.bindMemory(to: Int16.self))
    }
    #expect(values[0] == 32767)
    #expect(values[1] == -32768)
}

// MARK: - Event Equatable Tests

@Test func streamingEventEquatable() {
    let utt1 = StreamingUtterance(
        utteranceId: "1", text: "hello", startMs: 0, endMs: 500
    )
    let utt2 = StreamingUtterance(
        utteranceId: "1", text: "hello", startMs: 0, endMs: 500
    )
    let utt3 = StreamingUtterance(
        utteranceId: "1", text: "different", startMs: 0, endMs: 500
    )

    #expect(ASRStreamingEvent.partial(utt1) == ASRStreamingEvent.partial(utt2))
    #expect(ASRStreamingEvent.partial(utt1) != ASRStreamingEvent.partial(utt3))
    #expect(ASRStreamingEvent.partial(utt1) != ASRStreamingEvent.final(utt1))
    #expect(ASRStreamingEvent.silence(timestampMs: 1000) == ASRStreamingEvent.silence(timestampMs: 1000))
    #expect(ASRStreamingEvent.silence(timestampMs: 1000) != ASRStreamingEvent.silence(timestampMs: 2000))
}

// MARK: - End-to-End: CrispASRStreamingClient Pipeline

/// Helper: drain a client's event stream, returning all emitted events.
private func drainClient(
    _ client: CrispASRStreamingClient
) async -> [ASRStreamingEvent] {
    let stream = client.startStream()
    var events: [ASRStreamingEvent] = []
    do {
        for try await event in stream {
            events.append(event)
        }
    } catch {
        // Stream terminated — expected when mock queue drains.
    }
    return events
}

/// Fragmented JSON across two frames is correctly buffered and decoded
/// by the client's receive loop using the real CrispASR wire format.
@Test func clientPipelineHandlesFragmentedJSON() async {
    let transport = MockWebSocketTransport()
    // Frame 1: partial JSON, no newline.
    transport.feed(.string(#"{"type":"partial","utterance_id":1,"text":"hel"#))
    // Frame 2: rest + newline.
    transport.feed(.string(#"lo","t0":0.0,"t1":0.3}"# + "\n"))
    transport.finish()

    let client = CrispASRStreamingClient(
        transport: transport,
        serverURL: URL(string: "ws://localhost:8080")!
    )

    let events = await drainClient(client)

    let partials: [StreamingUtterance] = events.compactMap {
        if case .partial(let u) = $0 { return u }
        return nil
    }

    #expect(partials.count == 1)
    #expect(partials[0].text == "hello")
    #expect(partials[0].endMs == 300)
}

/// Fragmented JSON across three frames.
@Test func clientPipelineHandlesTripleFragment() async {
    let transport = MockWebSocketTransport()
    transport.feed(.string(#"{"type":"fi"#))
    transport.feed(.string(#"nal","utterance_id":1,"text":"ab"#))
    transport.feed(.string(#"c","t0":0.0,"t1":1.0}"# + "\n"))
    transport.finish()

    let client = CrispASRStreamingClient(
        transport: transport,
        serverURL: URL(string: "ws://localhost:8080")!
    )

    let events = await drainClient(client)

    let finals: [StreamingUtterance] = events.compactMap {
        if case .final(let u) = $0 { return u }
        return nil
    }

    #expect(finals.count == 1)
    #expect(finals[0].text == "abc")
    #expect(finals[0].endMs == 1000)
}

/// Batched JSON (multiple lines in one frame) through the client pipeline.
@Test func clientPipelineHandlesBatchedEvents() async {
    let transport = MockWebSocketTransport()
    let batch =
        #"{"type":"partial","utterance_id":1,"text":"a","t0":0.0,"t1":0.1}"# + "\n" +
        #"{"type":"partial","utterance_id":1,"text":"ab","t0":0.0,"t1":0.2}"# + "\n" +
        #"{"type":"final","utterance_id":1,"text":"abc","t0":0.0,"t1":0.3,"speaker_id":"spk_2"}"# + "\n"
    transport.feed(.string(batch))
    transport.finish()

    let client = CrispASRStreamingClient(
        transport: transport,
        serverURL: URL(string: "ws://localhost:8080")!
    )

    let events = await drainClient(client)

    let partials: [StreamingUtterance] = events.compactMap {
        if case .partial(let u) = $0 { return u }
        return nil
    }
    let finals: [StreamingUtterance] = events.compactMap {
        if case .final(let u) = $0 { return u }
        return nil
    }

    #expect(partials.count == 2)
    #expect(partials[0].text == "a")
    #expect(partials[1].text == "ab")
    #expect(finals.count == 1)
    #expect(finals[0].text == "abc")
    #expect(finals[0].speakerId == "spk_2")
}

/// Silence heartbeats flow through the client pipeline correctly.
@Test func clientPipelineHandlesSilenceHeartbeat() async {
    let transport = MockWebSocketTransport()
    transport.feed(.string(#"{"type":"silence","t":5.0}"# + "\n"))
    transport.finish()

    let client = CrispASRStreamingClient(
        transport: transport,
        serverURL: URL(string: "ws://localhost:8080")!
    )

    let events = await drainClient(client)

    let silences: [Int] = events.compactMap {
        if case .silence(let ms) = $0 { return ms }
        return nil
    }

    #expect(silences.count == 1)
    #expect(silences[0] == 5000)
}

/// Error state events from the server are emitted through the client pipeline.
@Test func clientPipelineHandlesConnectionStateEvents() async {
    let transport = MockWebSocketTransport()
    transport.feed(.string(#"{"type":"connectionState","state":"connected"}"# + "\n"))
    transport.feed(.string(#"{"type":"connectionState","state":"failed","error":"overloaded"}"# + "\n"))
    transport.finish()

    let client = CrispASRStreamingClient(
        transport: transport,
        serverURL: URL(string: "ws://localhost:8080")!
    )

    let events = await drainClient(client)

    let states: [ASRStreamingConnectionState] = events.compactMap {
        if case .connectionState(let s) = $0 { return s }
        return nil
    }

    // Lifecycle adds .connecting and .connected, then server sends .connected and .failed
    #expect(states.contains(.connected))
    let hasFailedWithMessage = states.contains { state in
        if case .failed(let err) = state,
           let connErr = err as? StreamingConnectionError,
           connErr.message == "overloaded" {
            return true
        }
        return false
    }
    #expect(hasFailedWithMessage)
}

/// Full mixed pipeline: fragments + batches + silence, end-to-end with real wire format.
@Test func clientPipelineFullMixedSession() async {
    let transport = MockWebSocketTransport()
    // Frame 1: fragmented partial.
    transport.feed(.string(#"{"type":"partial","utterance_id":1,"text":"xin "#))
    // Frame 2: complete the partial + newline + batched final + silence.
    transport.feed(.string(
        #"chào","t0":0.0,"t1":0.4}"# + "\n" +
        #"{"type":"final","utterance_id":1,"text":"xin chào","t0":0.0,"t1":0.5,"language":"vi"}"# + "\n" +
        #"{"type":"silence","t":2.0}"# + "\n"
    ))
    transport.finish()

    let client = CrispASRStreamingClient(
        transport: transport,
        serverURL: URL(string: "ws://localhost:8080")!
    )

    let events = await drainClient(client)

    let partials: [StreamingUtterance] = events.compactMap {
        if case .partial(let u) = $0 { return u }
        return nil
    }
    let finals: [StreamingUtterance] = events.compactMap {
        if case .final(let u) = $0 { return u }
        return nil
    }
    let silences: [Int] = events.compactMap {
        if case .silence(let ms) = $0 { return ms }
        return nil
    }

    #expect(partials.count == 1)
    #expect(partials[0].text == "xin chào")
    #expect(finals.count == 1)
    #expect(finals[0].text == "xin chào")
    #expect(finals[0].language == "vi")
    #expect(silences.count == 1)
    #expect(silences[0] == 2000)
}

/// Malformed JSON in the stream surfaces as connectionState(.failed); valid events still arrive.
@Test func clientPipelineDropsMalformedLines() async {
    let transport = MockWebSocketTransport()
    transport.feed(.string(
        "NOT VALID JSON\n" +
        #"{"type":"partial","utterance_id":1,"text":"ok","t0":0.0,"t1":0.1}"# + "\n"
    ))
    transport.finish()

    let client = CrispASRStreamingClient(
        transport: transport,
        serverURL: URL(string: "ws://localhost:8080")!
    )

    let events = await drainClient(client)

    let partials: [StreamingUtterance] = events.compactMap {
        if case .partial(let u) = $0 { return u }
        return nil
    }

    #expect(partials.count == 1)
    #expect(partials[0].text == "ok")
}

/// Client emits .connectionState(.connecting) and .connectionState(.connected)
/// as lifecycle events before processing any JSON-Lines.
@Test func clientEmitsLifecycleConnectionStates() async {
    let transport = MockWebSocketTransport()
    // No JSON-Lines — just finish immediately.
    transport.finish()

    let client = CrispASRStreamingClient(
        transport: transport,
        serverURL: URL(string: "ws://localhost:8080")!
    )

    let events = await drainClient(client)

    #expect(events.count >= 2)
    #expect(events[0] == .connectionState(.connecting))
    #expect(events[1] == .connectionState(.connected))
    // Give the onTermination Task time to call disconnect()
    try? await Task.sleep(nanoseconds: 50_000_000)
    #expect(transport.disconnected)
}

/// Client passes headers through to transport on connect.
@Test func clientPassesHeadersToTransport() async throws {
    let transport = MockWebSocketTransport()
    let url = URL(string: "ws://localhost:8080")!
    let headers = ["Authorization": "Bearer my-token"]

    let client = CrispASRStreamingClient(
        transport: transport,
        serverURL: url,
        headers: headers
    )
    _ = client.startStream()

    // Give the task a moment to call connect
    try await Task.sleep(nanoseconds: 100_000_000)

    #expect(transport.connectedURL == url)
    #expect(transport.connectedHeaders == headers)
}

/// Client with empty headers sends no Authorization header.
@Test func clientWithEmptyHeadersSendsNoAuth() async throws {
    let transport = MockWebSocketTransport()
    let url = URL(string: "ws://localhost:8080")!

    let client = CrispASRStreamingClient(
        transport: transport,
        serverURL: url,
        headers: [:]
    )
    _ = client.startStream()

    try await Task.sleep(nanoseconds: 100_000_000)

    #expect(transport.connectedURL == url)
    #expect(transport.connectedHeaders.isEmpty)
}
