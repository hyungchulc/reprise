import XCTest
@testable import RepriseCore

final class MeetingSummaryTests: XCTestCase {
    /// The summary is asked for owners of follow-ups, so each line says who spoke when that is known.
    func testTranscriptLinesForASummaryNameWhoSpoke() {
        let segments = [TranscriptSegment(start: 0, end: 4, text: "I will send the budget on Friday.", speaker: "Dana"),
                        TranscriptSegment(start: 3_725, end: 3_730, text: "Thanks.", speaker: "Speaker 2"),
                        TranscriptSegment(start: 65, end: 70, text: "Someone coughs.")]
        let moment = Moment(appName: "Meeting", text: SpeakerLabels.text(segments), kind: "meeting", audioDuration: 3_730, transcriptSegments: segments)
        XCTAssertEqual(MeetingSummarizer.lines(moment), ["[0:00] Dana: I will send the budget on Friday.",
                                                         "[1:05] Someone coughs.",
                                                         "[1:02:05] Speaker 2: Thanks."])
    }
}
