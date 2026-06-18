import Foundation

// MARK: - AX Participant

/// A participant detected in a meeting via macOS Accessibility API.
public struct AXParticipant: Equatable, Hashable, Sendable {
    /// Display name as shown in the meeting UI.
    public var name: String
    /// Whether the participant's microphone is currently muted.
    public var isMuted: Bool?
    /// Whether the participant's video is currently on.
    public var hasVideo: Bool?
    /// Whether the participant is currently speaking.
    public var isSpeaking: Bool?

    public init(
        name: String,
        isMuted: Bool? = nil,
        hasVideo: Bool? = nil,
        isSpeaking: Bool? = nil
    ) {
        self.name = name
        self.isMuted = isMuted
        self.hasVideo = hasVideo
        self.isSpeaking = isSpeaking
    }
}

// MARK: - AX Participant Reader Protocol

/// Protocol for reading participants from a meeting app's accessibility tree.
public protocol AXParticipantReader: Sendable {
    /// Reads the current list of meeting participants.
    func readParticipants() async throws -> [AXParticipant]
}

// MARK: - AX Name Filter

/// Filtering logic for participant names extracted from accessibility trees.
/// Separated from AX I/O so it can be tested without system dependencies.
public enum AXNameFilter: Sendable {
    /// Non-person labels commonly appearing in meeting UI toolbars and panels.
    /// Sorted for binary search; kept as a contiguous literal for compile-time allocation.
    static let excludedLabels: [String] = [
        // Meeting controls
        "Chat",
        "Chat with everyone",
        "Choose a layout",
        "End call",
        "Hang up",
        "Leave",
        "Leave call",
        "Meeting chat",
        "More options",
        "People",
        "Raise hand",
        "Reactions",
        "Share Screen",
        "Share content",
        "Show participants",
        "Start recording",
        "Stop sharing",
        "Together Mode",
        "Toggle mute",
        "Turn off camera",
        "Turn on camera",
        "View participants",
        "You",
        "Your name",
        // Google Meet specific
        "Activities",
        "Breakout rooms",
        "Captions",
        "Host controls",
        "In call messages",
        "Meeting details",
        "Meeting tools",
        "Notifications",
        "Whiteboard",
    ].sorted()

    /// Maximum length of a plausible person name in the meeting UI.
    /// Anything longer is likely a UI label, tooltip, or description.
    public static let maxNameLength = 120

    /// Returns `true` if `candidate` looks like a real person name.
    ///
    /// Filters out:
    /// - Empty/whitespace-only strings
    /// - Known non-person UI labels
    /// - Strings exceeding `maxNameLength`
    /// - Strings that are primarily digits, punctuation, or special characters
    /// - Strings containing newlines or tabs (multi-line UI labels)
    public static func isLikelyPersonName(_ candidate: String) -> Bool {
        let trimmed = candidate.trimmingCharacters(in: .whitespaces)
        guard !trimmed.isEmpty else { return false }
        guard trimmed.count <= maxNameLength else { return false }

        // Reject multi-line labels
        if trimmed.unicodeScalars.contains(where: { $0 == "\n" || $0 == "\r" || $0 == "\t" }) {
            return false
        }

        // Reject URL-like strings (contains protocol, www prefix, or path separators)
        let lowered = trimmed.lowercased()
        if lowered.contains("://") || lowered.hasPrefix("www.") || lowered.contains("/") {
            return false
        }

        // Reject strings that are primarily non-letter characters
        let letterCount = trimmed.unicodeScalars.filter { CharacterSet.letters.contains($0) }.count
        if letterCount * 2 < trimmed.count {
            return false
        }

        // Reject known UI labels (case-insensitive check)
        if excludedLabels.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame }) {
            return false
        }

        return true
    }

    /// Filters an array of raw name strings, returning only plausible person names.
    /// Deduplicates preserving first occurrence order. Empty names are dropped.
    public static func filterNames(_ names: [String]) -> [String] {
        var seen = Set<String>()
        var result = [String]()
        result.reserveCapacity(names.count)
        for name in names {
            guard isLikelyPersonName(name) else { continue }
            let normalized = name.trimmingCharacters(in: .whitespaces)
            // Case-insensitive dedup
            let lowered = normalized.lowercased()
            if seen.insert(lowered).inserted {
                result.append(normalized)
            }
        }
        return result
    }
}
