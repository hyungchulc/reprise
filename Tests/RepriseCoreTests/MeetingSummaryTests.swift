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

    /// A line too long for one part used to be cut to its first characters, and the rest reached no request.
    func testALineTooLongForOnePartIsSentWholeInPieces() throws {
        let budget = AIProviderKind.apple.budget.bytes
        let lines = ["[0:00] " + String(repeating: "가", count: 1_300) + " 끝표시", "[9:59] 다음 줄"]
        let parts = MeetingSummarizer.parts(lines, limit: MeetingSummarizer.transcriptLimit(budget: budget))
        XCTAssertGreaterThan(parts.count, 1)
        XCTAssertEqual(parts.flatMap { $0 }.joined(), lines.joined())
        // Two hundred characters of a title can be far more bytes than its share of a request, so it is cut by bytes.
        let family = "\u{1F468}\u{200D}\u{1F469}\u{200D}\u{1F467}\u{200D}\u{1F466}"
        for full in ["주간 회의", String(repeating: "가", count: 200), String(repeating: family, count: 200), String(repeating: "\"", count: 200)] {
            let title = MeetingSummarizer.title(full)
            XCTAssertFalse(title.isEmpty)
            XCTAssertTrue(full.hasPrefix(title))
            var sent = ""
            for (index, part) in parts.enumerated() {
                let request = try MeetingSummarizer.request(title: title, part: index + 1, of: parts.count, transcript: part)
                XCTAssertLessThanOrEqual(request.count, budget)
                let payload = try XCTUnwrap(JSONSerialization.jsonObject(with: request) as? [String: Any])
                XCTAssertEqual(payload["title"] as? String, title)
                sent += payload["transcript"] as? String ?? ""
            }
            XCTAssertTrue(sent.contains("끝표시"))
            XCTAssertTrue(sent.contains("다음 줄"))
        }
        XCTAssertEqual(MeetingSummarizer.title("주간 회의"), "주간 회의")
        XCTAssertEqual(MeetingSummarizer.title(String(repeating: "가", count: 200)).count, 149)
        XCTAssertEqual(MeetingSummarizer.title(String(repeating: family, count: 200)).count, 17)
        // No provider's budget is small enough for the floor under the transcript's share to raise it.
        for kind in AIProviderKind.allCases {
            XCTAssertEqual(MeetingSummarizer.transcriptLimit(budget: kind.budget.bytes), kind.budget.bytes - 512)
        }
    }

    func testPiecesOfALongLineEndAfterASpaceAndLoseNothing() {
        let line = Array(repeating: "회의록을 정리합니다.", count: 200).joined(separator: " ")
        let pieces = MeetingSummarizer.pieces(line, limit: 1_000)
        XCTAssertGreaterThan(pieces.count, 1)
        XCTAssertEqual(pieces.joined(), line)
        XCTAssertTrue(pieces.allSatisfy { MeetingSummarizer.jsonBytes($0.unicodeScalars) <= 1_000 })
        XCTAssertTrue(pieces.dropLast().allSatisfy { $0.hasSuffix(" ") })
        XCTAssertEqual(MeetingSummarizer.pieces("short line", limit: 1_000), ["short line"])
        // Without a space the cut falls between two characters, never inside one.
        let faces = String(repeating: "🙂", count: 400)
        XCTAssertEqual(MeetingSummarizer.pieces(faces, limit: 1_001).map(\.count), [250, 150])
    }

    /// The budget is kept against the request as it is written, where a quote or a slash takes two bytes.
    func testRequestBytesAreCountedAsTheyAreWritten() throws {
        let text = "He said \"yes\" / no \\ tab\there, 한글 🙂 \u{01} end"
        let written = try JSONSerialization.data(withJSONObject: [text]).count - 4
        XCTAssertEqual(MeetingSummarizer.jsonBytes(text.unicodeScalars), written)
    }
}
