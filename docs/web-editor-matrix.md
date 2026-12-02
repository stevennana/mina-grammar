# Browser editing-host qualification

Introduced in Mina Grammar 0.0.21. The native menu bar app reads macOS Accessibility (AX) objects. The test pages exercise the browser's editing stack; users do not need a content script or extension. The Chrome and Safari runtime changes are confined to MacIntegration.

## How to reproduce

Use a logged-in Mac with Accessibility access, Node/npm and Swift. Quit any other Mina Grammar instance. In a terminal at the repository root, run:

```sh
APP_NAME="Mina Grammar Web Preview" scripts/build-app.sh
app="$PWD/.build/Mina Grammar Web Preview.app"
scripts/test-web-editors.sh "$app" chrome > /tmp/mina-web-chrome.json
scripts/test-web-editors.sh "$app" safari > /tmp/mina-web-safari.json
```

Use `MG_MATRIX_CASES=iframe-cross,frame-switch,tinymce` to select cases. The runner installs locked npm versions under `.build/web-editors` and serves a disposable loopback fixture. Test libraries are not shipped in the app. Chrome runs with a separate profile and ordinary renderer accessibility settings. Safari opens and closes synthetic tabs. The driver selects Insert in the test process and uses a fixed local suggestion; saved app policies remain authoritative in normal launches.

## What a result measures

- A complete inline result requires a badge and a copied recommendation matching the exact sentence. In a fresh app session on the same fixture, Insert must dispatch one paste, update the document or editor model, preserve neighboring text and styled runs, and support one Undo. The report distinguishes exact text from browser-generated nonbreaking spaces and records whether the app independently confirmed the edit.
- The primary iframe tests cover an editable child body, two nested frames and a different-origin child. The last case serves the parent from 127.0.0.1 and the child from localhost. The parent has the same sentence. A separate test switches between same-URL sibling frames containing identical text while a delayed suggestion is pending and checks for stale actions and writes.
- Read-only and protected cases are measured while the specified field owns focus. The app should produce zero inline panels, body reads and provider requests during that interval. Read-only document selection via the global shortcut is tested separately. A detached preview is credited only when the draft contains the exact expected selection. Opening a manual paste area alone does not qualify automatic capture.
- The TinyMCE case uses its classic iframe editor and reads content back through TinyMCE. ProseMirror reads editor state, Quill reads its document, and CodeMirror reads the state document. The React fixture checks its controlled value. Fixture code and browser event listeners run only on the local test pages.

## Implementation and limits

Chrome can expose an editable designMode body as an AXGroup. To accept that group, the browser adapter requires a web document, an editable ancestor pointing to the group itself and a positively writable AX value. This excludes a noneditable island whose editable ancestor is a different element. Native read-only inputs expose a non-settable value in both tested browsers. The adapter checks this before reading the body. Ordinary page selection still uses the separate shortcut policy.

A browser can expose a plain element as a writable textbox solely because the page declares an ARIA role. Those signals alone cannot prove that the page implements editing or persists the result. Keep this case separate from a correctly declared readonly input. A canvas drawing, a shadow root or an iframe is not a support guarantee. Retest the actual focused surface and its model. Cross-origin observations here refer only to the tested loopback frames; sandboxed frames, remote services and collaborative persistence are separate qualifications.

Chrome and Safari default to Copy. Select Insert in Settings → Editor to try replacement. Promote additional surfaces only after a repeatable edit and Undo in the target configuration. [Support register](editor-support-register.md)

## Recorded results on macOS 15.6.1 (24G90)

Chrome 158.0.8127.89 and Safari 18.6 were tested with the packaged release candidate. The matrix contains 27 selection and safeguard cases plus two caret-only cases. Counts include intentional suppression and shortcut-only outcomes. On the final DMG, Chrome completed 11 exact edit-and-Undo cases and 10 spacing-limited edits. Safari completed 10 exact cases and 9 spacing-limited edits. An overall passing test run means the observations met the assertions. Entries marked limited still have a product limitation. The app's wire provider was Local examples. A separate installed-app probe uses a live provider on the Google Translate source field. These results describe synthetic document shapes in the listed editor versions, not every website embedding those editors.

