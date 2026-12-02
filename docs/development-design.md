# Mina Grammar development design

macOS desktop application. The original design was recorded on 2026-12-01. Release-specific results belong in the [roadmap](development-roadmap.md).

## Product and acceptance scenario

A menu bar app offers Korean-to-English translation and English correction or refinement at the point of writing. The user owns the edit. In plain-text TextEdit, for example, the local checker may flag “She have sent the report.” Clicking the badge requests a suggestion, highlights “has,” and offers Apply or Close. Applying changes only that sentence. A Korean request for a draft by Friday should retain both the deadline and the polite tone. Several English translations can satisfy the same request.

## Proposed selection editing workflow

The global shortcut opens a local preview of an explicit selection. The application sends editable paragraphs together so the model can use their shared context. Code and image payloads stay in session memory. The capture adapter determines whether the result can return to a verified range or should be copied for manual paste. [Selection shortcut design](selection-hotkey-design.md)

## Functional design

| ID | Feature | Behavior |
|---|---|---|
| F1 | Detect an editing target | Observe the foreground app and its focused field, value, and selection. Hide an obsolete badge on input. Reevaluate after 500 ms of stability. |
| F2 | Choose text and mode | Prefer an explicit selection, otherwise use the sentence containing the caret. Hangul or mixed Korean/English suggests translation. English issues suggest correction. Selected English without a detected issue suggests refinement. The card also supports explicit mode selection. |
| F3 | Identify candidates locally | Detect Hangul and use the local spelling/grammar checker for English. Use the local issue to select the correction mode and request a suggestion for the whole target. The design calls for deferring evaluation while an adapter can identify active IME composition. Measure actual detector coverage per editor. |
| F4 | Position the badge | Place the badge at the target’s bottom-left using character bounds, a verified paragraph estimate or the visible field edge. Keep the caret and text visible. Reevaluate bounds on scrolling, moving windows, or changing screens. Hide an offscreen card. |
| F5 | Present a suggestion | Show loading on click, compute word differences locally, show the full translation, and distinguish an unchanged result from failure. Retry only while the original target remains valid. |
| F6 | Apply or dismiss | Revalidate immediately before a partial replacement. Support one-step undo on approved editing surfaces. Close on dismissal, Esc, or departure. Copy only on user action. |
| F7 | Configure and degrade gracefully | Expose pause, exclusions, provider settings, and permission state. Fall back to field-edge placement when valid, manual entry when reading is unavailable, or copy when writing is unavailable. |

## Layers and contracts

Swift Package targets enforce the dependency graph. The app entry point constructs concrete adapters.

```text
MinaGrammarApp → Presentation, MacIntegration, AIIntegration, Application, Domain
Presentation   → Application, Domain
MacIntegration → Application, Domain
AIIntegration  → Application, Domain
Application    → Domain
```

| Module | Responsibility |
|---|---|
| Domain | Foundation value types for sentence ranges, modes, styles, inheritance, and pure decisions. |
| Application | Session state, request assembly, failure/recovery semantics, editor and provider ports, diagnostics policy, and placement decisions. |
| Presentation | AppKit/SwiftUI badge, cards, settings, capability indicators, diffs, and user commands. |
| MacIntegration | Accessibility observation, element lifetime, UTF-16 conversion, coordinates, local analysis, editor-specific replacement, Keychain, and local storage. |
| AIIntegration | Authentication, request/response formats, provider-specific options, cancellation, and failure conversion. |
| MinaGrammarApp | Process lifecycle, settings, object assembly, menu actions, and integration with macOS permissions. |

**EditorAccess / EditorTarget.** The monitor offers snapshots, fresh capture, change notifications, and stop. A target owns identity comparisons, text, bounds, and replacement semantics. Opaque editor identity stays in the adapter. A snapshot binds the app, window/document, field, text range, source, and selection. Normalize screen coordinates before presentation. Distinguish success, target change, permission loss, write failure, and uncertain outcome.

**SuggestionProvider.** Accept a resolved request and return English replacement text asynchronously. The provider receives the source and system instruction. App IDs, coordinates, document locations, and unrelated profiles stay local. Company Claude access is one supported configuration. Local analysis determines language and optional error range. Clipboard writing is an explicit user operation and can use an in-memory substitute in tests.

**Connection setup.** MinaGrammarApp opens AI Connection when there is no recognized saved provider and resolves the saved choice when a suggestion is requested. Presentation owns the settings draft and model picker. AIIntegration authenticates catalog and editing requests using each provider’s API. MacIntegration stores entered keys in Keychain and manages the macOS login item. The examples provider supplies deterministic responses for test launches.

