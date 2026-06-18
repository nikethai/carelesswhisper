import Core

/// Reads participant names from a Microsoft Teams web session in Chrome/Safari.
///
/// Teams renders its People panel as an `AXGroup` containing `AXStaticText`
/// children with participant names. The extraction logic searches for a
/// group whose heading or description matches "People"/"Participants" and
/// collects static text values from its subtree.
final class TeamsParticipantReader: AXParticipantReader, @unchecked Sendable {

    private let impl: AXParticipantReaderImpl

    init(bundleID: String = AXHelper.chromeBundleID) {
        self.impl = AXParticipantReaderImpl(
            bundleID: bundleID,
            windowTitleContains: "Microsoft Teams",
            maxSnapshotDepth: 10,
            participantExtractor: { snapshot in
                Self.extractParticipants(from: snapshot)
            }
        )
    }

    func readParticipants() async throws -> [AXParticipant] {
        try await impl.readParticipants()
    }
}

// MARK: - Extraction Logic (pure, testable with AXElement snapshots)

extension TeamsParticipantReader {

    /// Extracts participants from an `AXElement` snapshot tree.
    static func extractParticipants(from root: AXElement) -> [AXParticipant] {
        // Strategy 1: Find a group with a "People"/"Participants" heading.
        if let names = extractFromParticipantGroup(in: root) {
            return names
        }

        // Strategy 2: Fall back to collecting all static text through the filter.
        let rawNames = root.allStaticTextValues()
        let filtered = AXNameFilter.filterNames(rawNames)
        return filtered.map { AXParticipant(name: $0) }
    }

    /// Searches for a group whose heading child matches participant-related titles.
    private static func extractFromParticipantGroup(in root: AXElement) -> [AXParticipant]? {
        let participantTitles: Set<String> = [
            "People", "Participants", "Meeting participants",
            "People in this call", "In this call",
        ]

        for group in root.allDescendants(withRole: "AXGroup") {
            let hasMatchingHeading = group.children.contains { child in
                (child.role == "AXHeading" || child.role == "AXStaticText")
                    && child.title.map { participantTitles.contains($0) } == true
            }
            guard hasMatchingHeading else { continue }

            let rawNames = group.allStaticTextValues()
            let filtered = AXNameFilter.filterNames(rawNames)
            if !filtered.isEmpty {
                return filtered.map { AXParticipant(name: $0) }
            }
        }
        return nil
    }
}
