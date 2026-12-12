import XCTest
@testable import RepriseMCPKit

/// The meeting assistant's MCP client, against Reprise's own MCP helper as a stand-in server.
final class MCPToolHubTests: XCTestCase {
    func testCommandLinesSplitLikeAShell() throws {
        XCTAssertEqual(try MCPToolHub.commandWords(#"npx -y "@scope/server name" --root '/tmp/a b' plain\ word"#),
                       ["npx", "-y", "@scope/server name", "--root", "/tmp/a b", "plain word"])
        XCTAssertEqual(try MCPToolHub.commandWords("  uvx   tool  "), ["uvx", "tool"])
        XCTAssertThrowsError(try MCPToolHub.commandWords(#"npx "open"#))
        XCTAssertNotNil(MCPToolHub.locate("sh", in: MCPToolHub.searchPath()))
        XCTAssertNil(MCPToolHub.locate("reprise-no-such-program", in: MCPToolHub.searchPath()))
    }

    func testToolsStartOnOnlyWhenReadOnlyOrChosen() {
        let reader = MCPToolInfo(name: "read", description: "", inputSchema: "{}", readOnly: true)
        let writer = MCPToolInfo(name: "write", description: "", inputSchema: "{}", readOnly: false)
        var server = MCPServerSetting(name: "x", command: "x")
        XCTAssertTrue(server.allows(reader))
        XCTAssertFalse(server.allows(writer))
        server.toolChoices = ["write": true, "read": false]
        XCTAssertTrue(server.allows(writer))
        XCTAssertFalse(server.allows(reader))
    }

    /// The handshake completed, but its owner cancelled before the connection was published.
    func testCancelledDiscoveryDoesNotPublishAConnection() async throws {
        let helper = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("RepriseMCP")
        XCTAssertTrue(FileManager.default.isExecutableFile(atPath: helper.path))
        let vault = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-hub-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: vault, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: vault) }
        let discovered = expectation(description: "The helper listed its tools")
        let hub = MCPToolHub(beforePublishing: {
            discovered.fulfill()
            // Cooperate with cancellation, but return normally as a completed listTools can.
            while !Task.isCancelled { try? await Task.sleep(for: .milliseconds(5)) }
        })
        let server = MCPServerSetting(name: "Helper", command: "'\(helper.path)' --vault '\(vault.path)'")
        let connection = Task { try await hub.connect(server, secrets: MCPServerSecrets()) }
        await fulfillment(of: [discovered], timeout: 5)
        connection.cancel()
        do {
            _ = try await connection.value
            XCTFail("A cancelled discovery published its tools")
        } catch is CancellationError {
            // Expected.
        }
        do {
            _ = try await hub.call(server.id, tool: "reprise_library_status", arguments: "{}", timeout: 1)
            XCTFail("A cancelled connection remained available")
        } catch let failure as MCPToolFailure {
            XCTAssertEqual(failure.message, "The server is not connected.")
        }
        await hub.disconnectAll()
    }

    /// Starts the helper with an empty vault, lists its tools, calls one and stops it.
    func testConnectsListsCallsAndStopsACommandServer() async throws {
        let helper = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("RepriseMCP")
        guard FileManager.default.isExecutableFile(atPath: helper.path) else { throw XCTSkip("Build the RepriseMCP helper first.") }
        let vault = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-hub-test-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: vault, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: vault) }
        let hub = MCPToolHub()
        let server = MCPServerSetting(name: "Helper", command: "'\(helper.path)' --vault '\(vault.path)'")
        let tools = try await hub.connect(server, secrets: MCPServerSecrets())
        XCTAssertFalse(tools.isEmpty)
        XCTAssertTrue(tools.allSatisfy { $0.inputSchema.hasPrefix("{") })
        let status = try XCTUnwrap(tools.first { $0.name == "reprise_library_status" } ?? tools.first)
        let answer = try await hub.call(server.id, tool: status.name, arguments: "{}")
        XCTAssertFalse(answer.isEmpty)
        // Arguments that were cut off must not run the tool as if none had been given.
        do {
            _ = try await hub.call(server.id, tool: status.name, arguments: #"{"limit": 1"#)
            XCTFail("A call with cut-off arguments ran the tool")
        } catch let failure as MCPToolFailure {
            XCTAssertTrue(failure.message.contains("not complete JSON"), failure.message)
        }
        let bare = try await hub.call(server.id, tool: status.name, arguments: " ")
        XCTAssertFalse(bare.isEmpty, "No arguments at all is still a call without arguments")
        await hub.disconnectAll()
        do {
            _ = try await hub.call(server.id, tool: status.name, arguments: "{}")
            XCTFail("A disconnected server answered")
        } catch {}
        let missing = MCPServerSetting(name: "Missing", command: "reprise-no-such-program --flag")
        do {
            _ = try await hub.connect(missing, secrets: MCPServerSecrets())
            XCTFail("A missing program connected")
        } catch {
            XCTAssertTrue(error.localizedDescription.contains("was not found"))
        }
    }

