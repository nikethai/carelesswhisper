import XCTest
@testable import Core

final class SpeakerNameResolverTests: XCTestCase {

    // MARK: - Segment-level speakerName takes priority

    func testSegmentSpeakerNameUsedWhenPresent() {
        let result = SpeakerNameResolver.displayName(
            for: "spk_1",
            speakerName: "Alice",
            names: [:]
        )
        XCTAssertEqual(result, "Alice")
    }

    func testSegmentSpeakerNameSkipsEmpty() {
        let result = SpeakerNameResolver.displayName(
            for: "spk_1",
            speakerName: "",
            names: [:]
        )
        // Empty speakerName → fall through to placeholder
        XCTAssertEqual(result, "Speaker A")
    }

    // MARK: - User-assigned name from dictionary

    func testUserAssignedNamePreferred() {
        let result = SpeakerNameResolver.displayName(
            for: "spk_1",
            names: ["spk_1": "Bob"]
        )
        XCTAssertEqual(result, "Bob")
    }

    func testUserAssignedNameSkipsEmpty() {
        let result = SpeakerNameResolver.displayName(
            for: "spk_1",
            names: ["spk_1": ""]
        )
        XCTAssertEqual(result, "Speaker A")
    }

    // MARK: - Deterministic placeholder for spk_N IDs

    func testPlaceholderForSpk1() {
        XCTAssertEqual(
            SpeakerNameResolver.displayName(for: "spk_1"),
            "Speaker A"
        )
    }

    func testPlaceholderForSpk2() {
        XCTAssertEqual(
            SpeakerNameResolver.displayName(for: "spk_2"),
            "Speaker B"
        )
    }

    func testPlaceholderForSpk26() {
        XCTAssertEqual(
            SpeakerNameResolver.displayName(for: "spk_26"),
            "Speaker Z"
        )
    }

    func testPlaceholderForSpk27Wraps() {
        XCTAssertEqual(
            SpeakerNameResolver.displayName(for: "spk_27"),
            "Speaker A2"
        )
    }

    func testPlaceholderForSpk52() {
        XCTAssertEqual(
            SpeakerNameResolver.displayName(for: "spk_52"),
            "Speaker Z2"
        )
    }

    func testPlaceholderOrderIndependent() {
        // Resolution must not depend on call order
        let first = SpeakerNameResolver.displayName(for: "spk_3")
        let second = SpeakerNameResolver.displayName(for: "spk_1")
        let third = SpeakerNameResolver.displayName(for: "spk_3")

        XCTAssertEqual(first, "Speaker C")
        XCTAssertEqual(second, "Speaker A")
        XCTAssertEqual(third, "Speaker C") // same result regardless of call order
    }

    // MARK: - Non-spk_N IDs pass through

    func testNonSpkIdUsedDirectly() {
        XCTAssertEqual(
            SpeakerNameResolver.displayName(for: "Alice"),
            "Alice"
        )
    }

    func testSpkWithoutNumberUsedDirectly() {
        XCTAssertEqual(
            SpeakerNameResolver.displayName(for: "spk_alpha"),
            "spk_alpha"
        )
    }

    func testSpkWithZeroNumberUsedDirectly() {
        XCTAssertEqual(
            SpeakerNameResolver.displayName(for: "spk_0"),
            "spk_0"
        )
    }

    func testSpkWithNegativeNumberUsedDirectly() {
        XCTAssertEqual(
            SpeakerNameResolver.displayName(for: "spk_-1"),
            "spk_-1"
        )
    }

    // MARK: - Nil / empty fallback

    func testNilIdReturnsSpeaker() {
        XCTAssertEqual(
            SpeakerNameResolver.displayName(for: nil),
            "Speaker"
        )
    }

    func testEmptyIdReturnsSpeaker() {
        XCTAssertEqual(
            SpeakerNameResolver.displayName(for: ""),
            "Speaker"
        )
    }

    // MARK: - Priority chain

    func testSegmentNameOverridesUserAssigned() {
        let result = SpeakerNameResolver.displayName(
            for: "spk_1",
            speakerName: "FromSegment",
            names: ["spk_1": "FromDict"]
        )
        XCTAssertEqual(result, "FromSegment")
    }

    func testUserAssignedOverridesPlaceholder() {
        let result = SpeakerNameResolver.displayName(
            for: "spk_1",
            names: ["spk_1": "CustomName"]
        )
        XCTAssertEqual(result, "CustomName")
    }
}