A provider response field change belongs in that provider and its contract tests. A TextEdit range-write change belongs in the TextEdit adapter. A panel layout change belongs in Presentation. Introducing a new writing mode intentionally touches the mode, routing, UI, and instruction. See [style profiles](writing-style-profiles.md) and the [editor support register](editor-support-register.md).

## Execution and consistency

1. Capture an eligible field and wait for stability. Show a local candidate badge.
2. On explicit invocation, freeze the target and request identity, open the loading card, and start a provider request.
3. Validate the owner and request generation before showing success or error. Invalidate on caret movement, edits, focus changes, or close. Drop late callbacks.
4. Revalidate the focused field, document, UTF-16 range, and original text before writing. Some hosts require a temporary selection. Use only a tested write path. A successful API return by itself cannot establish document replacement.
5. Block duplicate Apply actions. If completion is uncertain, ask the user to inspect the editor and avoid an automatic second write. Reevaluate selection notifications from our own edit after it completes. See the [popup lifecycle](popup-lifecycle.md).

## Nonfunctional requirements

| Area | Goal and verification |
|---|---|
| Responsiveness | Measure 100 synthetic inputs of up to 1,000 UTF-16 units on a recorded Mac/OS/build. After debounce, analysis to badge p95 ≤ 150 ms, click to loading p95 ≤ 100 ms, departure to hide p95 ≤ 100 ms. Record network and idle time separately. |
| Resource use | Coalesce changes, stop observation on pause, keep one current suggestion request. Check observer teardown, candidate counts, and request counts during continuous input and app switches. |
| Privacy | Exclude protected or disabled targets before body reads. Keep keys in Keychain or the organization's gateway. Inspect transport payloads and diagnostic exports for leaks. [Error reporting](error-reporting.md) |
| Recovery | Initial request timeout is 20 seconds. Offer configuration guidance, retry timing, or a user-initiated retry according to the error. Keep incomplete responses out of the editor. Test delays, cancellation, malformed data, and reverse completion order. |
| Editing | Verify Tab acceptance, native Tab after a target change, Esc dismissal, and one-step undo in TextEdit. |
| Compatibility and quality | Approve direct writes per surface after verifying text boundaries, neighboring content, formatting where relevant, and undo. Check names, quantities, deadlines, negation, and commitment strength on realistic synthetic sentences. |
| Maintainability | Enforce target dependencies at build time and use fake editors/providers for use-case tests without live keys or AX permission. |

## Implementation and release

Probe editor capabilities first. Connect the complete local UI flow with fixtures and a fake provider. Add a real provider and exercise all three modes, timeout, cancellation, and recovery. Package a versioned DMG, test installation, permissions, update, and relaunch, then validate the file users actually receive. Track minimum verified OS, CPU, editor versions, signing, and distribution channel in the roadmap.

[Apple selected text](https://developer.apple.com/documentation/applicationservices/kaxselectedtextattribute) · [Apple range bounds](https://developer.apple.com/documentation/applicationservices/kaxboundsforrangeparameterizedattribute) · [Anthropic Messages API](https://platform.claude.com/docs/en/api/messages/create)

## Adaptive insertion

The app mode controls which actions the card offers. A ready card can start exactly one insertion for its current session ticket. Application chooses the write method using field evidence supplied by MacIntegration. An adapter preference takes priority, followed by a web-document ancestor or absence of a positive selected-text write report (paste), then a reported writable selected-text attribute (direct). The host's concrete view class is unnecessary. Editor eligibility and surface-specific exceptions remain in the adapter.

Both methods capture the original element, window, document, UTF-16 body and selection. At acceptance the writer checks that snapshot, establishes the target selection, then verifies its origin, exact range and unchanged body before editing. Safari additionally compares its web area and page. A change ends the attempt. A protected field or exclusion prevents capture. A recommendation still requires a readable field and usable range.

Direct insertion sets the selected-text attribute and compares the complete resulting body against the expected edit. Paste resolves the target process's standard Command-V menu item and invokes it once. It snapshots every available clipboard item and representation, publishes temporary plain text with an operation marker, checks ownership, and observes the target for up to 800 ms. On completion or normal app shutdown it restores the snapshot only while it owns the clipboard. A simultaneous user copy takes precedence. An unreadable clipboard representation, missing menu command, or unverifiable selection stops the paste. App termination by force during paste can leave temporary clipboard contents. An uncertain edit never starts a second write.

To qualify a new surface, use an isolated document with duplicate sentences, test one replacement and one Undo, confirm clipboard integrity, and record the host configuration. Copy defaults can remain appropriate on apps whose normal configuration cannot expose a target. See the [support register](editor-support-register.md).

[Bottom-left placement design and acceptance cases](bottom-left-placement.md)
