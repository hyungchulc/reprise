import Foundation
import XCTest
@testable import RepriseCore

final class MomentStoreTests: XCTestCase {
    private func temporaryRoot() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("RepriseStorageTests-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        addTeardownBlock { try? FileManager.default.removeItem(at: root) }
        return root
    }

    func testClosingTheLibraryStopsLateStorageQueriesAndPreservesSavedRows() async throws {
        let root = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        try await store.insert(Moment(id: "saved-before-quit", appName: "Fixture", byteCount: 32))
        let before = try await store.stats()
        XCTAssertEqual(before.storedBytes, 32)

        await store.closeForShutdown()
        await store.closeForShutdown()  // Both normal quit and the updater can ask to close.
        do {
            _ = try await store.stats(after: before)
            XCTFail("A late refresh must not query a closed database")
        } catch MomentStoreError.closed { }
        do {
            _ = try await store.prune(retentionDays: 1, maxBytes: 1)
            XCTFail("A late prune must not query or modify a closed database")
        } catch MomentStoreError.closed { }

        let reopened = try MomentStore(root: root, keys: testKeys)
        let after = try await reopened.stats()
        XCTAssertEqual(after.momentCount, 1)
        XCTAssertEqual(after.storedBytes, before.storedBytes)
    }

    /// AppKit asks whether to quit on the main thread, where the close cannot be awaited.
    @MainActor func testClosingFromTheMainThreadWithoutAwaitingStopsLateQueriesAndPreservesSavedRows() async throws {
        let root = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        try await store.insert(Moment(id: "saved-before-quit", appName: "Fixture", byteCount: 32))

        XCTAssertTrue(store.closeForShutdown(waitingAtMost: 10), "An idle library closes while the main thread waits")
        XCTAssertTrue(store.closeForShutdown(waitingAtMost: 10), "A second close has nothing left to do")
        do {
            _ = try await store.stats()
            XCTFail("A late refresh must not query a closed database")
        } catch MomentStoreError.closed { }

        let reopened = try MomentStore(root: root, keys: testKeys)
        let after = try await reopened.stats()
        XCTAssertEqual(after.momentCount, 1)
        XCTAssertEqual(after.storedBytes, 32)
    }

    /// A library still at work when AppKit asks is not closed under that work. The wait says no,
    /// the work ends on an open library, and the close that the quit then awaits still lands.
    @MainActor func testABusyLibraryOutlastsTheMainThreadsWaitAndClosesAfterItsWork() async throws {
        let root = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        try await store.insert(Moment(id: "saved-before-quit", appName: "Fixture", byteCount: 32))

        let entered = DispatchSemaphore(value: 0), release = DispatchSemaphore(value: 0)
        let work = Task.detached { try await holdLibrary(store, entered: entered, release: release) }
        XCTAssertTrue(arrives(entered, within: 30), "The fixture holds the store's actor")
        XCTAssertFalse(store.closeForShutdown(waitingAtMost: 0.2), "A busy library does not close within the wait")
        release.signal()
        let read = try await work.value
        XCTAssertEqual(read.storedBytes, 32, "Work that was running reads an open library to its end")

        await store.closeForShutdown()
        do {
            _ = try await store.stats()
            XCTFail("A late refresh must not query a closed database")
        } catch MomentStoreError.closed { }

        let reopened = try MomentStore(root: root, keys: testKeys)
        let after = try await reopened.stats()
        XCTAssertEqual(after.momentCount, 1)
        XCTAssertEqual(after.storedBytes, 32)
    }

    /// When mixing fails, a meeting keeps the others' audio in a file of its own. Deleting the meeting removes that too.
    func testDeletingAMeetingRemovesTheSystemAudioKeptBesideIt() async throws {
        let root = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        let meetings = root.appendingPathComponent("meetings")
        try FileManager.default.createDirectory(at: meetings, withIntermediateDirectories: true)
        for name in ["one.mic.m4a", "one.system.m4a", "two.m4a", "two.system.m4a"] {
            try Data("audio".utf8).write(to: meetings.appendingPathComponent(name))
        }
        try await store.insert(Moment(id: "one", appName: "Meeting", videoPath: "meetings/one.mic.m4a", kind: "meeting"))
        try await store.insert(Moment(id: "two", appName: "Meeting", videoPath: "meetings/two.m4a", kind: "meeting"))
        try await store.delete(ids: ["one"])
        let left = try FileManager.default.contentsOfDirectory(atPath: meetings.path).sorted()
        XCTAssertEqual(left, ["two.m4a", "two.system.m4a"], "Only the deleted meeting's own files go")
    }

