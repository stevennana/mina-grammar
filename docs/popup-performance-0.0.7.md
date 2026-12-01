# Popup latency verification for 0.0.7

2026-12-01 · M3 Pro, 18 GiB · macOS 15.6.1 (24G90) · TextEdit 1.20 · installed Apple Silicon local signed DMG. The historical image's SHA-256 was `a3de8a0269438ba3ef1ee54cbed59f6cd14c3369bf9e0d1408baddbd3ed4d201`.

## Method

The [benchmark](../scripts/benchmark-popup.swift) moves the caret between a Korean sentence and the next English line in a synthetic document shorter than 1,000 UTF-16 units. It presses the real Accessibility button and leaves while a delayed local example is loading. Network and provider completion time are outside the three UI intervals.

The app records analysis and handler entry with a monotonic clock. An external driver uses the same clock immediately before actions and when it observes WindowServer panel creation, size change, or disappearance. Rechecking roughly every 4 ms includes the query cost. These are window-system observations rather than physical mouse or pixel-camera measurements.

Native notifications and forced polling ran in separate app processes for 100 cycles each. The p95 is the 95th sorted sample. Optional timing output contains only event kinds and timestamps and is separate from diagnostics.

| Path | Interval | Samples | p50 ms | p95 ms | Max ms | p95 target ms |
|---|---|---:|---:|---:|---:|---:|
| AX notification | Analysis to badge | 100 | 29.5 | 43.0 | 47.3 | 150 |
| AX notification | Press to loading card | 100 | 49.1 | 61.8 | 69.5 | 100 |
| AX notification | Caret departure to hidden | 100 | 24.9 | 40.6 | 44.9 | 100 |
| AX notification | Caret entry to badge, including stabilization | 100 | 667.6 | 686.7 | 863.2 | — |
| AX notification | AX callback to hidden | 100 | 23.7 | 39.4 | 43.7 | — |
| AX notification | Press handler to loading | 100 | 49.1 | 61.8 | 69.5 | — |
| Polling | Analysis to badge | 100 | 34.3 | 48.5 | 50.1 | 150 |
| Polling | Press to loading card | 100 | 48.4 | 64.5 | 69.7 | 100 |
| Polling | Caret departure to hidden | 100 | 37.0 | 60.8 | 81.1 | 100 |
| Polling | Caret entry to badge, including stabilization | 100 | 1253.6 | 1269.9 | 1282.8 | — |
| Polling | Polling sample start to hidden | 95 | 31.5 | 45.4 | 46.2 | — |
| Polling | Press handler to loading | 100 | 48.4 | 64.4 | 69.6 | — |

All three primary intervals passed with 100/100 samples per path. Five polling callbacks may have started before the driver's caret movement. Those samples were omitted only from the supplementary callback interval, and remained in the external departure measurement.

In a preliminary ten-run test, the 250 ms idle timer and 500 ms cache were still active on an open card when notifications were unavailable. Departure-to-hide p95 was 694.8 ms. The fix refreshes the snapshot every 40 ms only while a card is visible in an editor that needs polling. Closing or cancellation restores idle cadence. The caret-entry rows include input stabilization and idle detection.

## Recovery and installed regression

The user chose to keep the actual Mac lock, sleep, and Accessibility settings unchanged. Integration tests injected lock and sleep notifications in loading and ready states. Old requests became invalid and a new location started in settling state. With overlapping causes, the timer remained stopped until all were cleared. A fake editor port simulated permission withdrawal and restoration. It verified inline dismissal, permission diagnostics, fresh observation, and manual suggestion generation without editor permission. These results do not measure actual system power or privacy-setting transitions.

Installed UI checks covered one injected failure and successful retry, inherited style, translation/correction/refinement, Tab acceptance, and undo. An exported JSONL parsed as one header and failure/success attempts under the same operation. Twenty-two automated tests passed, including live providers.
