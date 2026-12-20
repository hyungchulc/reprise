# Changelog

## 0.9.0-alpha.21

- **Screen text from MCP is no longer reported as finished while OCR is still writing.** `reprise_get_memory` and `reprise_search` read the text and its pending status from one row, so an empty or old excerpt is no longer returned as recognized.
- **A screen bookmarked just before archiving keeps its original.** The archive step rechecks the bookmark in the same update that moves a still into a movie, so a still bookmarked after selection is left in place.

## 0.9.0-alpha.20

- **Quitting no longer crashes while the library is being read.** Before it exits, Reprise now waits for the library query it is running, then closes the library, so a quit or an update install no longer leaves a crash report.
- **Log out, restart and updates are no longer held up by a paused Reprise.** With nothing recording, Reprise closes its library and agrees to quit at once, instead of answering cancel and quitting by itself a moment later.

## 0.9.0-alpha.19

- **A long transcript line reaches the summary whole.** A line too long for one part of a meeting summary is sent in pieces instead of being cut, and a long meeting title is cut by the bytes it takes, so every request stays inside the provider's budget.
- **A long meeting's summary is merged even when no two parts fit the budget together.**
- **Only web links are clickable in an assistant answer.**
- **OpenAI's own words are left out when it turns a key or a sign-in away.**
- **The summary transcript names who spoke each line.**
- **A short word heard in two languages is kept once.**
- **A part of the day beside a week or a month stays a search word.**
- **An Anthropic web answer leaves out what was said before the search.**
- **Cached prompt tokens count in the input a command-line run reports.**
- **Captions put a space before a phrase still being heard,** and keep captions that end in a line break.

## 0.9.0-alpha.18

- **Join passwords stay out of saved addresses.** Saved browser addresses drop meeting join passwords, share keys, session IDs and addresses carried inside them.
- **A recording opens where you chose, even after a lookup or refresh.** A late lookup no longer leaves its panel over a different screen, and a refresh keeps the timeline cursor on the open recording.
- **Deleting a meeting removes the other side's audio kept beside it,** unless another meeting still uses that recording.
- **A transcript survives an interrupted re-transcription.**
- **A stopped answer stays stopped.**
- **A tool call with cut-off arguments is refused** instead of run.
- **Time asleep no longer counts against the audio mix limit,** so a Mac that sleeps mid-mix keeps both sides of the meeting.

## 0.9.0-alpha.17

- **A deleted screen leaves the movie.** A movie written while one of its screens was deleted is rewritten without that screen on the next cleanup. If one movie cannot be rewritten, the cleanup goes on to the next.
- **Another recording opens at the chosen point.** Choosing a point in a recording while another is open starts there, and that point stays when the recording before it was still loading.
- **Quitting waits while a recording is saved.** A stop that arrives during the save waits until the audio is sealed and indexed, or has failed.
- **The recovery key works for a library opened through a link.**
- **Search keeps numbers like 24/7.** A number that is not a date stays a text search, and parts of the day follow the clock on a day it changes.
- **An excluded app matches whatever the case of its bundle ID.**
- **A silent Codex stops at the sign-in time limit.**
- **A screen that cannot be read clears its picture.** The previous screen no longer stays up under the new one.
- **Speaker clips stay inside the audio they are cut from.**
- **An answer that was stopped stays marked as stopped.**
- **Stopping a meeting that was not saved says so.**

## 0.9.0-alpha.16

- **Captions follow a new microphone.** When the caption input changes, Reprise opens that input and keeps listening. If it cannot open the input, it says why instead of going quiet.
- **An interrupted transcription does not leave an unencrypted copy.** The work folder is removed once it is an hour old and nothing is using it. The recording stays.
- **A CLI provider fails closed when its pipe guard cannot be set.** The request ends as a failure instead of running without the guard.
- **The tool server names the same version as the app.** RepriseMCP reports the app version, and the check rejects a mismatch.

