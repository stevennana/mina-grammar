# Mina Grammar user guide

## Install and try your first suggestion

1. Open the local-test DMG and drag the app to the **Applications** shortcut. Eject the image and launch the copy in Applications. To build the image yourself, follow the [developer guide](developer-guide.md).
2. Click **Aa** in the menu bar. To try the app without a key, open **Settings → AI Connection**, choose **Local examples**, and save.
3. Choose **Compose…**, enter `She have sent the report.`, and request a suggestion. Copy the example correction, `She has sent the report.` Compose works without Accessibility permission.
4. For inline suggestions, go to **Settings → Editor → Request permission** and enable the installed app in the macOS Accessibility list. You can also exclude apps from automatic detection in this tab.

Custom builds use the name chosen at build time. The current local DMG uses ad hoc signing. Gatekeeper may restrict a copy downloaded from the internet.

## Connect an AI provider

| Connection | Configuration |
|---|---|
| Claude API | Enter the Anthropic model ID and API key, then save. |
| OpenAI-compatible API | Enter the Chat Completions base URL, model ID, and key. Use **Models…** to search a supported server catalog or type the ID yourself. |
| Claude environment variables | Launch the executable from the terminal that exports the variables. |
| Automatic or local examples | Automatic uses Claude environment credentials when available. Choose Local examples to test fixed responses. |

For OpenRouter, use `https://openrouter.ai/api/v1`. Keys entered in Settings are stored in macOS Keychain. Leave the key field blank to retain an existing key for that connection. Compatible-server keys are scoped to the endpoint. Save the key in Settings for Finder launches, which may not inherit shell variables.

## Write, copy, and apply

- Pause after typing Korean to see **Translate**. An English error candidate offers **Correct**. Select grammatical English to **Refine** it. If no button appears, choose **Aa → Check current sentence**.
- Switch modes in the open card. Refine shows the source and proposal, with removed and added words marked. **No changes needed.** means that the provider returned the source unchanged.
- In plain-text TextEdit documents, click **Apply** or press **Tab** to replace only the target sentence or selection. **⌘Z** undoes that edit. In verified Safari fields, click **Copy** and paste the result yourself.
- **C** means copy only. A card with both Copy and Apply has no capability marker. Press **Esc** to dismiss it. Moving the caret or switching apps ends the previous session. Use **Aa → Pause** to suspend observation.

## Writing styles and diagnostics

In **Settings → Style**, edit a profile's name and instruction and select the overall default. For example, use Customer support as the default and Business email for one app. Compose uses the overall default. Save your changes and check the style name on the next card.

For an error, follow **Connection settings** or **Retry** in the card. To share diagnostic details, choose **Details… → Export this incident…**. After closing the card you can still use **Settings → Diagnostics** to export a single operation, the last 24 hours, or all retained events. The local limit is seven days and 3 MiB. Exports contain versions, times, error codes, and attempt/recovery information. Source text, suggestions, instructions, keys, server addresses, and document paths are excluded. Choose whether and where to share the saved file.

[Supported inputs and known limits](editor-support-register.md) · [Project home](../README.md)
