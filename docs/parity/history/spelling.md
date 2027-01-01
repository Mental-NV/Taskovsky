# Spelling and emoji in descriptions

2027-01-02 · [NOTE2-04](../groups/NOTE2.md#note2-04) · [Test recipe](../../spec/testing/lists.md#insert-emoji-and-correct-spelling) · [Plan](../evidence/NOTE2-04.json)

macOS 27.0.1 arm64, Swift 6.4.4, Xcode 27.3, Node 26.14.0 and .NET 10.0.404. [Pinned service](../README.md#pinned-inputs) unchanged. [Connected trial](../design/writing.md#emoji-and-spelling) on 8.2.20 (922). Verified the unique private title in recoverable Trash, then the original empty Inbox and disclosure states on relaunch. No saved reference frame or score.

| Directory | Tested Git tree |
| --- | --- |
| Sources | `58e6c8389be35a5bdf1e99c6e9bb28b423862206` |
| Tests | `5ed32713e24899c40aff1557affe45ed48355b79` |
| scripts | `07ecefd856a16972ef07fe1aa3a3058d142aec1a` |

## Checks

- [Mac regression](../../../Tests/TaskovskyMacTests/AccountWritingActionTests.swift) covered word boundaries, case-insensitive Ignore, absent and excess suggestions, an inactive input, stale choices, exact styled source, Reset, Escape, Undo, profile persistence and fresh profile defaults. Offline save, restart, dropped receipt, identical retry and clean download. [Independent reader](../../../scripts/check-parity-notes.mjs) confirmed one revision and all four records.
- Inspected seven private Mac frames at 1140 pt in English light and 581 and 400 pt in Russian dark. Checked initial text, restored bold source, separate task, corrected draft and saved note with the full glyph. Reviewed the picker and focus ring on the third tone in the signed app.
- Strict deep signature check passed. Shift-F10 opened the writing menu. Random enabled Reset. Escape cancelled and returned focus to the description. Control-Return reopened the menu. Search returned the exact joined teacher, Return inserted it, the input dictionary offered **incorrect** at the caret, Undo selected the original word and the pointer menu applied the same correction.
- In a second task Ignore suppressed that spelling. Toggled spelling off. Shift-F10 on the base emoji exposed five tones. Two Right presses focused the middle option. Escape closed the tones, then the sheet. Restart retained the task, spelling switch and confirmed glyph. Enabling spelling offered the ignored word again. Verified the saved note. Independent service checks before relaunch and after sign-out matched four note revisions and all four records.
- Full Mac run passed 1,393 XCTest cases and 49 Swift Testing cases. The skipped proxy test passed separately. All 39 independent readers and the comparator self-test passed. The full iOS 26.5 rerun started with 211 contracts passing. The [earlier iOS 27 selection](task-links.md#findings) also reproduced offscreen duration controls, a date label in a different region format, archive and tag picker misses, reminder formatting and a highlight geometry failure. Recheck the region explicitly and retain the original results.

## Findings

- Directly cancelling a model draft in the same test event as Reset left old text in the mounted field. The test now routes Escape through the editor and checks both the draft and displayed source before capture. Direct same-event cancellation outside this route remains unproven.
- The [link picker](task-links.md#findings) had inherited its container label on both buttons. Grouped the container and checked distinct Cancel, disabled Insert and focused Search labels in the signed build. Escape returned focus to the unchanged description.
- The system dictionary and picker have no approved exception. Check composition, VoiceOver, reduced motion, unsupported dictionaries, narrow placement, Windows readback and complete matched frames before closing any gate.
