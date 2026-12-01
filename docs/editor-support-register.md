# Editor support register and limitation policy

Editor compatibility baseline 0.0.8; user permissions added in 0.0.10. Record goals even when a surface fails. Capability markers on result cards are implemented. Policy-enforced app exclusion is a design item. No app has been designated for forced exclusion.

## Current decisions

From 0.0.14, the C marker reflects Copy mode. Insert mode offers a targeted replacement attempt on every captured inline result with changed text. Compatibility evidence determines defaults and support claims. Explicit user choices override the defaults.

| ID and tested surface | Goal | Evidence and remaining limit | Revisit when |
|---|---|---|---|
| TE-01 · TextEdit 1.20 plain text | Partial replacement with one undo | Tab changed only the second duplicate sentence and undo restored it. Rich documents remain outside the claim. | Re-run on changes to the shared editing contract. [Evidence](safari-e2e-0.0.8.md) |
| NT-01 · Notes 4.12.7, note body | Replace a sentence and undo without changing neighbors | On macOS 15.6.1 the installed app replaced the second of two matching sentences with Tab and restored the complete multiline note with one undo. Only the note body is eligible; selections containing an attachment placeholder cannot be applied. | Test mixed formatting, checklists, tables, and attachment editing separately. |
| MS-01 · Messages 14.0, unsent draft | Read and copy; investigate a verified editing path | The message body exposed read and selection. AXSelectedText was reported non-settable; a direct write returned success but left the text unchanged. In 0.0.13 the installed card offered C and copied the expected correction even with Insert selected. A separate native Cmd-V experiment on a recipient-free synthetic draft replaced exactly the selection and Cmd-Z restored it. Clipboard-mediated writes are not enabled in the product. | Qualify another edit path with range, single Undo, clipboard integrity, draft identity, and zero sends before promotion. |
| SF-01 · Safari 18.6 textarea/basic contenteditable | Maintain copy and qualify writes per surface | Both passed read, character placement, suggestion, and copy. An AX success status did not establish a working write. | Promote textarea writes only after DOM, input event, neighbors, and undo pass. [Probe](editor-e2e-feasibility.md) |
| CH-01 · Chrome 158 normal launch | Capture without user configuration | The focused input was unavailable. AXRole-first is a community result awaiting local verification. | Compare cold starts with direct and AXRole-first reads. [Plan](editor-expansion-plan.md) |
| CH-02 · Chrome 158 forced renderer AX | Repeat conditional copy support | Textarea had character bounds. Contenteditable used the field edge. Both copied. Direct writes remain unapproved. | Record normal launch separately. A geometry fix promotes only geometry. [Evidence](editor-e2e-feasibility.md) |
| VS-01 · VS Code 1.144 .txt body | Identify the active file/range and prevent writes elsewhere | Normal capture failed to yield a usable body. Isolated combined settings exposed suggestions and copy. Exact geometry, minimum settings, and edits remain open. | Vary one setting at a time, switch files with matching text, and test document version checks if using an extension. [Evidence](editor-e2e-feasibility.md) |

## History

Register a new surface with a goal and an unverified status. Key decisions by app ID, version, OS, surface, runtime conditions, and individual capability. Split rows when results differ. Webmail cannot inherit a passing textarea result.

Keep the previous decision and evidence when updating the table. Record date, app build, register ID, previous/new status, original goal, attempted alternatives, minimum affected scope, evidence link, and retest trigger. The adapter and its E2E fixture own the decision.

