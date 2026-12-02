# Mina Grammar

Mina Grammar is a macOS menu bar app for translating Korean into English, correcting English grammar, and refining wording. Click the button beside a sentence to request a suggestion from your configured AI provider. The app sends the target text and the writing instruction when you ask for a suggestion.

**[Download Mina Grammar 0.0.21 for Apple Silicon](https://github.com/stevennana/mina-grammar/releases/download/v0.0.21/MinaGrammar-0.0.21.dmg)** · [Release notes and SHA-256 checksum](https://github.com/stevennana/mina-grammar/releases/tag/v0.0.21)

Tested on macOS 15.6.1. The app is ad hoc signed and has no Apple notarization ticket.

| Guide | What it covers |
|---|---|
| [User guide](docs/user-guide.md) | Installation, AI connections, writing styles, editor controls, and diagnostic exports |
| [Local developer guide](docs/developer-guide.md) | Building from source, naming the app, creating a DMG, running installed-app tests, and measuring latency |
| [Coding agent guide](agent.md) | Module boundaries, compatibility decisions, repository language, and verification |

## Try it

1. On first launch, choose **Claude API** or **OpenAI-compatible API**, enter the connection details, select a model and click **Save**. Choose **Automatic** to finish setup without entering a key. Suggestions in that mode need credentials in the app’s environment. [Connection options](docs/user-guide.md#connect-an-ai-provider)
2. Enable macOS Accessibility for inline suggestions using the [permission guide](docs/user-guide.md#enable-accessibility). Open **Settings → Editor** to check its status. Use the **App permissions** table to search discovered apps and select Exclude, Copy, or Insert. Chrome, Safari, and Visual Studio Code default to Copy. Messages, TextEdit, Notes, and untested apps default to Insert. Insert offers Copy and a targeted replacement attempt even in untested apps. **Exclusive App** on an inline card immediately excludes its source app. In **Style**, choose a default writing style and optional per-app overrides.
3. Click the sentence button. In TextEdit, **Insert ⇥** lets you press Tab to replace the current sentence or selection. Press ⌘Z to restore the original. A small **C** in the upper-right corner identifies copy-only results.

## Edit multiple paragraphs

Select text, press **Control–Option–G**, edit the draft, and choose Translate, Correct or Refine. Recognized code and image data stay on your Mac. In hosts that expose only Copy, use the result clipboard to paste the suggestion yourself. [Selection shortcut guide](docs/user-guide.md#edit-a-selection-with-a-shortcut)

See the [Chrome and Safari compatibility matrix](docs/web-editor-matrix.md) for tested iframe configurations, JavaScript editors and spacing limitations.

## Editor support

| Editor | Verified behavior |
|---|---|
| TextEdit, plain text | Sentence detection, suggestions, copy, targeted replacement, Tab acceptance, and one-step undo |
| Apple Notes, plain text in the note body | Suggestions, copy, verified partial replacement, Tab acceptance, and one-step undo |
| Slack desktop, plain composer paragraph | Inline suggestions beside the rendered text when its bounds are available. Copy, Insert and one-step Undo verified in an unsent draft. |
| Messages, unsent message body | Suggestions, copy, targeted paste, and one-step undo in the composer. |
| Safari, standard HTML textareas and basic contenteditable fields | Copy by default, with native Tab navigation. Explicit Insert passed targeted paste and Undo on both fixture types. |
| Chrome | HTML text inputs and textareas support suggestions. Explicit Insert and Undo passed in the Google Translate source field. The address bar is excluded. |
| Visual Studio Code | Conditional targeted paste and Undo in an accessibility-enabled profile. Badge availability varied across runs. |

Check the [support register](docs/editor-support-register.md) for version-specific limits and retest conditions, and the [Safari E2E report](docs/safari-e2e-0.0.8.md) for the tested input types.

## Build a local DMG

On a Mac with Swift 6 tools:

```sh
git clone https://github.com/stevennana/mina-grammar.git
cd mina-grammar
./scripts/package-dmg.sh --local
```

Open `.build/releases/MinaGrammar-0.0.21.dmg` and drag the app to Applications. To choose your own display name and file name, for example:

```sh
APP_NAME="Steven's Grammar" ./scripts/package-dmg.sh --local
```

Developer ID signing and notarization are planned for a future release. See the [build and installation guide](docs/developer-guide.md).

## Design and development

- [Architecture](docs/development-design.md) and [development roadmap](docs/development-roadmap.md)
- [Popup lifecycle](docs/popup-lifecycle.md) and [latency measurements](docs/popup-performance-0.0.7.md)
- [Writing styles](docs/writing-style-profiles.md) and [error reporting](docs/error-reporting.md)
- [Editor feasibility study](docs/editor-e2e-feasibility.md) and [editor expansion plan](docs/editor-expansion-plan.md)
