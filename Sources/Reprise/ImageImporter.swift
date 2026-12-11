import Darwin
import Foundation
import ImageIO
import RepriseCore
import UniformTypeIdentifiers

actor ImageImporter {
    struct BatchResult: Sendable {
        let selected: Int
        var imported = 0
        var failed = 0
        var cancelled = false

        var notice: String? {
            guard failed > 0 || cancelled else { return nil }
            var parts = ["Imported \(imported) of \(selected) images."]
            if failed > 0 { parts.append("Failed: \(failed).") }
            if cancelled { parts.append("Import cancelled; the remaining images were not imported.") }
            return parts.joined(separator: " ")
        }
    }

    static let shared = ImageImporter { image in
        try await CaptureImageProcessor.shared.recognizeText(in: image, languages: ["en-US", "ko-KR"],
                                                             textScaleLimit: max(image.width, image.height))
    }
    private let recognize: @Sendable (CGImage) async throws -> String

    init(recognize: @escaping @Sendable (CGImage) async throws -> String) {
        self.recognize = recognize
    }

    func importBatch(_ urls: [URL], root: URL, cipher: VaultCipher,
                     save: @Sendable (Moment, Bool) async throws -> Void) async -> BatchResult {
        var result = BatchResult(selected: urls.count)
        for url in urls {
            do {
                try Task.checkCancellation()
                try await importFile(url, root: root, cipher: cipher, save: save)
                result.imported += 1
            } catch is CancellationError {
                result.cancelled = true
                break
            } catch {
                result.failed += 1
            }
        }
        return result
    }

    private func importFile(_ url: URL, root: URL, cipher: VaultCipher,
                            save: @Sendable (Moment, Bool) async throws -> Void) async throws {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil),
              let image = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                kCGImageSourceCreateThumbnailFromImageAlways: true,
                kCGImageSourceThumbnailMaxPixelSize: 2400,
                kCGImageSourceCreateThumbnailWithTransform: true
              ] as CFDictionary) else { throw CocoaError(.fileReadCorruptFile) }
        let encoded = NSMutableData()
        guard let encoder = CGImageDestinationCreateWithData(encoded as CFMutableData, UTType.jpeg.identifier as CFString, 1, nil) else {
            throw CocoaError(.fileWriteUnknown)
        }
        CGImageDestinationAddImage(encoder, image, [kCGImageDestinationLossyCompressionQuality: 0.8] as CFDictionary)
        guard CGImageDestinationFinalize(encoder) else { throw CocoaError(.fileWriteUnknown) }

        let text: String?
        do {
            try Task.checkCancellation()
            text = try await recognize(image)
        } catch is CancellationError {
            throw CancellationError()
        } catch {
            // Keep intact images when OCR fails; the background text reader can try again.
            text = nil
        }
        try Task.checkCancellation()
        let timestamp = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate ?? Date()
        let directory = root.resolvingSymlinksInPath().appendingPathComponent("imports", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
        // Keep cleanup scoped to the directory we opened and to this import's fresh file name.
        let dir = Darwin.open(directory.path, O_RDONLY | O_DIRECTORY | O_NOFOLLOW | O_CLOEXEC)
        guard dir >= 0 else { throw NSError(domain: NSPOSIXErrorDomain, code: Int(errno)) }
        defer { Darwin.close(dir) }
        let id = UUID().uuidString
        let name = "\(id).jpg"
        let relative = "imports/\(name)"
        try cipher.write(encoded as Data, to: directory.appendingPathComponent(name))
        var committed = false
        defer { if !committed { _ = Darwin.unlinkat(dir, name, 0) } }
        var file = stat()
        guard Darwin.fstatat(dir, name, &file, AT_SYMLINK_NOFOLLOW) == 0,
              file.st_mode & S_IFMT == S_IFREG else { throw CocoaError(.fileReadUnknown) }
        let moment = Moment(id: id, timestamp: timestamp, appName: "Imported", windowTitle: url.lastPathComponent,
                            text: text ?? "", imagePath: relative, thumbnailPath: relative, byteCount: file.st_size)
        try Task.checkCancellation()
        try await save(moment, text != nil)
        committed = true
    }
}
