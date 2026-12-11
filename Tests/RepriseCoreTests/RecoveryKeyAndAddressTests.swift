import CryptoKit
import XCTest
@testable import RepriseCore

final class RecoveryKeyAndAddressTests: XCTestCase {
    private func bytes(_ key: SymmetricKey) -> Data { key.withUnsafeBytes { Data($0) } }

    func testRecoveryKeyRoundTripsAndCatchesTypingMistakes() throws {
        let key = SymmetricKey(data: Data((0..<32).map { UInt8($0 * 7 & 0xFF) }))
        let text = RecoveryKey.encode(key)
        XCTAssertTrue(text.hasPrefix("R1-"))
        XCTAssertEqual(text.split(separator: "-").count, 12)
        XCTAssertEqual(bytes(try RecoveryKey.decode(text)), bytes(key))
        // Lowercase, spaces instead of dashes and look-alike letters still read back.
        let relaxed = text.lowercased().replacingOccurrences(of: "-", with: " ").replacingOccurrences(of: "1", with: "l")
        XCTAssertEqual(bytes(try RecoveryKey.decode(relaxed)), bytes(key))
        var changed = Array(text)
        changed[10] = changed[10] == "0" ? "2" : "0"
        XCTAssertThrowsError(try RecoveryKey.decode(String(changed))) { XCTAssertEqual($0 as? RecoveryKey.Failure, .checksum) }
        XCTAssertThrowsError(try RecoveryKey.decode(String(text.dropLast()))) { XCTAssertEqual($0 as? RecoveryKey.Failure, .malformed) }
        XCTAssertThrowsError(try RecoveryKey.decode("not a key")) { XCTAssertEqual($0 as? RecoveryKey.Failure, .malformed) }
    }

    /// The recovery key is checked against the library before it is kept, also when the library's
    /// folder is reached through a link, as the temporary folder is.
    func testTheKeyCheckOpensALibraryReachedThroughALink() throws {
        let base = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-unlock-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: base) }
        let library = base.appendingPathComponent("library"), link = base.appendingPathComponent("link")
        try FileManager.default.createDirectory(at: library, withIntermediateDirectories: true)
        let store = try MomentStore(root: library, keys: testKeys)
        try FileManager.default.createSymbolicLink(at: link, withDestinationURL: library)
        withExtendedLifetime(store) {
            XCTAssertTrue(MomentStore.canUnlock(root: link, keys: testKeys))
            XCTAssertFalse(MomentStore.canUnlock(root: link, keys: VaultKeys.ephemeral()))
            XCTAssertFalse(MomentStore.canUnlock(root: base.appendingPathComponent("missing"), keys: testKeys))
        }
    }

    func testBrowserAddressesKeepPagesAndDropSecrets() {
        XCTAssertEqual(BrowserAddress.sanitized(" https://user:pw@www.example.com/path?q=reprise&access_token=abc&code=1&page=2#section "),
                       "https://www.example.com/path?q=reprise&page=2")
        XCTAssertEqual(BrowserAddress.sanitized("https://example.com/reset?Session=1&SIG=2"), "https://example.com/reset")
        for other in ["file:///Users/me/notes.txt", "javascript:alert(1)", "about:blank", "chrome://settings", "not a url"] {
            XCTAssertNil(BrowserAddress.sanitized(other), other)
        }
        XCTAssertEqual(BrowserAddress.short("https://www.example.com/docs/page?x=1"), "example.com/docs/page")
        XCTAssertEqual(BrowserAddress.short("https://example.com/"), "example.com")
    }

    /// What lets someone into a meeting, a shared file or a signed-in session is left out of a saved address.
    func testAddressesDropJoinPasswordsShareKeysAndSessionIDs() throws {
        XCTAssertEqual(BrowserAddress.sanitized("https://us02web.zoom.us/j/81234567890?pwd=abc123&zak=xyz&tk=t1&uname=Kim"),
                       "https://us02web.zoom.us/j/81234567890?uname=Kim")
        XCTAssertEqual(BrowserAddress.sanitized("https://www.dropbox.com/scl/fi/abc/plan.pdf?rlkey=k1&dl=0"),
                       "https://www.dropbox.com/scl/fi/abc/plan.pdf?dl=0")
        XCTAssertEqual(BrowserAddress.sanitized("https://drive.google.com/file/d/1a/view?resourcekey=0-x&usp=sharing"),
                       "https://drive.google.com/file/d/1a/view?usp=sharing")
        XCTAssertEqual(BrowserAddress.sanitized("https://example.com/join?Passcode=1234&access_key=A1&room=7"),
                       "https://example.com/join?room=7")
        XCTAssertEqual(BrowserAddress.sanitized("https://example.com/app/page;jsessionid=ABC123;v=2/list?x=1"),
                       "https://example.com/app/page;v=2/list?x=1")
        // A name that only ends like a key still says which page this is.
        XCTAssertEqual(BrowserAddress.sanitized("https://wiki.example.com/pages/viewpage.action?spaceKey=ENG&title=Plan"),
                       "https://wiki.example.com/pages/viewpage.action?spaceKey=ENG&title=Plan")
        // The page to open after signing in is an address too, and can carry a secret of its own.
        let nested = try XCTUnwrap(BrowserAddress.sanitized(
            "https://example.com/login?next=https%3A%2F%2Fapp.example.com%2Fcb%3Ftoken%3Dabc%26tab%3D2&lang=en"))
        let items = URLComponents(string: nested)?.queryItems ?? []
        XCTAssertEqual(items.first { $0.name == "next" }?.value, "https://app.example.com/cb?tab=2")
        XCTAssertEqual(items.first { $0.name == "lang" }?.value, "en")
    }
}
