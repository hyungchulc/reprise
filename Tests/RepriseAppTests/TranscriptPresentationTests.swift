import XCTest
import RepriseCore
@testable import Reprise

final class TranscriptPresentationTests: XCTestCase {
    func testActiveRowUsesFilteredSavedOrderAndAnExclusiveEnd() {
        let transcript = TranscriptPresentation(segments: [
            TranscriptSegment(start: 2, end: 8, text: "first"),
            TranscriptSegment(start: 3, end: 4, text: "", speaker: "Discard"),
            TranscriptSegment(start: 1, end: 4, text: "last"),
            TranscriptSegment(start: 9, end: 10, text: "after gap")
        ])

        XCTAssertEqual(transcript.segments.map(\.text), ["first", "last", "after gap"])
        XCTAssertNil(transcript.activeIndex(at: 0))
        XCTAssertEqual(transcript.activeIndex(at: 3), 1)
        XCTAssertEqual(transcript.activeIndex(at: 4), 0)
        XCTAssertNil(transcript.activeIndex(at: 8))
        XCTAssertEqual(transcript.activeIndex(at: 9), 2)
    }

    func testSpeakerColorsFollowFirstSpeakingTimeButLabelsFollowSavedRows() {
        let transcript = TranscriptPresentation(segments: [
            TranscriptSegment(start: 5, end: 6, text: "later", speaker: "Mina"),
            TranscriptSegment(start: 6, end: 7, text: "same", speaker: "Mina"),
            TranscriptSegment(start: 0, end: 1, text: "first", speaker: "John"),
            TranscriptSegment(start: 7, end: 8, text: "unknown"),
            TranscriptSegment(start: 8, end: 9, text: "back", speaker: "Mina")
        ])

        XCTAssertEqual(transcript.segments.indices.map { transcript.speakerIndexToShow(at: $0) },
                       [1, nil, 0, nil, 1])
    }
}
