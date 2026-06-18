import Foundation
import Core
import Pipeline
import MeetingIntel
import Providers

struct StubProvider: LLMProvider {
    let id: String = "stub"

    func complete(_ request: LLMCompletionRequest) async throws -> String {
        let lineCount = request.user.split(separator: "\n").count
        return """
        {
          "summary": "Processed transcript with \(lineCount) lines.",
          "minutes": ["Transcript ingested successfully."],
          "action_items": [],
          "decisions": []
        }
        """
    }
}

struct CLI {
    var transcriptPath: String
    var title: String
    var offsetMs: Int

    static func parse() throws -> CLI {
        var transcriptPath: String?
        var title = "Meeting"
        var offsetMs = 0

        var iterator = CommandLine.arguments.dropFirst().makeIterator()
        while let arg = iterator.next() {
            switch arg {
            case "--transcript":
                transcriptPath = iterator.next()
            case "--title":
                title = iterator.next() ?? title
            case "--offset-ms":
                if let raw = iterator.next(), let value = Int(raw) {
                    offsetMs = value
                }
            default:
                break
            }
        }

        guard let transcriptPath else {
            throw CarelessWhisperError.invalidConfiguration("Missing required --transcript <path>")
        }

        return CLI(transcriptPath: transcriptPath, title: title, offsetMs: offsetMs)
    }
}

@main
struct CarelessWhisperMain {
    static func main() async {
        do {
            let cli = try CLI.parse()
            let data = try Data(contentsOf: URL(fileURLWithPath: cli.transcriptPath))
            let segments = try JSONDecoder().decode([TranscriptSegment].self, from: data)

            let pipeline = TranscriptPipeline(
                config: .init(timestampOffsetMs: cli.offsetMs)
            )
            let processed = pipeline.process(segments)

            let service = MeetingIntelligenceService(provider: StubProvider(), model: "stub")
            let summary = try await service.generate(
                meetingId: processed.first?.meetingId ?? UUID(),
                title: cli.title,
                transcript: processed
            )

            let output = MeetingArtifacts(summary: summary, transcript: processed)
            let encoded = try JSONEncoder().encode(output)
            if let json = String(data: encoded, encoding: .utf8) {
                print(json)
            }
        } catch {
            fputs("error: \(error.localizedDescription)\n", stderr)
            fputs("usage: carelesswhisper --transcript <path> [--title <value>] [--offset-ms <int>]\n", stderr)
            Foundation.exit(1)
        }
    }
}
