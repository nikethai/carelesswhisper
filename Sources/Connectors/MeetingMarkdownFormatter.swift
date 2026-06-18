import Foundation
import Core

struct MeetingMarkdownFormatOptions: Sendable {
    var includeFrontMatter: Bool
    var tags: [String]
    var generatedAt: Date

    init(includeFrontMatter: Bool = false, tags: [String] = [], generatedAt: Date = Date()) {
        self.includeFrontMatter = includeFrontMatter
        self.tags = tags
        self.generatedAt = generatedAt
    }
}

enum MeetingMarkdownFormatter {
    static func fileName(for meeting: MeetingSummary) -> String {
        let safeTitle = sanitizeFileName(meeting.title)
        return "\(safeTitle)-\(meeting.meetingId.uuidString.prefix(8)).md"
    }

    static func render(
        meeting: MeetingSummary,
        transcript: [TranscriptSegment],
        options: MeetingMarkdownFormatOptions = .init()
    ) -> String {
        var lines: [String] = []

        if options.includeFrontMatter {
            let formatter = ISO8601DateFormatter()
            lines.append("---")
            lines.append("title: \"\(escapeFrontMatter(meeting.title))\"")
            lines.append("date: \(formatter.string(from: options.generatedAt))")
            if !options.tags.isEmpty {
                lines.append("tags:")
                for tag in options.tags {
                    lines.append("  - \(sanitizeTag(tag))")
                }
            }
            lines.append("---")
            lines.append("")
        }

        lines.append("# \(meeting.title)")
        lines.append("")
        lines.append("## Summary")
        lines.append(meeting.summary)
        lines.append("")

        lines.append("## Minutes")
        if meeting.minutes.isEmpty {
            lines.append("- None")
        } else {
            for minute in meeting.minutes {
                lines.append("- \(minute)")
            }
        }
        lines.append("")

        lines.append("## Action Items")
        if meeting.actionItems.isEmpty {
            lines.append("- None")
        } else {
            for item in meeting.actionItems {
                var text = "- \(item.task)"
                if let owner = item.owner, !owner.isEmpty {
                    text += " (owner: \(owner))"
                }
                if let due = item.dueDateISO, !due.isEmpty {
                    text += " (due: \(due))"
                }
                lines.append(text)
            }
        }
        lines.append("")

        lines.append("## Decisions")
        if meeting.decisions.isEmpty {
            lines.append("- None")
        } else {
            for decision in meeting.decisions {
                lines.append("- \(decision)")
            }
        }
        lines.append("")

        lines.append("## Transcript")
        if transcript.isEmpty {
            lines.append("- No transcript captured")
        } else {
            for segment in transcript {
                let speaker = segment.speakerName ?? segment.speakerId ?? "speaker"
                let start = String(format: "%.1f", Double(segment.startMs) / 1000)
                let end = String(format: "%.1f", Double(segment.endMs) / 1000)
                lines.append("- [\(start)-\(end)] **\(speaker)**: \(segment.text)")
            }
        }

        return lines.joined(separator: "\n") + "\n"
    }

    private static func sanitizeFileName(_ input: String) -> String {
        let illegal = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        return input
            .components(separatedBy: illegal)
            .joined(separator: "-")
            .replacingOccurrences(of: " ", with: "-")
            .lowercased()
    }

    private static func sanitizeTag(_ value: String) -> String {
        value
            .trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: " ", with: "-")
            .lowercased()
    }

    private static func escapeFrontMatter(_ value: String) -> String {
        value
            .replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: "")
    }
}
