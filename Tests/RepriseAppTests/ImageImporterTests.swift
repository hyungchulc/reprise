import Foundation
import ImageIO
import RepriseCore
import UniformTypeIdentifiers
import XCTest
@testable import Reprise

final class ImageImporterTests: XCTestCase {
    func testCorruptAndUnsavedImagesDoNotStopLaterImagesOrLeaveMedia() async throws {
        let base = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: base) }
        let vault = base.appendingPathComponent("Vault")
        let store = try MomentStore(root: vault, keys: testKeys)
        let first = try makeImage("first", in: base)
        let corrupt = base.appendingPathComponent("private-input.png")
        try Data("not an image".utf8).write(to: corrupt)
        let unsaved = try makeImage("unsaved", in: base)
        let last = try makeImage("last", in: base)
        let importer = ImageImporter { _ in "synthetic OCR" }

        let result = await importer.importBatch([first, corrupt, unsaved, last], root: vault, cipher: store.cipher) { moment, textRead in
            if moment.windowTitle == unsaved.lastPathComponent { throw CocoaError(.fileWriteUnknown) }
            try await store.insert(moment, textRead: textRead)
        }
        XCTAssertEqual(result.imported, 2)
        XCTAssertEqual(result.failed, 2)
        XCTAssertFalse(result.cancelled)
        XCTAssertEqual(result.notice, "Imported 2 of 4 images. Failed: 2.")
        let moments = try await store.query(MomentQuery())
        XCTAssertEqual(Set(moments.map(\.windowTitle)), [first.lastPathComponent, last.lastPathComponent])
        XCTAssertTrue(moments.allSatisfy { $0.text == "synthetic OCR" })
        XCTAssertEqual(try importFiles(in: vault), Set(moments.map { URL(fileURLWithPath: $0.imagePath).lastPathComponent }))
        for moment in moments {
            let file = vault.appendingPathComponent(moment.imagePath)
            XCTAssertTrue(VaultCipher.isSealed(fileAt: file))
        }
    }

    func testCancellationKeepsCommittedImagesAndCleansPendingMedia() async throws {
        let base = try temporaryDirectory()
        defer { try? FileManager.default.removeItem(at: base) }
        let vault = base.appendingPathComponent("Vault")
        let store = try MomentStore(root: vault, keys: testKeys)
        let first = try makeImage("first", in: base)
        let cancelled = try makeImage("cancelled", in: base)
        let remaining = try makeImage("remaining", in: base)
        let importer = ImageImporter { _ in throw CocoaError(.fileReadUnknown) }

        let task = Task {
            await importer.importBatch([first, cancelled, remaining], root: vault, cipher: store.cipher) { moment, textRead in
                if moment.windowTitle == cancelled.lastPathComponent {
                    withUnsafeCurrentTask { $0?.cancel() }
                    try Task.checkCancellation()
                }
                try await store.insert(moment, textRead: textRead)
            }
        }
        let result = await task.value
        XCTAssertEqual(result.imported, 1)
        XCTAssertEqual(result.failed, 0)
        XCTAssertTrue(result.cancelled)
        let moments = try await store.query(MomentQuery())
        XCTAssertEqual(moments.map(\.windowTitle), [first.lastPathComponent])
        XCTAssertEqual(try importFiles(in: vault), Set(moments.map { URL(fileURLWithPath: $0.imagePath).lastPathComponent }))
        let pendingOCR = try await store.screensNeedingText(limit: 5)
        XCTAssertEqual(pendingOCR.map(\.id), moments.map(\.id))
    }

    private func temporaryDirectory() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-import-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        return root
    }

    private func importFiles(in vault: URL) throws -> Set<String> {
        Set(try FileManager.default.contentsOfDirectory(atPath: vault.appendingPathComponent("imports").path))
    }

    private func makeImage(_ name: String, in directory: URL) throws -> URL {
        let context = try XCTUnwrap(CGContext(data: nil, width: 16, height: 16, bitsPerComponent: 8, bytesPerRow: 0,
                                             space: CGColorSpaceCreateDeviceRGB(), bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue))
        let image = try XCTUnwrap(context.makeImage())
        let url = directory.appendingPathComponent("\(name).png")
        let writer = try XCTUnwrap(CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(writer, image, nil)
        XCTAssertTrue(CGImageDestinationFinalize(writer))
        return url
    }
}
