import Foundation
import SQLite3
import Core

struct SessionHistorySummary: Identifiable, Hashable, Sendable {
    let id: UUID
    let title: String
    let date: Date
    let durationSeconds: Double
    let asrModel: String
    let language: String
    let createdAt: Date
    let summaryContent: String
    let transcriptPreview: String
    let segmentCount: Int

    var durationText: String {
        let totalSeconds = max(0, Int(durationSeconds.rounded()))
        let minutes = totalSeconds / 60
        let seconds = totalSeconds % 60

        if minutes == 0 {
            return "\(seconds)s"
        }

        return "\(minutes)m \(seconds)s"
    }
}

struct SessionHistoryDetail: Identifiable, Sendable {
    let session: SessionHistorySummary
    let summary: MeetingSummary?
    let transcript: [TranscriptSegment]

    var id: UUID { session.id }

    var renderedSummary: String {
        if let summary {
            return SessionHistoryFormatting.renderSummary(summary)
        }
        return session.summaryContent
    }

    var transcriptText: String {
        SessionHistoryFormatting.renderTranscript(transcript)
    }
}

struct SessionPersistenceInput: Sendable {
    let id: UUID
    let title: String
    let date: Date
    let durationSeconds: Double
    let asrModel: String
    let language: String
    let transcript: [TranscriptSegment]
    let summary: MeetingSummary
    let renderedSummary: String
}

enum SessionHistoryFormatting {
    static func renderSummary(_ summary: MeetingSummary) -> String {
        var lines: [String] = []
        lines.append("Summary")
        lines.append(summary.summary.isEmpty ? "No summary" : summary.summary)
        lines.append("")

        lines.append("Minutes")
        if summary.minutes.isEmpty {
            lines.append("- None")
        } else {
            for minute in summary.minutes {
                lines.append("- \(minute)")
            }
        }
        lines.append("")

        lines.append("Action Items")
        if summary.actionItems.isEmpty {
            lines.append("- None")
        } else {
            for item in summary.actionItems {
                var line = "- \(item.task)"
                if let owner = item.owner, !owner.isEmpty {
                    line += " (owner: \(owner))"
                }
                if let due = item.dueDateISO, !due.isEmpty {
                    line += " (due: \(due))"
                }
                lines.append(line)
            }
        }
        lines.append("")

        lines.append("Decisions")
        if summary.decisions.isEmpty {
            lines.append("- None")
        } else {
            for decision in summary.decisions {
                lines.append("- \(decision)")
            }
        }

        return lines.joined(separator: "\n")
    }

    static func renderTranscript(_ transcript: [TranscriptSegment]) -> String {
        transcript
            .map { segment in
                let speaker = segment.speakerName ?? segment.speakerId ?? "Speaker"
                let start = String(format: "%.1f", Double(segment.startMs) / 1000)
                let end = String(format: "%.1f", Double(segment.endMs) / 1000)
                return "[\(start)-\(end)] \(speaker): \(segment.text)"
            }
            .joined(separator: "\n")
    }
}

private final class SQLiteConnection {
    let handle: OpaquePointer

    init(handle: OpaquePointer) {
        self.handle = handle
    }

    deinit {
        sqlite3_close(handle)
    }
}

private let sqliteTransient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

