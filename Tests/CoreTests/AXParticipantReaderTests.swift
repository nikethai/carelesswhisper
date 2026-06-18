import Testing
import Core

// MARK: - AXNameFilter.isLikelyPersonName

@Test func acceptsSimplePersonName() {
    #expect(AXNameFilter.isLikelyPersonName("Alice"))
    #expect(AXNameFilter.isLikelyPersonName("Bob Smith"))
    #expect(AXNameFilter.isLikelyPersonName("María García"))
}

@Test func acceptsNameWithDiacritics() {
    #expect(AXNameFilter.isLikelyPersonName("Nguyễn Văn A"))
    #expect(AXNameFilter.isLikelyPersonName("Łukasz Kowalski"))
}

@Test func rejectsEmptyString() {
    #expect(!AXNameFilter.isLikelyPersonName(""))
}

@Test func rejectsWhitespaceOnly() {
    #expect(!AXNameFilter.isLikelyPersonName("   "))
    #expect(!AXNameFilter.isLikelyPersonName("\t"))
}

@Test func rejectsYouLabel() {
    #expect(!AXNameFilter.isLikelyPersonName("You"))
    #expect(!AXNameFilter.isLikelyPersonName("you"))
}

@Test func rejectsShareScreenLabel() {
    #expect(!AXNameFilter.isLikelyPersonName("Share Screen"))
    #expect(!AXNameFilter.isLikelyPersonName("Share content"))
}

@Test func rejectsMeetingControlLabels() {
    let labels = [
        "Chat", "End call", "Leave call", "More options",
        "People", "Raise hand", "Reactions", "Toggle mute",
        "Meeting chat", "Together Mode", "Show participants",
    ]
    for label in labels {
        #expect(!AXNameFilter.isLikelyPersonName(label), "Should reject: \(label)")
    }
}

@Test func rejectsGoogleMeetControlLabels() {
    let labels = [
        "Activities", "Breakout rooms", "Captions",
        "Host controls", "Meeting tools", "Whiteboard",
    ]
    for label in labels {
        #expect(!AXNameFilter.isLikelyPersonName(label), "Should reject: \(label)")
    }
}

@Test func rejectsLongStrings() {
    let long = String(repeating: "A", count: 200)
    #expect(!AXNameFilter.isLikelyPersonName(long))
}

@Test func acceptsMaxLengthName() {
    let maxLen = String(repeating: "A", count: AXNameFilter.maxNameLength)
    #expect(AXNameFilter.isLikelyPersonName(maxLen))
}

@Test func rejectsPrimarilyNumericStrings() {
    #expect(!AXNameFilter.isLikelyPersonName("12345"))
    #expect(!AXNameFilter.isLikelyPersonName("12:34:56"))
    #expect(!AXNameFilter.isLikelyPersonName("###"))
}

@Test func rejectsMultilineStrings() {
    #expect(!AXNameFilter.isLikelyPersonName("Alice\nBob"))
    #expect(!AXNameFilter.isLikelyPersonName("Name\tDescription"))
}

@Test func rejectsURLLikeStrings() {
    #expect(!AXNameFilter.isLikelyPersonName("https://example.com"))
    #expect(!AXNameFilter.isLikelyPersonName("meet.google.com/abc-defg-hij"))
}

// MARK: - AXNameFilter.filterNames

@Test func filterNamesDeduplicatesCaseInsensitive() {
    let input = ["Alice", "Bob", "alice", "BOB", "Charlie"]
    let filtered = AXNameFilter.filterNames(input)
    #expect(filtered == ["Alice", "Bob", "Charlie"])
}

@Test func filterNamesPreservesFirstOccurrence() {
    let input = ["Bob", "bob", "BOB"]
    let filtered = AXNameFilter.filterNames(input)
    #expect(filtered == ["Bob"])
}

@Test func filterNamesDropsNonPersonEntries() {
    let input = [
        "Alice", "Chat", "Bob", "Share Screen", "Charlie",
        "End call", "María", "You", "David",
    ]
    let filtered = AXNameFilter.filterNames(input)
    #expect(filtered == ["Alice", "Bob", "Charlie", "María", "David"])
}

@Test func filterNamesTrimsWhitespace() {
    let input = ["  Alice  ", "  Bob  "]
    let filtered = AXNameFilter.filterNames(input)
    #expect(filtered == ["Alice", "Bob"])
}

@Test func filterNamesReturnsEmptyForAllNonPerson() {
    let input = ["Chat", "You", "Share Screen", "End call"]
    let filtered = AXNameFilter.filterNames(input)
    #expect(filtered.isEmpty)
}

@Test func filterNamesReturnsEmptyForEmptyInput() {
    let filtered = AXNameFilter.filterNames([])
    #expect(filtered.isEmpty)
}

// MARK: - AXParticipant

@Test func axParticipantEquality() {
    let a = AXParticipant(name: "Alice", isMuted: true)
    let b = AXParticipant(name: "Alice", isMuted: true)
    #expect(a == b)
}

@Test func axParticipantInequalityByName() {
    let a = AXParticipant(name: "Alice")
    let b = AXParticipant(name: "Bob")
    #expect(a != b)
}

@Test func axParticipantHashable() {
    let a = AXParticipant(name: "Alice")
    let b = AXParticipant(name: "Alice")
    var set = Set<AXParticipant>()
    set.insert(a)
    set.insert(b)
    #expect(set.count == 1)
}
