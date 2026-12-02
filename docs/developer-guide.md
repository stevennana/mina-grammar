# Build Mina Grammar locally

## Requirements and first launch

Use Swift 6 or later and the macOS SDK. Installed builds have been tested on macOS 15.6.1, Apple Silicon, with Swift 6.1.2. The deployment target is macOS 13. A clean-install test on that version is outstanding. Install Command Line Tools with `xcode-select --install` if needed.

```sh
swift --version
xcrun --show-sdk-path
git clone https://github.com/stevennana/mina-grammar.git
cd mina-grammar
./scripts/build-app.sh
.build/MinaGrammar.app/Contents/MacOS/MinaGrammar --dev-mode
```

The script packages the release executable in a menu bar app and verifies its signature. The default file name is `MinaGrammar.app`, and its display name is **Mina Grammar**. Launch with `--settings` to open Settings or `--dev-mode --compose` to open the manual composer. Quit the running instance before testing another build. Developer mode skips default login-item registration. To test normal first launch, install the app in Applications and launch that copy. In a fresh user account, verify that **AI Connection** is selected, **Automatic → Save** completes setup without credentials, and the next launch remembers the choice.

## Developer menu

Quit the running instance, then launch the executable with the per-launch flag:

```sh
.build/MinaGrammar.app/Contents/MacOS/MinaGrammar --dev-mode
```

**Pencil menu → Check current sentence** manually probes the focused editor and opens a suggestion. If capture is unavailable, it reports the problem. **Compose…** opens the separate **Text to check** test window. Both commands require developer mode. The next ordinary launch restores the standard menu.

## Customize the app name

Set `APP_NAME` to the desired name without its extension. Double quotes preserve the spaces and apostrophe in this example.

```sh
APP_NAME="Steven's Grammar" ./scripts/build-app.sh
".build/Steven's Grammar.app/Contents/MacOS/MinaGrammar" --settings
```

Pass the same value to the DMG script, which rebuilds the app.

```sh
APP_NAME="Steven's Grammar" ./scripts/package-dmg.sh --local
(cd .build/releases && shasum -a 256 -c "Steven's Grammar-0.0.21.dmg.sha256")
```

| Item | Result |
|---|---|
| App bundle | `.build/Steven's Grammar.app` |
| Finder display name and settings title | `Steven's Grammar` and `Steven's Grammar Settings` |
| Installer | `.build/releases/Steven's Grammar-0.0.21.dmg` |
| Mounted volume | `Steven's Grammar 0.0.21` |
| Image contents | `Steven's Grammar.app` and an Applications shortcut |

These builds share a bundle identity, preferences, and Keychain services. The diagnostic storage directory and bundle ID retain their historical internal identifiers so an upgrade can read existing records and settings. The executable is always `MinaGrammar`. Run one copy at a time and check Accessibility permission after installation. Names cannot contain slashes, colons, or control characters.

## Package and check the installation

```sh
./scripts/package-dmg.sh --local
(cd .build/releases && shasum -a 256 -c MinaGrammar-0.0.21.dmg.sha256)
```

Copy the app to Applications, eject the DMG, and test the installed copy. For a custom name:

```sh
codesign --verify --strict "/Applications/Steven's Grammar.app"
"/Applications/Steven's Grammar.app/Contents/MacOS/MinaGrammar" --accessibility-status
```

Ad hoc signing requires no paid membership. The published 0.0.21 asset uses this ad hoc build path. For a Developer ID signed and notarized distribution, configure a Developer ID Application signing identity in `SIGN_IDENTITY` and a notarytool Keychain profile in `NOTARY_PROFILE`, then run `./scripts/package-dmg.sh` without `--local`. [VERSION](../VERSION) sets the release version. `BUILD_NUMBER` defaults to 1.

## System instructions and style profiles

