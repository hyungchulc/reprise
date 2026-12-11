import Foundation
import XCTest
@testable import RepriseCore

final class ChatGPTSignInTests: XCTestCase {
    /// The time limit has to end a Codex that never answers; reading its output alone would wait for it.
    func testASilentCodexIsGivenUpOnAtTheTimeLimit() async throws {
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-silent-codex-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        let codex = folder.appendingPathComponent("codex")
        try Data("#!/bin/sh\nexec /bin/sleep 15\n".utf8).write(to: codex)
        try FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: codex.path)
        let started = Date()
        do {
            _ = try await ChatGPTSignIn.token(codex: codex, timeout: 0.5)
            XCTFail("A Codex that says nothing has no token to give")
        } catch let failure as ChatGPTSignIn.Failure {
            guard case .unavailable = failure else { return XCTFail("\(failure)") }
        }
        XCTAssertLessThan(Date().timeIntervalSince(started), 8, "The call waited for Codex to end instead of for the time limit")
    }
}
