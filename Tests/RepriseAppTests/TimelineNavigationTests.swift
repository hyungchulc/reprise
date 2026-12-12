import AppKit
import XCTest
import RepriseCore
@testable import Reprise

final class TimelineNavigationTests: XCTestCase {
    func testScrollAxesUseNativeDeltas() {
        XCTAssertEqual(MemoryTimeline.scrollOffset(x: 0, y: -3, precise: true), -12)
        XCTAssertEqual(MemoryTimeline.scrollOffset(x: 0, y: 3, precise: true), 12)
        XCTAssertEqual(MemoryTimeline.scrollOffset(x: 3, y: 1, precise: true), -12)
        XCTAssertEqual(MemoryTimeline.scrollOffset(x: -3, y: 1, precise: true), 12)
        XCTAssertEqual(MemoryTimeline.scrollOffset(x: 0, y: -1, precise: false), -40)
    }

    @MainActor func testContinuousInputLoadsOlderHistoryBeforeGestureEnds() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        for index in 0..<360 {
            try await model.store.insert(Moment(id: "frame-\(index)", timestamp: Date(timeIntervalSince1970: Double(index * 10)), appName: "Fixture"))
        }
        await model.reload()
        XCTAssertEqual(model.moments.count, 200)
        let initialOldest = try XCTUnwrap(model.moments.last?.timestamp)
        var movedBeyondInitialWindow = false
        for index in 0..<85 {
            model.scrollTimeline(x: 0, y: -8, precise: true)
            try await Task.sleep(for: .milliseconds(5))
            if index < 80, let selected = model.selection, selected.timestamp < initialOldest { movedBeyondInitialWindow = true }
        }
        XCTAssertTrue(movedBeyondInitialWindow, "History loading must not debounce forever during a gesture")
        try await settle { abs((model.selection?.timestamp.timeIntervalSince1970 ?? 0) - 870) <= 5 }
        XCTAssertEqual(model.timelineDate?.timeIntervalSince1970, 870)
        let window = try await model.store.timeline(around: Date(timeIntervalSince1970: 1605), countPerSide: 2)
        XCTAssertEqual(window.map(\.id), ["frame-162", "frame-161", "frame-160", "frame-159"])
    }

    @MainActor func testCursorAccumulatesAcrossSparseFramesAndReversesAtBounds() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        for time in [0, 200] {
            try await model.store.insert(Moment(id: "frame-\(time)", timestamp: Date(timeIntervalSince1970: Double(time)), appName: "Fixture"))
        }
        await model.reload()
        for _ in 0..<6 { model.scrollTimeline(x: 0, y: -5, precise: true) }
        XCTAssertEqual(model.timelineDate?.timeIntervalSince1970, 80)
        XCTAssertEqual(model.selection?.id, "frame-0")
        model.scrollTimeline(x: 0, y: -10_000, precise: true)
        XCTAssertEqual(model.timelineDate?.timeIntervalSince1970, 0)
        model.scrollTimeline(x: 0, y: 2.5, precise: true)
        XCTAssertEqual(model.timelineDate?.timeIntervalSince1970, 10)
        model.scrollTimeline(x: 0, y: 10_000, precise: true)
        model.scrollTimeline(x: 0, y: -2.5, precise: true)
        XCTAssertEqual(model.timelineDate?.timeIntervalSince1970, 190)
        model.select(try XCTUnwrap(model.moments.last))
        model.scrollTimeline(x: 0, y: 2.5, precise: true)
        XCTAssertEqual(model.timelineDate?.timeIntervalSince1970, 10)
    }

    @MainActor func testLongRecordingGapMovesDirectlyToAdjacentSession() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        for time in [0, 30, 32_730, 32_760] {
            try await model.store.insert(Moment(id: "frame-\(time)", timestamp: Date(timeIntervalSince1970: Double(time)), appName: "Fixture"))
        }
        await model.reload()
        XCTAssertEqual(model.timelineAxis.positions, [0, 30, 62, 92])
        await model.jump(to: Date(timeIntervalSince1970: 32_730))
        model.scrollTimeline(x: 0, y: -1, precise: true)
        XCTAssertEqual(model.timelineDate?.timeIntervalSince1970, 30)
        XCTAssertEqual(model.selection?.id, "frame-30")
        model.scrollTimeline(x: 0, y: 1, precise: true)
        XCTAssertEqual(model.timelineDate?.timeIntervalSince1970, 32_730)
        XCTAssertEqual(model.selection?.id, "frame-32730")
        model.moveTimeline(from: Date(timeIntervalSince1970: 32_760), by: -80)
        XCTAssertEqual(model.timelineDate?.timeIntervalSince1970, 12)
    }

    @MainActor func testOverviewFillsBothViewportSidesBeyondPreviewWindow() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        model.setTimelineViewport(width: 2_000)
        for index in 0..<1_200 {
            try await model.store.insert(Moment(id: "frame-\(index)", timestamp: Date(timeIntervalSince1970: Double(index * 10)), appName: "Fixture", text: String(repeating: "body ", count: 200)))
        }
        await model.reload()
        XCTAssertEqual(model.moments.count, 200)
        XCTAssertGreaterThan(model.timelineAxis.entries.count, 400)
        await model.jump(to: Date(timeIntervalSince1970: 6_000))
        let center = model.timelineAxis.position(of: try XCTUnwrap(model.timelineDate))
        XCTAssertGreaterThanOrEqual(center, 4_000)
        XCTAssertGreaterThanOrEqual(model.timelineAxis.extent - center, 4_000)
        XCTAssertLessThanOrEqual(model.moments.count, 240, "Wide rail metadata must not load all OCR bodies")
    }

    @MainActor func testManualSelectionWinsOverPendingHistoryLoad() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        for index in 0..<250 {
            try await model.store.insert(Moment(id: "frame-\(index)", timestamp: Date(timeIntervalSince1970: Double(index * 10)), appName: "Fixture"))
        }
        await model.reload()
        let newest = try XCTUnwrap(model.selection)
        model.scrub(to: Date(timeIntervalSince1970: 50))
        await Task.yield()
        model.select(newest)
        try await Task.sleep(for: .milliseconds(80))
        XCTAssertEqual(model.selection?.id, newest.id)
        XCTAssertEqual(model.timelineDate, newest.timestamp)
    }

    @MainActor func testPreviewPublishesWhileInputContinuesAndDropsQueuedIntermediateFrames() async throws {
        var decoded: [String] = []
        var releaseFirst: CheckedContinuation<Void, Never>?
        var releaseLast: CheckedContinuation<Void, Never>?
        let loader = MemoryImageLoader { url, _, _ in
            decoded.append(url.lastPathComponent)
            if decoded.count == 1 { await withCheckedContinuation { releaseFirst = $0 } }
            else { await withCheckedContinuation { releaseLast = $0 } }
            return NSImage(size: NSSize(width: 2, height: 2))
        }
        defer { loader.cancel() }
        loader.request(key: "first", url: URL(fileURLWithPath: "/first"), maxPixels: 4000, keepsPreviousImage: true)
        await Task.yield()
        for index in 0..<50 {
            loader.request(key: "frame-\(index)", url: URL(fileURLWithPath: "/frame-\(index)"), maxPixels: 4000, keepsPreviousImage: true)
        }
        releaseFirst?.resume()
        try await settle { releaseLast != nil }
        XCTAssertEqual(loader.loadedKey, "first", "A completed preview must not be discarded merely because input continues")
        XCTAssertEqual(decoded, ["first", "frame-49"])
        releaseLast?.resume()
        try await settle { loader.loadedKey == "frame-49" }
    }

    @MainActor func testCancelledPreviewCannotPublish() async throws {
        var release: CheckedContinuation<Void, Never>?
        let loader = MemoryImageLoader { _, _, _ in
            await withCheckedContinuation { release = $0 }
            return NSImage(size: NSSize(width: 2, height: 2))
        }
        loader.request(key: "old", url: URL(fileURLWithPath: "/old"), maxPixels: 4000, keepsPreviousImage: true)
        try await settle { release != nil }
        loader.clear()
        release?.resume()
        await Task.yield()
        XCTAssertNil(loader.image)
        XCTAssertEqual(loader.loadedKey, "")
    }

    @MainActor func testScreenThatCannotBeReadDoesNotKeepShowingTheOneBeforeIt() async throws {
        let loader = MemoryImageLoader { url, _, _ in
            url.lastPathComponent == "missing" ? nil : NSImage(size: NSSize(width: 2, height: 2))
        }
        defer { loader.cancel() }
        loader.request(key: "shown", url: URL(fileURLWithPath: "/shown"), maxPixels: 4000, keepsPreviousImage: true)
        try await settle { loader.loadedKey == "shown" }
        XCTAssertNotNil(loader.image)
        loader.request(key: "missing", url: URL(fileURLWithPath: "/missing"), maxPixels: 4000, keepsPreviousImage: true)
        try await settle { loader.image == nil }
        XCTAssertEqual(loader.loadedKey, "")
    }

    /// Latest memory lands on the newest screen from far back and clears the search and filters.
    @MainActor func testLatestShowsTheNewestScreenFromAnOlderWindow() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        for index in 0..<600 {
            try await model.store.insert(Moment(id: "frame-\(index)", timestamp: Date(timeIntervalSince1970: Double(index * 10)),
                                                appName: index.isMultiple(of: 2) ? "Notes" : "Mail"))
        }
        await model.reload()
        await model.jump(to: Date(timeIntervalSince1970: 50))
        XCTAssertFalse(model.moments.contains { $0.id == "frame-599" }, "the loaded window moved to the oldest screens")
        model.appFilter = "Mail"; model.search = "budget"
        await model.showLatest()
        XCTAssertEqual(model.selection?.id, "frame-599")
        XCTAssertEqual(model.timelineDate, model.selection?.timestamp)
        XCTAssertEqual(model.moments.first?.id, "frame-599")
        XCTAssertNil(model.appFilter)
        XCTAssertEqual(model.search, "")
    }

    @MainActor func testFollowingLatestScreenContinuesWhenMeetingIsNewer() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        let first = Moment(id: "first-screen", timestamp: Date(timeIntervalSince1970: 10), appName: "Notes")
        let next = Moment(id: "next-screen", timestamp: Date(timeIntervalSince1970: 20), appName: "Notes")
        let meeting = Moment(id: "meeting", timestamp: Date(timeIntervalSince1970: 30), appName: "Meeting", kind: "meeting")
        try await model.store.insert(first)
        try await model.store.insert(meeting)
        await model.reload()
        XCTAssertEqual(model.selection?.id, first.id)
        XCTAssertEqual(model.stats.newest, meeting.timestamp)

        try await model.store.insert(next)
        await model.reload(preserve: true)
        XCTAssertEqual(model.selection?.id, next.id)
        XCTAssertEqual(model.timelineDate, next.timestamp)
    }

    @MainActor func testOpeningLatestTimelineRefreshesWindowAndPreservesSearchDraft() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        let prior = Moment(id: "older", timestamp: Date(timeIntervalSince1970: 1), appName: "Mail")
        let cached = Moment(id: "cached", timestamp: Date(timeIntervalSince1970: 2), appName: "Notes")
        let fresh = Moment(id: "fresh", timestamp: Date(timeIntervalSince1970: 3), appName: "Calendar")
        try await model.store.insert(prior)
        try await model.store.insert(cached)
        await model.reload()
        model.select(prior)
        model.search = "draft"
        model.appFilter = "Mail"
        try await model.store.insert(fresh)
        await model.reload(preserve: true)
        XCTAssertEqual(model.selection?.id, prior.id, "Background refresh should respect browsing position")

        await model.openLatestTimeline()
        XCTAssertEqual(model.selection?.id, fresh.id)
        XCTAssertEqual(model.timelineDate, fresh.timestamp)
        XCTAssertEqual(model.moments.first?.id, fresh.id)
        XCTAssertEqual(model.search, "draft")
        XCTAssertEqual(model.appFilter, "Mail")
    }

    @MainActor func testBackgroundRefreshDoesNotSupersedeOpeningLatest() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        let older = Moment(id: "older", timestamp: Date(timeIntervalSince1970: 1), appName: "Notes")
        let cached = Moment(id: "cached", timestamp: Date(timeIntervalSince1970: 2), appName: "Notes")
        let captured = Moment(id: "captured", timestamp: Date(timeIntervalSince1970: 3), appName: "Notes")
        try await model.store.insert(older)
        try await model.store.insert(cached)
        await model.reload()
        model.select(older)
        var release: CheckedContinuation<Void, Never>?
        let opening = Task {
            await model.openLatestTimeline { request in
                let snapshot = try await model.store.query(request)
                await withCheckedContinuation { release = $0 }
                return snapshot
            }
        }
        try await settle { release != nil }
        guard let release else { opening.cancel(); return }
        try await model.store.insert(captured)
        await model.reload(preserve: true, afterCapture: true)
        XCTAssertEqual(model.selection?.id, older.id)
        release.resume()
        await opening.value
        XCTAssertEqual(model.selection?.id, captured.id)
    }

    @MainActor func testManualSelectionSupersedesOpeningLatest() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        let older = Moment(id: "older", timestamp: Date(timeIntervalSince1970: 1), appName: "Notes")
        let latest = Moment(id: "latest", timestamp: Date(timeIntervalSince1970: 2), appName: "Notes")
        try await model.store.insert(older)
        try await model.store.insert(latest)
        var release: CheckedContinuation<Void, Never>?
        let opening = Task {
            await model.openLatestTimeline { _ in
                await withCheckedContinuation { release = $0 }
                return [latest]
            }
        }
        try await settle { release != nil }
        guard let release else { opening.cancel(); return }
        model.select(older)
        release.resume()
        await opening.value
        XCTAssertEqual(model.selection?.id, older.id)
    }

    @MainActor func testAnOlderRecordingLookupDoesNotPinItsPanelToNewNavigation() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        let nearby = Moment(id: "meeting-screen", timestamp: Date(timeIntervalSince1970: 100), appName: "Notes")
        let later = Moment(id: "later-screen", timestamp: Date(timeIntervalSince1970: 4000), appName: "Notes")
        let meeting = Moment(id: "meeting", timestamp: nearby.timestamp, appName: "Meeting", kind: "meeting", audioDuration: 60)
        try await model.store.insert(nearby)
        try await model.store.insert(later)
        await model.reload()
        var release: CheckedContinuation<Void, Never>?
        let opened = Task {
            await model.openRecording(meeting) { _ in
                await withCheckedContinuation { release = $0 }
                return nearby
            }
        }
        try await settle { release != nil }
        guard let release else { opened.cancel(); return }
        model.select(later)
        release.resume()
        await opened.value
        XCTAssertEqual(model.selection?.id, later.id)
        XCTAssertNil(model.openRecording, "The old recording must not appear with the newly chosen screen")
    }

    @MainActor func testRecordingCanOpenFromTheRailWithoutAnyScreens() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        let start = Date(timeIntervalSince1970: 100)
        let inside = start.addingTimeInterval(30)
        let meeting = Moment(id: "meeting", timestamp: start, appName: "Meeting", kind: "meeting", audioDuration: 60)
        try await model.store.insert(meeting)
        await model.openRecording(id: meeting.id, at: inside)
        await model.reload(preserve: true)
        XCTAssertEqual(model.openRecording?.id, meeting.id)
        XCTAssertEqual(model.recordingOffset, 30)
        XCTAssertEqual(model.timelineDate, inside)
        XCTAssertNil(model.selection)
    }

    @MainActor func testClosingTheRecordingCancelsItsPendingOpen() async throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        let meeting = Moment(id: "meeting", appName: "Meeting", kind: "meeting")
        var release: CheckedContinuation<Void, Never>?
        let opened = Task {
            await model.openRecording(meeting) { _ in
                await withCheckedContinuation { release = $0 }
                return nil
            }
        }
        try await settle { release != nil }
        guard let release else { opened.cancel(); return }
        model.closeRecording()
        release.resume()
        await opened.value
        XCTAssertNil(model.openRecording)
    }

    @MainActor func testMediaMoveUpdatesBothKindsOfSearchResultsAndTheOpenScreen() throws {
        let root = temporaryRoot()
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        let moved = Moment(id: "moved", appName: "Notes", imagePath: "old.heic", thumbnailPath: "old-thumb.jpg")
        let unchanged = Moment(id: "unchanged", appName: "Mail", imagePath: "keep.heic")
        model.moments = [moved, unchanged]
        model.matchingMoments = [moved]
        model.aiMatches = [unchanged, moved]
        model.select(moved)
        model.refreshDisplayedMedia(affected: [moved.id]) { moment in
            guard moment.id == moved.id else { return moment }
            var updated = moment
            updated.imagePath = ""
            updated.thumbnailPath = "new-thumb.heic"
            updated.videoPath = "archive.mov"
            updated.videoOffset = 45
            return updated
        }
        XCTAssertEqual(model.moments.last, unchanged)
        XCTAssertEqual(model.matchingMoments.first?.thumbnailPath, "new-thumb.heic")
        XCTAssertEqual(model.aiMatches?.last?.videoPath, "archive.mov")
        XCTAssertEqual(model.selection?.videoOffset, 45)
        XCTAssertEqual(model.timelineDate, moved.timestamp)
    }

    private func temporaryRoot() -> URL { FileManager.default.temporaryDirectory.appendingPathComponent("reprise-timeline-\(UUID().uuidString)") }

    @MainActor private func settle(_ condition: () -> Bool) async throws {
        for _ in 0..<100 {
            if condition() { return }
            try await Task.sleep(for: .milliseconds(5))
        }
        XCTFail("Timed out waiting for bounded timeline work")
    }
}
