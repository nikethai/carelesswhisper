import Foundation

/// Resolves a diarization speaker identifier to a human-friendly display name.
///
/// Resolution order:
/// 1. User-assigned name from `names[id]` (if non-empty).
/// 2. Stable placeholder for numeric-ordered IDs (`spk_1` → "Speaker A", `spk_2` → "Speaker B", …).
/// 3. The raw `speakerId` itself (handles server-assigned names like "Alice").
/// 4. `"Speaker"` as final fallback.
///
/// Placeholders are order-independent: `spk_1` is always "Speaker A" regardless of
/// which segment appears first. This prevents label reshuffling when diarization
/// delivers segments out of order.
public enum SpeakerNameResolver: Sendable {

    /// Characters used for placeholder generation (A–Z).
    private static let alphabet: [Character] = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")

    /// Resolve a speaker ID to a display name.
    /// - Parameters:
    ///   - speakerId: The raw diarization identifier (e.g. `"spk_1"`, `"Alice"`, `nil`).
    ///   - speakerName: Pre-resolved name already stored on the segment, if any.
    ///   - names: The current user-assigned speaker name dictionary.
    /// - Returns: A non-empty display name suitable for UI rendering.
    public static func displayName(
        for speakerId: String?,
        speakerName: String? = nil,
        names: [String: String] = [:]
    ) -> String {
        // 1. Segment already carries a resolved name (e.g. after renameSpeaker).
        if let segmentName = speakerName, !segmentName.isEmpty {
            return segmentName
        }

        guard let id = speakerId, !id.isEmpty else {
            return "Speaker"
        }

        // 2. User-assigned name in the dictionary.
        if let assigned = names[id], !assigned.isEmpty {
            return assigned
        }

        // 3. Deterministic placeholder for "spk_N" patterns.
        if let placeholder = placeholderLabel(for: id) {
            return placeholder
        }

        // 4. Use the raw ID (e.g. server-assigned name like "Alice").
        return id
    }

    /// Extracts a stable letter-based placeholder from IDs matching `spk_<digits>`.
    private static func placeholderLabel(for id: String) -> String? {
        guard id.hasPrefix("spk_") else { return nil }

        let suffix = id.dropFirst(4)
        guard let n = Int(suffix), n > 0 else { return nil }

        let index = (n - 1) % alphabet.count
        let letter = alphabet[index]
        let label = "Speaker \(letter)"

        // For n > 26, append a disambiguating number: "Speaker A2", "A3", …
        let cycle = (n - 1) / alphabet.count
        if cycle == 0 {
            return label
        }
        return "\(label)\(cycle + 1)"
    }
}
