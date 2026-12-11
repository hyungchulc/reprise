import Foundation
import XCTest
@testable import RepriseCore

/// A screen deleted while its movie is being written must still leave that movie.
final class ArchivePurgeTests: XCTestCase {
    private func temporaryRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-purge-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }

    func testScreenDeletedWhileItsMovieWasEncodingIsQueuedForRemoval() async throws {
        let root = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        let captures = root.appendingPathComponent("captures")
        try FileManager.default.createDirectory(at: captures, withIntermediateDirectories: true)
        let old = Date().addingTimeInterval(-7_200)
        for (index, id) in ["a", "b", "c", "d"].enumerated() {
            try Data("still".utf8).write(to: captures.appendingPathComponent("\(id).heic"))
            try await store.insert(Moment(id: id, timestamp: old.addingTimeInterval(Double(index)), appName: "Editor",
                                          imagePath: "captures/\(id).heic", byteCount: 5))
        }
        func entry(_ id: String, _ offset: Double) -> MomentStore.ArchiveEntry {
            MomentStore.ArchiveEntry(id: id, imagePath: "captures/\(id).heic", offset: offset, byteCount: 5)
        }
        // Nothing was deleted while this movie was written, so nothing is queued.
        let whole = try await store.archive([entry("c", 0), entry("d", 1)], into: "archive/whole.mp4")
        XCTAssertEqual(whole, ["c", "d"])
        let none = try await store.pendingArchivePurges()
        XCTAssertTrue(none.isEmpty)
        // The encoder has read both stills; one is deleted before the rows move to the movie.
        try await store.delete(ids: ["b"], purgeArchivedFrames: true)
        let archived = try await store.archive([entry("a", 0), entry("b", 1)], into: "archive/partial.mp4")
        XCTAssertEqual(archived, ["a"])
        let pending = try await store.pendingArchivePurges()
        XCTAssertEqual(pending, ["archive/partial.mp4"], "The movie still holds the deleted screen's frame")
    }

    func testScreenDeletedWhileItsMovieWasRewrittenIsQueuedForRemoval() async throws {
        let root = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        let old = Date().addingTimeInterval(-7_200)
        let movie = "archive/first.mp4", rewritten = "archive/second.mp4", settled = "archive/third.mp4"
        for (index, id) in ["a", "b", "c"].enumerated() {
            try await store.insert(Moment(id: id, timestamp: old.addingTimeInterval(Double(index)), appName: "Editor",
                                          videoPath: movie, videoOffset: Double(index), byteCount: 5))
        }
        try await store.delete(ids: ["a"], purgeArchivedFrames: true)
        let queued = try await store.pendingArchivePurges()
        XCTAssertEqual(queued, [movie])
        // The purge reads the frames to keep, and one of them is deleted while the new movie is written.
        let kept = try await store.frames(inArchive: movie)
        XCTAssertEqual(kept.map(\.id), ["b", "c"])
        try await store.delete(ids: ["b"], purgeArchivedFrames: true)
        let moves = kept.enumerated().map { index, moment in
            MomentStore.ArchiveMove(id: moment.id, from: moment.videoOffset ?? 0, to: Double(index), byteCount: 5)
        }
        let moved = try await store.replaceArchive(movie, with: rewritten, moves: moves)
        XCTAssertEqual(moved, ["c"])
        let pending = try await store.pendingArchivePurges()
        XCTAssertEqual(pending, [rewritten], "The new movie still holds the screen deleted meanwhile")
        // The next purge finds nothing else deleted and settles the request.
        let left = try await store.frames(inArchive: rewritten)
        XCTAssertEqual(left.map(\.id), ["c"])
        let last = try await store.replaceArchive(rewritten, with: settled, moves: [MomentStore.ArchiveMove(id: "c", from: 1, to: 0, byteCount: 5)])
        XCTAssertEqual(last, ["c"])
        let done = try await store.pendingArchivePurges()
        XCTAssertTrue(done.isEmpty)
    }

    func testAMovieThatCannotBeRewrittenDoesNotHoldUpTheOnesAfterIt() async throws {
        let root = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        let old = Date().addingTimeInterval(-7_200)
        let damaged = "archive/damaged.mp4", gone = "archive/gone.mp4"
        try FileManager.default.createDirectory(at: root.appendingPathComponent("archive"), withIntermediateDirectories: true)
        try Data("not a movie".utf8).write(to: root.appendingPathComponent(damaged))
        for (index, id) in ["a", "b"].enumerated() {
            try await store.insert(Moment(id: id, timestamp: old.addingTimeInterval(Double(index)), appName: "Editor",
                                          videoPath: damaged, videoOffset: Double(index), byteCount: 5))
        }
        // The second movie's file is missing, so its request can be settled without an encoder.
        for (index, id) in ["c", "d"].enumerated() {
            try await store.insert(Moment(id: id, timestamp: old.addingTimeInterval(Double(index + 2)), appName: "Editor",
                                          videoPath: gone, videoOffset: Double(index), byteCount: 5))
        }
        try await store.delete(ids: ["a"], purgeArchivedFrames: true)
        try await store.delete(ids: ["c"], purgeArchivedFrames: true)
        let queued = try await store.pendingArchivePurges()
        XCTAssertEqual(queued, [damaged, gone], "The damaged movie is the first one a pass takes")
        let report = try await FrameArchiver(store: store, root: root).purgeDeletedFrames(quality: FrameArchive.balancedQuality)
        XCTAssertNotNil(report.failure, "The movie that could not be rewritten is reported")
        XCTAssertTrue(report.frames.isEmpty)
        let pending = try await store.pendingArchivePurges()
        XCTAssertEqual(pending, [damaged], "The damaged movie stays queued and the one after it is settled")
        let kept = try await store.moment(id: "b")
        XCTAssertEqual(kept?.videoPath, damaged)
    }
}