actor SessionHistoryStore {
    private let connection: SQLiteConnection
    private let encoder = JSONEncoder()
    private let decoder = JSONDecoder()
    private let iso8601Formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return formatter
    }()

    init(databaseURL: URL? = nil) throws {
        let resolvedURL = try Self.resolveDatabaseURL(customURL: databaseURL)

        var handle: OpaquePointer?
        if sqlite3_open(resolvedURL.path, &handle) != SQLITE_OK || handle == nil {
            let message = handle.flatMap { sqlite3_errmsg($0) }.map { String(cString: $0) } ?? "Unknown SQLite error"
            if let handle {
                sqlite3_close(handle)
            }
            throw CarelessWhisperError.requestFailed("Unable to open history database: \(message)")
        }

        connection = SQLiteConnection(handle: handle!)

        try Self.execute("PRAGMA foreign_keys = ON;", on: connection.handle)
        try Self.execute("PRAGMA journal_mode = WAL;", on: connection.handle)
        try Self.migrateDatabase(connection.handle)
    }

    func saveSession(_ input: SessionPersistenceInput) throws {
        try execute("BEGIN IMMEDIATE TRANSACTION;")

        do {
            try deleteRelatedRows(for: input.id)

            let insertSession = try prepare(
                """
                INSERT INTO sessions (
                    id, title, date, duration, asr_model, language, created_at
                ) VALUES (?, ?, ?, ?, ?, ?, ?);
                """
            )
            defer { sqlite3_finalize(insertSession) }

            try bindText(input.id.uuidString, to: insertSession, at: 1)
            try bindText(input.title, to: insertSession, at: 2)
            try bindText(iso8601Formatter.string(from: input.date), to: insertSession, at: 3)
            sqlite3_bind_double(insertSession, 4, input.durationSeconds)
            try bindText(input.asrModel, to: insertSession, at: 5)
            try bindText(input.language, to: insertSession, at: 6)
            try bindText(iso8601Formatter.string(from: Date()), to: insertSession, at: 7)
            try step(insertSession)

            let insertSegment = try prepare(
                """
                INSERT INTO segments (
                    id, session_id, speaker_id, speaker_name, language, text,
                    start_ms, end_ms, confidence, source, is_silence, order_index
                ) VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?, ?);
                """
            )
            defer { sqlite3_finalize(insertSegment) }

            let insertSearch = try prepare(
                "INSERT INTO segment_search (session_id, text) VALUES (?, ?);"
            )
            defer { sqlite3_finalize(insertSearch) }

            for (index, segment) in input.transcript.enumerated() {
                sqlite3_reset(insertSegment)
                sqlite3_clear_bindings(insertSegment)

                try bindText(segment.id.uuidString, to: insertSegment, at: 1)
                try bindText(input.id.uuidString, to: insertSegment, at: 2)
                try bindOptionalText(segment.speakerId, to: insertSegment, at: 3)
                try bindOptionalText(segment.speakerName, to: insertSegment, at: 4)
                try bindText(segment.language, to: insertSegment, at: 5)
                try bindText(segment.text, to: insertSegment, at: 6)
                sqlite3_bind_int64(insertSegment, 7, Int64(segment.startMs))
                sqlite3_bind_int64(insertSegment, 8, Int64(segment.endMs))
                if let confidence = segment.confidence {
                    sqlite3_bind_double(insertSegment, 9, confidence)
                } else {
                    sqlite3_bind_null(insertSegment, 9)
                }
                try bindText(segment.source.rawValue, to: insertSegment, at: 10)
                sqlite3_bind_int(insertSegment, 11, segment.isSilence ? 1 : 0)
                sqlite3_bind_int(insertSegment, 12, Int32(index))
                try step(insertSegment)

                sqlite3_reset(insertSearch)
                sqlite3_clear_bindings(insertSearch)
                try bindText(input.id.uuidString, to: insertSearch, at: 1)
                try bindText(segment.text, to: insertSearch, at: 2)
                try step(insertSearch)
            }

            let insertSummary = try prepare(
                """
                INSERT INTO summaries (
                    id, session_id, content, format, payload_json, created_at
                ) VALUES (?, ?, ?, ?, ?, ?);
                """
            )
            defer { sqlite3_finalize(insertSummary) }

            let summaryData = try encoder.encode(input.summary)
            let summaryJSON = String(decoding: summaryData, as: UTF8.self)

            try bindText(UUID().uuidString, to: insertSummary, at: 1)
            try bindText(input.id.uuidString, to: insertSummary, at: 2)
            try bindText(input.renderedSummary, to: insertSummary, at: 3)
            try bindText("plain", to: insertSummary, at: 4)
            try bindText(summaryJSON, to: insertSummary, at: 5)
            try bindText(iso8601Formatter.string(from: Date()), to: insertSummary, at: 6)
            try step(insertSummary)

            try execute("COMMIT;")
        } catch {
            try? execute("ROLLBACK;")
            throw error
        }
    }

    func fetchSessions(matching searchQuery: String) throws -> [SessionHistorySummary] {
        let trimmedQuery = searchQuery.trimmingCharacters(in: .whitespacesAndNewlines)
        let sql: String

        if trimmedQuery.isEmpty {
            sql = baseSessionQuery + " ORDER BY s.date DESC, s.created_at DESC;"
        } else if let ftsQuery = makeFTSQuery(from: trimmedQuery), !ftsQuery.isEmpty {
            sql =
                """
                \(baseSessionQuery)
                WHERE s.title LIKE ? ESCAPE '\\'
                   OR EXISTS (
                        SELECT 1
                        FROM summaries
                        WHERE summaries.session_id = s.id
                          AND summaries.content LIKE ? ESCAPE '\\'
                   )
                   OR EXISTS (
                        SELECT 1
                        FROM segment_search
                        WHERE segment_search.session_id = s.id
                          AND segment_search MATCH ?
                   )
                ORDER BY s.date DESC, s.created_at DESC;
                """
        } else {
            sql =
                """
                \(baseSessionQuery)
                WHERE s.title LIKE ? ESCAPE '\\'
                   OR EXISTS (
                        SELECT 1
                        FROM summaries
                        WHERE summaries.session_id = s.id
                          AND summaries.content LIKE ? ESCAPE '\\'
                   )
                ORDER BY s.date DESC, s.created_at DESC;
                """
        }

        let statement = try prepare(sql)
        defer { sqlite3_finalize(statement) }

        if !trimmedQuery.isEmpty {
            let likePattern = "%" + escapeLike(trimmedQuery) + "%"
            try bindText(likePattern, to: statement, at: 1)
            try bindText(likePattern, to: statement, at: 2)
            if let ftsQuery = makeFTSQuery(from: trimmedQuery), !ftsQuery.isEmpty, sqlite3_bind_parameter_count(statement) >= 3 {
                try bindText(ftsQuery, to: statement, at: 3)
            }
        }

        var sessions: [SessionHistorySummary] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let id = uuid(from: statement, index: 0),
                  let title = text(from: statement, index: 1),
                  let sessionDate = date(from: statement, index: 2),
                  let asrModel = text(from: statement, index: 4),
                  let language = text(from: statement, index: 5),
                  let createdAt = self.date(from: statement, index: 6) else {
                continue
            }

            let durationSeconds = sqlite3_column_double(statement, 3)
            let summaryContent = text(from: statement, index: 7) ?? ""
            let transcriptPreview = text(from: statement, index: 8) ?? ""
            let segmentCount = Int(sqlite3_column_int(statement, 9))

            sessions.append(
                SessionHistorySummary(
                    id: id,
                    title: title,
                    date: sessionDate,
                    durationSeconds: durationSeconds,
                    asrModel: asrModel,
                    language: language,
                    createdAt: createdAt,
                    summaryContent: summaryContent,
                    transcriptPreview: transcriptPreview,
                    segmentCount: segmentCount
                )
            )
        }

        return sessions
    }

    func loadSessionDetail(id: UUID) throws -> SessionHistoryDetail? {
        let sessionStatement = try prepare(baseSessionQuery + " WHERE s.id = ? LIMIT 1;")
        defer { sqlite3_finalize(sessionStatement) }
        try bindText(id.uuidString, to: sessionStatement, at: 1)

        guard sqlite3_step(sessionStatement) == SQLITE_ROW,
              let sessionId = uuid(from: sessionStatement, index: 0),
              let title = text(from: sessionStatement, index: 1),
              let sessionDate = date(from: sessionStatement, index: 2),
              let asrModel = text(from: sessionStatement, index: 4),
              let language = text(from: sessionStatement, index: 5),
              let createdAt = self.date(from: sessionStatement, index: 6) else {
            return nil
        }

        let summaryContent = text(from: sessionStatement, index: 7) ?? ""
        let transcriptPreview = text(from: sessionStatement, index: 8) ?? ""
        let segmentCount = Int(sqlite3_column_int(sessionStatement, 9))
        let session = SessionHistorySummary(
            id: sessionId,
            title: title,
            date: sessionDate,
            durationSeconds: sqlite3_column_double(sessionStatement, 3),
            asrModel: asrModel,
            language: language,
            createdAt: createdAt,
            summaryContent: summaryContent,
            transcriptPreview: transcriptPreview,
            segmentCount: segmentCount
        )

        let summary = try loadSummary(for: sessionId)
        let transcript = try loadTranscript(for: sessionId)
        return SessionHistoryDetail(session: session, summary: summary, transcript: transcript)
    }

    func deleteSession(id: UUID) throws {
        try execute("BEGIN IMMEDIATE TRANSACTION;")

        do {
            try deleteRelatedRows(for: id)

            let statement = try prepare("DELETE FROM sessions WHERE id = ?;")
            defer { sqlite3_finalize(statement) }
            try bindText(id.uuidString, to: statement, at: 1)
            try step(statement)

            try execute("COMMIT;")
        } catch {
            try? execute("ROLLBACK;")
            throw error
        }
    }

    private func loadSummary(for sessionId: UUID) throws -> MeetingSummary? {
        let statement = try prepare(
            "SELECT payload_json FROM summaries WHERE session_id = ? ORDER BY created_at DESC LIMIT 1;"
        )
        defer { sqlite3_finalize(statement) }
        try bindText(sessionId.uuidString, to: statement, at: 1)

        guard sqlite3_step(statement) == SQLITE_ROW,
              let payloadJSON = text(from: statement, index: 0) else {
            return nil
        }

        let data = Data(payloadJSON.utf8)
        return try decoder.decode(MeetingSummary.self, from: data)
    }

    private func loadTranscript(for sessionId: UUID) throws -> [TranscriptSegment] {
        let statement = try prepare(
            """
            SELECT id, start_ms, end_ms, speaker_id, speaker_name, language, text,
                   confidence, source, is_silence
            FROM segments
            WHERE session_id = ?
            ORDER BY order_index ASC;
            """
        )
        defer { sqlite3_finalize(statement) }
        try bindText(sessionId.uuidString, to: statement, at: 1)

        var transcript: [TranscriptSegment] = []
        while sqlite3_step(statement) == SQLITE_ROW {
            guard let id = uuid(from: statement, index: 0),
                  let language = text(from: statement, index: 5),
                  let textValue = text(from: statement, index: 6),
                  let sourceValue = text(from: statement, index: 8) else {
                continue
            }

            let confidence = sqlite3_column_type(statement, 7) == SQLITE_NULL ? nil : sqlite3_column_double(statement, 7)
            let source = TranscriptSource(rawValue: sourceValue) ?? .unknown

            transcript.append(
                TranscriptSegment(
                    id: id,
                    meetingId: sessionId,
                    startMs: Int(sqlite3_column_int64(statement, 1)),
                    endMs: Int(sqlite3_column_int64(statement, 2)),
                    speakerId: text(from: statement, index: 3),
                    speakerName: text(from: statement, index: 4),
                    language: language,
                    text: textValue,
                    confidence: confidence,
                    source: source,
                    isSilence: sqlite3_column_int(statement, 9) == 1
                )
            )
        }

        return transcript
    }

    private func deleteRelatedRows(for sessionId: UUID) throws {
        for sql in [
            "DELETE FROM segment_search WHERE session_id = ?;",
            "DELETE FROM summaries WHERE session_id = ?;",
            "DELETE FROM segments WHERE session_id = ?;"
        ] {
            let statement = try prepare(sql)
            try bindText(sessionId.uuidString, to: statement, at: 1)
            try step(statement)
            sqlite3_finalize(statement)
        }
    }

    private func execute(_ sql: String) throws {
        if sqlite3_exec(connection.handle, sql, nil, nil, nil) != SQLITE_OK {
            throw sqliteError()
        }
    }

    private func prepare(_ sql: String) throws -> OpaquePointer {
        var statement: OpaquePointer?
        if sqlite3_prepare_v2(connection.handle, sql, -1, &statement, nil) != SQLITE_OK || statement == nil {
            throw sqliteError()
        }
        return statement!
    }

    private func step(_ statement: OpaquePointer) throws {
        let code = sqlite3_step(statement)
        guard code == SQLITE_DONE else {
            throw sqliteError()
        }
    }

    private func bindText(_ value: String, to statement: OpaquePointer, at index: Int32) throws {
        let code = value.withCString { pointer in
            sqlite3_bind_text(statement, index, pointer, -1, sqliteTransient)
        }

        if code != SQLITE_OK {
            throw sqliteError()
        }
    }

    private func bindOptionalText(_ value: String?, to statement: OpaquePointer, at index: Int32) throws {
        if let value {
            try bindText(value, to: statement, at: index)
        } else {
            sqlite3_bind_null(statement, index)
        }
    }

    private func text(from statement: OpaquePointer, index: Int32) -> String? {
        guard let cString = sqlite3_column_text(statement, index) else {
            return nil
        }
        return String(cString: cString)
    }

    private func uuid(from statement: OpaquePointer, index: Int32) -> UUID? {
        guard let text = text(from: statement, index: index) else {
            return nil
        }
        return UUID(uuidString: text)
    }

    private func date(from statement: OpaquePointer, index: Int32) -> Date? {
        guard let text = text(from: statement, index: index) else {
            return nil
        }
        return iso8601Formatter.date(from: text)
    }

    private func sqliteError() -> CarelessWhisperError {
        let message = String(cString: sqlite3_errmsg(connection.handle))
        return .requestFailed("SQLite error: \(message)")
    }

    private func makeFTSQuery(from rawQuery: String) -> String? {
        let tokens = rawQuery
            .lowercased()
            .split { !$0.isLetter && !$0.isNumber }
            .map(String.init)
            .filter { !$0.isEmpty && !fts5ReservedWords.contains($0) }

        guard !tokens.isEmpty else {
            return nil
        }

        return tokens.map { "\"\($0)\"*" }.joined(separator: " AND ")
    }

    private let fts5ReservedWords: Set<String> = ["and", "or", "not", "near"]

    private func escapeLike(_ query: String) -> String {
        query
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "%", with: "\\%")
            .replacingOccurrences(of: "_", with: "\\_")
    }

    private static func resolveDatabaseURL(customURL: URL?) throws -> URL {
        if let customURL {
            let directory = customURL.deletingLastPathComponent()
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            return customURL
        }

        let appSupport = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let directory = appSupport.appending(path: "CarelessWhisper", directoryHint: .isDirectory)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory.appending(path: "history.sqlite")
    }

    private static func migrateDatabase(_ handle: OpaquePointer) throws {
        let currentVersion = try currentSchemaVersion(on: handle)

        if currentVersion < 1 {
            try execute(
                """
                CREATE TABLE IF NOT EXISTS sessions (
                    id TEXT PRIMARY KEY,
                    title TEXT NOT NULL,
                    date TEXT NOT NULL,
                    duration REAL NOT NULL,
                    asr_model TEXT NOT NULL,
                    language TEXT NOT NULL,
                    created_at TEXT NOT NULL
                );
                """,
                on: handle
            )

            try execute(
                """
                CREATE TABLE IF NOT EXISTS segments (
                    id TEXT PRIMARY KEY,
                    session_id TEXT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
                    speaker_id TEXT,
                    speaker_name TEXT,
                    language TEXT NOT NULL,
                    text TEXT NOT NULL,
                    start_ms INTEGER NOT NULL,
                    end_ms INTEGER NOT NULL,
                    confidence REAL,
                    source TEXT NOT NULL,
                    is_silence INTEGER NOT NULL,
                    order_index INTEGER NOT NULL
                );
                """,
                on: handle
            )

            try execute(
                """
                CREATE TABLE IF NOT EXISTS summaries (
                    id TEXT PRIMARY KEY,
                    session_id TEXT NOT NULL REFERENCES sessions(id) ON DELETE CASCADE,
                    content TEXT NOT NULL,
                    format TEXT NOT NULL,
                    payload_json TEXT,
                    created_at TEXT NOT NULL
                );
                """,
                on: handle
            )

            try execute(
                """
                CREATE VIRTUAL TABLE IF NOT EXISTS segment_search
                USING fts5(session_id UNINDEXED, text, tokenize = 'unicode61');
                """,
                on: handle
            )

            try execute("CREATE INDEX IF NOT EXISTS idx_segments_session_id ON segments(session_id, order_index);", on: handle)
            try execute("CREATE INDEX IF NOT EXISTS idx_summaries_session_id ON summaries(session_id);", on: handle)

            try execute("PRAGMA user_version = 1;", on: handle)
        }
    }

    private static func currentSchemaVersion(on handle: OpaquePointer) throws -> Int {
        var statement: OpaquePointer?
        if sqlite3_prepare_v2(handle, "PRAGMA user_version;", -1, &statement, nil) != SQLITE_OK || statement == nil {
            throw sqliteError(on: handle)
        }
        defer { sqlite3_finalize(statement) }

        guard sqlite3_step(statement) == SQLITE_ROW else {
            return 0
        }

        return Int(sqlite3_column_int(statement, 0))
    }

    private static func execute(_ sql: String, on handle: OpaquePointer) throws {
        if sqlite3_exec(handle, sql, nil, nil, nil) != SQLITE_OK {
            throw sqliteError(on: handle)
        }
    }

    private static func sqliteError(on handle: OpaquePointer) -> CarelessWhisperError {
        let message = String(cString: sqlite3_errmsg(handle))
        return .requestFailed("SQLite error: \(message)")
    }

    private var baseSessionQuery: String {
        """
        SELECT s.id,
               s.title,
               s.date,
               s.duration,
               s.asr_model,
               s.language,
               s.created_at,
               COALESCE((
                   SELECT content
                   FROM summaries
                   WHERE session_id = s.id
                   ORDER BY created_at DESC
                   LIMIT 1
               ), '') AS summary_content,
               COALESCE((
                   SELECT text
                   FROM segments
                   WHERE session_id = s.id
                   ORDER BY order_index ASC
                   LIMIT 1
               ), '') AS transcript_preview,
               COALESCE((
                   SELECT COUNT(*)
                   FROM segments
                   WHERE session_id = s.id
               ), 0) AS segment_count
        FROM sessions s
        """
    }
}
