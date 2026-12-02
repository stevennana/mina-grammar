# Mina Grammar roadmap and acceptance criteria

## Current scope

[Version 0.0.21](https://github.com/stevennana/mina-grammar/releases/tag/v0.0.21) ships an Apple Silicon DMG. TextEdit and Notes support direct replacement on tested plain-text surfaces. Messages and the Slack desktop composer support targeted paste on the tested surfaces. Safari defaults to Copy, with Insert available by app preference. Chrome recognizes web inputs and excludes its address bar. VS Code support remains conditional. The [support register](editor-support-register.md) tracks configuration limits and the deferred delayed-paste case. Developer ID signing and notarization remain open.

The global selection shortcut opens an editable multi-paragraph draft and keeps recognized code and image content local. [Selection behavior and verification](selection-hotkey-design.md)

## Release history

| Version | Delivered | Verified outcome |
|---|---|---|
| 0.0.1 | Menu bar app, inline suggestions, translation, correction, refinement, targeted edit, and local DMG | Installed copy translated the middle line, kept both line breaks, and restored it with one undo. Tested stale response rejection and scroll tracking. |
| 0.0.2 | Dedicated settings, Anthropic and OpenAI-compatible APIs, endpoint-specific Keychain items | A local compatible server accepted the saved credentials and returned a correction that applied and undid in TextEdit. |
| 0.0.3 | Searchable model list and OpenRouter environment integration | Selected Gemini from the live catalog and corrected a sentence in TextEdit. |
| 0.0.4 | Editable styles, a global default, and per-app overrides | Compose and TextEdit used different styles, and removing the override restored inheritance. [Style report](writing-style-profiles.md) |
| 0.0.5 | Tab acceptance | Tab replaced one target. After moving the caret, Tab inserted an ordinary tab at the new location. |
| 0.0.6 | Local incident journal and scoped JSONL export | Failure, retry, Tab, undo, and file export passed. Failure and recovery shared an operation ID. The feature build passed 21 tests. The settings order became AI Connection, Style, Editor, Diagnostics. [Diagnostics](error-reporting.md) |
| 0.0.7 | Notification and polling latency measurements, faster polling for open cards | Both paths passed 100/100 samples on macOS 15.6.1 arm64. Interruptions were simulated at the user's request. Verified installed editing and diagnostic recovery. [Measurements](popup-performance-0.0.7.md) |
| 0.0.8 | Safari adapter, reusable installed-app tests, copy-only marker, configurable local branding | Fifteen fixture cases and a real-provider Safari case passed. TextEdit retained direct Apply and Undo. [Safari report](safari-e2e-0.0.8.md) |
| 0.0.9 | Mina Grammar branding and English interface and documentation | Settings, stored keys, diagnostic modes, and built-in style migration remained compatible. |
| 0.0.10 | Locally discovered app list with Exclude, Copy, and Insert preferences | Verified unknown-app copy defaults, disabled unverified insertion, legacy exclusions, saved TextEdit preferences, and capability-based card actions. |
| 0.0.11 | Single Exclude, Copy, or Insert policy per app and one-click popup exclusion | Insert includes Copy and uses the verified write capability of the active editor. |
| 0.0.12 | Evidence-based policy defaults | Chrome, Safari and VS Code default to Copy. Explicit user choices take precedence and writes remain capability-gated. |
| 0.0.13 | Notes body insertion and Messages composer qualification | Verified Tab replacement and Undo in Notes. In Messages verified Copy and preserved draft with an Insert preference. |
| 0.0.14 | Inline Insert follows the effective app mode, including unregistered editors | Two disposable editor runs verified button insertion with Undo and a single ignored write with an incident alert. Notes passed replacement and Undo. The Messages rerun stopped before editing because its draft already contained text. |
| 0.0.15 | Field-based direct replacement or native paste | Installed app passed the 19-case Safari/TextEdit suite. Messages and Notes passed replacement and Undo. Fresh Chrome and Code profiles exposed different limits depending on accessibility configuration. [Support register](editor-support-register.md) |
| 0.0.16 | Preserve questions and requests in all writing modes | With the previous Refine prompt the live model answered a question about its name. The installed Safari search-field regression returned “What is your name?” for “what is your name?” and preserved the source. |
| 0.0.17 | Slack desktop composer discovery and inline badge placement | Slack 4.53.292 exposed the focused composer after an application role query. The packaged app placed the badge beside plain paragraph text and passed Refine, Copy, Insert and single-step Undo in an unsent draft. |
| 0.0.18 | First-launch AI setup, authenticated model catalogs, app and menu icons, Accessibility guidance, and Open at login | Tested custom compatible endpoints, Claude model discovery, configurable environment variable names, and saving Automatic without a key. Login-item choices persisted after app relaunch. |
| 0.0.20 | Global selection shortcut, protected document editing, multiline badge placement and Chrome web fields | See the selection verification report and editor support register for tested surfaces and limitations. |
| 0.0.21 | Web editing hosts, read-only filtering and paragraph range handling | Chrome and Safari tested across 29 cases each. [Compatibility matrix](web-editor-matrix.md) |

## Milestones and gates

| Stage | Deliverable | Gate |
|---|---|---|
| 1. Editor feasibility | An AX probe and an app/version/input support matrix | Observe reads, anchors, scrolling, partial writes, preserved boundaries, and undo. Record direct apply, copy only, or manual input separately. |
| 2. Layer contracts | Package targets, ports, and session transitions | Exercise start, close, cancel, late responses, and double apply with fixtures. Close one card and open another in the UI. Only the latest result may remain. |
| 3. Detection and placement | F1–F4 from the [design](development-design.md) | Verify mixed-language text, IME composition, emoji, wrapping, scrolling, and multiple screens. Secure/excluded body reads and automatic badge AI requests must be zero. |
| 4. Card and safe editing | F5–F7 and the complete local UI flow | Select the second of two identical sentences, apply once, and undo. Move or edit during a request and confirm zero stale writes. Exercise copy-only, manual entry, unchanged results, mode switching, and pause. |
| 5. AI quality and recovery | Replaceable provider implementation, three writing modes, and typed errors | Test auth, limits, timeout, cancellation, invalid responses, and retry. Compare meaning and tone on synthetic tasks. Confirm the original survives failure and the export excludes sensitive data. |
| 6. Performance, interruption, and distribution | Versioned macOS release and a compatibility report | Measure UI latency, verify interruption and recovery, install the final artifact, and run the actual editor acceptance paths. Public-channel verification follows signing and notarization. |

Stages 1–4 can run without a company API key. Each stage includes the corresponding installed UI journey. Record build, OS/editor versions, input, expected and observed outcome, and pass/fail. An unexecuted required path keeps its gate open. Use the [popup test cases](popup-lifecycle.md#acceptance-tests) for stages 3 and 4.

## Stage 5 evidence

The refinement card shows removed and added words. Configuration errors lead to connection guidance. A supplied Retry-After date controls retry availability. A partial or unparseable response cannot be applied. Application owns failure categories, the provider adapter interprets HTTP, and the TextEdit adapter performs a revalidated range write.

- Actual refinement shortened “It is possible that Mina may deliver 12 units by Friday, but she cannot promise delivery.” to “Mina may deliver 12 units by Friday, but cannot guarantee it.” The name, quantity, deadline, possibility, and qualification survived. Only the selected line changed and undo restored it.
- The same build changed “She have” to “She has” and translated a Korean request into an English request for a draft by Friday.
- A controlled first failure preserved the original. One retry produced a proposal, Apply succeeded, and undo restored the sentence. A delayed retry delivered after a line change never resurfaced. A fixed unchanged result showed no Apply action.
- Ten tests passed at that gate, including live calls and transport fixtures for 400, 401, 403, 404, 429, 5xx, offline, timeout, truncated and invalid replies, Retry-After dates/seconds, and the request contract.

## Stage 6 and outstanding work

1. **Latency.** Instrument monotonic event times without text or keys. Report p50, p95, maximum, and misses per path. Targets are analysis → badge 150 ms, click → loading 100 ms, departure → hide 100 ms at p95. Separate the 500 ms stability interval, network delay, notification delivery, and polling. Mark partial measurements when the initiating event is unavailable. The 0.0.7 baseline and 0.0.8 regression passed.
2. **Interruptions.** Exercise loading and ready cards with simulated lock, sleep, and permission changes. Old cards and writes must stay invalid after resumption. Manual compose works without editor permission. Regranting permission must allow a new inline session. The user's Mac remained unlocked with its permissions intact.
3. **Installed regression.** Repeat translation, correction, refinement, inherited styles, Tab and undo, failure/retry, and diagnostic export parsing. Keep Esc and native Tab at a new position working. Full keyboard-only operation and screen-reader support are outside product scope. Magnified placement remains an optional check.
4. **Packaging.** Produce a versioned read-only DMG containing the signed app and an Applications link. Record version, CPU, verified OS, signing status, and checksums. The local workflow uses ad hoc signing. The planned public path uses Developer ID, notarization, and a stapled ticket.
5. **Distribution.** Test first install on a clean Mac, update from an older build, saved preferences, Keychain, AX permission, and relaunch. Download the exact published artifact, eject the image, and run the writing flows in the installed copy. The minimum declared OS is 13. The Apple Silicon DMG and checksum are published on GitHub Releases. Remaining distribution checks include macOS 13, a separate clean Mac, and the Developer ID signing and notarization path. Additional editors and automatic updates have separate scopes.

## Acceptance fixtures and historical observations

For translation, preserve the polite request for a draft by Friday. For correction, change only the incorrect verb in “She have sent the report.” For refinement, “We may deliver 12 units by Friday” may remain unchanged. Never turn possibility into a promise. For race tests, change the target date while a request is in flight and deliver its original response last.

Initial tests on macOS 15.6.1 arm64 verified mixed Korean/English and UTF-16 ranges, request replacement, endpoint validation, and three synthetic live requests. In the early UI build, Compose corrected “He write reports every Monday.” and copied the exact result. Translation returned “Please send me the draft by Thursday.” Once Accessibility was enabled, a three-line TextEdit test exposed a trailing newline being replaced. After the range fix, both neighbors survived and one undo restored the original. The same case passed after isolating TextEdit behavior behind the adapter.

For the 0.0.1 DMG, the image checksum and installed app signature were verified. The app launched after ejecting the volume, retained its existing AX permission, and passed the middle-line translation and undo journey. Ten automated tests including real calls passed. For ongoing editor work, see the [feasibility study](editor-e2e-feasibility.md) and [expansion plan](editor-expansion-plan.md).