## 0.9.0-alpha.15

- **The overlay opens on the newest screen.** Opening the full overlay reads the newest saved
  screen before it counts the library. A refresh in the background keeps the place on the
  timeline, Search Only no longer moves it, and a notification or citation still opens its
  own memory. A newer meeting no longer stops Latest from following new screens, and an
  empty library says how to start saving screens.
- **Search keeps up with typing.** Changing the words or the filters drops the lookup that
  was running, and results that arrive after search is closed are ignored.
- **Export says what it exports.** Export All Memories exports the whole library. Export
  Matching Memories and Export Supporting Memories export the local matches and the memories
  behind an AI answer, and no more than those. The save dialog says that the JSON is not
  encrypted, and only the account that saved the file can read it.
- **Delete removes the memory it asked about.** The confirmation keeps the exact memory.
  After an older screen is deleted the timeline stays near that time; it used to jump to
  the newest screen.
- **An import goes on past a damaged image.** One image that cannot be read or saved no
  longer stops the rest, and the result says how many of the chosen images were imported.
- **Recordings seek from the keyboard.** A step made with the keyboard or with VoiceOver
  seeks at once. A drag still seeks once, when it is let go.
- **The lists of excluded apps and private title words keep their line breaks.** The editor
  in Settings used to drop them.
- **The assistant marks a question answered only when it was.** A heard question that the
  queue set aside or replaced stays open.
- **Tool servers follow their settings.** Editing an MCP server clears the tools of the old
  connection, closing a connection check cancels it and disconnects, and a refresh that was
  cancelled no longer leaves its connection behind.
- **A tool server that stops reading no longer ends Reprise.** A call to an MCP command
  server that had stopped reading closed the whole app, with no error and no crash report.
  The call now fails with an error and Reprise keeps running.
- **Smaller fixes.** A prompt cancelled while it waits behind another answer passes its turn
  on. Only http and https addresses are kept as cited pages. A failed OpenAI answer session
  is closed. Captions and the assistant window are not placed while no screen is attached.
  A search answer stays when its usage cannot be saved.
- **RepriseMCP no longer crashes while it shuts down.** It ran its exit-time cleanup while a
  worker thread was still closing the library. It now leaves at once; it opens the library
  read-only, so nothing needs saving.

## 0.9.0-alpha.14

- **The meeting assistant waits for the others to finish asking.** It used to answer the
  moment a line ended in a question mark, often while they were still asking. Now it answers
  once they have been quiet for two and a half seconds, and the question runs from the start
  of their turn to its end, with the sentences around the question mark.
- **Answer Last Question answers in full, and only the question asked.** It waits for the
  others to finish the line they are saying, then answers their latest turn with every point
  that matters. Lines an answer already took in never join the next question, and each
  question the others ask is answered apart from the answers before it, so two questions no
  longer run together. Answers that come on their own stay brief.
- **Answers say more.** An answer starts with a sentence that can be said as it is, then gives
  the facts behind it, with numbers, dates, names and reasons, as points. OpenAI answers with
  gpt-realtime-2, which reasons better than the first gpt-realtime. A lead-in such as "Let me
  check" before a search no longer shows up in the answer.
- **Answers from the AI & Models provider see the newest lines.** The provider read the first
  4 KB of the transcript, its oldest lines, so a long conversation could leave out the
  question itself. The transcript now fits whole, with the question and the lines just before it.

## 0.9.0-alpha.13

- **RepriseMCP marks screens whose text is still to be read.** `reprise_search` and
  `reprise_get_memory` give `text_pending: true` for a screen saved before its text could be
  read, so a reader that copies screen text elsewhere can come back for it once Reprise has
  read it.
- **A restart Reprise makes on its own resumes recording whenever it was on**, also when the
  quit before it was cut short.

## 0.9.0-alpha.12

