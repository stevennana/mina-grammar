# Mina Grammar coding agent guide

## Start here

Read [VERSION](VERSION), check `git status -sb`, inspect the relevant code and [roadmap](docs/development-roadmap.md). Preserve the user's changes. Check the [editor support register](docs/editor-support-register.md) and versioned E2E evidence before claiming a capability. Distinguish planned behavior from observed results.

Use **Mina Grammar** for the product and **MinaGrammar** for its executable. Write repository documentation, code comments, examples, release notes, and product UI in English. Korean belongs in conversation with the user. Preserve Korean input support, Unicode test coverage, and user-authored content.

## Choose the change boundary

| Module | Responsibility |
|---|---|
| Domain | Sentences, UTF-16 ranges, modes, style profiles, and inheritance |
| Application | Editor/provider ports, request construction, session ownership and cancellation, placement, recovery, and diagnostics policy |
| Presentation | Badges, cards, settings, available actions, and user intent |
| MacIntegration | AX observation and editing, editor eligibility, geometry, shortcuts, Keychain, and local stores |
| AIIntegration | Provider endpoints, authentication, wire encoding, response validation, and error mapping |
| MinaGrammarApp | Concrete assembly, status menu, app lifecycle, and coordination |
| scripts | Bundle/DMG packaging, installed-app E2E, and latency measurements |

Keep editor-specific initialization, geometry fixes, and write behavior in the adapter. The card consumes location and capabilities. A provider translates the same suggestion request into its own API. [Architecture](docs/development-design.md) · [Editor expansion contract](docs/editor-expansion-plan.md)

## Preserve these behaviors

- An explicit action starts an AI request. Reject protected fields and excluded apps before reading the body. Keep text, results, style instructions, keys, and endpoint addresses out of diagnostic logs.
- Bind a suggestion and its actions to the originating session. Discard late responses after departure or dismissal. Recheck identity, range, and text before a write. An uncertain write must never be retried automatically.
- Offer Insert for every captured inline target in Insert mode. Test replacement and undo before claiming compatibility. Safari copy-only cards show C and leave Tab to the browser. Full-capability cards omit the marker.
- Keep shared editing rules and mode instructions in the request builder. The read-only preview shows the composed system instruction. Use the resolved profile’s AI instruction for tone and send the source in a separate user message. [Developer guide and examples](docs/developer-guide.md#system-instructions-and-style-profiles)
- Resolve per-app style from the captured editor. Save preferences on explicit confirmation and use a snapshot for the open card. [Popup lifecycle](docs/popup-lifecycle.md) · [Styles](docs/writing-style-profiles.md) · [Diagnostics](docs/error-reporting.md)

## Verify and deliver

1. Build affected targets and run `swift test --disable-xctest`. Use synthetic text for authorized live-provider checks.
2. Verify UI changes through a packaged app's normal entry points. Run `./scripts/test-editors.sh /Applications/MinaGrammar.app` for Safari copy and TextEdit Tab/Undo. Compare the latency baseline when changing placement, session timing, or polling. [Build and test commands](docs/developer-guide.md)
3. Record the app/OS version, test configuration, limits, and retest criteria for support changes. Separate the observed outcome from outstanding tests.
4. Preserve stable persistence identifiers when changing display names. Keep secrets, personal environment files, build products, and DMGs out of Git.
