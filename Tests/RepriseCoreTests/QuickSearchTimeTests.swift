import XCTest
@testable import RepriseCore

final class QuickSearchTimeTests: XCTestCase {
    private let calendar: Calendar = {
        var value = Calendar(identifier: .gregorian)
        value.timeZone = TimeZone(identifier: "Europe/Stockholm")!
        value.firstWeekday = 2
        return value
    }()
    /// Wednesday 14 October 2026, 15:30 in Stockholm.
    private var now: Date { day(10, 14, 15).addingTimeInterval(1_800) }
    private func day(_ month: Int, _ day: Int, _ hour: Int = 0, year: Int = 2026) -> Date {
        calendar.date(from: DateComponents(year: year, month: month, day: day, hour: hour))!
    }
    private func parse(_ text: String) -> QuickSearchTime? { QuickSearchTime.parse(text, now: now, calendar: calendar) }

    func testDayWordsShowThatLocalDay() {
        for text in ["오늘", "오늘꺼", "today", "Today"] {
            XCTAssertEqual(parse(text)?.interval, DateInterval(start: day(10, 14), end: day(10, 15)), text)
            XCTAssertEqual(parse(text)?.text, "", text)
        }
        let meeting = parse("어제 회의")
        XCTAssertEqual(meeting?.interval, DateInterval(start: day(10, 13), end: day(10, 14)))
        XCTAssertEqual(meeting?.label, "Yesterday")
        XCTAssertEqual(meeting?.text, "회의")
        XCTAssertEqual(parse("3일 전")?.interval.start, day(10, 11))
        XCTAssertEqual(parse("10월 13일")?.interval.start, day(10, 13))
        XCTAssertEqual(parse("12/25")?.interval.start, day(12, 25, year: 2025))
        XCTAssertEqual(parse("월요일에 본 문서")?.interval.start, day(10, 12))
        XCTAssertEqual(parse("월요일에 본 문서")?.text, "본 문서")
    }

    func testWeeksMonthsAndPartsOfTheDay() {
        XCTAssertEqual(parse("지난주")?.interval, DateInterval(start: day(10, 5), end: day(10, 12)))
        XCTAssertEqual(parse("this month")?.interval.start, day(10, 1))
        let evening = parse("어제 저녁")
        XCTAssertEqual(evening?.interval, DateInterval(start: day(10, 13, 17), end: day(10, 13, 22)))
        XCTAssertEqual(evening?.label, "Yesterday evening")
        XCTAssertEqual(parse("어젯밤")?.interval.end, day(10, 14, 4))
    }

    func testAPartOfTheDayBesideAWeekOrMonthStaysASearchWord() {
        let week = parse("지난주 저녁 회의")
        XCTAssertEqual(week?.interval, DateInterval(start: day(10, 5), end: day(10, 12)))
        XCTAssertEqual(week?.label, "Last week")
        XCTAssertEqual(week?.text, "저녁 회의")
        XCTAssertEqual(parse("last month morning standup")?.text, "morning standup")
        // Beside a day it still narrows the time and leaves the search words.
        XCTAssertEqual(parse("어제 저녁 회의")?.text, "회의")
    }

    func testEverydayWordsStayTextSearches() {
        for text in ["회의", "budget forecast", "점심 메뉴", "good morning", "13일", ""] { XCTAssertNil(parse(text), text) }
    }

    func testNumbersThatAreNotDatesStayTextSearches() {
        for text in ["24/7", "24/7 지원", "16/9", "13/5", "0/5", "2026-13-05", "13월 5일"] { XCTAssertNil(parse(text), text) }
        XCTAssertEqual(parse("12/25")?.interval.start, day(12, 25, year: 2025))
        XCTAssertEqual(parse("2026-10-13")?.interval.start, day(10, 13))
    }

    func testPartsOfTheDayFollowTheClockOnDaysItChanges() {
        // Clocks in Stockholm went back an hour on 25 October 2026 and forward on 29 March 2026.
        let evening = QuickSearchTime.parse("어제 저녁", now: day(10, 26, 10), calendar: calendar)
        XCTAssertEqual(evening?.interval, DateInterval(start: day(10, 25, 17), end: day(10, 25, 22)))
        let morning = QuickSearchTime.parse("어제 아침", now: day(3, 30, 10), calendar: calendar)
        XCTAssertEqual(morning?.interval, DateInterval(start: day(3, 29, 6), end: day(3, 29, 11)))
    }

