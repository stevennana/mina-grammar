# Writing instructions and per-app defaults

Implemented in 0.0.4. A writing mode selects translation, correction, or refinement. A style profile supplies the tone independently. Style rules do not expand an editor's write permissions.

## User workflow

Settings → Style stores named instructions. Choose a default and override it per installed app. Example interpretations of “I need the screenshot to check the issue.” include:

| Style | Example suggestion |
|---|---|
| Customer support | Could you share the screenshot so I can look into the issue? |
| Business email | Please send the screenshot so I can review the issue. |
| Friend | Can you send me the screenshot so I can take a look? |

Judge meaning and tone rather than matching a fixed translation. Starter instructions request a courteous next step, concise business language, or casual conversational English. Users may write instructions in their own language. Original adds no tone override. All modes receive labeled source text and preserve questions and requests when editing them.

- **Profiles.** Create, duplicate, rename, edit, or delete a profile. For example, duplicate Customer support, name it Technical support, and ask for one clear troubleshooting step at a time.
- **Default.** Editing a profile and choosing the overall default are independent actions.
- **Overrides.** Choose an installed app and a profile, or Use default. The picker shows the inherited name. Changes to the default propagate to apps that inherit it.
- **Preview.** Select a mode to see the full instruction locally. Save commits the profiles, default, and overrides together. Cancel discards the draft.

## Resolution

Resolve the explicit app override first, then the valid overall default, then Original. Compose or an unidentified source uses the default. A missing profile reference falls back instead of preventing a request. For example, Outlook configured with Business email uses that style when an eligible target can be read. TextEdit without an override inherits Customer support. Removing the Outlook override restores inheritance. Per-site, recipient, and account rules are separate from an app-level mapping.

Use the bundle ID captured with the original editor target. Looking up the foreground app after showing Settings or the card can return Mina Grammar itself. Display names are independent of identity.

## Contracts

Domain owns StyleProfile (stable ID, name, instruction) and StylePreferences (profiles, default ID, and app mappings). Application owns StylePreferencesStore and constructs a SuggestionRequest from the resolved profile snapshot and writing mode. Preview and live requests use the same instruction builder. MacIntegration obtains the app ID, selects installed apps, and persists the versioned local record. Presentation edits a draft and shows the actual style on the result card. AIIntegration sends Claude's system field or the OpenAI-compatible system message. Local examples return fixed responses regardless of style.

Only the source, resolved instruction, and provider options go to the provider. App identity and the list of other profiles stay local. A new editor can use the existing resolver by supplying its source app ID.

Translation should preserve the message in English with the selected tone. Correction should make minimal changes and leave grammatical English unchanged. Refinement may rewrite expression. Preserve facts, quantities, negation, speaker, and commitments, and return only replacement text. Send source material as a separate user message.

## Persistence and session ownership

References use stable IDs, so renaming a profile preserves mappings. First launch and upgrades without profiles start with Original. Keep style data separate from credentials. Validate names, duplicate names/IDs, blank instructions, and dangling references. Original is always recoverable.

Deleting an assigned profile shows the affected default and apps. On Save, fall back to Original for a deleted default and inheritance for affected overrides. Preserve unrelated mappings. A live session holds the selected profile ID, name, and instruction. Retry and mode changes use that snapshot. Opening/saving Settings ends the old session. Apply new preferences to the next invocation.

## Implementation and acceptance

Test inheritance, overrides, unknown apps, renaming, deletion, old settings, save/cancel, and relaunch. Original must use the mode instruction without a custom tone. Use mock transports to verify equivalent instructions for both providers and a distinct user message. Neither app IDs nor unrelated instructions belong in requests.

Test the installed settings UI with a Customer support default and a TextEdit Business email override. Compare Compose and TextEdit, then return TextEdit to inheritance. Compare support and friend styles on the same live input. Verify meaning, edit range, undo, and behavior after settings changes during a request.

In 0.0.4, the settings survived relaunch, cards showed the expected profiles, and inheritance resumed after removing the assignment. An OpenRouter request using a custom friend instruction returned a short casual question. Apply and undo passed in TextEdit. Seventeen automated tests passed, including transport contract checks.
