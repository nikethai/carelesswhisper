import Testing
import Core
@testable import CarelessWhisperApp

// MARK: - TeamsParticipantReader Protocol Conformance

@Test func teamsReaderConformsToAXParticipantReader() {
    let reader = TeamsParticipantReader()
    let _: AXParticipantReader = reader
}

// MARK: - Teams Extract Participants (snapshot-based, no live AX needed)

@Test func teamsExtractParticipantsFromSnapshot() {
    // Simulate a Teams "People" panel snapshot with heading + participant names.
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(
                role: "AXGroup",
                children: [
                    AXElement(role: "AXHeading", title: "People", children: []),
                    AXElement(role: "AXStaticText", value: "Alice Johnson"),
                    AXElement(role: "AXStaticText", value: "Bob Chen"),
                    AXElement(role: "AXStaticText", value: "Charlie Davis"),
                ]
            ),
        ]
    )
    let participants = TeamsParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.map(\.name) == ["Alice Johnson", "Bob Chen", "Charlie Davis"])
}

@Test func teamsExtractParticipantsFiltersToolbarLabels() {
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(
                role: "AXGroup",
                children: [
                    AXElement(role: "AXHeading", title: "People", children: []),
                    AXElement(role: "AXStaticText", value: "Alice Johnson"),
                    AXElement(role: "AXStaticText", value: "Chat"),
                    AXElement(role: "AXStaticText", value: "Bob Chen"),
                    AXElement(role: "AXStaticText", value: "More options"),
                    AXElement(role: "AXStaticText", value: "Share content"),
                    AXElement(role: "AXStaticText", value: "Diana Müller"),
                ]
            ),
        ]
    )
    let participants = TeamsParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.map(\.name) == ["Alice Johnson", "Bob Chen", "Diana Müller"])
}

@Test func teamsExtractParticipantsReturnsEmptyForNoMatches() {
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(role: "AXStaticText", value: "Chat"),
            AXElement(role: "AXStaticText", value: "Share Screen"),
        ]
    )
    let participants = TeamsParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.isEmpty)
}

@Test func teamsExtractParticipantsReturnsEmptyForEmptyTree() {
    let snapshot = AXElement(role: "AXGroup")
    let participants = TeamsParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.isEmpty)
}

@Test func teamsExtractParticipantsDeduplicatesNames() {
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(
                role: "AXGroup",
                children: [
                    AXElement(role: "AXHeading", title: "Participants", children: []),
                    AXElement(role: "AXStaticText", value: "Alice"),
                    AXElement(role: "AXStaticText", value: "alice"),
                    AXElement(role: "AXStaticText", value: "Bob"),
                ]
            ),
        ]
    )
    let participants = TeamsParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.map(\.name) == ["Alice", "Bob"])
}

@Test func teamsExtractParticipantsHandlesParticipantsHeading() {
    // Teams also uses "Participants" as heading text
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(
                role: "AXGroup",
                children: [
                    AXElement(role: "AXHeading", title: "Participants", children: []),
                    AXElement(role: "AXStaticText", value: "Eve Torres"),
                ]
            ),
        ]
    )
    let participants = TeamsParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.map(\.name) == ["Eve Torres"])
}