**Settings → Style → Preview the system instruction** shows the complete, read-only system instruction for the profile being edited and the mode selected in the preview. The preview uses the current draft. Saving a profile makes its edits available to future requests. Choosing a profile to preview does not change the default style or any app assignment.

| Part of the system instruction | Scope and source |
|---|---|
| Common editing rules | Built into the app for every mode, profile, editor and AI provider. Preserve the speaker, addressee, facts and intent. Keep questions as questions and requests as requests. Return only the replacement text. Developers change these rules in `SuggestionRequest`. |
| Mode instruction | Translate asks for natural professional English. Correct asks for minimal grammar and spelling fixes. Refine asks for clarity and concision. |
| Profile instruction | The **Name** identifies the profile in Settings. Its editable **AI instruction** supplies the wording and tone. **Original** adds no tone instruction. In Correct mode, the prompt explicitly asks the model to leave grammatical English unchanged even when a custom style is selected. |

At request time, resolve one profile using the originating editor’s saved app override, then the default style, then **Original** as the fallback. Build one system instruction from the common rules, the active mode and that profile. Send the editor text separately as the user message labeled `Source text to edit:`. Both the preview and the provider adapters use the same request builder. [Request builder](../Sources/Application/SuggestionRequest.swift) · [Profile resolution](../Sources/Domain/StylePreferences.swift)

### Example: one request, different tones

Suppose **Customer support** is the default and Slack has a **Friend** override. Both editors contain `Can you send me the invoice?`. The following outputs illustrate the intended behavior.

| Editor and mode | Effective profile | Example replacement |
|---|---|---|
| TextEdit · Refine | Customer support (default) | Could you please send me the invoice? |
| Slack · Refine | Friend (app override) | Can you send the invoice my way? |
| TextEdit · Correct | Customer support (default) | Can you send me the invoice? |

All three outputs keep the author asking the recipient for an invoice. A reply such as “I’ll send it today” reverses those roles and invents a promise. Treat it as a regression regardless of the selected style. To check the Slack example in Settings, preview **Friend** with **Refine**. To reproduce it in the editor, save **Friend** as Slack’s override. [Style workflow and acceptance tests](writing-style-profiles.md)

## Providers and tests

- **Automatic** checks the standard Claude key first, then the compatible-server variables `LLM_BASE`, `TOKEN`, and `MODEL` when the Claude key is absent. A provider request requires a configured connection.
- **Claude environment variables** reads the three names saved in Settings. With the standard names, only `ANTHROPIC_API_KEY` is required. The base defaults to `https://api.anthropic.com` and the client supplies a default model. With custom base or model names, export their values as well.
- **Claude API** loads its catalog from `https://api.anthropic.com/v1/models` using the entered or saved key. The client follows pagination. The live Claude test also checks catalog access when configured for the official endpoint.
- Select OpenAI-compatible API in Settings. `LLM_BASE` and `MODEL` provide initial values. `TOKEN` can authenticate requests to the matching endpoint. Run the executable from the exporting shell to test this path.
- To exercise recovery without an account, launch with `--dev-mode -provider examples -exampleFailFirst YES`. Select `I just wanted to ask if you could share the draft.` in TextEdit, choose Refine, and retry after the first failure.

```sh
swift test --disable-xctest
# Optional tests that send synthetic input to the configured services
LIGHT_GRAMMAR_LIVE_TEST=1 swift test --disable-xctest --filter liveProvider
LIGHT_GRAMMAR_OPENROUTER_TEST=1 swift test --disable-xctest --filter liveOpenRouterModelsAndCorrection
```

Run installed-app E2E tests and benchmarks on a logged-in Mac. Quit Mina Grammar first. The app and driver need Accessibility permission. Keep the temporary fixture in the foreground. Supply the path to the bundle you want to test.

```sh
app="/Applications/MinaGrammar.app"
./scripts/test-editors.sh "$app"
# Sends one synthetic Korean sentence to the selected live provider
./scripts/test-editors.sh "$app" --live
swift scripts/benchmark-popup.swift "$app" 100
swift scripts/benchmark-popup.swift "$app" 100 --polling
```