    /// The guard that makes such a write fail reports when it could not be set, so the connection can fail first.
    func testAPipeIsGuardedAndAClosedDescriptorIsNot() {
        let pipe = Pipe()
        XCTAssertTrue(MCPToolHub.failsWithoutSignal(pipe.fileHandleForWriting.fileDescriptor))
        XCTAssertFalse(MCPToolHub.failsWithoutSignal(-1))
    }

    /// A server that stopped reading fails the call. Writing to it must not end Reprise with SIGPIPE.
    func testACallToAServerThatStoppedReadingFails() async throws {
        let helper = Bundle(for: Self.self).bundleURL.deletingLastPathComponent().appendingPathComponent("RepriseMCP")
        guard FileManager.default.isExecutableFile(atPath: helper.path) else { throw XCTSkip("Build the RepriseMCP helper first.") }
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-hub-pipe-\(UUID().uuidString)")
        let vault = folder.appendingPathComponent("vault")
        try FileManager.default.createDirectory(at: vault, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }
        // A relay hands the hub's requests to the helper. Once the relay is stopped nobody reads them, while
        // the server's output stays open for a while, so the hub cannot tell the server is gone before it writes.
        let script = folder.appendingPathComponent("server.sh"), relay = folder.appendingPathComponent("relay.pid")
        try """
        exec 3<&0 </dev/null
        /bin/sh -c 'echo $$ > "$0"; exec /bin/cat' "$1" <&3 3<&- | "$2" --vault "$3" 3<&- | { /bin/cat; /bin/sleep 8; } 3<&- &
        exec 3<&-
        wait

        """.write(to: script, atomically: true, encoding: .utf8)
        let hub = MCPToolHub()
        let server = MCPServerSetting(name: "Relayed", command: "/bin/sh '\(script.path)' '\(relay.path)' '\(helper.path)' '\(vault.path)'")
        let tools = try await hub.connect(server, secrets: MCPServerSecrets())
        let tool = try XCTUnwrap(tools.first { $0.name == "reprise_library_status" } ?? tools.first)
        _ = try await hub.call(server.id, tool: tool.name, arguments: "{}")
        let written = try String(contentsOf: relay, encoding: .utf8).trimmingCharacters(in: .whitespacesAndNewlines)
        let pid = try XCTUnwrap(Int32(written))
        kill(pid, SIGKILL)
        var waited = 0
        while kill(pid, 0) == 0, waited < 300 {
            try await Task.sleep(for: .milliseconds(10))
            waited += 1
        }
        do {
            _ = try await hub.call(server.id, tool: tool.name, arguments: "{}", timeout: 4)
            XCTFail("A server that stopped reading answered")
        } catch {}
        await hub.disconnectAll()
    }
}
