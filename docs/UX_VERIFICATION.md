# Reprise workflow verification

Use a separate, disposable vault and synthetic content. Do not turn on capture,
change the permissions of someone's installed app, use their cloud credentials, or
request paid model calls as a side effect of running tests.

`swift test` exercises the App, Core and MCP targets on macOS. Tests that require
external services or live devices may skip by design. After building, run
`node script/check_mcp.mjs .build/debug/RepriseMCP` for the local stdio smoke check.

| Feature | What to verify | Covered without real user data |
| --- | --- | --- |
| Start, reopen, Dock/menu/shortcuts | Reopen after browsing an old day; latest saved screen opens. An older notification/citation still opens its target. Search Only doesn't move the timeline. | Timeline model tests; verify actual AppKit entry points, multi-display and Space focus manually. |
| Capture and exclusion rules | Edit multiple bundle IDs/title phrases, including pasted whitespace; check foreground/background exclusions and unchanged-screen behavior. Start/pause stay explicit. | Rule parsing/matching and synthetic image processing. ScreenCaptureKit, an actual display switch and prompt transitions are manual. |
| OCR and browser metadata | Save a synthetic still; if text reading cannot finish, capture can continue and OCR retries separately. Check URL and private-title behavior in a disposable browser profile. | Image encryption, recognition lane and browser-address tests; real browser permissions and app coverage are manual. |
| Timeline, calendar and accessibility | Latest, 30-second movement, large gaps, historic dates, the empty-vault explanation, search-selected memories and recording lanes. Explicit navigation must win over background refresh. | Timeline navigation and calendar tests; toolbar keyboard/VoiceOver and focus smoke remain manual. |
| Search and AI answers | Type rapidly, change filters or close; stale lookups must not publish. Check local Korean text/date queries, saved conversations, citations, follow-ups, and failed/cancelled answers. | Deterministic search lifecycle, query/time, retrieval, saved-answer and search view tests; each live provider is opt-in. |
| Import, archive, retention, delete, export | Mix a valid and an unreadable image; confirm later files import and counts are clear. Verify new media stays sealed, rewrites do not strand previews, deleting an old record keeps you nearby, and explicit full/matching/AI-evidence exports have the right scope and are owner-readable only. | Synthetic vault/media, retention, archive, export and media-remapping tests. Exported JSON is intentionally plaintext; choose its destination accordingly. |
| Meeting record and transcription | Test explicit microphone and optional system audio, save/stop, failed transcription retry, language and speaker selection, summary settings and retention of audio if transcription fails. | Existing fixtures, routing/merge and synthetic audio tests; real microphone, system audio and hosted transcription/summarization require separate opt-in. |
| Audio playback and transcript | Use click/drag, keyboard, and VoiceOver seeking; verify actual audio position, pause/resume, speaker labels, active row and scrolling of long transcripts. | Synthetic WAV, intercepted player seek and transcript presentation tests; actual output devices are manual. |
| Live captions | Check start/stop, input selection, translation, readable styling/placement and no unexpected recording. | Synthetic caption state tests; real microphone/system audio, translation and display changes are manual. |
| Meeting assistant | Repeat an identical utterance, reopen the window with transcript and answers already loaded, compare Reduce Motion, and confirm citations open the intended record. | Transcript/answer state and answer-router tests; live listening, streaming latency and handoff are manual. |
| AI providers and provider settings | Check account/model/thinking/Fast settings, unavailable provider messages, source URLs and returned usage data. | Catalog/config and mocked route/parsing tests; external sign-in, billable calls and model availability are not covered. |
| MCP in and out | Incoming memory access should default deny. In the server editor, check a server, then edit the connection or cancel; stale discovered tools must not remain selectable. | Local MCP tests/stdio smoke; external MCP auth, host installations and the editor's in-window interaction are manual. |
| Onboarding, permissions, appearance, reminders | Validate denial/approval/reopen, launch/drop-down settings, global shortcuts, text size, theme, contrast and Reduce Motion without changing defaults. | Preference and limited view tests; OS prompts, accessibility and true multi-display layout are manual. |
| Updates, signing, release | Keep feed/signing contracts unchanged. Verify a signed update, clean install and rollback on suitable macOS versions in a release pass. | Existing signing/manifest checks where available. No update feed, signing, packaging or release channels changed in the UX pass. |