- **Screens are saved even when text recognition stops answering.** A capture now waits at
  most 20 seconds for a screen's text. After that the screen is saved without its text, and
  Reprise reads the text in the background later. Before, one Vision request that never
  returned held up every capture behind it. After the macOS 27.2 update, the first request
  waited on the Neural Engine compiler, and no screen was saved until Reprise was restarted.
  Imported pictures are saved the same way.
- **Reprise restarts itself when text recognition or capture stays stuck.** This happens
  when text recognition fails for ten minutes in a row, or when one capture runs for ten
  minutes. Reprise restarts in the background, at most once an hour, and only when no
  window is open and no meeting, captions, assistant, answer, import or download is running.
  Recording comes back as it was, and the window stays closed.
- **Background reading also covers screens saved without text**, besides screens from
  before 0.8.1. It keeps looking for them while Reprise runs. Settings > Screen Recording
  shows how many are left. Screens saved without the menu bar are read from their top edge.

## 0.9.0-alpha.11

- **Overlay buttons take clicks across their whole cell.** Latest memory, search, screen
  text, zoom, playback, recording, close and More answered only on the icon's own shape, a
  few points across, so a click beside the icon on its bar did nothing; 7 points from the
  centre of the Latest memory arrow already missed. Each icon now answers across its cell,
  and the icons stay where they were.
- **Latest memory moves at once.** It shows the newest screen first and counts the library
  behind it. Before, it counted every memory before anything moved, and a scroll in that
  time dropped the jump.

## 0.9.0-alpha.10

- **Screens are saved without the menu bar.** The memory overlay keeps the live menu bar
  and shows each memory below it, where the screen showed it. Before, the live menu bar sat
  on top of the one in the saved screen whenever Reprise was in the menu bar only, since
  such an app cannot hide it. Screens saved earlier are shown without their menu bar too;
  their files stay as they are. A full-screen window that covers the top edge is still
  saved whole and shown below the menu bar.
- **The Dock alone hides while the overlay is open**, and the overlay's top controls sit
  below the menu bar on every display.

## 0.9.0-alpha.9

- **Scrolling reads only what came into view.** When part of the screen only scrolled, the
  lines already read move along with it, and only the rows that came into view are read. In
  our samples a scrolled page cost about half of reading it whole.
- **Lighter checks for misread lines.** Box borders drawn in text, as in terminal apps, no
  longer count as signs of a misread line, and a line read again is remembered while it stays
  on screen or scrolls. In 0.9.0-alpha.8 these checks took about half of the screen reading.
- **Counting the library after each capture** reads only the new memories; the whole library
  is counted at most once a minute.

## 0.9.0-alpha.8

- **Lighter screen reading.** Each new screen is compared with the last one in small tiles,
  and only the lines that changed are read again; the rest keep the text read before. Every
  change is still saved and typed text is still read. In our samples saving a screen after a
  typed word took about a third of the CPU of reading the whole screen, and after a blinking
  cursor about a quarter.
- **Korean, Japanese and Chinese inside Latin lines.** A line mostly in Latin letters used to
  turn the Korean, Japanese or Chinese in it into stray letters and bars. Such lines are now
  read again with that language first, so "Stockholm Central에서 만나요" keeps its Korean.
- **No dictionary correction of screen text.** Text is read as shown, which keeps names and
  code intact and costs about half as much; Korean reads the same.

## 0.9.0-alpha.7

- **Find speakers with OpenAI.** Settings > Audio & Meetings > Speakers > Find speakers
  chooses OpenAI's diarization model instead of the speaker model on this Mac, through your
  ChatGPT plan or OpenAI API key. The words still come from the chosen engine; OpenAI only
  says who spoke when. Long recordings go in 20-minute pieces with a short clip of each
  voice, so a voice keeps its name through the whole meeting. When OpenAI cannot help, the
  speaker model on this Mac takes over if it is downloaded.

## 0.9.0-alpha.6