    func testModelFamiliesGroupThinkingLevels() {
        let options = [("gpt-5.3-codex", "GPT-5.3 Codex"), ("gpt-5.3-codex-high", "GPT-5.3 Codex High"),
                       ("gpt-5.3-codex-low-fast", "GPT-5.3 Codex Low Fast"), ("gpt-5.3-codex-fast", "GPT-5.3 Codex Fast"),
                       ("gemini-3.8-flash-high", "Gemini 3.8 Flash (High)"), ("gemini-3.8-flash-low", "Gemini 3.8 Flash (Low)"),
                       ("claude-opus-5.5-xhigh", "Claude Opus 5.5 Extra High"), ("sonnet", "Sonnet")]
            .map { AIModelOption(id: $0.0, name: $0.1) }
        let families = AIModelFamily.families(options)
        XCTAssertEqual(families.map(\.id), ["gpt-5.3-codex", "gpt-5.3-codex-fast", "gemini-3.8-flash", "claude-opus-5.5", "sonnet"])
        XCTAssertEqual(families.map(\.name), ["GPT-5.3 Codex", "GPT-5.3 Codex Fast", "Gemini 3.8 Flash", "Claude Opus 5.5", "Sonnet"])
        XCTAssertEqual(families[0].levels.map(\.level), ["", "high"])
        XCTAssertEqual(families[2].levels.map(\.level), ["low", "high"])
        XCTAssertEqual(families[2].model(keeping: "high"), "gemini-3.8-flash-high")
        XCTAssertEqual(families[2].model(keeping: "xhigh"), "gemini-3.8-flash-low")
        XCTAssertEqual(AIModelFamily.geminiDefault(options), "gemini-3.8-flash-low")
    }

    func testThinkingLevelReachesEachProvider() {
        func value(after flag: String, _ configuration: AIProviderConfiguration) -> String? {
            let args = AICommand.arguments(configuration: configuration)
            return args.firstIndex(of: flag).map { args[$0 + 1] }
        }
        XCTAssertEqual(value(after: "--effort", AIProviderConfiguration()), "high")
        XCTAssertEqual(value(after: "--effort", AIProviderConfiguration(reasoningEffort: "max")), "max")
        XCTAssertEqual(value(after: "--effort", AIProviderConfiguration(reasoningEffort: "invented")), "high")
        XCTAssertEqual(value(after: "--reasoning-effort", AIProviderConfiguration(provider: .grok, reasoningEffort: "low")), "low")
        XCTAssertTrue(AICommand.arguments(configuration: AIProviderConfiguration(provider: .codex)).contains { $0.hasPrefix("model_reasoning_effort=") })
    }

    func testFastTwinsAreFoundByName() {
        let grok = ["grok-4.6", "grok-4.5", "grok-4.7", "grok-4.7-build-fast"]
        XCTAssertEqual(AIModelFamily.speedCounterpart(of: "grok-4.7", fast: true, in: grok), "grok-4.7-build-fast")
        XCTAssertEqual(AIModelFamily.speedCounterpart(of: "grok-4.7-build-fast", fast: false, in: grok), "grok-4.7")
        XCTAssertNil(AIModelFamily.speedCounterpart(of: "grok-4.6", fast: true, in: grok))
        let cursor = ["grok-4.7", "grok-4.7-fast", "composer-2.5", "composer-2.5-fast", "cursor-grok-4.5-fast"]
        XCTAssertEqual(AIModelFamily.speedCounterpart(of: "composer-2.5", fast: true, in: cursor), "composer-2.5-fast")
        XCTAssertEqual(AIModelFamily.speedCounterpart(of: "grok-4.7-fast", fast: false, in: cursor), "grok-4.7")
        XCTAssertNil(AIModelFamily.speedCounterpart(of: "cursor-grok-4.5-fast", fast: false, in: cursor))
        let listed = AIClient.grokModels("Available models:\n  - grok-4.7\n  * grok-4.7-build-fast (default)\n")
        XCTAssertEqual(listed.map(\.isDefault), [false, true])
    }

