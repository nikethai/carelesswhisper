import Foundation

enum CaptureMode: String, CaseIterable, Identifiable {
    case microphone = "Microphone"
    case systemAudio = "System Audio"
    case microphoneAndSystem = "Mic + System"

    var id: String { rawValue }
}

/// Tracks the physical origin of an audio chunk so transcript segments
/// can be attributed to the local user ("You") vs remote participants.
enum AudioSource: Sendable {
    case microphone
    case systemAudio
}
