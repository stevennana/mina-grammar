# Safari, Chrome, and VS Code expansion plan

The native baseline is 0.0.8 on macOS 15.6.1 arm64. TextEdit plain text supports direct editing. The [feasibility report](editor-e2e-feasibility.md) records the original probes.

## Unit of support

Track **app/version × input surface × runtime configuration × operation**. Safari textarea and basic contenteditable are separate regression targets. Chrome without flags failed to expose a focused page field in the initial probe. A forced-AX profile supported both surfaces for copy, with exact bounds only in textarea. Normal VS Code capture was insufficient. A controlled combination supported copy for a small .txt body with field-edge placement. Webmail, complex document editors, code completion, notebooks, search, and terminal input require their own decisions.

## Layer boundaries

Keep goals, unresolved limits, experiments, and promotions in the [support register](editor-support-register.md).

- **MacIntegration** reuses generic AX capture where possible. Adapters distinguish tab/document/field or active file/editor, reject protected targets before reading, and normalize native coordinates. Identical text in two documents must produce distinct owners.
- **Application** compares opaque EditorTarget snapshots, owns generations and capabilities, and distinguishes character, field-edge, or absent placement. If identity is uncertain, end the inline session. Exercise additions to the port with a synthetic target before connecting a new host.
- **Presentation and assembly** display only available actions. Place a badge at the known character or visible field edge. A copy-only card leaves Tab to the host. Register adapters at a single assembly point.
- **Domain and AIIntegration** retain the shared sentence, style, and provider contracts. Browser URLs, file paths, full unrelated content, and editor versions do not enter AI payloads or diagnostic exports.

The placement calculation originally lived in App.tick(). Version 0.0.8 moved the shared decision to EditorPlacement. Test for a reused field with the same text in different documents before extending identity comparison.

## Repeatable installed-app tests

Create disposable UTF-8 and HTML fixtures with duplicate sentences, emoji, mixed input, line breaks, and scrollable content. Use separate ordinary, styled, and password fields. A controlled provider supplies fixed, delayed, or failed responses. Test-only counters record event types rather than content.

Use normal Safari and isolated Chrome/VS Code profiles. Confirm foreground window identity and body focus before sending input. Stop input if the fixture loses ownership. Drive the real badge, card, copy, and apply paths. Compare both clipboard and source values, and restore only clipboard changes owned by the test. Record app/OS versions, flags, expected/actual placement, passes, failures, and unmet prerequisites. Run at least one representative synthetic live request on promotion.

| Case | Observable gate |
|---|---|
| Selection and placement | Locate the second identical sentence using a caret or selection. Request only the intended text. Distinguish character and field-edge bounds. |
| Copy and Tab | Clipboard equals the result, source stays unchanged, and Tab in a copy-only card retains host behavior. |
| Scroll and departure | No duplicate request while the target remains visible. Close after departure or loss of visibility. Discard stale actions after field, tab, or file changes. |
| Late response | Leave and return to a matching sentence in another document. The old response must not replace the new badge, card, or text. |
| Ineligible input | Zero protected/excluded body reads and requests. Address bars, search fields, and terminals cannot be mistaken for the supported document body. |
| Recovery and regression | One user retry produces one request and the same operation ID. TextEdit must still replace one sentence once and undo in one step. Compare [latency measurements](popup-performance-0.0.7.md) when shared timing changes. |

## Technical review

**Chrome.** The Karabiner issue reports that reading the application's AXRole first made subsequent focused-element reads succeed. Chromium exposes its accessibility tree on demand. An available tree or successful setter does not prove a working edit. Reproduce the read-only approach on Chrome 158 before requiring flags. [Karabiner report](https://github.com/pqrs-org/Karabiner-Elements/issues/4611) · [Chromium design](https://www.chromium.org/developers/design-documents/accessibility/) · [Activation and action timing](https://github.com/vercel-labs/agent-desktop/blob/main/docs/solutions/runtime-errors/chromium-readable-tree-with-inactive-ax-actions.md)

