import XCTest
import RepriseCore
@testable import Reprise

final class MemoryDeletionTests: XCTestCase {
    @MainActor func testDeleteAnOlderScreenStaysNearItsTimeAndRemovesSearchMatches() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-delete-\(UUID().uuidString)")
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown(); try? FileManager.default.removeItem(at: root) }
        let older = frame("older", at: 10)
        let target = frame("target", at: 20)
        let newest = frame("newest", at: 2_000)
        for moment in [older, target, newest] { try await model.store.insert(moment) }
        await model.reload()
        model.select(target)
        model.matchingMoments = [target, older]
        model.aiMatches = [newest, target]
        await model.deleteConfirmed(target)
        XCTAssertEqual(model.selection?.id, older.id)
        XCTAssertEqual(model.timelineDate, older.timestamp)
        XCTAssertFalse(model.moments.contains { $0.id == target.id })
        XCTAssertEqual(model.matchingMoments.map(\.id), [older.id])
        XCTAssertEqual(model.aiMatches?.map(\.id), [newest.id])
        let deleted = try await model.store.moment(id: target.id)
        XCTAssertNil(deleted)
    }

    @MainActor func testDeletingAConfirmedScreenPreservesANewerSelection() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-delete-\(UUID().uuidString)")
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown(); try? FileManager.default.removeItem(at: root) }
        let target = frame("confirmed", at: 10)
        let current = frame("current", at: 30)
        let newest = frame("newest", at: 100)
        for moment in [target, current, newest] { try await model.store.insert(moment) }
        await model.reload()
        model.select(target)
        model.select(current)
        await model.deleteConfirmed(target)
        XCTAssertEqual(model.selection?.id, current.id)
        XCTAssertEqual(model.timelineDate, current.timestamp)
        let deleted = try await model.store.moment(id: target.id)
        let retained = try await model.store.moment(id: current.id)
        XCTAssertNil(deleted)
        XCTAssertNotNil(retained)
    }

    @MainActor func testConfirmedRecordingDeletionDoesNotCloseNewSelection() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-delete-\(UUID().uuidString)")
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown(); try? FileManager.default.removeItem(at: root) }
        let first = Moment(id: "first", timestamp: Date(timeIntervalSince1970: 10), appName: "A", kind: "meeting")
        let second = Moment(id: "second", timestamp: Date(timeIntervalSince1970: 40), appName: "B", kind: "meeting")
        for moment in [first, second, frame("near-second", at: 35)] { try await model.store.insert(moment) }
        await model.reload()
        await model.openRecording(first)
        // The confirmation captured first before the selected recording changed.
        await model.openRecording(second)
        let date = model.timelineDate
        await model.deleteConfirmed(first)
        XCTAssertEqual(model.openRecording?.id, second.id)
        XCTAssertEqual(model.timelineDate, date)
        let deleted = try await model.store.moment(id: first.id)
        let retained = try await model.store.moment(id: second.id)
        XCTAssertNil(deleted)
        XCTAssertNotNil(retained)
    }

    @MainActor func testDeletingLastScreenClearsTheTimeline() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-delete-\(UUID().uuidString)")
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown(); try? FileManager.default.removeItem(at: root) }
        let target = frame("only", at: 10)
        try await model.store.insert(target)
        await model.reload()
        await model.deleteConfirmed(target)
        XCTAssertNil(model.selection)
        XCTAssertNil(model.timelineDate)
        XCTAssertTrue(model.timelineAxis.entries.isEmpty)
    }

    private func frame(_ id: String, at seconds: TimeInterval) -> Moment {
        Moment(id: id, timestamp: Date(timeIntervalSince1970: seconds), appName: "Fixture")
    }
}
