import XCTest
@testable import RepriseCore

/// OpenAI speaker finding: what is uploaded, how turns are read, and which clips carry voices on.
final class OpenAIDiarizationTests: XCTestCase {
    func testTheUploadAsksForSpeakersAndCarriesKnownVoices() throws {
        let request = OpenAIDiarization.request(Data([1, 2, 3]), filename: "recording.m4a", mimeType: "audio/mp4", bearer: "made-up", language: "ko",
                                                references: [.init(name: "Speaker 1", wav: Data([9]))], timeout: 60)
        XCTAssertEqual(request.url?.absoluteString, "https://api.openai.com/v1/audio/transcriptions")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer made-up")
        let body = String(decoding: try XCTUnwrap(request.httpBody), as: UTF8.self)
        for part in ["name=\"model\"\r\n\r\ngpt-4o-transcribe-diarize", "name=\"response_format\"\r\n\r\ndiarized_json",
                     "name=\"chunking_strategy\"\r\n\r\nauto", "name=\"language\"\r\n\r\nko", "name=\"known_speaker_names[]\"\r\n\r\nSpeaker 1",
                     "name=\"known_speaker_references[]\"\r\n\r\ndata:audio/wav;base64,CQ==", "filename=\"recording.m4a\"\r\nContent-Type: audio/mp4"] {
            XCTAssertTrue(body.contains(part), part)
        }
    }

    /// A refusal is saved with the recording, so the part of the key that OpenAI echoes stays out of it.
    func testARefusedKeyOrSignInIsNotQuoted() {
        let echoed = "Incorrect API key provided: made-up*************1234. You can find your API key at https://platform.openai.com/account/api-keys."
        for status in [401, 403] {
            let refusal = OpenAIRealtime.refused(status: status, detail: echoed, apiKey: true)
            XCTAssertEqual(refusal.message, "OpenAI did not accept the API key. Check it in AI & Models > API Keys.")
            XCTAssertEqual(refusal.code, "unauthorized")
        }
        XCTAssertEqual(OpenAIRealtime.refused(status: 401, detail: "Your authentication token has expired.", apiKey: false).message,
                       "OpenAI did not accept the ChatGPT sign-in. Sign in to Codex again.")
        XCTAssertEqual(OpenAIRealtime.refused(status: 403, detail: "Country, region, or territory not supported", apiKey: true).message,
                       "OpenAI did not accept the API key (Country, region, or territory not supported). Check it in AI & Models > API Keys.")
    }

    func testTurnsAreReadAndEachVoiceGivesOneClip() {
        let turns = OpenAIDiarization.turns(from: ["segments": [
            ["speaker": "A", "start": 0.0, "end": 1.0, "text": "1번 안건입니다."],
            ["speaker": "A", "start": 1.5, "end": 3.3, "text": "진행 상황을 말씀해 주세요."],
            ["speaker": "B", "start": 4.4, "end": 19.0, "text": "길게 말합니다."],
            ["speaker": "A", "start": 20.0, "end": 21.5, "text": "좋아요."],
            ["speaker": "C", "start": 24.0, "end": 25.0, "text": "네."],
            ["speaker": "", "start": 26, "end": 27, "text": "no speaker"],
            ["speaker": "A", "start": 30, "end": 29, "text": "backwards"]]])
        XCTAssertEqual(turns.map(\.speaker), ["A", "A", "B", "A", "C"])
        let spans = OpenAIDiarization.referenceSpans(turns)
        XCTAssertEqual(spans.map(\.speaker), ["A", "B"], "C spoke under two seconds")
        XCTAssertEqual(spans[0].start, 0); XCTAssertEqual(spans[0].end, 3.3, "short turns across a brief pause count as one stretch")
        XCTAssertEqual(spans[1].end, 14.4, accuracy: 0.001, "clips stop at ten seconds")
        let wav = OpenAIDiarization.wav([0, 0.5, -0.5, 1], sampleRate: 16_000)
        XCTAssertEqual(wav.count, 44 + 8)
        XCTAssertEqual(String(decoding: wav.prefix(4), as: UTF8.self), "RIFF")
    }

    /// A clip is cut from the samples by the model's times, which can fall outside the audio.
    func testClipSamplesStayInsideTheAudio() {
        // One second of audio at 16 kHz.
        XCTAssertEqual(OpenAIDiarization.sampleRange(start: 0.25, end: 0.5, sampleRate: 16_000, count: 16_000), 4_000..<8_000)
        XCTAssertEqual(OpenAIDiarization.sampleRange(start: 0.5, end: 3, sampleRate: 16_000, count: 16_000), 8_000..<16_000)
        XCTAssertEqual(OpenAIDiarization.sampleRange(start: 2, end: 4, sampleRate: 16_000, count: 16_000), 16_000..<16_000,
                       "a turn placed after the audio ends gives no samples instead of a range past the end")
        XCTAssertEqual(OpenAIDiarization.sampleRange(start: -1, end: 0.5, sampleRate: 16_000, count: 16_000), 0..<8_000)
        XCTAssertEqual(OpenAIDiarization.sampleRange(start: .nan, end: .infinity, sampleRate: 16_000, count: 16_000), 0..<16_000)
        XCTAssertEqual(OpenAIDiarization.sampleRange(start: 0, end: 1, sampleRate: 16_000, count: 0), 0..<0)
        let samples = [Float](repeating: 0.25, count: 8)
        let range = OpenAIDiarization.sampleRange(start: 3, end: 5, sampleRate: 4, count: samples.count)
        XCTAssertEqual(OpenAIDiarization.wav(samples[range], sampleRate: 4).count, 44, "an empty clip is a header with no samples")
    }
}
