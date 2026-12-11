import XCTest
@testable import RepriseCore

/// The answer session's queue, without the network: the session never opens, so only turns are at stake.
final class RealtimeAnswersTests: XCTestCase {
    /// Holds whoever asks for the account until released.
    private actor Gate {
        private var open = false
        private(set) var reached = false
        private var held: [CheckedContinuation<Void, Never>] = []

        func pass() async {
            reached = true
            if !open { await withCheckedContinuation { held.append($0) } }
        }

        func release() {
            open = true
            held.forEach { $0.resume() }
            held = []
        }
    }

    private struct NoAccount: Error {}

    private func eventually(_ what: String, _ condition: () async -> Bool) async {
        for _ in 0..<500 {
            if await condition() { return }
            try? await Task.sleep(for: .milliseconds(10))
        }
        XCTFail("Timed out waiting until \(what).")
    }

    /// Three prompts queue up and the middle one is given up while it waits. The one behind it still gets its turn.
    func testAPromptCancelledWhileItWaitsPassesItsTurnOn() async {
        let gate = Gate()
        let session = RealtimeAnswers(instructions: "", tools: []) {
            await gate.pass()
            throw NoAccount()
        }
        func ask(_ prompt: String) -> Task<Void, Never> {
            Task { do { for try await _ in session.answer(prompt) {} } catch {} }
        }
        let first = ask("one")
        await eventually("the first prompt holds the turn") { await gate.reached }
        let second = ask("two")
        await eventually("the second prompt waits") { await session.waitingCount == 1 }
        let third = ask("three")
        await eventually("the third prompt waits") { await session.waitingCount == 2 }
        second.cancel()
        await second.value
        await gate.release()
        await first.value
        let gotItsTurn = await withTaskGroup(of: Bool.self, returning: Bool.self) { group in
            group.addTask { await third.value; return true }
            group.addTask { try? await Task.sleep(for: .seconds(5)); return false }
            let won = await group.next() ?? false
            // Lets go of a prompt that never got its turn, so a failure leaves nothing waiting.
            await session.close()
            group.cancelAll()
            return won
        }
        XCTAssertTrue(gotItsTurn, "The prompt behind a cancelled one never got its turn.")
    }
}