| Date / build | IDs | Change |
|---|---|---|
| 2026-12-01 / 0.0.7 | SF-01, CH-01/02, VS-01 | Initial probes showed independent outcomes for reading, exact placement, and writing. Retain each unachieved goal. [Results](editor-e2e-feasibility.md) |
| 2026-12-01 / 0.0.8 | SF-01 | Exploratory copy success promoted to installed regression. Write limitation retained. [Results](safari-e2e-0.0.8.md) |
| 2026-12-01 / 0.0.8 | TE-01 | Direct apply remained supported after Safari integration. Tab and undo passed. |
| 2026-12-01 / 0.0.13 | NT-01, MS-01 | Promoted plain Notes body replacement; Messages remains copy-only by default. See the opt-in [installed test procedure](developer-guide.md#notes-and-messages-fixtures). |

## From observations to runtime policy

Track evidence status (untested, conditional, passed, failed, or under review) separately from allowed actions. A network error, expired key, revoked grant, or single timeout cannot establish permanent editor incompatibility.

| Condition | Product action |
|---|---|
| Replace or undo fails | Record the failure and select Copy as the tested default where appropriate. An explicit Insert override still offers one attempt. |
| Character geometry missing | Place the button at a visible field edge if target ownership is known. Close when visibility becomes uncertain. Mark available result actions. Keep geometry details in the register. |
| No usable body | No inline UI or automatic request. Developer mode offers a separate manual Compose test. |
| Unsafe surface within an otherwise usable app | Exclude just that surface before reading its body when metadata can distinguish it. Explain the reason in settings or on explicit invocation. |
| No safe automatic path anywhere in the app | Proposed policy lists it under read-only compatibility exclusions. Stop observation, reads, requests, writes, and Tab capture. Independent Compose in developer mode remains available for text the user enters manually. |

To confirm a limitation, reproduce the failed goal, document alternatives, retain safe capabilities, and choose the smallest affected scope. An app-wide exclusion needs app-wide evidence, such as inability to distinguish protected inputs before reading. Scope the conclusion to the tested release and method. New APIs, versions, or adapter changes trigger review. Removing a restriction requires rerunning its original failure case and existing editor regressions.

## Implementation boundaries and future tests

A future versioned policy catalog should reference a register ID, app/version/surface condition, capabilities, reason code, evidence, and retest conditions. Keep uncertain version ranges out of shipped rules. MacIntegration checks app-level exclusions before attaching observers and surface exclusions before reading text. On departure, invalidate the card, request, write, and shortcut.

Application resolves actions from the saved mode or compatibility default. Protected fields take precedence. Either a user or a policy exclusion stops automatic handling. An unknown eligible surface defaults to Insert using the shared range-validated writer. Presentation consumes available actions: **C** means copy, Insert includes Copy, and all available actions means no marker. Loading, error, and unchanged cards show none. The proposed settings UI distinguishes editable user exclusions from read-only compatibility exclusions and preserves the user's choice when a policy restriction is lifted. Neither AI requests nor diagnostic exports need app IDs or site addresses.

Exercise full support, copy-only, limited geometry, manual entry, surface exclusion, and enforced exclusion with fake adapters. Include unknown versions and overlapping user/policy rules. Repeat the installed fixture with each new adapter. For enforced exclusions verify zero observer attachments, reads, requests, panels, writes, or intercepted Tabs, including a late completion during transition. Reject conflicting policy rules and UI actions wider than the approved capability. Test synthetic exclusions before adding evidence-backed production rules and link the next Chrome investigation to CH-01.

## User permissions in 0.0.10

Discovery is independent of captured editor content. The Editor tab lists seen regular applications and manual additions by bundle identifier, supports search, and saves Exclude, Copy, and Insert choices. Existing exclusions remain in effect. Unverified apps are copy-only; approved insertion still requires a writable target and a valid session at the moment of application. A user exclusion takes precedence over action choices. These settings do not promote a surface in the compatibility register.

## Exclusive policy modes in 0.0.11

One selected mode per app. New entries default to Insert and fall back to Copy where replacement is unverified. Existing explicit copy-only and exclusion choices carry forward; old insert-only and combined choices become Insert with copy. The inline Exclusive App button persists Exclude immediately against the session owner and discards the pending suggestion.

Installed UI check: excluding TextEdit from its card immediately changed the TextEdit row in an already-open settings window. The old card closed without writing. After restarting the app, the row still selected Exclude. Selecting Insert and saving restored both actions.

## Compatibility defaults in 0.0.12

SF-01, CH-01/02, and VS-01 now supply a Copy default in Settings. These hosts have useful copy paths, so none is excluded by default. TextEdit and unknown apps retain the Insert preference. User overrides take priority, while the adapter and current field must independently qualify for a write.