- **Transcribe with Gemini.** Choose Gemini in Settings > Audio & Meetings, or in Audio >
  Transcribe With, to have Google's Gemini listen to a meeting recording, with your Google AI
  plan through the Antigravity CLI or with a Gemini API key. Gemini also tells the voices
  apart, so recordings up to 20 minutes get speaker labels without the speaker model;
  longer ones are labeled on this Mac when the speaker model is downloaded. Through
  Antigravity it takes a few minutes for each 20 minutes of a recording. When Gemini cannot
  transcribe, Reprise transcribes with Apple on this Mac instead and says why.
- The Audio menu and the menu bar menu choose the transcription engine.

## 0.9.0-alpha.5

- **The meeting assistant searches the web.** When a question needs the public web, such
  as news, prices, people or a version number, the assistant searches it and shows the
  pages it used beside the memories; a page opens in the browser. It searches through
  Codex or Claude Code signed in on this Mac, within the plan's limits, or with an
  OpenAI, Gemini or Anthropic API key. When OpenAI answers, it decides when to search;
  with another provider, the assistant searches when your memories have nothing. Settings
  > Meeting Assistant > Web Search chooses the route.
- **Plug in your own MCP servers.** Settings > Meeting Assistant > MCP Tools adds a server
  by command, such as `npx -y …`, or by address, with environment variables or a token
  kept in the login keychain. Check starts the server and lists its tools: tools that only
  read start on, and tools that change things start off. While OpenAI answers, the
  assistant calls the tools that are on by itself, and servers turned on mid-meeting join
  without starting over.
- Source buttons under an answer wrap onto more lines.

## 0.9.0-alpha.4

- **Search, summaries and the meeting assistant with an API key.** AI & Models offers
  OpenAI API, Anthropic API and Gemini API beside the subscriptions. Paste a key and
  Reprise answers searches, writes meeting summaries and answers in the meeting assistant
  with it, billed by the token to that API account, with no CLI or subscription. The
  model list comes from the key's account; Automatic uses each vendor's fast, low-cost
  model, such as the newest GPT mini, Claude Haiku or Gemini Flash. Keys stay in the
  login keychain and go only to their vendor, and an error says whether the key, the
  model or the account's limit was the problem.
- AI & Models > API Keys holds all three keys, and the usage list names each provider.

## 0.9.0-alpha.3

- **Meeting assistant.** A small window beside the meeting hears you through the
  microphone and the others through Mac audio, writes down what each side says, and
  answers when the others ask a question: about a second after the question, from what
  was said and from your memories, with buttons that open the memories it used. Type
  your own question in the window, or answer the last question with a shortcut. The
  window floats over other apps, also full-screen ones, without taking focus. What the
  assistant hears is not saved.
- **Fast answers with OpenAI, or with any provider.** With the ChatGPT plan of the Codex
  CLI on this Mac or an OpenAI API key, OpenAI's Realtime model answers as text and
  searches your memories while it answers. Without OpenAI, the provider chosen in AI &
  Models answers from the conversation and the memories that match the question's
  words; with Apple's on-device model or Ollama, nothing leaves the Mac. On macOS 26 the
  assistant can also listen on this Mac.
- **Open it how you work.** Settings > Meeting Assistant can open it with every meeting
  recording and close it when the recording stops. Settings > General > Shortcuts sets
  shortcuts for Meeting Assistant and Answer Last Question, and the menu bar menu and
  the Audio menu have both commands.
- **Live listening stops when the Mac sleeps.** Like meeting recordings, live captions
  and the assistant stop when the Mac sleeps or you switch users, so the microphone never
  comes back on by itself.
- Live Captions settings list the spoken languages also when OpenAI makes the captions.

## 0.9.0-alpha.2

