import XCTest
import RepriseCore
@testable import Reprise

final class MemoryExportScopeTests: XCTestCase {
    @MainActor func testMatchingExportUsesTimeParsingAndAllExportIsExplicit() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-export-scope-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }

        let today = model.calendar.startOfDay(for: Date())
        try await model.store.insert(Moment(id: "today", timestamp: today.addingTimeInterval(60), appName: "Notes", text: "needle"))
        try await model.store.insert(Moment(id: "earlier", timestamp: today.addingTimeInterval(-120), appName: "Notes", text: "needle"))
        model.searchPresented = true
        model.search = "today needle"
        let scope = try XCTUnwrap(model.searchExportScope)
        guard case .matching = scope else { return XCTFail("Expected local matching scope") }

        // Scope is captured before opening the save dialog, not read from mutable UI state later.
        model.search = "something else"
        let file = root.appendingPathComponent("export.json")
        try await model.writeMemoryExport(to: file, scope: scope)
        XCTAssertEqual(try exportedIDs(from: file), ["today"])
        try await model.writeMemoryExport(to: file, scope: .library)
        XCTAssertEqual(try exportedIDs(from: file), ["today", "earlier"])
    }

    @MainActor func testSupportingExportCannotFallBackToWholeVaultWithEmptyDraftOrMissingRows() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-export-evidence-\(UUID())")
        defer { try? FileManager.default.removeItem(at: root) }
        let model = try AppModel(root: root, keys: testKeys)
        defer { model.shutdown() }
        let evidence = Moment(id: "evidence", appName: "Notes", text: "intended")
        let disappeared = Moment(id: "gone", appName: "Notes")
        try await model.store.insert(evidence)
        try await model.store.insert(Moment(id: "unrelated", appName: "Mail", text: "not intended"))

        model.searchPresented = true
        XCTAssertTrue(model.search.isEmpty)
        model.aiMatches = [disappeared, evidence, evidence]
        let scope = try XCTUnwrap(model.searchExportScope)
        guard case .supporting = scope else { return XCTFail("Expected supporting scope") }
        let file = root.appendingPathComponent("export.json")
        try await model.writeMemoryExport(to: file, scope: scope)
        XCTAssertEqual(try exportedIDs(from: file), ["evidence"])
        try await model.store.delete(ids: [evidence.id])
        try await model.writeMemoryExport(to: file, scope: scope)
        XCTAssertEqual(try exportedIDs(from: file), [])

        model.aiMatches = []
        XCTAssertNil(model.searchExportScope)
        model.searchPresented = false
        model.aiMatches = [evidence]
        XCTAssertNil(model.searchExportScope)
    }

    private func exportedIDs(from file: URL) throws -> [String] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try decoder.decode([Moment].self, from: Data(contentsOf: file)).map(\.id)
    }
}
