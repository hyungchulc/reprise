import AVFoundation
import XCTest
@testable import Reprise

/// macOS stops the microphone's audio engine when the input device changes; the source opens it again.
final class LiveAudioSourceTests: XCTestCase {
    /// Stands in for the audio engine, so no device or permission is needed.
    private final class Microphones: @unchecked Sendable {
        var opened: [NSObject] = []
        var closed = 0
        var available = Int.max
        var failures: [String] = []

        func open(_ heard: @escaping @Sendable (AVAudioPCMBuffer) -> Void) throws -> OpenMicrophone {
            guard opened.count < available else { throw SystemAudioFailure("No microphone is available.") }
            let engine = NSObject()
            opened.append(engine)
            return OpenMicrophone(engine: engine) { self.closed += 1 }
        }

        func makeSource() -> LiveAudioSource {
            let source = LiveAudioSource(.microphone, sampleRate: 16_000, deliver: { _ in }, failed: { self.failures.append($0) })
            source.openMicrophone = self.open
            return source
        }

        /// What macOS posts when the input of an engine changes.
        @MainActor func change(_ index: Int) async {
            NotificationCenter.default.post(name: .AVAudioEngineConfigurationChange, object: opened[index])
            // The source answers on the main queue, after the notification returns.
            await withCheckedContinuation { continuation in DispatchQueue.main.async { continuation.resume() } }
        }
    }

    @MainActor func testTheMicrophoneOpensAgainWhenItsInputChanges() async throws {
        let microphones = Microphones()
        let source = microphones.makeSource()
        try await source.start()
        XCTAssertEqual(microphones.opened.count, 1)

        await microphones.change(0)
        XCTAssertEqual(microphones.opened.count, 2)
        XCTAssertEqual(microphones.closed, 1, "The engine that stopped is closed before the next one opens")

        // Only the engine that is open now is followed.
        await microphones.change(0)
        XCTAssertEqual(microphones.opened.count, 2)
        await microphones.change(1)
        XCTAssertEqual(microphones.opened.count, 3)
        XCTAssertEqual(microphones.closed, 2)
        XCTAssertEqual(microphones.failures, [])

        source.stop()
        XCTAssertEqual(microphones.closed, 3)
    }

    @MainActor func testAMicrophoneThatDoesNotOpenAgainIsReported() async throws {
        let microphones = Microphones()
        microphones.available = 1
        let source = microphones.makeSource()
        try await source.start()

        await microphones.change(0)
        XCTAssertEqual(microphones.failures, ["The microphone changed and did not start again. No microphone is available."])
        XCTAssertEqual(microphones.closed, 1)

        // Nothing is left open, so stopping and a late change do nothing more.
        source.stop()
        await microphones.change(0)
        XCTAssertEqual(microphones.closed, 1)
        XCTAssertEqual(microphones.failures.count, 1)
    }

    @MainActor func testAChangeAfterStoppingOpensNothing() async throws {
        let microphones = Microphones()
        let source = microphones.makeSource()
        try await source.start()
        source.stop()
        XCTAssertEqual(microphones.closed, 1)

        await microphones.change(0)
        XCTAssertEqual(microphones.opened.count, 1)
        XCTAssertEqual(microphones.closed, 1)
    }
}
