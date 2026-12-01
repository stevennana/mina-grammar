# Safari installed-app regression for 0.0.8

The installed local DMG ran on macOS 15.6.1 arm64 with Safari 18.6 and TextEdit 1.20. The Safari claim is suggestions and copy in standard HTML textareas and basic contenteditable fields. Complex webmail/document editors and direct Safari replacement remain separate work.

## Results

| Case | Observed result |
|---|---|
| Plain input | With emoji and two matching sentences, the caret in the second occurrence produced a badge at the expected final character. One failed request, one retry, and copy yielded the expected counts and clipboard value, preserving the source. |
| Styled input | Selected the second occurrence in bold. Verified the UTF-16 selection, character bounds, clipboard match, unchanged body, absence of Apply, and native Tab focus movement. |
| Scroll and focus | A small scroll repositioned the existing result without a new request. An offscreen target closed the card. Changing fields or opening a different page with the same text discarded late responses. Focusing the address bar ended the session without further body reads or requests. |
| Password and excluded app | Started a separate test process with the target already focused. Confirmed that the protection branch ran, followed by zero body reads, requests, and visible panels. |
| TextEdit | Tab changed only the second occurrence. The editor received one replacement call, and one undo restored all lines. |
| Live provider | Sent one synthetic Korean request to the configured OpenRouter endpoint. Verified the English result preserved “draft” and “Friday” and that Copy matched it. |

The local fixture suite passed 15 cases and the live suite passed one. Test counters are opt-in and write only fixed event names to the test process's stderr, separate from the product journal.

## Performance regression

The same TextEdit fixture and driver as in 0.0.7 ran 100 samples per path. Each value is p95 excluding input stabilization and provider response time. This table measures TextEdit, not Safari.

| Path | Analysis to badge (150 ms target) | Press to loading (100 ms target) | Departure to hidden (100 ms target) |
|---|---:|---:|---:|
| AX notification | 50.2 ms | 65.5 ms | 45.6 ms |
| Polling | 50.7 ms | 65.9 ms | 69.4 ms |

The next editor investigation is conditional Chrome capture in normal and isolated profiles. VS Code follows as a separate surface.