- **Live captions.** Reprise listens to what the Mac plays, or to the microphone, and
  shows captions over every app, also full-screen video, translated into your language
  as they are spoken: a Swedish video gets Korean captions about two seconds behind the
  speech. Turn them on from the Reprise menu or with a shortcut. Move Captions lets you
  drag them anywhere, such as below a video; clicks pass through them. Captions are not
  saved.
- **Captions by OpenAI or by this Mac.** OpenAI's live translation recognizes the spoken
  language by itself and writes captions in 57 languages, with the ChatGPT plan of the
  Codex CLI on this Mac or an OpenAI API key. On macOS 26, this Mac makes captions with
  Apple's speech recognition and translation once the spoken language is chosen, and
  nothing leaves the Mac. Settings > Live Captions says when this Mac cannot recognize
  or translate a language, and downloads a translation language when it can. Automatic
  uses OpenAI when its account works and this Mac otherwise, also when the connection
  drops.
- **Caption style.** Text size, color, background, number of lines, top or bottom, and
  the spoken words above the translation, with a preview.
- **More shortcuts.** Settings > General > Shortcuts sets shortcuts for Live Captions
  and Record Meeting beside Search Memory and Search Only. They work in every app; the
  next press turns captions off or stops and saves the meeting, and a notification says
  what the meeting shortcut did. The menu bar menu and a new Audio menu have the same
  commands.

## 0.9.0-alpha.1

- **Choose the transcription engine.** Settings > Audio & Meetings offers three:
  Apple's speech models on this Mac (as before), OpenAI's Whisper on this Mac through
  WhisperKit, and OpenAI's newest transcription models online. Whisper downloads once
  from Hugging Face, in the size you pick (Large v3 Turbo, 627 MB, is recommended), and
  recordings never leave the Mac. OpenAI offers GPT Transcribe, GPT Live Transcribe,
  GPT-4o Transcribe, GPT-4o mini Transcribe and GPT Realtime Whisper.
- **OpenAI with a ChatGPT plan or an API key.** With a ChatGPT plan, Reprise asks the
  Codex CLI on this Mac for its ChatGPT sign-in each time, keeps it in memory and never
  stores it. Without a subscription, an OpenAI API key works instead; it stays in the
  login keychain. The recording goes to OpenAI in ten-minute pieces, three at a time,
  and an hour of audio takes about a minute. When neither account works, or OpenAI
  fails, the recording is transcribed with Apple on this Mac, and the transcript says so.
- **Transcribe again with another engine.** The transcribe button in a recording uses
  the chosen engine; its menu transcribes that one recording with another.
- **Speaker labels.** Turn on Label speakers and a speaker model, about 30 MB, finds who
  is speaking, on this Mac, with every engine. The transcript and its text name each
  speaker, such as Speaker 1; click a name to rename that speaker everywhere in the
  recording, so summaries and searches say who said what. Recordings up to two hours
  are labeled.
- **Long follow-up threads keep their topic.** Each question still carries the last four
  turns in full, and now also up to eight earlier questions of the same thread.

## 0.8.2-alpha.2

- **The search bar fits again.** Fast mode is a bolt button beside the thinking level,
  so the Audio switch keeps its full width.
- **Recordings open only when you choose them.** Moving through the timeline steps
  through screens alone. A recording opens from its lane under the timeline, at the
  moment you click, from search results or from a citation, and stays open while the
  timeline is anywhere within the recording, not just at its start. The recording panel
  has close and delete buttons.
- **Context window choice.** Settings > AI & Models offers the windows the provider's
  CLI has for the model: Claude 1M or 500K on its latest models, Grok 256K or 500K.
  Claude Code works within 500K and compacts at its edge while the model keeps 1M. Grok
  applies a window only to a model named on its command line, so choosing one while
  Grok's default model is in use names that model. Codex keeps the window its own model
  catalog sets.
- **Codex follows the catalog it uses.** When Codex's own config names a model catalog
  with `model_catalog_json`, Reprise lists models, thinking levels, Fast mode and context
  windows from that file, as Codex does, instead of from Codex's download cache. Models a
  proxy serves under a provider prefix, such as `cursor/...`, are left out, because
  Reprise runs Codex against OpenAI directly.
