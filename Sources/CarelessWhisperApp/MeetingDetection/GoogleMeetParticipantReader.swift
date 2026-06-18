import Core

/// Reads participant names from a Google Meet web session in Chrome/Safari.
///
/// Meet's participant panel has a heading like "3 in call" or "In call"
/// followed by participant name elements. This reader locates that heading
/// and extracts names from the surrounding group.
final class GoogleMeetParticipantReader: AXParticipantReader, @unchecked Sendable {

    private let impl: AXParticipantReaderImpl

    /// - Parameter bundleID: Browser bundle ID. Defaults to Chrome; pass
    ///   `AXHelper.safariBundleID` for Safari.
    init(bundleID: String = AXHelper.chromeBundleID) {
        self.impl = AXParticipantReaderImpl(
            bundleID: bundleID,
            windowTitleContains: "Meet",
            maxSnapshotDepth: 12,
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

extension GoogleMeetParticipantReader {

    /// Extracts participants from an `AXElement` snapshot tree.
    static func extractParticipants(from root: AXElement) -> [AXParticipant] {
        // Strategy 1: Find the "In call" or "N in call" section.
        if let names = extractFromCallSection(in: root) {
            return names
        }

        // Strategy 2: Fallback — filter all staticText values.
        let rawNames = root.allStaticTextValues()
        let filtered = AXNameFilter.filterNames(rawNames)
        return filtered.map { AXParticipant(name: $0) }
    }

    /// Searches for a group with an "in call" heading and extracts names.
    private static func extractFromCallSection(in root: AXElement) -> [AXParticipant]? {
        for group in root.allDescendants(withRole: "AXGroup") {
            let hasCallHeading = group.children.contains { child in
                (child.role == "AXHeading" || child.role == "AXStaticText")
                    && child.title.map { isCallHeading($0) } == true
            }
            guard hasCallHeading else { continue }

            let rawNames = group.allStaticTextValues()
            let filtered = AXNameFilter.filterNames(rawNames)
            if !filtered.isEmpty {
                return filtered.map { AXParticipant(name: $0) }
            }
        }
        return nil
    }

    /// Returns `true` if `title` matches "In call" or "N in call".
    static func isCallHeading(_ title: String) -> Bool {
        let lowered = title.lowercased().trimmingCharacters(in: .whitespaces)
        if lowered == "in call" { return true }
        if lowered.hasSuffix(" in call") {
            let prefix = lowered.dropLast(" in call".count)
            return !prefix.isEmpty && prefix.allSatisfy { $0.isNumber || $0.isWhitespace }
        }
        return false
    }
}
