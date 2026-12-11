import AppKit
import AVFoundation
import SwiftUI
import XCTest
@testable import RepriseCore
@testable import Reprise

final class MemoryAudioTests: XCTestCase {
    @MainActor func testAudioOpensSeeksAndReleasesWithoutVideoPlayer() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-audio-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("silence.wav")
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 24_000, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 48_000))
        buffer.frameLength = 48_000
        buffer.floatChannelData?[0].initialize(repeating: 0, count: 48_000)
        do { let file = try AVAudioFile(forWriting: url, settings: format.settings); try file.write(from: buffer) }
        let moment = Moment(appName: "Meeting", windowTitle: "Synthetic recording", text: "Synthetic transcript", videoPath: "silence.wav", kind: "meeting")
        let audio = MemoryAudioPlayer()
        defer { audio.unload() }
        await audio.load(moment: moment, root: root, cipher: testKeys.cipher)
        XCTAssertTrue(audio.canPlay, audio.error ?? "Audio unavailable")
        XCTAssertEqual(audio.duration, 2, accuracy: 0.01)
        XCTAssertFalse(audio.isPlaying, "Opening a recording must not auto-play")
        let recorder = MeetingRecorder(store: try MomentStore(root: root, keys: testKeys), root: root, languages: SpeechLanguages(),
                                       speechModels: LocalSpeechModels(directory: root.appendingPathComponent("Models")))
        let view = NSHostingView(rootView: MemoryAudioPanel(moment: moment, audio: audio, recorder: recorder, transcriptExpanded: .constant(true), transcriptHeight: 160))
        view.frame = NSRect(x: 0, y: 0, width: 620, height: 260)
        view.layoutSubtreeIfNeeded()
        XCTAssertNotNil(view.bitmapImageRepForCachingDisplay(in: view.bounds))
        audio.seek(to: 500); XCTAssertEqual(audio.position, 2)
        audio.seek(to: -5); XCTAssertEqual(audio.position, 0)
        audio.seek(to: .nan); XCTAssertEqual(audio.position, 0)
        audio.togglePlayback(); XCTAssertTrue(audio.isPlaying)
        audio.pause(); XCTAssertFalse(audio.isPlaying)
        // A sealed recording plays through the vault reader without a plaintext copy.
        XCTAssertTrue(try testKeys.cipher.sealFile(at: url))
        await audio.load(moment: moment, root: root, cipher: testKeys.cipher)
        XCTAssertTrue(audio.canPlay, audio.error ?? "Sealed audio unavailable")
        XCTAssertEqual(audio.duration, 2, accuracy: 0.01)
        await audio.load(moment: Moment(appName: "Screen"), root: root, cipher: testKeys.cipher)
        XCTAssertFalse(audio.canPlay)
        XCTAssertEqual(audio.duration, 0)
        XCTAssertFalse(audio.isPlaying)
    }

    /// A point chosen in another recording must not move the recording that is still loaded.
    @MainActor func testAPositionMeantForAnotherRecordingIsNotApplied() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-audio-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("silence.wav")
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 8_000, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_000))
        buffer.frameLength = 16_000
        buffer.floatChannelData?[0].initialize(repeating: 0, count: Int(buffer.frameLength))
        do { let file = try AVAudioFile(forWriting: url, settings: format.settings); try file.write(from: buffer) }
        let first = Moment(id: "first", appName: "Meeting", videoPath: url.lastPathComponent, kind: "meeting")
        let audio = MemoryAudioPlayer()
        defer { audio.unload() }
        XCTAssertFalse(audio.seek(to: 1, inRecording: first.id), "Nothing is loaded yet")
        await audio.load(moment: first, root: root, cipher: testKeys.cipher)
        XCTAssertTrue(audio.canPlay, audio.error ?? "Audio unavailable")
        XCTAssertFalse(audio.seek(to: 1, inRecording: "second"))
        XCTAssertFalse(audio.seek(to: 1, inRecording: nil))
        XCTAssertEqual(audio.position, 0, "The loaded recording stays where it was")
        XCTAssertTrue(audio.seek(to: 1, inRecording: first.id))
        XCTAssertEqual(audio.position, 1)
        audio.unload()
        XCTAssertFalse(audio.seek(to: 1, inRecording: first.id))
    }

    /// A recording that is still loading when another one is chosen must leave that one's position for it.
    @MainActor func testALoadThatWasOvertakenLeavesThePositionForTheNextRecording() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-audio-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("silence.wav")
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 8_000, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_000))
        buffer.frameLength = 16_000
        buffer.floatChannelData?[0].initialize(repeating: 0, count: Int(buffer.frameLength))
        do { let file = try AVAudioFile(forWriting: url, settings: format.settings); try file.write(from: buffer) }
        let first = Moment(id: "first", appName: "Meeting", videoPath: url.lastPathComponent, kind: "meeting")
        let second = Moment(id: "second", appName: "Meeting", videoPath: url.lastPathComponent, kind: "meeting")
        var seeks: [Double] = []
        let audio = MemoryAudioPlayer { item in
            let player = SeekTrackingPlayer(playerItem: item)
            player.onSeek = { seeks.append($0) }
            return player
        }
        defer { audio.unload() }
        // What the memory view holds: the recording that is open and the position chosen in it.
        var current = first.id
        var offset: TimeInterval?
        var takers: [String] = []
        let earlier = Task {
            await audio.open(first, root: root, cipher: testKeys.cipher,
                             waiting: { current == $0 ? offset : nil },
                             used: { offset = nil; takers.append(first.id) })
        }
        var turns = 0
        while !audio.isLoading, turns < 1_000 { await Task.yield(); turns += 1 }
        // The second recording is chosen at 1.5 s while the first is still on its way.
        current = second.id
        offset = 1.5
        earlier.cancel()
        let later = Task {
            await audio.open(second, root: root, cipher: testKeys.cipher,
                             waiting: { current == $0 ? offset : nil },
                             used: { offset = nil; takers.append(second.id) })
        }
        await earlier.value
        await later.value
        XCTAssertTrue(audio.canPlay, audio.error ?? "Audio unavailable")
        XCTAssertEqual(takers, [second.id], "Only the recording the position was chosen for may take it")
        XCTAssertNil(offset)
        XCTAssertEqual(seeks, [1.5], "The second recording starts at the chosen point")
    }

    @MainActor func testNonDragSliderChangesSeekAndDragSeeksOnlyOnce() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-audio-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let url = root.appendingPathComponent("silence.wav")
        let format = try XCTUnwrap(AVAudioFormat(standardFormatWithSampleRate: 8_000, channels: 1))
        let buffer = try XCTUnwrap(AVAudioPCMBuffer(pcmFormat: format, frameCapacity: 16_000))
        buffer.frameLength = 16_000
        buffer.floatChannelData?[0].initialize(repeating: 0, count: Int(buffer.frameLength))
        do { let file = try AVAudioFile(forWriting: url, settings: format.settings); try file.write(from: buffer) }
        var seeks: [Double] = []
        let audio = MemoryAudioPlayer { item in
            let player = SeekTrackingPlayer(playerItem: item)
            player.onSeek = { seeks.append($0) }
            return player
        }
        defer { audio.unload() }
        await audio.load(moment: Moment(appName: "Meeting", videoPath: url.lastPathComponent, kind: "meeting"),
                         root: root, cipher: testKeys.cipher)
        XCTAssertTrue(audio.canPlay, audio.error ?? "Audio unavailable")

        audio.scrub(to: 1)
        XCTAssertEqual(seeks, [1], "A non-drag slider adjustment must reach the underlying player")
        audio.togglePlayback()
        audio.setScrubbing(true)
        audio.setScrubbing(true)
        XCTAssertFalse(audio.isPlaying)
        audio.scrub(to: 1.25)
        audio.scrub(to: 1.5)
        XCTAssertEqual(audio.position, 1.5)
        XCTAssertEqual(seeks, [1], "Drag updates the preview without repeatedly seeking")
        audio.setScrubbing(false)
        audio.setScrubbing(false)
        XCTAssertEqual(seeks, [1, 1.5], "Release commits exactly one seek")
        XCTAssertTrue(audio.isPlaying, "Repeat editing callbacks must not lose prior playback intent")
    }

    @MainActor func testMissingAndCorruptAudioFailWithoutCrash() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-audio-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try Data("not audio".utf8).write(to: root.appendingPathComponent("bad.m4a"))
        let audio = MemoryAudioPlayer()
        defer { audio.unload() }
        for path in ["missing.m4a", "bad.m4a", "../outside.m4a"] {
            await audio.load(moment: Moment(appName: "Meeting", videoPath: path, kind: "meeting"), root: root, cipher: testKeys.cipher)
            XCTAssertFalse(audio.canPlay)
            XCTAssertNotNil(audio.error)
            XCTAssertFalse(audio.isLoading)
        }
        XCTAssertEqual(MemoryAudioPanel.timestamp(.nan), "0:00")
        XCTAssertEqual(MemoryAudioPanel.timestamp(3_661), "1:01:01")
    }

    @MainActor func testHistoryRestoresAcrossFilterChangesWithoutCallingProvider() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-answer-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        let memory = Moment(id: "saved", appName: "Meeting", text: "Original", kind: "meeting")
        let response = AIResponse(text: "Saved answer [1]", citations: [AICitation(momentID: "saved", label: "1")], usage: UsageEntry(provider: "grok", model: "old-model"))
        var history = SearchHistory()
        history.record("original question", result: SavedSearchResult(response: response, moments: [memory], appName: "Meeting", kind: "meeting"))
        history.record("legacy question")
        try history.save(root: root, cipher: testKeys.cipher)
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        try await model.store.insert(memory)
        model.provider.executablePath = "/nonexistent/no-inference-allowed"
        await model.restoreSearch("original question")
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertEqual(model.response, response)
        XCTAssertEqual(model.displayedMatches.map(\.id), [memory.id])
        XCTAssertEqual(model.mode, "meetings")
        XCTAssertEqual(model.appFilter, "Meeting")
        XCTAssertNotNil(model.restoredSearchDate)
        XCTAssertEqual(model.search, "")
        XCTAssertEqual(model.searchTurns.map(\.question), ["original question"])
        XCTAssertFalse(model.asking)
        let usage = try await model.store.usage(since: nil)
        XCTAssertTrue(usage.isEmpty)
        model.endSearchSession()
        XCTAssertEqual(model.search, "")
        XCTAssertNil(model.response)
        await model.restoreSearch("legacy question")
        XCTAssertNil(model.response)
        XCTAssertNotNil(model.searchNotice)
        XCTAssertFalse(model.asking)
        await model.restoreSearch("original question")
        model.search = "what happened next?"
        XCTAssertEqual(model.response, response, "Follow-up drafting must keep the answer and sources visible")
        XCTAssertEqual(model.searchTurns.count, 1)
        model.searchPresented = true
        XCTAssertTrue(model.dismissSearch())
        XCTAssertFalse(model.searchPresented)
        XCTAssertNil(model.response, "Escape starts a new search; the answer stays in recent searches")
        XCTAssertFalse(model.dismissSearch(), "The second Escape can close the overlay")
        await model.restoreSearch("original question")
        XCTAssertEqual(model.response, response)
        model.startNewSearch()
        XCTAssertEqual(model.search, "")
        XCTAssertTrue(model.searchTurns.isEmpty)
        XCTAssertNil(model.response)
        XCTAssertNil(model.restoredSearchDate)
    }
}

private final class SeekTrackingPlayer: AVPlayer {
    var onSeek: (Double) -> Void = { _ in }

    override func play() {}
    override func pause() {}

    override func seek(to time: CMTime, toleranceBefore: CMTime, toleranceAfter: CMTime) {
        onSeek(time.seconds)
    }
}