- **Grok shows its context window.** Grok answers show the ring too, 256K by default.
  Reprise reads the window from the model list the Grok CLI downloads for each request,
  and the choices in Settings from the CLI's cached copy of that list, taking only the
  window fields.

## 0.8.2-alpha.1

- **Fast mode.** A Fast switch next to the thinking level, and in Settings, for models
  that have one. Claude uses its `fastMode` setting on Opus 5.5, Opus 5 and Opus 4.8;
  Anthropic bills it to usage credits even while the plan has usage left. Codex uses
  the Fast service tier its model catalog lists, such as "2x speed, increased usage".
  Grok and Cursor switch to the model's `-fast` twin, so their model menus now list
  each model once. Turning Fast mode on asks first and says what it costs.
- **Context use.** Each answer shows how much of the model's context window the request
  filled, as a ring with a percentage, for Claude, Codex, OpenCode and Ollama. Grok,
  Gemini and Cursor report the tokens but not their window, so only the count shows.
  Reprise sends the last few turns and fresh excerpts with every question, so a long
  conversation never fills the window.
- **Recordings stay in view during search.** The recording panel above the bottom bar
  stays open while search is open. Choosing a recording in the results opens it there
  instead of inside the results.
- **Audio filter switches at once.** Turning on Audio or choosing an app no longer
  shows the previous screen results until the new list arrives.
- **Search Only shortcut.** A second shortcut in Settings > General opens just the
  search box, with no memory view behind it, and leaves the menu bar and Dock in place.
  Escape or a click elsewhere closes it, and opening a memory from it shows the full
  view. It has no default; record one to use it.

## 0.8.1-alpha.4

- Starting screen recording from the memory window keeps the window open. Recording is
  on at once, and screens are saved again when the window closes, as before.

## 0.8.1-alpha.3

- **Recording no longer stops a minute after launch.** In 0.8.1-alpha.1 and alpha.2,
  reading older screens again ran text recognition at background priority beside the
  capture's own; Vision stalled both, so no screen was saved after the first minute and
  quitting or updating could hang. All text recognition now runs one request at a time
  at utility priority, and quitting or updating waits at most five seconds for capture.

## 0.8.1-alpha.2

- **Answers no longer fail over citation slips.** An answer that wrote a label in
  another form, or cited a memory in its text without listing it, failed with "The
  response cites evidence that was not supplied." Labels are now read leniently,
  references to evidence that was not supplied are removed from the answer, and only
  an answer whose citations were all invented is rejected.

## 0.8.1-alpha.1

- **Korean screen text.** Text recognition put English first, which dropped or garbled
  Korean, so Korean words on screen could not be found. Recognition now detects the
  language itself and reads Korean, English and Swedish on the same screen. Screens
  saved before this version are read again in the background, newest first and one at
  a time; it waits while on battery, and Settings > Screen Recording shows how many
  remain.
- **Time words in search.** 오늘, 어제 저녁, 지난주, 3일 전, 10월 13일, today, last week
  and similar words show that time instead of searching for the words. A time word
  alone spreads up to 96 activities across that time, and other words search the text
  inside it. Parts of the day count only beside a day word, since they are also
  everyday words.
- **Model and thinking level in search.** Menus next to the provider choose the model
  and its thinking level, and Settings has the same choices. Claude, Codex and Grok
  take the level as a setting (high unless changed); Gemini and Cursor models are
  grouped into families with their levels. While the model list loads, Settings keeps
  the saved model instead of opening the identifier field.
- **Escape starts a new search.** Closing search with Escape clears it, so the next
  search starts fresh; an answered search stays under recent searches, and one still
  answering is kept. The minimize button still keeps the search.
