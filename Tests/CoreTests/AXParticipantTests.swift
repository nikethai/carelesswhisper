import Testing
import Core
@testable import CarelessWhisperApp

// MARK: - AXElement Tests

@Test("AXElement init stores all fields")
func axElementInit() {
    let el = AXElement(
        role: "AXStaticText",
        title: "Title",
        value: "Value",
        subrole: "AXContentList",
        description: "desc",
        children: []
    )
    #expect(el.role == "AXStaticText")
    #expect(el.title == "Title")
    #expect(el.value == "Value")
    #expect(el.subrole == "AXContentList")
    #expect(el.description == "desc")
    #expect(el.children.isEmpty)
}

@Test("AXElement default init nils optional fields")
func axElementDefaults() {
    let el = AXElement(role: "AXGroup")
    #expect(el.title == nil)
    #expect(el.value == nil)
    #expect(el.subrole == nil)
    #expect(el.description == nil)
    #expect(el.children.isEmpty)
}

@Test("firstChild(withRole) does BFS")
func axElementBFS() {
    let tree = AXElement(role: "AXWindow", children: [
        AXElement(role: "AXGroup", children: [
            AXElement(role: "AXButton", title: "inner"),
        ]),
        AXElement(role: "AXButton", title: "outer"),
    ])
    let found = tree.firstChild(withRole: "AXButton")
    #expect(found?.title == "outer")
}

@Test("firstChild returns nil when not found")
func axElementBFSNotFound() {
    let tree = AXElement(role: "AXWindow", children: [
        AXElement(role: "AXGroup"),
    ])
    #expect(tree.firstChild(withRole: "AXButton") == nil)
}

@Test("allStaticTextValues collects from nested tree")
func axElementStaticText() {
    let tree = AXElement(role: "AXWindow", children: [
        AXElement(role: "AXGroup", children: [
            AXElement(role: "AXGroup", children: [
                AXElement(role: "AXStaticText", value: "Deep"),
            ]),
        ]),
        AXElement(role: "AXStaticText", value: "Shallow"),
    ])
    let values = tree.allStaticTextValues()
    #expect(values == ["Deep", "Shallow"])
}

@Test("allStaticTextValues skips empty and nil values")
func axElementSkipsNil() {
    let tree = AXElement(role: "AXWindow", children: [
        AXElement(role: "AXStaticText", value: "A"),
        AXElement(role: "AXStaticText"),
        AXElement(role: "AXStaticText", value: ""),
        AXElement(role: "AXStaticText", value: "B"),
    ])
    #expect(tree.allStaticTextValues() == ["A", "B"])
}

@Test("allDescendants returns matching elements")
func axElementDescendants() {
    let tree = AXElement(role: "AXWindow", children: [
        AXElement(role: "AXStaticText", value: "A"),
        AXElement(role: "AXGroup", children: [
            AXElement(role: "AXStaticText", value: "B"),
            AXElement(role: "AXButton", title: "C"),
        ]),
    ])
    let texts = tree.allDescendants(withRole: "AXStaticText")
    #expect(texts.count == 2)
    #expect(texts.map(\.value) == ["A", "B"])
}

// MARK: - Teams Extraction Tests

@Test("Teams: extracts names from People heading group")
func teamsExtractFromPeopleHeading() {
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(role: "AXGroup", children: [
                AXElement(role: "AXHeading", title: "People"),
                AXElement(role: "AXStaticText", value: "Alice Johnson"),
                AXElement(role: "AXStaticText", value: "Bob Chen"),
                AXElement(role: "AXStaticText", value: "Chat"),
            ]),
        ]
    )
    let participants = TeamsParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.map(\.name) == ["Alice Johnson", "Bob Chen"])
}

@Test("Teams: extracts names from Participants heading group")
func teamsExtractFromParticipantsHeading() {
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(role: "AXGroup", children: [
                AXElement(role: "AXStaticText", title: "Participants"),
                AXElement(role: "AXStaticText", value: "Carol"),
                AXElement(role: "AXStaticText", value: "Dave"),
            ]),
        ]
    )
    let participants = TeamsParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.map(\.name) == ["Carol", "Dave"])
}

@Test("Teams: filters out UI toolbar labels")
func teamsFiltersToolbarLabels() {
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(role: "AXGroup", children: [
                AXElement(role: "AXHeading", title: "People"),
                AXElement(role: "AXStaticText", value: "Alice"),
                AXElement(role: "AXStaticText", value: "End call"),
                AXElement(role: "AXStaticText", value: "Toggle mute"),
                AXElement(role: "AXStaticText", value: "Bob"),
            ]),
        ]
    )
    let participants = TeamsParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.map(\.name) == ["Alice", "Bob"])
}

@Test("Teams: returns empty for all-UI-label tree")
func teamsEmptyForAllLabels() {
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

@Test("Teams: returns empty for empty tree")
func teamsEmptyTree() {
    let snapshot = AXElement(role: "AXGroup")
    let participants = TeamsParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.isEmpty)
}

// MARK: - Meet Extraction Tests

@Test("Meet: extracts names from 'In call' heading")
func meetExtractFromInCall() {
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(role: "AXGroup", children: [
                AXElement(role: "AXHeading", title: "In call"),
                AXElement(role: "AXStaticText", value: "Carol"),
                AXElement(role: "AXStaticText", value: "Dave"),
                AXElement(role: "AXStaticText", value: "Activities"),
            ]),
        ]
    )
    let participants = GoogleMeetParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.map(\.name) == ["Carol", "Dave"])
}

@Test("Meet: extracts names from '3 in call' heading")
func meetExtractFromNInCall() {
    let snapshot = AXElement(
        role: "AXGroup",
        children: [
            AXElement(role: "AXGroup", children: [
                AXElement(role: "AXHeading", title: "3 in call"),
                AXElement(role: "AXStaticText", value: "Eve"),
                AXElement(role: "AXStaticText", value: "Frank"),
                AXElement(role: "AXStaticText", value: "Grace"),
            ]),
        ]
    )
    let participants = GoogleMeetParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.map(\.name) == ["Eve", "Frank", "Grace"])
}

@Test("Meet: returns empty for empty tree")
func meetEmptyTree() {
    let snapshot = AXElement(role: "AXWindow")
    let participants = GoogleMeetParticipantReader.extractParticipants(from: snapshot)
    #expect(participants.isEmpty)
}

// MARK: - isCallHeading Tests

@Test("isCallHeading matches 'In call'")
func isCallHeadingMatches() {
    #expect(GoogleMeetParticipantReader.isCallHeading("In call"))
    #expect(GoogleMeetParticipantReader.isCallHeading("in call"))
}

@Test("isCallHeading matches 'N in call'")
func isCallHeadingN() {
    #expect(GoogleMeetParticipantReader.isCallHeading("3 in call"))
    #expect(GoogleMeetParticipantReader.isCallHeading("12 in call"))
}

@Test("isCallHeading rejects unrelated titles")
func isCallHeadingRejects() {
    #expect(!GoogleMeetParticipantReader.isCallHeading("People"))
    #expect(!GoogleMeetParticipantReader.isCallHeading("Chat"))
    #expect(!GoogleMeetParticipantReader.isCallHeading(""))
}