E2E tests check Safari suggestions and copy, secure/excluded fields, delayed responses, and TextEdit replacement and undo. The clipboard is restored after a successful copy check. Move focus away from password fields before the Tab acceptance test. Benchmark JSON includes p50, p95, maximum, and missing samples for notification and polling paths. Exit code 2 indicates a missed target or sample, and 1 indicates an execution error. [Latency baseline](popup-performance-0.0.7.md) · [Editor test results](safari-e2e-0.0.8.md)

[Architecture](development-design.md) · [Agent instructions](../agent.md) · [README](../README.md)

## Selection shortcut fixtures

The selection build uses SwiftPM’s pinned Swift cmark dependency. The packaging script includes its license with the app. Quit other Mina Grammar instances so the test bundle can register Control–Option–G. Run the following from the repository root with the app and driver allowed in macOS Accessibility.

```sh
python3 scripts/selection-wire-test.py /Applications/MinaGrammar.app
```

This launches TextEdit, a disposable copy-only host and an isolated Chrome profile. Each case sends synthetic prose to a loopback HTTP server that checks the transmitted JSON. The tests compare restored Markdown, HTML and native attachment data. For live testing, launch the compiled driver from a shell exporting `LLM_BASE`, `MODEL` and `TOKEN`:

```sh
MG_SELECTION_LIVE=1 .build/editor-e2e/driver /Applications/MinaGrammar.app scripts/editor-e2e/fixture.html --selection-textedit
```

[Feature design and local evidence](selection-hotkey-design.md#local-verification-on-macos-1561)

## Notes and Messages fixtures

These opt-in cases use real local apps and the installed Mina Grammar bundle with the examples provider. Quit Mina Grammar before starting the driver. Prepare only a disposable, unlocked Notes body or a new Messages draft with an empty recipient field. Leave the body focused. The driver checks its identifier and exact content before selection; it never sends a message or deletes a note.

For Notes, enter these five lines with no trailing newline:

```text
MG test.
She have sent the report.
Between.
She have sent the report.
End.
```

Run `./scripts/test-editors.sh /Applications/MinaGrammar.app --notes`. The expected result is one Tab replacement at the second occurrence followed by a single undo that restores all five lines.

For Messages, use the single unsent line `MG test. She have sent the report. End.` and run `./scripts/test-editors.sh /Applications/MinaGrammar.app --messages`. This verifies both actions in the default Insert mode, a single targeted paste into the draft, one Undo and clipboard restoration.

Run `./scripts/test-editors.sh /Applications/MinaGrammar.app --unregistered` to exercise the default Insert policy with a disposable AppKit editor that has no registered adapter or override. Repeat with `--ignore-write` to verify that the same buttons appear when the editor ignores a write, the source remains intact, and the incident dialog opens.

Use `--paste` for an unregistered editor that reports selected text as non-settable. Use `--chrome` and `--vscode` to probe separate profiles with renderer accessibility enabled and Insert explicitly selected. The Code profile additionally enables editor accessibility support. The default suite covers both Safari Copy mode and explicit Insert on its plain and rich web fixtures.

Use `--chrome-default` and `--vscode-default` for the same isolated fixtures without accessibility flags. A missing readable body is reported as a failed prerequisite. The driver uses a disposable profile and leaves ordinary user profiles intact.

In 0.0.21, `--chrome-default` verifies targeted textarea replacement and Undo, Refine and Copy in a single-line HTML input, and suppression in the address bar. The opt-in `--chrome-translate` opens Google Translate in a disposable Chrome profile with default accessibility settings. It submits the prefilled synthetic question to the configured AI provider and checks Insert and Undo in the source field.

For the web editor matrix, including TinyMCE Classic and same- or different-origin frames, see [browser editing-host qualification](web-editor-matrix.md).
