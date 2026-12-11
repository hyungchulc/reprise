import Foundation
import RepriseMCPKit

@main struct RepriseMCPMain {
    static func main() async {
        // Leave with _exit: exit() runs static destructors (SQLCipher's codec state among them) while a
        // worker thread is still releasing the MomentStore, which crashed in sqlite3FreeCodecArg.
        // The library opens read-only and stdout is unbuffered fd writes, so there is nothing to save.
        do {
            try await RepriseMCPServer.run(arguments: Array(CommandLine.arguments.dropFirst()))
            fflush(stdout)
            _exit(0)
        } catch {
            FileHandle.standardError.write(Data("Reprise MCP: \(error.localizedDescription)\n".utf8))
            fflush(stdout)
            _exit(1)
        }
    }
}
