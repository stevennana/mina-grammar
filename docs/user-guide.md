# Mina Grammar user guide

## Install and try your first suggestion

1. Download the Apple Silicon DMG from the [0.0.21 release](https://github.com/stevennana/mina-grammar/releases/tag/v0.0.21). Open the DMG and drag the app to the **Applications** shortcut. Eject the image and launch the copy in Applications. To build the image yourself, follow the [developer guide](developer-guide.md).
2. On first launch, select an AI connection and click **Save**. Choose **Automatic** to continue without entering credentials. Reopen **AI Connection** from the pencil menu → **Settings**.
3. For inline suggestions, follow the [Accessibility setup steps](#enable-accessibility). Manage per-app behavior in the App permissions table under **Settings → Editor**.
4. In a TextEdit plain-text document, select `She have sent the report.` and click its inline badge. Choose **Correct** to request a correction from your provider.

Custom builds use the name chosen at build time. The 0.0.21 download uses ad hoc signing. Gatekeeper may restrict a copy downloaded from the internet.

In the Slack desktop composer, select an English sentence to refine it. For a plain paragraph, look just below the end of the text. The button can appear at the input field’s edge when Slack does not expose usable text bounds.

## Enable Accessibility

Mina Grammar uses macOS Accessibility to locate the current sentence, place its inline button and apply an edit you accept. On the first launch without permission, Settings shows a setup guide. You can reopen it from **Pencil menu → Set Up Accessibility…** while permission is missing.

1. Click **Open Accessibility Settings**. You can also open **System Settings → Privacy & Security → Accessibility**.
2. Turn on the installed copy of **Mina Grammar**. If it is missing from the list, click **+**, choose the app in **Applications**, and click **Open**. For a custom build, look for its chosen display name.
3. Return to Mina Grammar. **Settings → Editor → Accessibility** should show **Allowed**. If macOS asks you to quit and reopen the app, do so. Select a sentence in a plain-text TextEdit document to try the inline button.

If the installed app still shows **Required** after an update, quit it and check that the entry in the Accessibility list points to the copy you use. If necessary, remove the old Mina Grammar entry with **−**, add the copy from Applications with **+**, enable it and reopen the app.

[Apple’s Accessibility permission guide](https://support.apple.com/guide/mac-help/mh43185/mac)

In 0.0.21, click inside a Chrome webpage’s text field and select the sentence to refine. This includes the Google Translate source field. Chrome starts in Copy mode. Choose **Settings → Editor → Chrome → Insert** and save to replace the selection directly. The Chrome address bar is excluded.

## Start at login

On its first normal launch, the installed app registers to open when you sign in to your Mac. To change this, open **Pencil menu → Settings → General**, change **Open at login**, and click **Save**. If approval is pending, select **Open Login Items** and allow the app in macOS System Settings. Later launches respect changes made in either location.

## Connect an AI provider

| Connection | Configuration |
|---|---|
| Claude API | Check the displayed Anthropic URL, enter your API key, click **Load models…**, and choose a model. You can also type a model ID. |
| OpenAI-compatible API | Enter your server’s base URL, then its API key. Choose **Load models…** and select a model, or enter an ID manually for servers without a catalog. |
| Claude environment variables | Set the variable names for your key, base URL, and model. Launch the executable from a process that exports them. |
| Automatic | Save without credentials. At request time the app tries standard Claude environment variables first, then the OpenAI-compatible LLM_BASE, TOKEN and MODEL variables. With neither configured, open AI Connection to choose a provider. |

For OpenRouter, use `https://openrouter.ai/api/v1`. Keys entered in Settings are stored in macOS Keychain. Leave the key field blank to retain an existing key for that connection. Compatible-server keys are scoped to the endpoint. For Finder and login launches, choose **Claude API** or **OpenAI-compatible API** and save the key in Settings. Variables exported in `.zshrc` are available to a process started from that shell and may be absent when macOS launches the app at login.

For a company Claude gateway, choose **Claude environment variables**. Enter variable *names* such as `WORK_CLAUDE_KEY`, `WORK_CLAUDE_BASE`, and `WORK_CLAUDE_MODEL` in the three fields. Export their values in your shell, then launch the installed executable from that shell. Supply values for all three custom names. **Automatic** uses the standard variable names.

If **Load models…** fails, check the base URL and key first. If your compatible server accepts chat requests but has no model catalog, type the model ID supplied by its administrator and click **Save**.

## App permissions

Settings → Editor lists running regular apps at launch and adds newly activated apps, even when their input fields cannot be read. Discovery stores bundle IDs locally and needs no Accessibility permission. Search by display name or bundle ID, or choose **Add app…**. For example, search for `codex` if the app appears under a different display name.

| Setting | Effect |
|---|---|
| Exclude | Skip automatic reads, suggestions, copying, and insertion for this app. Select Copy or Insert in Settings to resume. |
| Copy | Show suggestions for readable fields and offer Copy only. Tab stays with the editor. |
| Insert | Always includes Copy. Show Insert and Copy with no C marker. Insert attempts one replacement at the original target. Some editors ignore it. |

Chrome, Safari, and Visual Studio Code start in Copy mode. Messages, TextEdit, Notes, and untested apps start in Insert mode. Where the editor exposes a suitable selection, Mina Grammar chooses direct replacement or the editor’s Paste command. Paste temporarily uses the clipboard and restores its contents unless you copy something else. Saved choices take precedence over these defaults.

Use one of the three option buttons for each app, then **Save**. **Cancel** discards pending settings edits. To stop suggestions immediately, click **Exclusive App** in the lower-right corner of an inline card. It closes the card, cancels pending work, and saves Exclude for the originating app. The Editor list reflects the change without another Save. The copy-only card shows **C**; full actions have no marker.

## Write, copy, and apply

- Pause after typing Korean to see **Translate**. An English error candidate offers **Correct**. Select grammatical English to **Refine** it.
- Switch modes in the open card. Refine shows the source and proposal, with removed and added words marked. **No changes needed.** means that the provider returned the source unchanged.
- In plain-text TextEdit documents and plain text in the Notes body, click **Insert** or press **Tab** to replace only the target sentence or selection. **⌘Z** undoes that edit. In a Messages draft, **Insert** uses the editor’s Paste command. In Safari’s default Copy mode, click **Copy** and paste the result yourself.
- Press **Esc** to dismiss it. Moving the caret or switching apps ends the previous session. Use **Pencil menu → Pause** to suspend observation.

## Writing styles and diagnostics

### Edit a writing style

In **Settings → Style → Edit profiles**, choose the profile you want to edit. **Name** is the label you see in Settings and on suggestion cards. **AI instruction** is where you describe how the English should sound, for example “Use short, friendly sentences and natural contractions.” **Original** uses the built-in rules with no added tone. To customize it, choose **Duplicate** and edit the copy.

**Preview the system instruction** shows the built-in editing rules together with the mode and profile you are previewing. This preview is read-only. Choosing **Friend** here lets you inspect its instructions. To use it when writing, assign it under **Style preferences** and click **Save**.

### Choose which style an app uses

**An app uses its saved override first. Every app without an override uses Default style.** To use a polite tone in most apps and a casual tone in Slack:

1. Under **Style preferences**, set **Default style** to **Customer support**.
2. Click **Add app override…**, choose Slack, then select **Friend** in the Slack row.
3. Click **Save**. Open a new suggestion in Slack and look for **Style · Friend** on the card. To make Slack follow your default again, select **Use default** in its row and save.

Suppose you write **“Can you send me the invoice?”** in both TextEdit and Slack. With the settings above, here are example suggestions:

| Where you write | Style used | Example suggestion |
|---|---|---|
| TextEdit · Refine | Customer support (default) | Could you please send me the invoice? |
| Slack · Refine | Friend (Slack override) | Can you send the invoice my way? |
| TextEdit · Correct | Customer support (default) | Can you send me the invoice? |

**Refine** can change the phrasing while keeping your request for an invoice. **Correct** keeps this sentence as written because its grammar is already correct.

### Diagnostics

For an error, follow **Connection settings** or **Retry** in the card. To share diagnostic details, choose **Details… → Export this incident…**. After closing the card you can still use **Settings → Diagnostics** to export a single operation, the last 24 hours, or all retained events. The local limit is seven days and 3 MiB. Exports contain versions, times, error codes, and attempt/recovery information. Source text, suggestions, instructions, keys, server addresses, and document paths are excluded. Choose whether and where to share the saved file.

[Supported inputs and known limits](editor-support-register.md) · [Project home](../README.md)

## Edit a selection with a shortcut

The inline button aligns with the start of a sentence. For a wrapped or multiline target, it appears below the selected text at the left. A verified paragraph can supply an approximate position when character bounds are missing. If only the input field is measurable, the button stays at its visible edge.

Select the paragraphs you want to edit and press **Control–Option–G**. In **Settings → General → Edit selection shortcut**, you can choose Control–Option–M or Off. Resolve a shortcut conflict there and click Save.

Edit the **Draft** text directly, then choose Translate, Correct or Refine. Each request uses your latest draft. The app rechecks Markdown after edits and keeps recognized code, images, attachments and their metadata local. Shaded captured objects stay protected. If the source supplied ordinary text without code formatting, wrap any code you want to protect in Markdown backticks or fences before sending.

The **Suggestion** below the draft highlights new wording. Changing the draft discards its previous suggestion. Copy reconstructs the result with the protected content. In a verified plain-text editor, Insert rechecks the original selection before replacing it; moving the caret invalidates Insert. Rich and detached results use Copy. To bring additional rich content with embedded objects into the workflow, select it in the source app and invoke the shortcut again.
