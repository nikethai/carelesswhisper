import ApplicationServices
import Core
import Foundation

/// Convenience base for `AXParticipantReader` implementations that need
/// to find a meeting window and extract participants from its AX tree.
///
/// Concrete readers (Teams, Google Meet) inject a `participantExtractor`
/// closure that operates on a snapshot `AXElement`, keeping extraction
/// logic pure and testable.
///
/// This class handles the live AX I/O: finding the running app, capturing
/// the window snapshot, and dispatching to the extractor.
final class AXParticipantReaderImpl: @unchecked Sendable {

    private let bundleID: String
    private let windowTitleContains: String
    private let maxSnapshotDepth: Int
    private let participantExtractor: @Sendable (AXElement) -> [AXParticipant]

    /// - Parameters:
    ///   - bundleID: Bundle identifier of the target application.
    ///   - windowTitleContains: Substring to match the window title (e.g. "Microsoft Teams", "Meet").
    ///   - maxSnapshotDepth: Maximum AX tree depth when snapshotting. Lower = faster, higher = more complete.
    ///   - participantExtractor: Pure function that extracts participants from a snapshot tree.
    init(
        bundleID: String,
        windowTitleContains: String,
        maxSnapshotDepth: Int = 15,
        participantExtractor: @Sendable @escaping (AXElement) -> [AXParticipant]
    ) {
        self.bundleID = bundleID
        self.windowTitleContains = windowTitleContains
        self.maxSnapshotDepth = maxSnapshotDepth
        self.participantExtractor = participantExtractor
    }
}

// MARK: - AXParticipantReader

extension AXParticipantReaderImpl: AXParticipantReader {
    func readParticipants() async throws -> [AXParticipant] {
        // AX calls are synchronous C functions — dispatch off main thread.
        try await withCheckedThrowingContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                let participants = self.readParticipantsSync()
                continuation.resume(returning: participants)
            }
        }
    }
}

// MARK: - Private (synchronous AX work)

extension AXParticipantReaderImpl {
    private func readParticipantsSync() -> [AXParticipant] {
        guard let snapshot = AXHelper.browserWindowSnapshot(
            bundleID: bundleID,
            titleContains: windowTitleContains,
            maxDepth: maxSnapshotDepth
        ) else { return [] }
        return participantExtractor(snapshot)
    }
}
