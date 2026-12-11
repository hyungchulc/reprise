import XCTest
import RepriseCore
@testable import Reprise

final class CapturePrivacyRulesTests: XCTestCase {
    func testMultilineDraftKeepsItsNewlineAfterPublishingButAcceptsExternalAdditions() {
        let draft = " com.example.First \r\n\t\r\ncom.example.Second\r\ncom.example.First\r\n"
        let entries = CapturePrivacyRules.entries(from: draft)
        XCTAssertEqual(entries, ["com.example.First", "com.example.Second"])
        XCTAssertEqual(CapturePrivacyRules.synchronizedDraft(draft, with: entries), draft)
        XCTAssertEqual(CapturePrivacyRules.synchronizedDraft(draft, with: entries + ["com.example.Third"]),
                       "com.example.First\ncom.example.Second\ncom.example.Third")
    }

    func testPaddedSavedExclusionsMatchWithoutChangingTitleSemantics() {
        var settings = CaptureSettings()
        settings.excludedBundleIDs = ["  com.example.Private\t", "\t", "com.example.Private"]
        settings.excludedTitleTerms = ["  PRIVATE browsing \t", " 인코그니토 ", "\t"]
        let rules = CapturePrivacyRules(settings)
        XCTAssertTrue(rules.excludes(bundleID: "com.example.Private"))
        XCTAssertFalse(rules.excludes(bundleID: "com.example.Private.Other"))
        XCTAssertFalse(rules.excludes(bundleID: ""))
        XCTAssertTrue(rules.excludes(title: "Safari · Private Browsing"))
        XCTAssertTrue(rules.excludes(title: "브라우저 - 인코그니토"))
        XCTAssertFalse(rules.excludes(title: "ordinary title"))
    }

    /// macOS matches bundle IDs without regard to case, so a hand-typed one must too.
    func testBundleIDsMatchWhateverTheirCase() {
        var settings = CaptureSettings()
        settings.excludedBundleIDs = ["com.google.chrome", "COM.EXAMPLE.Notes"]
        let rules = CapturePrivacyRules(settings)
        XCTAssertTrue(rules.excludes(bundleID: "com.google.Chrome"))
        XCTAssertTrue(rules.excludes(bundleID: "com.example.notes"))
        XCTAssertFalse(rules.excludes(bundleID: "com.google.Chrome.helper"))
    }
}
