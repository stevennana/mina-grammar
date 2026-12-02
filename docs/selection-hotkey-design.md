# Edit a selection with a global shortcut

**Proposed feature.** A user selects one or more paragraphs, presses a configurable shortcut, and reviews the full selection in a popup. This covers two workflows: editing several paragraphs with their shared context and getting a suggestion in an app that cannot display an inline badge. The existing inline card remains the sentence-oriented entry point.

## Capture and popup ownership

Register one global key combination while Mina Grammar is running. A proposed default is Control–Option–G. Settings should allow changing or disabling it and report a registration conflict. Capture the frontmost process and window before showing or focusing the popup. Ignore key repeats. A new invocation cancels the previous session and discards its late results. A global shortcut is feasible independently of editor-specific detection. [HotKey implementation](https://github.com/soffes/HotKey)

| Source | How the selection reaches the popup | Result actions |
|---|---|---|
| Accessible editor with an explicit nonempty selection | Capture the exact selected range, including newlines, and source identity. Prefer a structured representation when attachments are present. Never expand an empty selection to the current sentence. | Copy. Offer Insert under the saved Insert policy when a complete replacement can be represented and the original target can be revalidated. |
| App with an eligible focused text surface and a working Copy command, but insufficient selection APIs | Invoke the source app’s Copy command once while it still owns focus. A new pasteboard generation provides a candidate selection for local preview. | Detached popup with Copy. The user pastes the approved result in the desired editor. |
| App without a usable Copy command, or ambiguous capture | Show a manual paste area; require the user to paste into it explicitly. Never populate it from an old clipboard value on timeout. | Detached popup with Copy. |

Respect Pause, Exclude, secure input and existing surface exclusions, including browser address bars. When focus metadata is insufficient to distinguish protected input, use explicit manual paste. A native macOS Service is an additional possible capture route for hosts that provide selected content to Services. It needs its own compatibility probe. [Apple Services guide](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/SysServices/Articles/providing.html)

For automatic Copy, snapshot supported clipboard representations before dispatch. Abort the automatic path if a faithful snapshot is unavailable. Inspect individual items and types. A changed generation is evidence of a write and does not identify its author. Abort on source change, timeout or competing writes. Restore the previous clipboard only when ownership of the captured change can be established and the generation still matches. Otherwise leave the newer contents alone. Show the captured preview before allowing any provider request. [Apple pasteboard items](https://developer.apple.com/documentation/appkit/nspasteboarditem) · [Pasteboard change count](https://developer.apple.com/documentation/appkit/nspasteboard/changecount)

The shortcut opens a local preview. Translate, Correct or Refine explicitly starts one request with all eligible paragraphs and the source app’s saved style. Opening the panel is an expected focus transfer. Moving to another external editor, document or selection invalidates the Insert target. The detached popup may stay open for Copy until dismissed. Escape, close, or a superseding invocation ends the session. Before Insert, restore source focus and revalidate the original field, document, selected range and content. Never apply at the current caret as a fallback or retry an uncertain write.

### Example session

Select two paragraphs surrounding a code block and an image in TextEdit, then invoke the shortcut. The preview shows all four parts in order. Choosing Refine sends the two paragraphs and the positions of the protected objects in one request. The restored result uses the original code and image. If the user switches documents before accepting, Copy remains available in the preview and Insert loses its target. In an app that provides the selection only through Copy, the same session starts detached.

## Protect code and images locally

Use a source-position-aware CommonMark parser to find fenced and indented code blocks, inline code spans, inline images and reference images. Preserve the original slices, delimiters, indentation and line endings locally. Protect image alt text, titles, destinations and reference definitions, including shared definitions and data URLs. If a definition is shared with prose, protect the referring markup too. Parse HTML or rich clipboard representations locally when available. Treat code nodes and image attachments as opaque, including filenames, bytes and metadata. Never fetch a remote image to build the preview. [CommonMark specification](https://spec.commonmark.org/0.31.2/)

Use **standalone placeholders** for whole protected objects. XLIFF uses an identified standalone placeholder and can store its original representation separately. Mina Grammar can borrow that pattern and use JSON with its existing AI providers. This is a proposed application format. [OASIS XLIFF 2.1, standalone codes](https://docs.oasis-open.org/xliff/xliff-core/v2.1/os/xliff-core-v2.1-os.html#ph)

For example, a selection contains a paragraph, a fenced command, a second paragraph and a Markdown image. The local popup shows the original code and a local image thumbnail or an “Image omitted” chip. The provider sees only this ordered content plus the editing and style instructions:

```json
[
  {"id":"t1","text":"We has updated the service."},
  {"id":"p1","omit":"code"},
  {"id":"t2","text":"Please checks the screenshot."},
  {"id":"p2","omit":"image"}
]
```

The response supplies only the editable spans:

```json
[{"id":"t1","text":"We have updated the service."},
 {"id":"t2","text":"Please check the screenshot."}]
```

Generate IDs within each request. Preserve paragraph separators and the ordered layout locally. Validate the response against the exact editable IDs, count, order and string schema before enabling Copy or Insert. Reject unknown, duplicate or missing IDs, added protected entries, empty replacements for nonempty prose, and malformed or truncated responses. Reassemble from the local layout, replacing only validated editable spans. Literal placeholder-like text in prose remains data. Code and images never need to be echoed by the model. If the request exceeds a provider limit, ask for a smaller selection instead of silently truncating it.

**Boundary of protection.** A selection can begin inside a code fence or a rich editor can copy code as ordinary text. A flattened selection alone cannot reliably recover those boundaries. Where possible, identify surrounding Markdown structure locally and intersect it with the exact selected range; do not send surrounding text. For opaque copy-only sources, show exactly what would be sent and allow the user to protect ambiguous code with Markdown fences in the editable draft. When known rich metadata cannot be reconciled with the selected text, hold the request until the user resolves the preview. An attachment-only or code-only selection produces no AI request. A text-only clipboard can preserve Markdown image syntax but cannot recreate a lost binary image or its location. Offer rich Copy/Insert only after that representation round-trips with attachments intact.

## Layer responsibilities

| Layer | Responsibility |
|---|---|
| MacIntegration | Register the shortcut, observe focus and security state, obtain AX/clipboard representations, perform validated writes. App-specific capture behavior stays in adapters. |
| Domain | Ordered editable and protected spans, source ranges and local reconstruction. Keep macOS handles out of the model. |
| Application | Own selection sessions, policy, style snapshots, request-size checks and response validation. Pass only the sanitized projection to providers. Keep the existing plain-string sentence request separate from this document contract. |
| AIIntegration | Encode the sanitized request for Claude and compatible servers; decode the structured answer. Validate in Application even when the server supports schema-constrained output. |
| Presentation | Scrollable preview, local code/image display, editable-span diff, mode and available actions. Make detached Copy and target invalidation visible. |

Keep originals and attachment payloads in session memory only. Diagnostic events may record capture route, counts and error codes. Exclude content, private maps, URLs, clipboard values and full model payloads from logs and exports.

## Delivery and acceptance

1. **Capture and lifecycle.** Prototype the shortcut and local preview with no network traffic. Test a TextEdit multiline selection, Slack or Chrome, and a copy-capable fixture whose selection AX API is unavailable. Test an empty selection with a prepopulated clipboard, shortcut conflict, secure/excluded fields, late Copy, intervening user copy and app switching. Confirm the exact selected paragraphs and no stale clipboard disclosure.
2. **Protected content and providers.** Test longer and unclosed fences, tildes, indentation, inline backticks, reference images, HTML images, attachments, CRLF, emoji, repeated placeholders and partial selections. Plant unique canaries in code, image bytes, URL, alt text and reference metadata. Inspect serialized outbound requests for both providers, including retries, and assert that none contains a canary. Test invalid response IDs and verify exact restoration of protected slices.
3. **Installed UI.** Exercise shortcut → preview → Refine → Copy in a detached host, then verified Insert and one Undo in TextEdit. Compare surrounding text, paragraphs, code and image representations. Switch apps, tabs and lines during capture and during a delayed request. Confirm zero writes to the new target. Qualify rich attachments independently before exposing rich Insert. Use one live synthetic multi-paragraph request in addition to deterministic fixtures.

The existing delayed-Paste limitation still applies to native insertion. Detached Copy avoids dispatching Paste into an unverified editor. [Editor support register](editor-support-register.md#todo)

## Feature-branch implementation

The prototype registers Control–Option–G, Control–Option–M or Off. Swift cmark parses Markdown with source positions. Only literal prose matching the source slice is editable. Markdown syntax and unmatched ranges stay local, and raw HTML in a Markdown source conservatively protects the document. Rich clipboard HTML is parsed as a local tree, and native RTFD attachments are retained for rich Copy. The editable draft automatically includes prose on explicit submission. The app preserves captured protected spans and reparses newly edited Markdown. The preview accepts a maximum 512 KB of UTF-8 source and a 48 KB serialized projection.

The installed-app driver covers TextEdit, a native app exposing Copy without AX selection data, and an actual Chrome read-only page with an embedded image. Run `python3 scripts/selection-wire-test.py /path/to/MinaGrammar.app` with other instances closed. The loopback server observes serialized HTTP requests and rejects protected text, alt text, URL and image-data canaries. Run the optional TextEdit case with `MG_SELECTION_LIVE=1`, a configured compatible provider, and synthetic text to check real model output. Both provider encodings, partial Markdown selections, response validation and RTFD attachment bytes are covered in `SelectionDocumentTests`.

### Local verification on macOS 15.6.1

| Surface | Observed outcome |
|---|---|
| TextEdit 1.20, plain text | The registered shortcut captured two paragraphs with a fenced code block and a Markdown image. Insert replaced the selection and one Undo restored the whole source. A live OpenRouter model also completed the edit. |
| Disposable native editor with no accessible selection range/value | Its normal Copy command populated the detached preview. A single request edited both paragraphs, and Copy reconstructed the full Markdown document. |
| Chrome 158.0.8127.89, read-only local webpage | A DOM selection included prose, code and an embedded image. Restored HTML retained the code, image source data and alt text. The shortcut did not open a selection preview in the address bar. |
| TextEdit 1.20, RTFD | A native attachment retained its original bytes in the restored rich clipboard result. The wire verifier saw the two prose segments. |
| TextEdit during a delayed reply | Moving the caret invalidated Insert. A second invocation with an empty selection offered manual paste and left a prepopulated clipboard intact. |

The wire tests inspect the inbound HTTP body at a loopback server. Separate transport tests inspect both the Claude and compatible-server encodings. Live tests use synthetic prose. A plain-text copy that has lost its code formatting still requires human review. Rich Insert and automatic capture of every third-party app remain unverified.
