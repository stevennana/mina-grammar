# Editor E2E feasibility study

2026-12-01 · Mina Grammar 0.0.7 installation · macOS 15.6.1 arm64. This study tested existing read, suggestion, and copy behavior and investigated prerequisites for replacement. It did not add an editor adapter.

| App and input surface | Configuration | Observed result |
|---|---|---|
| Safari 18.6, textarea | Normal launch | Detected the target sentence and placed the badge 2 pt below its end. Suggestion and copy passed. |
| Safari 18.6, contenteditable with a bold middle line | Normal launch | Read the sentence, obtained character bounds, displayed the badge, and copied the result. |
| Chrome 158.0.8127.88, textarea | Separate profile with `--force-renderer-accessibility` | Read text and selection, obtained character bounds, and copied the result. Badge offset was 2 pt below the end. |
| Chrome, contenteditable | Same test profile | Read the target. The last character had no usable bounds. Suggestion and copy worked from a field-edge badge. |
| VS Code 1.144.0, Monaco plain-text file | Isolated user data, extensions disabled, renderer AX forced, `editor.accessibilitySupport: on`, body focused | Read the sentence and selection. Character bounds were unavailable. The field-edge badge, suggestion, and copy worked. |

Normal Chrome and VS Code launches did not supply AXFocusedUIElement in these tests. Temporarily enabling Electron's AXManualAccessibility in VS Code exposed an AXTextArea whose value was empty. Its original value was restored. The combined test options above established a working configuration. The minimum necessary combination remains unknown.

Safari and AX-enabled Chrome exposed actual HTML password inputs as AXSecureTextField. The app showed zero panels. The experiment did not change system Accessibility permission or enable a screen reader.

## Method and limits

Browser fixtures were local HTML. The VS Code fixture was a temporary plain-text file. A Korean sentence requesting a draft by Friday sat between two English lines. With the caret inside it, the installed app's button opened a fixed suggestion, “Could you share the draft by Friday?” Copy updated the system clipboard to that value and preserved the original field. This isolates editor behavior from AI latency and quality.

Only the TextEdit adapter authorized direct writes. In separate synthetic write probes, a surface could report a writable selection range and selected text, and return a successful AX write status, while its actual body remained unchanged. This occurred in all three candidate apps. None earned Apply, Tab, or Undo support from that probe. Results for basic fields do not establish compatibility with webmail, online document editors, or other Monaco configurations.

## Expansion order

1. Promote Safari's ordinary and rich fixtures separately. Test exact placement, copy, departure, and zero reads/requests for password fields.
2. Run Chrome with normal settings and a separate forced-AX profile. Record field-edge fallback independently from character placement. [Chromium AX testing](https://new.chromium.org/developers/accessibility/testing/automated-testing/ax-inspect/)
3. Isolate VS Code body, search, and terminal focus. Move between files and lines while a result is pending. Determine which settings a normal user actually needs. [Electron accessibility](https://www.electronjs.org/docs/latest/tutorial/accessibility)
4. Evaluate host-specific write paths separately. Verify target identity, input events, adjacent text/formatting and a single undo before enabling Apply and Tab. Keep host-specific logic inside the adapter. [Expansion plan](editor-expansion-plan.md)