**Browser geometry and edits.** Grammarly described using DOM ranges and field-relative geometry in its extension. That evidence concerns rendering and does not establish the current Mac app's replacement algorithm. Safari's existing AX results already support copy. Explore an extension only where exact positioning or actual application needs an in-page implementation. [Grammarly engineering](https://www.grammarly.com/blog/engineering/making-grammarly-feel-native-on-every-website/) · [Safari results](safari-e2e-0.0.8.md)

**VS Code.** Monaco's accessibility textarea or EditContext can expose only part of the document. Prefer a dedicated extension experiment for writes. Capture the active document, version, selection, and source. Use one TextEditor.edit replacement after revalidation. Keep URIs local. [EditContext discussion](https://github.com/microsoft/vscode/issues/222010) · [Edit/cursor race](https://github.com/microsoft/vscode/issues/116945)

## Adapter isolation and transport

Application owns EditorAccess and EditorTarget. AXEditor registers implementations. SafariTarget limits capture to a web document. Current writes are synchronous and placement is in native screen coordinates. Chrome initialization needs no new common contract. For remote edits, first introduce a host-neutral asynchronous apply result in a separate change. Avoid blocking the main thread.

An adapter owns native or DOM identity, CSS scaling, scrolling, editor transactions, and undo. Shared code handles eligibility, the placement kind, valid ownership, and the result of one edit. Keep provider and card code free of host-specific branches. A normal adapter change affects its implementation, registration, fixture, and tests.

A future extension bridge would exchange versioned local messages containing an opaque target token, revision, request ID, replacement, and acknowledgment. Recheck ownership immediately before writing. Disconnection or timeout after a possible write yields an uncertain result without automatic retransmission. Choose a single owner for the panel, shortcut, and edit when native and extension paths both see an input. Reconnect with a new session. Chrome Native Messaging with an extension allowlist is a candidate. Other hosts need separate transport decisions. The Mac app retains keys, AI calls, and diagnostics. [Chrome Native Messaging](https://developer.chrome.com/docs/extensions/develop/concepts/native-messaging)

## Implementation sequence

| Stage | Experiment | Promotion or stop condition |
|---|---|---|
| Complete, shared harness and Safari | Run basic textarea/contenteditable, password, address bar departure, delayed focus changes, and TextEdit undo in an installed bundle. | Preserve the [0.0.8 release results](safari-e2e-0.0.8.md). |
| Next, normal Chrome | Compare existing lookup, one AXRole read followed by bounded asynchronous focus retries, and forced AX. Use fresh processes/profiles for each condition. Cancel retries on departure. | Five cold starts per condition. Promote the normal read adapter after 5/5 correct sentences and selections plus UI gates. Otherwise report normal and forced results separately. Test AXEnhancedUserInterface independently if needed. |
| Browser writes | Start with one engine and a plain textarea. Consider a style-matched measurement element for textareas or a DOM range for contenteditable. | Verify actual DOM value, input events, neighboring text, and one-step undo. Keep copy-only status on failure. Evaluate rich editors, frames, and webmail independently. [Textarea geometry](https://github.com/component/textarea-caret-position) · [ProseMirror transactions](https://discuss.prosemirror.net/t/replace-selection-with-new-text-without-losing-selected-state/4883) |
| VS Code plain text | Compare defaults, renderer AX alone, editor setting alone, and both. Try an extension-owned single edit against a captured document version. | Test duplicate text in two files, split views, edits during a request, search/terminal departure, saved file content, and undo. Test Tab conflicts separately from an explicit editor command. |

For each PR, identify the adapter and registration changes. Explain shared-port changes with concrete callers and test them before integration. Require zero AI requests on badge display, one per click, zero stale writes, zero protected reads/requests, and verified source/clipboard values. Distinguish returned AX status from actual document change. A write with uncertain outcome allows zero automatic retries. Chrome AXRole, browser writes, and a VS Code extension remain planned experiments.
