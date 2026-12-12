import XCTest
@testable import RepriseCore

final class MeetingSummaryMergeTests: XCTestCase {
    /// A long meeting is summarized in parts and the parts are merged, so every round has to end with fewer of them.
    func testEveryMergeRoundTakesSomeSummariesTogether() {
        // Groups that fit the budget are taken as before.
        XCTAssertEqual(MeetingSummarizer.mergeGroups([1_000, 1_000, 1_000, 1_000], limit: 3_584), [0..<3, 3..<4])
        XCTAssertEqual(MeetingSummarizer.mergeGroups([3_000, 500, 3_000, 500], limit: 3_584), [0..<2, 2..<4])
        XCTAssertEqual(MeetingSummarizer.mergeGroups([500], limit: 3_584), [0..<1])
        XCTAssertEqual(MeetingSummarizer.mergeGroups([], limit: 3_584), [])
        // The on-device budget with summaries of about 2 KB each: no two fit, and they are still merged in pairs.
        XCTAssertEqual(MeetingSummarizer.mergeGroups([2_000, 2_000, 2_000], limit: 3_584), [0..<2, 2..<3])
        XCTAssertEqual(MeetingSummarizer.mergeGroups([2_000, 2_000], limit: 3_584), [0..<2])
        for count in 2...9 {
            XCTAssertLessThan(MeetingSummarizer.mergeGroups(Array(repeating: 5_000, count: count), limit: 3_584).count, count)
        }
    }
}