    func testFastModeReachesClaudeOnlyOnOpus() {
        func settings(_ configuration: AIProviderConfiguration) -> String? {
            let args = AICommand.arguments(configuration: configuration)
            return args.firstIndex(of: "--settings").map { args[$0 + 1] }
        }
        XCTAssertEqual(settings(AIProviderConfiguration(model: "opus", fast: true)), #"{"disableAllHooks":true,"fastMode":true}"#)
        XCTAssertEqual(settings(AIProviderConfiguration(model: "sonnet", fast: true)), #"{"disableAllHooks":true}"#)
        XCTAssertEqual(settings(AIProviderConfiguration(model: "opus")), #"{"disableAllHooks":true}"#)
    }

    func testCodexFastTierAndWindowComeFromItsCatalog() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-codex-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        try FileManager.default.createDirectory(at: home.appendingPathComponent(".codex"), withIntermediateDirectories: true)
        let catalog = #"{"models":[{"slug":"sol","visibility":"list","priority":1,"context_window":500000,"service_tiers":[{"id":"priority","name":"Fast","description":"2x speed, increased usage"}]},{"slug":"plain","visibility":"list","priority":2,"context_window":272000,"service_tiers":[]}]}"#
        try Data(catalog.utf8).write(to: home.appendingPathComponent(".codex/models_cache.json"))
        XCTAssertEqual(CodexAnswerCatalog.fastTier(model: "sol", home: home)?.id, "priority")
        XCTAssertEqual(CodexAnswerCatalog.fastTier(model: "sol", home: home)?.note, "2x speed, increased usage")
        XCTAssertNil(CodexAnswerCatalog.fastTier(model: "plain", home: home))
        XCTAssertEqual(CodexAnswerCatalog.contextWindow(model: "plain", home: home), 272000)
    }

    func testCodexReadsTheCatalogItsConfigNames() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-codex-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        let codex = home.appendingPathComponent(".codex")
        try FileManager.default.createDirectory(at: codex, withIntermediateDirectories: true)
        try Data(#"{"models":[{"slug":"sol","visibility":"list","context_window":250000}]}"#.utf8).write(to: codex.appendingPathComponent("models_cache.json"))
        XCTAssertEqual(CodexAnswerCatalog.contextWindow(model: "sol", home: home), 250000)
        try Data(#"{"models":[{"slug":"sol","visibility":"list","context_window":500000},{"slug":"cursor/x","visibility":"list"}]}"#.utf8).write(to: home.appendingPathComponent("managed.json"))
        try Data("model = \"sol\"\nmodel_catalog_json = \"~/managed.json\" # managed\n[features]\nmodel_catalog_json = \"/elsewhere.json\"\n".utf8)
            .write(to: codex.appendingPathComponent("config.toml"))
        XCTAssertEqual(CodexAnswerCatalog.contextWindow(model: "sol", home: home), 500000)
        XCTAssertEqual(CodexAnswerCatalog.models(home: home)?.compactMap { $0["slug"] as? String }, ["sol"])
    }

    func testGrokWindowsComeOnlyFromItsCatalogInfo() throws {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent("grok-models-\(UUID().uuidString).json")
        defer { try? FileManager.default.removeItem(at: url) }
        try Data(#"{"identity":"someone","models":{"grok-4.7":{"api_key":null,"info":{"context_window":256000,"context_windows":[256000,500000]}},"broken":{"info":{"context_window":"big"}}}}"#.utf8).write(to: url)
        XCTAssertEqual(AIProcessRunner.grokWindows(url), ["grok-4.7": 256000])
        let listed = ["grok-4.7-build-fast": 256000, "grok-4.6": 256000]
        XCTAssertEqual(AICommand.grokWindow(listed, requested: "", served: "grok-4.7-build"), 256000)
        XCTAssertEqual(AICommand.grokWindow(["grok-4.7": 500000, "grok-4.6": 256000], requested: "grok-4.7", served: "grok-4.7-build"), 500000)
        XCTAssertNil(AICommand.grokWindow(["grok-4.7": 500000, "grok-4.6": 256000], requested: "", served: "grok-5"))
    }

    func testClaudeWindowChoiceCoversItsMillionTokenModels() {
        XCTAssertEqual(AIProviderKind.claude.contextWindows(model: "opus")?.options, [500_000, 1_000_000])
        XCTAssertEqual(AIProviderKind.claude.contextWindows(model: "")?.standard, 1_000_000)
        XCTAssertNotNil(AIProviderKind.claude.contextWindows(model: "claude-sonnet-5-5"))
        XCTAssertNil(AIProviderKind.claude.contextWindows(model: "claude-opus-4-6"))
        XCTAssertNil(AIProviderKind.claude.contextWindows(model: "sonnet[1m]"))
    }

    func testGrokWindowChoiceNamesTheModelInItsConfig() throws {
        let home = FileManager.default.temporaryDirectory.appendingPathComponent("grok-home-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: home) }
        try FileManager.default.createDirectory(at: home.appendingPathComponent(".grok"), withIntermediateDirectories: true)
        try Data(#"{"identity":"someone","models":{"grok-4.7":{"info":{"context_window":256000,"context_windows":[256000,500000]}},"grok-4.7-build-fast":{"info":{"context_window":256000,"context_windows":[500000,256000]}}}}"#.utf8)
            .write(to: home.appendingPathComponent(".grok/models_cache.json"))
        XCTAssertEqual(AICommand.grokCatalogWindows(model: "grok-4.7", home: home)?.options, [256000, 500000])
        XCTAssertEqual(AICommand.grokCatalogWindows(model: "", home: home)?.standard, 256000)
        XCTAssertNil(AICommand.grokCatalogWindows(model: "grok-5", home: home))
        XCTAssertTrue(AICommand.grokConfig(window: ("grok-4.7-build-fast", 500000)).hasSuffix("\n[model.\"grok-4.7-build-fast\"]\ncontext_window = 500000\n"))
        XCTAssertEqual(AICommand.grokConfig(window: nil), AICommand.grokConfig)
    }

    func testClaudeContextCountsCachedTokens() throws {
        let data = Data(#"{"type":"result","subtype":"success","is_error":false,"result":"{\"answer\":\"ok\"}","structured_output":{"answer":"ok"},"usage":{"input_tokens":12,"cache_creation_input_tokens":3000,"cache_read_input_tokens":17000,"output_tokens":40},"modelUsage":{"claude-opus-5-5":{"contextWindow":1000000}}}"#.utf8)
        let parsed = try AIResponseParser.structured(data, provider: .claude, requestedModel: "opus", duration: 1)
        XCTAssertEqual(parsed.context, AIContextUse(tokens: 20012, window: 1_000_000))
        XCTAssertEqual(parsed.context?.fraction ?? 0, 0.020012, accuracy: 0.000001)
    }

    func testClaudeUsageCountsCachedTokensAsInput() throws {
        let data = Data(#"{"type":"result","subtype":"success","is_error":false,"result":"{\"answer\":\"ok\"}","structured_output":{"answer":"ok"},"usage":{"input_tokens":12,"cache_creation_input_tokens":3000,"cache_read_input_tokens":17000,"output_tokens":40}}"#.utf8)
        let parsed = try AIResponseParser.structured(data, provider: .claude, requestedModel: "opus", duration: 1)
        XCTAssertEqual(parsed.usage.inputTokens, 20012)
        XCTAssertEqual(parsed.usage.outputTokens, 40)
    }

    func testWideScriptsLeadTextRecognition() {
        XCTAssertEqual(ScreenTextLanguages.hints(["en-US", "ko-KR"]), ["ko-KR", "en-US"])
        XCTAssertEqual(ScreenTextLanguages.hints(["sv-SE", "en-US"]), ["sv-SE", "en-US"])
    }

    func testRecognizedTextReplacesTheOldTextInSearch() async throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("reprise-reread-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: root) }
        let store = try MomentStore(root: root, keys: testKeys)
        try await store.insert(Moment(id: "screen", timestamp: Date(timeIntervalSince1970: 100), appName: "Fixture", text: "QEOE E"))
        // A screen saved before its text could be read waits for it.
        try await store.insert(Moment(id: "unread", timestamp: Date(timeIntervalSince1970: 200), appName: "Fixture"), textRead: false)
        let pending = try await store.screensNeedingText(limit: 20)
        XCTAssertEqual(pending.map(\.id), ["unread"])
        let flagged = try await store.textPending(ids: ["screen", "unread", "missing"])
        XCTAssertEqual(flagged, ["unread"])
        try await store.saveRecognizedText(id: "screen", text: "오늘 회의 예산")
        try await store.saveRecognizedText(id: "unread", text: "Approved the hiring plan")
        let left = try await store.screensNeedingTextCount()
        XCTAssertEqual(left, 0)
        let found = try await store.search(MomentQuery(text: "예산"))
        XCTAssertEqual(found.map(\.id), ["screen"])
        let old = try await store.search(MomentQuery(text: "QEOE"))
        XCTAssertTrue(old.isEmpty)
    }
}
