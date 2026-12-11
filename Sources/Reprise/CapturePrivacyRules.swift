import Foundation
import RepriseCore

/// One snapshot shared by all privacy checks in a capture.
struct CapturePrivacyRules {
    private let bundleIDs: Set<String>
    private let titleTerms: [String]

    init(_ settings: CaptureSettings) {
        bundleIDs = Set(Self.normalized(settings.excludedBundleIDs).map { $0.lowercased() })
        titleTerms = Self.normalized(settings.excludedTitleTerms)
    }

    /// macOS treats bundle IDs without regard to case, so a hand-typed "com.google.chrome" excludes Chrome.
    func excludes(bundleID: String) -> Bool { bundleIDs.contains(bundleID.lowercased()) }

    func excludes(title: String) -> Bool {
        titleTerms.contains { title.localizedCaseInsensitiveContains($0) }
    }

    static func entries(from draft: String) -> [String] {
        normalized(draft.split(whereSeparator: \.isNewline).map(String.init))
    }

    static func normalized(_ values: [String]) -> [String] {
        var seen = Set<String>()
        return values.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty && seen.insert($0).inserted }
    }

    /// Do not rewrite the editor's own text (including its trailing newline or spaces)
    /// when its parsed entries are published back. A picker update still appears in it.
    static func synchronizedDraft(_ draft: String, with entries: [String]) -> String {
        let entries = normalized(entries)
        return Self.entries(from: draft) == entries ? draft : entries.joined(separator: "\n")
    }
}
