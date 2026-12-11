import XCTest
@testable import Reprise

final class AssistantTranscriptTailTests: XCTestCase {
    func testRepeatedWordsOnNewRowStillMoveTheScrollTarget() {
        let first = MeetingAssistant.Line(speaker: .them, text: "Yes")
        let second = MeetingAssistant.Line(speaker: .you, text: "Yes")
        XCTAssertNotEqual(AssistantTranscriptTail(first), AssistantTranscriptTail(second))
    }

    func testPartialTextUpdateMovesTailButMetadataOnlyChangeDoesNot() {
        let original = MeetingAssistant.Line(speaker: .them, text: "A partial")
        var updated = original
        updated.final = true
        XCTAssertEqual(AssistantTranscriptTail(original), AssistantTranscriptTail(updated))
        updated.text = "A partial answer"
        XCTAssertNotEqual(AssistantTranscriptTail(original), AssistantTranscriptTail(updated))
    }
}
