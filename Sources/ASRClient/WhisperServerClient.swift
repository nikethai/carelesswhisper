import Foundation
import Core

private struct WhisperSegmentDTO: Decodable {
    let start: Double?
    let end: Double?
    let text: String?
    let speaker: String?
    let language: String?
    let noSpeechProb: Double?

    enum CodingKeys: String, CodingKey {
        case start
        case end
        case text
        case speaker
        case language
        case noSpeechProb = "no_speech_prob"
    }
}

private struct WhisperResponseDTO: Decodable {
    let text: String?
    let language: String?
    let segments: [WhisperSegmentDTO]?
}

public struct WhisperServerClient: ASRClient {
    public var baseURL: URL
    public var httpClient: HTTPClient

    public init(baseURL: URL, httpClient: HTTPClient = URLSessionHTTPClient()) {
        self.baseURL = baseURL
        self.httpClient = httpClient
    }

    public func transcribeFile(
        meetingId: UUID,
        fileURL: URL,
        options: TranscriptionRequestOptions
    ) async throws -> [TranscriptSegment] {
        let endpoint = baseURL.appending(path: "/v1/audio/transcriptions")
        let audioData = try Data(contentsOf: fileURL)
        let boundary = "Boundary-\(UUID().uuidString)"

        let body = try buildMultipartBody(
            boundary: boundary,
            fileFieldName: "file",
            filename: fileURL.lastPathComponent,
            mimeType: "audio/wav",
            fileData: audioData,
            fields: [
                "model": options.model,
                "language": options.language,
                "response_format": options.responseFormat,
                "diarize": options.diarize ? "true" : "false"
            ]
        )

        let request = HTTPRequest(
            url: endpoint,
            method: "POST",
            headers: [
                "Content-Type": "multipart/form-data; boundary=\(boundary)"
            ],
            body: body
        )

        let response = try await httpClient.send(request)

        guard (200..<300).contains(response.statusCode) else {
            throw CarelessWhisperError.requestFailed("whisper-server returned \(response.statusCode)")
        }

        return try parseResponse(meetingId: meetingId, data: response.body, defaultLanguage: options.language)
    }

    private func parseResponse(meetingId: UUID, data: Data, defaultLanguage: String?) throws -> [TranscriptSegment] {
        let decoder = JSONDecoder()
        let decoded = try decoder.decode(WhisperResponseDTO.self, from: data)

        let language = decoded.language ?? defaultLanguage ?? "en"

        if let segments = decoded.segments, !segments.isEmpty {
            return segments.map { segment in
                let startMs = Int((segment.start ?? 0) * 1000)
                let endMs = Int((segment.end ?? segment.start ?? 0) * 1000)
                let text = segment.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                let noSpeechProb = segment.noSpeechProb ?? 0

                return TranscriptSegment(
                    meetingId: meetingId,
                    startMs: startMs,
                    endMs: max(endMs, startMs),
                    speakerId: segment.speaker,
                    language: segment.language ?? language,
                    text: text,
                    confidence: noSpeechProb > 0 ? 1.0 - noSpeechProb : nil,
                    source: .whisper,
                    isSilence: noSpeechProb >= 0.85
                )
            }
        }

        let fullText = decoded.text?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !fullText.isEmpty else {
            return []
        }

        return [
            TranscriptSegment(
                meetingId: meetingId,
                startMs: 0,
                endMs: 0,
                language: language,
                text: fullText,
                source: .whisper,
                isSilence: false
            )
        ]
    }

    private func buildMultipartBody(
        boundary: String,
        fileFieldName: String,
        filename: String,
        mimeType: String,
        fileData: Data,
        fields: [String: String?]
    ) throws -> Data {
        var data = Data()

        for (key, maybeValue) in fields {
            guard let value = maybeValue else { continue }

            guard let prefix = "--\(boundary)\r\n".data(using: .utf8),
                  let disposition = "Content-Disposition: form-data; name=\"\(key)\"\r\n\r\n".data(using: .utf8),
                  let valueData = "\(value)\r\n".data(using: .utf8) else {
                throw CarelessWhisperError.invalidConfiguration("Failed to encode field \(key)")
            }

            data.append(prefix)
            data.append(disposition)
            data.append(valueData)
        }

        guard let filePrefix = "--\(boundary)\r\n".data(using: .utf8),
              let fileDisposition = "Content-Disposition: form-data; name=\"\(fileFieldName)\"; filename=\"\(filename)\"\r\n".data(using: .utf8),
              let fileType = "Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8),
              let separator = "\r\n".data(using: .utf8),
              let suffix = "--\(boundary)--\r\n".data(using: .utf8) else {
            throw CarelessWhisperError.invalidConfiguration("Failed to encode multipart body")
        }

        data.append(filePrefix)
        data.append(fileDisposition)
        data.append(fileType)
        data.append(fileData)
        data.append(separator)
        data.append(suffix)

        return data
    }
}