- **Apple Intelligence searches.** Search plans from the on-device model no longer fail
  as invalid: a same-day range means that day, unusable fields are dropped, time words
  in the question fill missing dates, and a wrong kind falls back to all memories.

## 0.8.0-alpha.1

- More AI providers. **Gemini** runs through Google's Antigravity CLI (`agy`), which
  replaced the personal Gemini CLI; **Cursor** through `cursor-agent`; **OpenCode** with
  its free models and no account, zero-retention models first; **Apple Intelligence**
  with Apple's on-device model on macOS 26; and **Ollama** with models on this Mac,
  downloadable from Settings. Every CLI keeps the no-tools contract: tools are denied
  by each CLI's own permissions and a kernel sandbox, and any tool use fails the request.
  Google has suspended accounts that used Gemini sign-ins through third-party tools;
  Reprise runs Google's own CLI and never reads the sign-in, but choose Gemini only if
  you accept that risk. With no model chosen, Gemini uses its light-thinking Flash
  model, about 6 seconds a request; Antigravity's own default thought for over a minute.
- **Install** in Settings > AI & Models runs a missing provider's official installer in
  Terminal. Apple Intelligence opens its System Settings page instead.
- **Meeting summaries.** When a transcript is ready, the chosen provider writes an
  overview, key points, decisions and action items, and a notification opens the
  recording. Long meetings are summarized in parts and merged. Recordings have Summary
  and Transcript tabs, and a summary says when its transcript has changed. Turn the
  automatic summary off in Settings > Audio & Meetings.
- **Recovery key.** Settings > Privacy > Encryption shows the library's recovery key
  after your Mac password or Touch ID, to copy or save. If the keychain loses the key,
  Reprise asks for it when it opens and puts it back.
- **Browser addresses.** Screens from Safari and Chromium browsers keep the page address,
  without fragments, sign-in tokens or private windows. Addresses are searchable and
  a button opens the page again. macOS asks once per browser; Settings > Privacy turns
  it off.
- **Multiple displays.** Reprise captures the display you are using: the one with the
  front window, or the one you scrolled or clicked in more recently than you typed.
  Each display keeps its own resolution, and 1x displays get sharper OCR.
- **Search.** Korean words now match with particles (회의 finds 회의에서), and the AI
  plans terms without particles and adds the English or Korean equivalent.
- The MCP `reprise_get_memory` tool returns a meeting's summary and a screen's address.

## 0.7.0-alpha.1

- The menu bar no longer makes a screen count as new. Its clock and live status items,
  such as CPU or network meters, changed in most captures. On one real hour, a fifth of
  saved screens differed only there or not visibly at all, and each one cost OCR and
  storage. The menu bar stays in the saved image but is left out of screen text, unless a
  full-screen app covers it.
- Compressed screens older than 7 days are re-encoded once at half resolution, never
  below 1280 pixels on the longer side. That uses a quarter of the pixels, so a month of
  history takes far less space; search text, thumbnails and the timeline are unchanged,
  but small text in old screenshots gets harder to read. Choose the age or turn it off in
  **Settings > Storage > Compression**.
- JPEG thumbnails from early versions are re-encoded as HEIC in the background, about
  half their size.

## 0.6.0-alpha.2

- Recent searches saved before encryption, including their saved answers, are sealed
  as soon as Reprise opens. 0.6.0-alpha.1 left them readable until the next search.

## 0.6.0-alpha.1

- The vault is encrypted. The database moves to SQLCipher (AES-256 with per-page HMAC,
  full-text search unchanged), and screenshots, thumbnails, imports, compressed screen
  movies, meeting recordings and search history are sealed with AES-256-GCM. New
  screens are encoded in memory and written only sealed; compressed movies are sealed
  fragment by fragment as they are encoded.
- One random key per library lives in the login keychain as “Reprise Vault Key”.
  Reprise and its MCP helper read it without asking; macOS asks you before any other
  program can. Deny such a request unless you started it.
