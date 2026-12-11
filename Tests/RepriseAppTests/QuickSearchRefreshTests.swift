import XCTest
import RepriseCore
@testable import Reprise

final class QuickSearchRefreshTests: XCTestCase {
    private func temporaryRoot() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("reprise-quick-search-\(UUID().uuidString)")
    }

    @MainActor func testEditingDraftInvalidatesAnAlreadyRunningLookupBeforeDebounce() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        let now = Date()
        let old = Moment(id: "old", timestamp: now, appName: "Fixture", text: "obsolete")
        let current = Moment(id: "current", timestamp: now, appName: "Fixture", text: "currentneedle")
        try await model.store.insert(current)

        var unblock: CheckedContinuation<Void, Never>?
        let olderRead = Task {
            await model.refreshMatches { _, _ in
                await withCheckedContinuation { unblock = $0 }
                return ([old], 17)
            }
        }
        while unblock == nil { await Task.yield() }
        model.search = "currentneedle"
        unblock?.resume()
        await olderRead.value

        XCTAssertFalse(model.matchingMoments.contains { $0.id == "old" })
        XCTAssertNil(model.searchTimeTotal)
        await model.refreshMatches()
        XCTAssertEqual(model.matchingMoments.map(\.id), ["current"])
    }

    @MainActor func testClosingSearchDiscardsEvenAStillRunningUnfilteredLookup() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        let row = Moment(id: "late", timestamp: Date(), appName: "Fixture")

        var unblock: CheckedContinuation<Void, Never>?
        let lookup = Task {
            await model.refreshMatches { _, _ in
                await withCheckedContinuation { unblock = $0 }
                return ([row], 17)
            }
        }
        while unblock == nil { await Task.yield() }
        model.endSearchSession()
        unblock?.resume()
        await lookup.value

        XCTAssertTrue(model.matchingMoments.isEmpty)
        XCTAssertNil(model.searchTimeTotal)
    }
}
