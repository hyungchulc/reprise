import Darwin
import Foundation

/// The private folder a transcription works in, beside the recording it transcribes. On macOS 25
/// and earlier it holds an unencrypted copy of a sealed recording while the work runs. The folder
/// stays locked for that time, so `MomentStore.removeAbandonedWork` leaves it alone however old it
/// looks. When Reprise quits midway the lock goes with it, and the folder left behind is removed.
public final class TranscriptionWork: Sendable {
    /// Why a work folder was not used.
    struct LockFailure: LocalizedError {
        let code: Int32
        var errorDescription: String? { "The work folder could not be locked: \(String(cString: strerror(code)))." }
    }

    static let prefix = ".transcript-"
    public let directory: URL
    private let descriptor: Int32

    /// Makes a new work folder beside `recording` and locks it.
    public convenience init(beside recording: URL) throws { try self.init(beside: recording, lock: Self.lock) }

    /// A folder that cannot be locked is removed again before anything is written to it: cleanup
    /// could not tell it from one left behind.
    init(beside recording: URL, lock: (URL) throws -> Int32) throws {
        let directory = recording.deletingLastPathComponent().appendingPathComponent(Self.prefix + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        let descriptor: Int32
        do { descriptor = try lock(directory) }
        catch {
            _ = rmdir(directory.path)
            throw error
        }
        self.directory = directory
        self.descriptor = descriptor
    }

    /// Opens the folder and takes its lock; the descriptor holds the lock until it is closed. On a
    /// disk without locks cleanup cannot take one either and removes nothing, so the folder is used
    /// as it is there.
    static func lock(_ directory: URL) throws -> Int32 {
        let descriptor = Darwin.open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard descriptor >= 0 else { throw LockFailure(code: errno) }
        guard flock(descriptor, LOCK_EX | LOCK_NB) == 0 || errno == ENOTSUP else {
            let code = errno
            Darwin.close(descriptor)
            throw LockFailure(code: code)
        }
        return descriptor
    }

    /// Removes the folder with everything in it. The lock is let go with this object.
    public func remove() { try? FileManager.default.removeItem(at: directory) }

    deinit { Darwin.close(descriptor) }
}