- The first launch converts the existing library: the encrypted database is checked
  against the original before it replaces it, and older media are sealed in the
  background within a minute or two. A copy of a real library (3,500 memories,
  3,900 files, 440 MB) converted in about 8 seconds.
- MCP consent is signed with a keychain-derived key, so another program can no longer
  enable MCP access by editing `mcp-access.json`. The current setting is kept once
  during conversion. Restart MCP clients after updating so they launch the new helper.
- Meeting recordings are sealed when recording stops and are transcribed from the
  sealed file; playback and screen decoding read sealed files without plaintext copies.
- A library that cannot be opened, for example because its key is missing, now shows
  an explanation instead of crashing at launch.

`sqlite3`, Quick Look and other apps can no longer open vault files. If the login
keychain is reset, the vault cannot be decrypted. Apple Development signing and the
Sparkle public key are unchanged; this release is still unnotarized.

## 0.5.0-alpha.1

- Multilingual meeting transcription. Choose up to five languages in Audio settings.
  On macOS 26 and later, every chosen language hears the recording in one on-device
  SpeechAnalyzer pass, and each passage keeps the language whose recognizer is most
  confident. Speech models download as soon as a language is chosen; no Speech
  Recognition permission is needed. Earlier macOS versions use on-device Dictation
  models for each language.
- Screen compression. Screens older than 15 minutes move into HEVC movies, roughly
  4–7 times smaller than the HEIC stills in our samples. Search text, thumbnails and
  bookmarked screens are unchanged. Deleting a compressed screen also re-encodes its
  movie without it. New thumbnails are HEIC. Settings > Storage > Compression.
- Settings keep their values when a later version adds options. Earlier releases
  reset every setting in that case.
- Screen recording that was on resumes after a crash, force quit, power loss,
  restart or shutdown.
- The vault folder and database are now private to your macOS account (0700/0600);
  the database was readable by other local accounts.
- Bookmark and storage changes no longer rewrite the full-text index, and files left
  by an interrupted capture or compression are cleaned up.

The vault is still not application-encrypted. Apple Development signing and the
Sparkle public key are unchanged; this release is still unnotarized.

## 0.4.0-alpha.3

- Maintenance release to exercise the signed Sparkle update from alpha.2.
- No feature, settings, database schema or vault-location changes.

Apple Development signing and the Sparkle public key are unchanged. This release
is still unnotarized. A successful manual alpha.2 installation has been confirmed
on the maintainer's Mac; the earlier interruption's cause remains unconfirmed.

## 0.4.0-alpha.2

- Fix the MCP result initializer for the Swift toolchain used by GitHub Actions.
- Build each app in a fresh staging bundle before replacing the local artifact.
- Include explicit copy-and-open instructions in the DMG and distinguish copying
  failures from first-launch Gatekeeper approval.
- Publish new versioned DMG and ZIP downloads without replacing alpha.1 assets.

The reported installation interruption has not yet been reproduced or resolved.
This remains an Apple Development-signed, unnotarized alpha, not a notarization fix.

## 0.4.0-alpha.1

First public alpha.

- Native screen-memory timeline with local OCR, app icons, calendar navigation,
  recording-gap compression and configurable global shortcut.
- Inline AI search with memory citations, follow-up conversations and saved history.
- Explicit microphone/system-audio recording, local transcription and inline playback.
- Codex, Claude and Grok subscription CLI adapters with editable model selection.
- Opt-in read-only MCP tools and client installation from Settings.
- Sparkle updates from GitHub Releases with signed feed and archive verification.
- English documentation, Korean README, DMG and app ZIP distribution.

Known alpha limits include unencrypted local storage, incomplete title-based
privacy/meeting detection, sampled AI evidence, CLI compatibility requirements,
unavailable subscription quota, Apple Silicon-only prebuilt binaries and no Apple
notarization. Apple Intelligence/PCC and Rewind library migration are not included.
