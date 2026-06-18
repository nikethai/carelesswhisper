import Testing
import Core
@testable import CarelessWhisperApp

// MARK: - GoogleMeetParticipantReader Protocol Conformance

@Test func meetReaderConformsToAXParticipantReader() {
    let reader = GoogleMeetParticipantReader()
    let _: AXParticipantReader = reader
}

// MARK: - Meet Extract Participants (snapshot-based, no live AX needed)

@Test func meetExtractParticipantsFromInCallSection() {
    // Simulate a Google Meet "In call" section with participant names.
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(
                role: "AXGroup",
                children: [
                    AXElement(role: "AXHeading", title: "3 in call", children: []),
                    AXElement(role: "AXStaticText", value: "Alice Johnson"),
                    AXElement(role: "AXStaticText", value: "Bob Chen"),
                    AXElement(role: "AXStaticText", value: "Charlie Davis"),
                ]
            ),
        ]
    )
    let participants = GoogleMeetParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.map(\.name) == ["Alice Johnson", "Bob Chen", "Charlie Davis"])
}

@Test func meetExtractParticipantsFromInCallHeadingWithoutCount() {
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(
                role: "AXGroup",
                children: [
                    AXElement(role: "AXHeading", title: "In call", children: []),
                    AXElement(role: "AXStaticText", value: "Alice"),
                    AXElement(role: "AXStaticText", value: "Bob"),
                ]
            ),
        ]
    )
    let participants = GoogleMeetParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.map(\.name) == ["Alice", "Bob"])
}

@Test func meetExtractParticipantsFiltersUIText() {
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(
                role: "AXGroup",
                children: [
                    AXElement(role: "AXHeading", title: "2 in call", children: []),
                    AXElement(role: "AXStaticText", value: "Alice"),
                    AXElement(role: "AXStaticText", value: "Activities"),
                    AXElement(role: "AXStaticText", value: "Bob"),
                    AXElement(role: "AXStaticText", value: "Host controls"),
                    AXElement(role: "AXStaticText", value: "Captions"),
                ]
            ),
        ]
    )
    let participants = GoogleMeetParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.map(\.name) == ["Alice", "Bob"])
}

@Test func meetExtractParticipantsReturnsEmptyForNoMatches() {
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(role: "AXStaticText", value: "Activities"),
            AXElement(role: "AXStaticText", value: "Host controls"),
        ]
    )
    let participants = GoogleMeetParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.isEmpty)
}

@Test func meetExtractParticipantsReturnsEmptyForEmptyTree() {
    let snapshot = AXElement(role: "AXGroup")
    let participants = GoogleMeetParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.isEmpty)
}

// MARK: - isCallHeading

@Test func isCallHeadingMatchesInCall() {
    #expect(GoogleMeetParticipantReader.isCallHeading("In call"))
    #expect(GoogleMeetParticipantReader.isCallHeading("in call"))
    #expect(GoogleMeetParticipantReader.isCallHeading("IN CALL"))
}

@Test func isCallHeadingMatchesNumberInCall() {
    #expect(GoogleMeetParticipantReader.isCallHeading("3 in call"))
    #expect(GoogleMeetParticipantReader.isCallHeading("12 in call"))
    #expect(GoogleMeetParticipantReader.isCallHeading("1 in call"))
}

@Test func isCallHeadingRejectsNonMatching() {
    #expect(!GoogleMeetParticipantReader.isCallHeading("People"))
    #expect(!GoogleMeetParticipantReader.isCallHeading("Participants"))
    #expect(!GoogleMeetParticipantReader.isCallHeading(""))
    #expect(!GoogleMeetParticipantReader.isCallHeading("incall"))
}