    /// Two meetings that use one microphone file share the system audio beside it as well.
    func testSystemAudioBesideASharedMicrophoneFileGoesWithTheLastMeeting() async throws {
        let root = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        let meetings = root.appendingPathComponent("meetings")
        try FileManager.default.createDirectory(at: meetings, withIntermediateDirectories: true)
        for name in ["shared.mic.m4a", "shared.system.m4a"] {
            try Data("audio".utf8).write(to: meetings.appendingPathComponent(name))
        }
        try await store.insert(Moment(id: "one", appName: "Meeting", videoPath: "meetings/shared.mic.m4a", kind: "meeting"))
        try await store.insert(Moment(id: "two", appName: "Meeting", videoPath: "meetings/shared.mic.m4a", kind: "meeting"))
        try await store.delete(ids: ["one"])
        var left = try FileManager.default.contentsOfDirectory(atPath: meetings.path).sorted()
        XCTAssertEqual(left, ["shared.mic.m4a", "shared.system.m4a"], "Both files stay while a meeting still uses them")
        try await store.delete(ids: ["two"])
        left = try FileManager.default.contentsOfDirectory(atPath: meetings.path).sorted()
        XCTAssertEqual(left, [], "Both files go with the last meeting that used them")
    }

    /// A transcription that was interrupted keeps its partial text only for a meeting that had none.
    func testAnInterruptedTranscriptionDoesNotReplaceATranscript() {
        let fresh = Moment(appName: "Meeting", kind: "meeting")
        let transcribed = Moment(appName: "Meeting", text: "The whole meeting.", kind: "meeting")
        XCTAssertTrue(fresh.takesTranscript("The first half", interrupted: true))
        XCTAssertFalse(transcribed.takesTranscript("The first half", interrupted: true))
        XCTAssertTrue(transcribed.takesTranscript("A new transcript.", interrupted: false))
        XCTAssertFalse(transcribed.takesTranscript("", interrupted: false))
        XCTAssertFalse(fresh.takesTranscript("", interrupted: true))
    }

