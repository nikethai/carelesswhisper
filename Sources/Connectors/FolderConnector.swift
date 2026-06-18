import Foundation
import Core

public struct FolderConnectorConfig: Equatable, Sendable {
    public var directoryPath: String
    public var folder: String
    public var frontMatterTags: [String]

    public init(directoryPath: String, folder: String = "Meetings", frontMatterTags: [String] = []) {
        self.directoryPath = directoryPath
        self.folder = folder
        self.frontMatterTags = frontMatterTags
    }
}

public actor FolderConnector: TranscriptConnector {
    public let id: String
    public let config: FolderConnectorConfig

    public init(id: String = "folder", config: FolderConnectorConfig) {
        self.id = id
        self.config = config
    }

    public func send(meeting: MeetingSummary, transcript: [TranscriptSegment]) async throws {
        let root = URL(fileURLWithPath: config.directoryPath, isDirectory: true)
        let sanitizedFolder = config.folder
            .replacingOccurrences(of: "..", with: "")
            .trimmingCharacters(in: CharacterSet(charactersIn: "/\\"))
        let effectiveFolder = sanitizedFolder.isEmpty ? "Meetings" : sanitizedFolder
        let targetFolder = root.appending(path: effectiveFolder, directoryHint: .isDirectory)

        try FileManager.default.createDirectory(at: targetFolder, withIntermediateDirectories: true)

        let outputURL = targetFolder.appending(path: MeetingMarkdownFormatter.fileName(for: meeting))
        let markdown = MeetingMarkdownFormatter.render(
            meeting: meeting,
            transcript: transcript,
            options: .init(includeFrontMatter: true, tags: config.frontMatterTags)
        )

        try markdown.write(to: outputURL, atomically: true, encoding: .utf8)
    }
}