| Editing surface or safeguard | Chrome | Safari |
|---|---|---|
| Text input and textarea | Exact edit and Undo | Exact edit and Undo |
| Caret at the beginning of the second sentence in a textarea and of the second paragraph in an editable iframe | Exact translation, Insert and Undo in both probes | Exact translation, Insert and Undo in both probes |
| React 19.3.1 controlled textarea | Exact controlled value and Undo | Exact controlled value and Undo |
| ProseMirror View 1.41.3, Quill 2.0.3, CodeMirror 6.0.2 | Exact document/model and Undo | Exact document/model and Undo |
| iframe editable body, whole middle paragraph | Exact edit and Undo | Exact edit and Undo |
| TinyMCE Classic 8.11.0, whole middle paragraph | Exact serialized paragraph and Undo | Exact serialized paragraph and Undo |
| Rich div, ARIA textbox backed by contenteditable, editable body | Spacing caveat | Spacing caveat |
| Styled text run in editable iframe, nested iframe, different-origin iframe or TinyMCE Classic | Spacing caveat | Spacing caveat |
| Open and closed Shadow DOM with an editable descendant | Spacing caveat | Spacing caveat with native keyboard selection; focus-sensitive in repeat runs |
| contenteditable plaintext-only | Exact edit and Undo | Exact source captured in the shortcut draft |
| designMode iframe | Inline Copy and Insert with spacing caveat | Exact source captured in the shortcut draft |
| Identical text in same-URL sibling frames | Delayed result dropped on frame switch; zero writes | Same |
| Static article, readonly input | Inline suppressed; exact shortcut draft | Same |
| ARIA readonly, contenteditable=false island, password | No inline panel, body read or request while focused | Same |
| ARIA textbox on a nonediting div with no readonly declaration | False-positive badge seen in exploratory runs | False-positive badge seen |
| Minimal canvas selection/copy fixture | No inline badge; manual preview opened. Exact native Copy was unavailable in the tested setup. | EditContext unavailable; this canvas supplied a custom Copy handler and the shortcut captured its synthetic selection |

**Spacing caveat.** When replacing a bold run between differently formatted siblings, both browsers changed an ordinary space into U+00A0. The fixture confirmed the visible wording, input/model update, neighboring styled runs and exact restoration with one Undo. Mina Grammar reported the write as unconfirmed because the full text differed. Whole-paragraph fixtures above avoided this discrepancy. Keep the exact post-write check and never automatically retry. No promotion of the browser-wide Copy default is implied.

**Paragraph offsets.** In the Chrome iframe and TinyMCE three-paragraph fixtures, the selected 50 UTF-16 units started at 7 in AXSelectedTextRange and 8 in AXValue. The latter included a paragraph newline. The adapter checks both literal and newline-excluding offsets against AXSelectedText and refuses ambiguous mappings. For an explicit selection it preserves the native selection when pasting. For a caret at an ambiguous paragraph seam, the Chrome adapter inspects the owning AX text run and its prefix. It selects a verified run with native text markers and checks both marker endpoints before pasting. A sentence spanning multiple runs may remain copy-only in practice if that selection cannot be established. The shared sentence resolver gives the next sentence its start offset and still resolves a caret at the end of a document. The writer compares the reread body against the document-relative replacement.

**Selection notes.** Safari exposed designMode as AXWebArea with an exact selected marker string but no numeric selection range or usable text value. It did not qualify for the inline writer. Shadow DOM selection varied with focus and how the selection was established; native keyboard selection was included in the test. A successful run on one selected range does not establish reliable caret tracking, boundary placement, or support inside every shadow component.

## Follow-up priorities

1. Investigate whether rich paste can preserve U+0020 at styled boundaries. The acceptance check should compare Unicode text and surrounding markup before classifying an edit as exact.
2. Retest Safari's marker-only and Shadow DOM selections across focus changes before expanding inline eligibility. Keep explicit selection capture available when a reliable source can be identified.
3. Qualify composition with a Korean input method, edits spanning inline objects, sandboxed frames and document persistence in specific applications. An editing-model update and Undo test does not exercise saving to a server.

[Browser adapter](../Sources/MacIntegration/BrowserTarget.swift) · [Chrome marker handling](../Sources/MacIntegration/ChromeTarget.swift) · [Range tests](../Tests/GrammarTests/ChromeSelectionRangeTests.swift) · [Pinned editor versions](../scripts/web-editors/package.json)
