import Foundation
import Core

public struct ObsidianConnectorConfig: Equatable, Sendable {
    public var vaultPath: String
    public var folder: String

    public init(vaultPath: String, folder: String = "Meetings") {
        self.vaultPath = vaultPath
        self.folder = folder
    }
}

public actor ObsidianConnector: TranscriptConnector {
    public let id: String
    public let config: ObsidianConnectorConfig

    public init(id: String = "obsidian", config: ObsidianConnectorConfig) {
        self.id = id
        self.config = config
    }

    public func send(meeting: MeetingSummary, transcript: [TranscriptSegment]) async throws {
        let root = URL(fileURLWithPath: config.vaultPath, isDirectory: true)
        let targetFolder = root.appending(path: config.folder, directoryHint: .isDirectory)

        try FileManager.default.createDirectory(at: targetFolder, withIntermediateDirectories: true)

        let outputURL = targetFolder.appending(path: MeetingMarkdownFormatter.fileName(for: meeting))
        let markdown = MeetingMarkdownFormatter.render(meeting: meeting, transcript: transcript)
        try markdown.write(to: outputURL, atomically: true, encoding: .utf8)
    }
}
