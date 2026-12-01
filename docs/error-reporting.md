# Error reporting and local diagnostic export

Introduced in 0.0.6. Users can recover where a request failed and later export a file that connects the failure to its retry.

## User experience

A timeout while refining text leaves the original intact and offers Retry. Details shows the error code, time, incident ID, Copy incident details, and Export this incident. Departure dismisses the card according to normal session rules. Settings → Diagnostics retains the incident without adding a permanent menu action or repeated system notifications.

| Failure | Location and recovery |
|---|---|
| Authentication or model configuration | Explain key, model, or endpoint issues in the card or model-list settings. Offer Connection settings. |
| Rate limit or service unavailable | Show the retry time if supplied. Permit a user-initiated retry at the allowed time. |
| Offline, DNS, TLS, timeout | Report the observed failure class. Suggest checking connectivity or, for TLS, the address and certificate. |
| Truncated or invalid response | Suggest a shorter range or retry. Do not apply incomplete output. |
| Permission loss or editor write failure | Notify the user on the relevant target or retain the incident for later inspection. When the write outcome is uncertain, ask the user to inspect the editor and avoid an automatic second write. |
| Keychain, settings, or export failure | Explain the problem in Settings or the save workflow. Preserve the draft and allow another attempt or destination. |

Close, Esc, mode replacement, target departure, discarded late responses, and normal copy-only behavior do not count as failures.

## Data flow

AIIntegration maps HTTP status, approved transport categories, and completion reasons to structured failures. MacIntegration distinguishes target changes, missing permission, refused/uncertain writes, and missing versus inaccessible Keychain items. Application assigns an operation ID, increments the attempt on retry, and assigns an incident ID for a failure. One user action produces one incident at the use-case boundary. Presentation renders the same failure/recovery model in the card and Settings. The domain remains independent of logging, and tests can inject an in-memory journal.

A code such as `NET_TIMEOUT` identifies a failure class. The incident ID identifies a particular occurrence. The operation ID links attempts. Cancelled callbacks cannot resurrect cards or duplicate incidents.

## Schema and data minimization

The journal stores typed event fields. These include schema version, UTC timestamp, app/build, operation and incident IDs, attempt, operation, stage, mode, provider family, stable code, HTTP status or OS error number, elapsed time, optional retry time, and recovery. Exports include OS and CPU information in their header. Classify the editor as TextEdit plain text, manual, or other. Successful retries of recorded failures share the operation ID.

Exclude source text, proposals, clipboard data, style names/instructions, keys, environment variables, bodies, headers, base URLs, model IDs, paths, window titles, and user/device identifiers. Do not serialize arbitrary error descriptions or free-form dictionaries: upstream errors can echo input and credentials. An abbreviated example of the event fields:

```json
{"schema":1,"operation":"suggest","attempt":1,"stage":"awaitResponse","code":"NET_TIMEOUT","elapsedMS":20011,"recovery":"retry"}
```

## Retention, export, and interpretation

- **Local storage.** Store JSON Lines under Application Support in user-private files. Retain seven days, at most three 1 MiB segments. Serialize writers and coordinate rotation/deletion across processes. Ignore damaged trailing rows.
- **Storage failure.** Writing can proceed even if the journal cannot. Keep up to 50 recent incidents in memory and show storage status. Never recursively log the logger's own failure.
- **Export.** Default to all attempts of the selected operation. Also offer the last 24 hours or all retained events. Preview the scope, field types, and count. Freeze the snapshot before opening the save dialog. Atomically write a dated `MinaGrammar-diagnostics-*.jsonl` file with one header and chronological events. Cancelling creates no file. Saving is local, and the user decides whether to share it.
- **User controls.** Disabling file recording stops new disk events. Clear history removes local segments and in-memory records. Previously exported files remain at the selected locations.
- **Interpretation.** Find the incident ID, then group by operation ID. A 429, retry time, and subsequent success point to rate limiting and recovery. DNS failure without HTTP status points to the network. A successful AI reply followed by a write error points to the editor adapter. These records cannot by themselves establish prose quality or a provider's internal root cause.
- **Unexpected exit.** A missing clean-exit marker can also reflect forced termination. On next launch, describe the previous session as possibly interrupted. The final event or a popup at crash time is not guaranteed. Never attach crash dumps or system reports automatically.

## Acceptance and verification

1. Inject offline, DNS, TLS, 429, 5xx, timeout, and truncated replies. Distinguish editor and Keychain failures. A cancel records zero errors and one failure records one incident.
2. Test rotation, expiry, concurrent writers, deletion, no-disk mode, and failed writes. Seed sensitive-looking strings and check local records, exports, and copied summaries.
3. In the installed TextEdit flow, fail the first request, inspect Details, retry, apply, and undo. Export the incident and **parse the saved file**. Verify ID, linked success, and exclusion of unrelated operations. Check save cancellation and an unwritable location.
4. Exercise uncertain writes, settings failures, app switches, and the previous-exit marker. Avoid duplicate writes, preserve settings drafts, and check for stale cards.

The 0.0.6 installed run reproduced the first failure, recovered via Retry, applied with Tab, and undid with ⌘Z. After relaunch it found the previous-exit marker and original incident. Export parsing verified one header, two events, one operation ID, attempts 1 and 2, and the exact incident ID shown in the UI. Source, keys, and server addresses were absent. Twenty-one tests passed including live-provider calls and tests of response conversion, expiry/rotation, multiple writers, disabling and clearing storage, and the 50-event memory fallback.