    func testPersistenceTimeRangeReopeningAndBookmarkCache() async throws {
        let root = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        let timestamp = Date(timeIntervalSince1970: 1_700_000_000)
        let first = Moment(id: "first", timestamp: timestamp, appName: "Editor", text: "original text\0tail", videoPath: "clips/screen.mov", videoOffset: 4.5, byteCount: 12)
        try await store.insert(first)
        // A recording nearer than any screen: the timeline steps past it and opens it only from its lane.
        try await store.insert(Moment(id: "recording", timestamp: timestamp.addingTimeInterval(-50), appName: "Meeting", text: "", kind: "meeting"))
        try await store.insert(Moment(id: "later", timestamp: timestamp.addingTimeInterval(1), appName: "Browser", text: "later text"))
        _ = try await store.moment(id: "first")
        let reopened = try MomentStore(root: root, keys: testKeys)
        let found = try await reopened.moment(id: "first")
        XCTAssertEqual(found, first)
        let range = try await reopened.query(MomentQuery(since: timestamp, until: timestamp))
        XCTAssertEqual(range.map(\.id), ["first"])
        let page = try await reopened.query(MomentQuery(limit: 1, offset: 1))
        XCTAssertEqual(page.map(\.id), ["first"])
        let nearestBefore = try await reopened.nearest(to: timestamp.addingTimeInterval(-100))
        let nearestAfter = try await reopened.nearest(to: timestamp.addingTimeInterval(100))
        let nearestTie = try await reopened.nearest(to: timestamp.addingTimeInterval(0.5))
        let nearestExact = try await reopened.nearest(to: timestamp.addingTimeInterval(1))
        XCTAssertEqual(nearestBefore?.id, "first")
        XCTAssertEqual(nearestAfter?.id, "later")
        XCTAssertEqual(nearestTie?.id, "first")
        XCTAssertEqual(nearestExact?.id, "later")
        try await reopened.setBookmarked(id: "first", value: true)
        let bookmarked = try await reopened.moment(id: "first")
        XCTAssertEqual(bookmarked?.isBookmarked, true)
        let crossConnection = try await store.moment(id: "first")
        XCTAssertEqual(crossConnection?.isBookmarked, true)
        let bookmarks = try await reopened.query(MomentQuery(appName: "Editor", bookmarkedOnly: true, kind: "screen"))
        XCTAssertEqual(bookmarks.map(\.id), ["first"])
        var updated = first
        updated.text = "replacement content"
        try await reopened.insert(updated)
        let oldMatches = try await reopened.query(MomentQuery(text: "original"))
        let newMatches = try await reopened.query(MomentQuery(text: "replacement"))
        XCTAssertTrue(oldMatches.isEmpty)
        XCTAssertEqual(newMatches.map(\.id), ["first"])
        try await reopened.delete(ids: ["first"])
        let deleted = try await reopened.moment(id: "first")
        XCTAssertNil(deleted)
        let deletedMatches = try await reopened.query(MomentQuery(text: "replacement"))
        XCTAssertTrue(deletedMatches.isEmpty)

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try XCTUnwrap(TimeZone(identifier: "Europe/Stockholm"))
        let localDay = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 10, day: 25)))
        let interval = try XCTUnwrap(calendar.dateInterval(of: .day, for: localDay))
        XCTAssertEqual(interval.duration, 25 * 3_600)
        let firstTwoThirty = interval.start.addingTimeInterval(2.5 * 3_600)
        let secondTwoThirty = interval.start.addingTimeInterval(3.5 * 3_600)
        XCTAssertEqual(calendar.component(.hour, from: firstTwoThirty), 2)
        XCTAssertEqual(calendar.component(.hour, from: secondTwoThirty), 2)
        try await reopened.insert(Moment(id: "dst-first", timestamp: firstTwoThirty, appName: "Calendar"))
        try await reopened.insert(Moment(id: "dst-second", timestamp: secondTwoThirty, appName: "Calendar"))
        try await reopened.insert(Moment(id: "next-midnight", timestamp: interval.end, appName: "Calendar"))
        // Query's until is inclusive, so use the preceding representable instant for a half-open local day.
        let dayQuery = MomentQuery(since: interval.start, until: Date(timeIntervalSince1970: interval.end.timeIntervalSince1970.nextDown))
        let dayMoments = try await reopened.query(dayQuery)
        XCTAssertEqual(dayMoments.map(\.id), ["dst-second", "dst-first"])
        let reopenedTime = try await reopened.nearest(to: secondTwoThirty)
        XCTAssertEqual(reopenedTime?.id, "dst-second")
        try await reopened.delete(ids: ["later", "dst-first", "dst-second", "next-midnight"])
        let emptyNearest = try await reopened.nearest(to: localDay)
        XCTAssertNil(emptyNearest)
    }

    func testSearchTreatsOperatorsQuotesAndPunctuationAsLiteralTokens() async throws {
        let store = try MomentStore(root: temporaryRoot(), keys: testKeys)
        try await store.insert(Moment(id: "literal", appName: "Notes", windowTitle: "Plan", text: "alpha OR beta don't 안녕"))
        try await store.insert(Moment(id: "other", appName: "Notes", text: "alpha gamma"))
        let operators = try await store.query(MomentQuery(text: "alpha OR beta"))
        XCTAssertEqual(operators.map(\.id), ["literal"])
        let punctuation = try await store.query(MomentQuery(text: "\"alpha\" : (beta*)"))
        XCTAssertEqual(punctuation.map(\.id), ["literal"])
        let unicode = try await store.query(MomentQuery(text: "don't 안녕"))
        XCTAssertEqual(unicode.map(\.id), ["literal"])
        for malformed in ["\"", "***", "NEAR(", "x' OR 1=1 --", "AND NOT", "{text}:"] {
            _ = try await store.query(MomentQuery(text: malformed))
        }
        let emptySyntax = try await store.query(MomentQuery(text: "\"***():"))
        XCTAssertTrue(emptySyntax.isEmpty)
    }

    func testWordsMatchWithKoreanParticlesAndPageAddressesAreSearchable() async throws {
        let store = try MomentStore(root: temporaryRoot(), keys: testKeys)
        try await store.insert(Moment(id: "korean", appName: "Notes", text: "내일 회의에서 예산을 정하자"))
        try await store.insert(Moment(id: "page", appName: "Safari", windowTitle: "Docs", text: "Overview",
                                      url: "https://developer.apple.com/documentation/foundationmodels?token=secret#top"))
        let particle = try await store.query(MomentQuery(text: "회의 예산"))
        XCTAssertEqual(particle.map(\.id), ["korean"])
        let address = try await store.query(MomentQuery(text: "foundationmodels"))
        XCTAssertEqual(address.map(\.id), ["page"])
        let saved = try await store.moment(id: "page")
        XCTAssertEqual(saved?.url, "https://developer.apple.com/documentation/foundationmodels")
        let short = try await store.query(MomentQuery(text: "doc"))
        XCTAssertTrue(short.isEmpty, "Short Latin words match whole words only")
    }

    func testDeletionPreservesSharedMediaAndRejectsEscapesIncludingReplacedSymlink() async throws {
        let root = try temporaryRoot()
        let outside = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        let shared = root.appendingPathComponent("shared.bin")
        try Data([1, 2, 3]).write(to: shared)
        try await store.insert(Moment(id: "a", appName: "Test", imagePath: "./shared.bin"))
        try await store.insert(Moment(id: "b", appName: "Test", videoPath: "shared.bin"))
        try await store.delete(ids: ["a", "missing", "a"])
        XCTAssertTrue(FileManager.default.fileExists(atPath: shared.path))
        try await store.delete(ids: ["b"])
        XCTAssertFalse(FileManager.default.fileExists(atPath: shared.path))

        let folder = root.appendingPathComponent("media")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        try Data([4]).write(to: folder.appendingPathComponent("keep.bin"))
        let protected = outside.appendingPathComponent("keep.bin")
        try Data([9]).write(to: protected)
        try await store.insert(Moment(id: "replace", appName: "Test", imagePath: "media/keep.bin"))
        try FileManager.default.removeItem(at: folder)
        try FileManager.default.createSymbolicLink(at: folder, withDestinationURL: outside)
        try await store.delete(ids: ["replace"])
        XCTAssertEqual(try Data(contentsOf: protected), Data([9]))
        for path in ["../keep.bin", protected.path, "media/keep.bin", "./library.sqlite", "x/../library.sqlite", "a\0b"] {
            do {
                try await store.insert(Moment(appName: "Test", imagePath: path))
                XCTFail("Accepted unsafe path \(path)")
            } catch is MomentStoreError { }
        }
        let remaining = try await store.stats()
        XCTAssertEqual(remaining.momentCount, 0)
    }

    /// After a capture the count reads only the new moments; it must match a full count.
    /// The mark of where screens without the menu bar begin is set once per library.
    func testScreensWithoutMenuBarBeginAtTheLibrarysFirstOpening() throws {
        let root = try temporaryRoot(), before = Date()
        let first = try XCTUnwrap(try MomentStore(root: root, keys: testKeys).screensWithoutMenuBarSince)
        XCTAssertEqual(first.timeIntervalSince1970, before.timeIntervalSince1970, accuracy: 5)
        Thread.sleep(forTimeInterval: 0.05)
        XCTAssertEqual(try MomentStore(root: root, keys: testKeys).screensWithoutMenuBarSince, first)
        XCTAssertNil(try MomentStore(root: root, readOnly: true, keys: testKeys).screensWithoutMenuBarSince)
    }

    func testStatsAfterNewMomentsMatchAFullCount() async throws {
        let store = try MomentStore(root: try temporaryRoot(), keys: testKeys)
        let start = Date(timeIntervalSince1970: 1_800_000_000)
        try await store.insert(Moment(id: "a", timestamp: start, appName: "Notes", byteCount: 10))
        try await store.insert(Moment(id: "b", timestamp: start.addingTimeInterval(3), appName: "browser", byteCount: 20))
        let known = try await store.stats()
        try await store.insert(Moment(id: "c", timestamp: start.addingTimeInterval(6), appName: "Mail", byteCount: 30))
        try await store.insert(Moment(id: "d", timestamp: start.addingTimeInterval(9), appName: "Notes", byteCount: 40))
        let counted = try await store.stats(after: known), full = try await store.stats()
        XCTAssertEqual(counted.momentCount, full.momentCount)
        XCTAssertEqual(counted.storedBytes, full.storedBytes)
        XCTAssertEqual(counted.newest, full.newest)
        XCTAssertEqual(counted.oldest, full.oldest)
        XCTAssertEqual(counted.apps, full.apps)
        let unchanged = try await store.stats(after: full)
        XCTAssertEqual(unchanged.momentCount, full.momentCount)
    }

    func testRetentionAndBudgetPreserveBookmarksAndReportStats() async throws {
        let root = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        let now = Date()
        try await store.insert(Moment(id: "old", timestamp: now.addingTimeInterval(-10 * 86_400), appName: "A", byteCount: 50))
        try await store.insert(Moment(id: "bookmark", timestamp: now.addingTimeInterval(-20 * 86_400), appName: "B", isBookmarked: true, byteCount: 30))
        try await store.insert(Moment(id: "recent", timestamp: now, appName: "C", byteCount: 40))
        let ageRemoved = try await store.prune(retentionDays: 7, maxBytes: 100)
        XCTAssertEqual(ageRemoved, 1)
        let budgetRemoved = try await store.prune(retentionDays: 7, maxBytes: 10)
        XCTAssertEqual(budgetRemoved, 1)
        let stats = try await store.stats()
        XCTAssertEqual(stats.momentCount, 1)
        XCTAssertEqual(stats.storedBytes, 30)
        XCTAssertGreaterThan(stats.databaseBytes, 0)
        XCTAssertEqual(stats.apps, ["B"])
        XCTAssertEqual(try XCTUnwrap(stats.oldest).timeIntervalSince1970, now.addingTimeInterval(-20 * 86_400).timeIntervalSince1970, accuracy: 0.000001)
        XCTAssertEqual(stats.newest, stats.oldest)
        let bookmark = try await store.moment(id: "bookmark")
        XCTAssertEqual(bookmark?.isBookmarked, true)
    }

    func testUsageUnknownMetricsAndExportAllPagesWithFilters() async throws {
        let root = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        let date = Date(timeIntervalSince1970: 1_700_000_000)
        try await store.recordUsage(UsageEntry(id: "unknown", timestamp: date, provider: "local", model: "test", durationSeconds: 1.25, succeeded: false))
        try await store.recordUsage(UsageEntry(id: "measured", timestamp: date.addingTimeInterval(1), provider: "local", model: "test", inputTokens: 123, outputTokens: 45, costUSD: 0.5))
        let usage = try await store.usage(since: nil)
        XCTAssertEqual(usage.map(\.id), ["measured", "unknown"])
        XCTAssertNil(usage.last?.inputTokens)
        XCTAssertNil(usage.last?.costUSD)
        XCTAssertEqual(usage.last?.succeeded, false)
        let recentUsage = try await store.usage(since: date.addingTimeInterval(0.5))
        XCTAssertEqual(recentUsage.map(\.id), ["measured"])
        for index in 0..<1_003 {
            try await store.insert(Moment(id: "m-\(index)", timestamp: date.addingTimeInterval(Double(index)), appName: "Export", text: "needle"))
        }
        try await store.insert(Moment(id: "excluded", appName: "Other", text: "needle"))
        let export = root.appendingPathComponent("export.json")
        try await store.export(to: export, query: MomentQuery(text: "needle", appName: "Export", limit: 1))
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let moments = try decoder.decode([Moment].self, from: Data(contentsOf: export))
        XCTAssertEqual(moments.count, 1_003)
        XCTAssertEqual(moments.first?.id, "m-1002")
        XCTAssertEqual(moments.last?.id, "m-0")
        XCTAssertEqual(Set(moments.map(\.id)).count, moments.count)
        XCTAssertTrue(moments.allSatisfy { $0.appName == "Export" })
        let attributes = try FileManager.default.attributesOfItem(atPath: export.path)
        XCTAssertEqual((attributes[.posixPermissions] as? NSNumber)?.intValue, 0o600,
                       "Explicit export is plaintext, so it should be readable only by the account that requested it")
        try await store.export(to: export, query: MomentQuery(text: "needle", appName: "Export", offset: 1_001))
        let tail = try decoder.decode([Moment].self, from: Data(contentsOf: export))
        XCTAssertEqual(tail.map(\.id), ["m-1", "m-0"])
        do {
            try await store.export(to: root.appendingPathComponent("library.sqlite"), query: MomentQuery())
            XCTFail("Export overwrote the live database")
        } catch is MomentStoreError { }
        let afterRejectedExport = try await store.stats()
        XCTAssertEqual(afterRejectedExport.momentCount, 1_004)
    }

    func testWorkLeftByAnInterruptedTranscriptionIsRemoved() async throws {
        let root = try temporaryRoot()
        let store = try MomentStore(root: root, keys: testKeys)
        let files = FileManager.default
        let meetings = root.appendingPathComponent("meetings")
        try files.createDirectory(at: meetings, withIntermediateDirectories: true)
        let recording = meetings.appendingPathComponent("kept.m4a")
        try Data("audio".utf8).write(to: recording)
        // One transcription ended without removing its folder, as when Reprise quits midway. One is
        // running. One folder is written by a version that does not lock it.
        let abandoned: URL
        do {
            let ended = try TranscriptionWork(beside: recording)
            abandoned = ended.directory
        }
        let running = try TranscriptionWork(beside: recording)
        let unlocked = meetings.appendingPathComponent(".transcript-unlocked")
        try files.createDirectory(at: unlocked, withIntermediateDirectories: true)
        for folder in [abandoned, running.directory, unlocked] {
            try Data("recording in the clear".utf8).write(to: folder.appendingPathComponent("source.m4a"))
        }
        // Everything looks two hours old, as after the Mac slept. Only the unlocked folder was written
        // just now, as it is with every chunk of a running transcription.
        let past = Date().addingTimeInterval(-7_200)
        for old in [abandoned.appendingPathComponent("source.m4a"), abandoned, running.directory.appendingPathComponent("source.m4a"),
                    running.directory, unlocked.appendingPathComponent("source.m4a"), recording] {
            try files.setAttributes([.modificationDate: past], ofItemAtPath: old.path)
        }

        let reclaimed = await store.removeAbandonedWork()
        XCTAssertEqual(reclaimed, Int64("recording in the clear".utf8.count))
        XCTAssertFalse(files.fileExists(atPath: abandoned.path), "The unencrypted copy of an interrupted transcription is removed with its folder")
        XCTAssertTrue(files.fileExists(atPath: running.directory.appendingPathComponent("source.m4a").path), "Work that a running transcription holds is kept however old it looks")
        XCTAssertTrue(files.fileExists(atPath: unlocked.appendingPathComponent("source.m4a").path), "Work written lately may still be in use")
        XCTAssertTrue(files.fileExists(atPath: recording.path), "A recording is kept even when no memory points at it")

        running.remove()
        XCTAssertFalse(files.fileExists(atPath: running.directory.path))
    }

    func testAWorkFolderThatCannotBeLockedIsNotUsed() throws {
        let files = FileManager.default
        let meetings = try temporaryRoot().appendingPathComponent("meetings")
        try files.createDirectory(at: meetings, withIntermediateDirectories: true)
        let recording = meetings.appendingPathComponent("kept.m4a")
        try Data("audio".utf8).write(to: recording)

        // Without its lock a folder would look abandoned to cleanup, so none is handed out.
        struct NoLock: Error {}
        XCTAssertThrowsError(try TranscriptionWork(beside: recording) { _ in throw NoLock() }) { XCTAssertTrue($0 is NoLock) }
        XCTAssertEqual(try files.contentsOfDirectory(atPath: meetings.path), ["kept.m4a"], "The folder made for the work is removed again, and nothing else")

        // What cannot be opened as a folder is not locked, and a folder is locked once.
        XCTAssertThrowsError(try TranscriptionWork.lock(recording))
        let work = try TranscriptionWork(beside: recording)
        XCTAssertThrowsError(try TranscriptionWork.lock(work.directory))
        work.remove()
        XCTAssertEqual(try files.contentsOfDirectory(atPath: meetings.path), ["kept.m4a"])
    }
}

/// Stands in for work that holds the library, such as a long prune: it stays on the store's actor
/// until released, then reads once more, as that work would.
private func holdLibrary(_ store: isolated MomentStore, entered: DispatchSemaphore, release: DispatchSemaphore) throws -> LibraryStats {
    entered.signal()
    release.wait()
    return try store.stats()
}

private func arrives(_ semaphore: DispatchSemaphore, within seconds: TimeInterval) -> Bool {
    semaphore.wait(timeout: .now() + seconds) == .success
}
