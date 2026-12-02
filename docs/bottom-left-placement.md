# Bottom-left placement of the inline badge

Start the badge at the left edge of the target text and leave a two-point gap underneath. For a sentence within a paragraph, use its actual start offset in the document. For an explicit selection or a wrapped sentence, use the left edge and the lowest line of the target range. Ignore trailing line terminators when measuring the range. The badge and its suggestion card share the same anchor.

MacIntegration reports accessibility character-range bounds separately from optional paragraph bounds. A paragraph estimate must identify the containing paragraph by source offset and content. Application prefers a measured text range. If an editor returns only the first and last glyph of a multiline range, their union supplies an endpoint estimate. It can miss an indented intermediate line extending farther left. Next come a verified paragraph estimate and the existing visible field edge. A paragraph estimate for a mid-paragraph sentence describes the paragraph as a whole. A known offscreen start suppresses the badge rather than moving it to an unrelated visible corner. Presentation aligns the panel's left edge, clamps to the visible screen and flips above the anchor if there is insufficient room below.

Verify short and mid-paragraph sentences, repeated text, wraps, explicit multiline selections, trailing newlines, unavailable bounds and offscreen endpoints. Measure the actual packaged panel against accessibility rectangles in TextEdit, browser fields and the Slack composer. Record coordinate provenance independently of the app's insertion policy.

## Local verification

On macOS 15.6.1, the packaged branch build was compared with the installed 0.0.20 release using identical selections in a disposable Slack 4.53.292 composer. The offsets below are screen points between the badge's left edge and the rendered paragraph's left edge. A middle-of-paragraph estimate identifies the paragraph and does not locate the exact word.

| Slack selection | Release offset | Branch offset | Field-edge fallback, release → branch |
|---|---:|---:|---|
| Short first paragraph | 103 | 0 | No → No |
| Words inside the second paragraph | 752 | 0 | Yes → No |
| Both paragraphs | 752 | 0 | Yes → No |

Chrome 158 in a disposable profile with default accessibility returned empty bounds for individual characters and the full textarea range. The app used the measured field edge for short, mid-paragraph and multiline selections. With renderer accessibility forced in a separate test profile, all three matched the text's bottom-left bounds. These observations apply to the tested textarea and configuration. Safari plain and rich fields passed their second-occurrence coordinate checks.

The TextEdit latency smoke test used ten samples per run. P95 timings in milliseconds:

| Build and notification mode | Analysis to badge | Click to loading | Departure to hidden |
|---|---:|---:|---:|
| 0.0.20 release, native | 49 | 41 | 20 |
| Branch, native | 45 | 42 | 17 |
| Branch, polling | 45 | 44 | 43 |

To repeat the Slack geometry test, focus a disposable draft with the following two paragraphs, then run `scripts/test-editors.sh /path/to/MinaGrammar.app --slack-placement`. The driver selects known text without sending the draft.

```text
Short question?
Please let me know. Could you share the document?
```
