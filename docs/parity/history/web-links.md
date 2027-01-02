# Web links in descriptions

2027-01-02 · [NOTE2-08](../groups/NOTE2.md#note2-08) · [Recipe](../../spec/testing/lists.md#edit-web-links) · [Plan](../evidence/NOTE2-08.json) `1cd4d3340c25b33f30e9a1dce7838e7e76f73baa6987cc9d831a1df4099045b5`

macOS 27.0.1 arm64, Swift 6.4.4, Xcode 27.3, Node 26.14.0, .NET 10.0.404. Unchanged [reference pin](../README.md#pinned-inputs). Connected [TickTick 8.2.20 (922)](../design/writing.md#web-links). Verified recoverable cleanup and restored Inbox and sidebar after relaunch. Kept no reference images.

| Directory | Tested Git tree |
| --- | --- |
| Sources | `9ab3f8ece5764f839bd137b995cb8f599cf50b08` |
| Tests before moving the pointer test into a popover | `4bf171f04bc7537459ba18510640b21dbd283c30` |
| Tests after that change | `7ee0407fac834bed961213e9666e86d759dad482` |
| scripts | `06e3b8cc71ef0325aac0c381a7f51d5e2779855c` |

## Checks

- [Shared tests](../../../Tests/TaskovskySyncTests/MarkdownLinkTests.swift) checked trigger boundaries, selected blocks, label fallback, escaping, format preservation, Unicode and stale bytes. The [hosted editor](../../../Tests/TaskovskyMacTests/AccountWebWritingTests.swift) exercised Format, slash, context edit, ⌘K, validation, stale callbacks, permission loss, cancellation, Undo and offline restart. Lost success response, identical retry and fresh download passed. The independent reader verified five content revisions and eight full records.
- At 1140 pt the English Add Link panel showed Tide log, an empty URL with blue focus and a single-line error on refusal. The Russian dark panel had a selected name and the full destination at 581 and 400 pt. The two-line error fit above all three buttons at 581 pt. These were hosted checks.
- Fresh pinned archive passed six contract tests and 34 service checks. Apple codec harness passed on Mac and iOS 27 with 30 codec and 74 semantic cases. Synthetic comparison detected 180 of 6,000 pixels shifted.
- iPhone app and both test bundles built. On iOS 27, 307 sync tests including live replay, 211 contracts and 13 rich-description navigation tests passed. Checked identical shared sources `fb826f9463a5d202be12f12706e7d0fdffe8440f` and sync tests `511c61c87339f1ee42f6972a420cfc36f37cacdc`.
- Packaged with strict deep signature verification. Repeated the five saves under a separate account. Opened from the chain icon, rejected `invalid`, used Return, reopened from the end with ⌘K, cancelled a changed name, saved both fields, removed the destination and used ⌘Z. Verified the restored name and full address on relaunch and removed it again. Opened and escaped in detached and immersive editors. The independent reader verified five revisions and eight complete records after sign-out.
- Full Mac run passed 1,408 XCTest and 49 Swift Testing cases. The one skipped proxy case passed separately. All 43 independent readbacks passed. After moving only the pointer test into a popover, repeated the two hosted and 20 shared checks with a fresh account, verified five revisions and eight records, then ran the pointer check twice more.

## Findings

- First clicks could leave focus or its outline on the previous field. The original hosted check reproduced the problem. The fix accepts first clicks and updates the outline on focus transfer. In the popover both field centers and their padding accepted AppKit mouse events. The first color assertion used the enclosing appearance. Verified the exact accent resolved in the popover instead.
- In the signed app, Shift-Tab moved the outline and selected the entire name. Accessibility actions on the buttons worked. Raw coordinate clicks through the desktop driver had no visible effect on either field or Cancel. Recheck physical mouse input on the active popover before closing this gate.
- Separate iOS 27 diagnostic run reproduced all three [earlier navigation failures](blocks.md#iphone-diagnostics) with five assertions. Today was unhittable twice, archived detail and title state were missing immediately after the tap, and the parent tag row was unavailable after discard and reopen. Check actual hit targets and transition completion. Highlight and Board were outside this run.
- No Windows session, reviewed native exceptions or scored TickTick pairs. Recheck focus, invalid input, removal Undo, composition, motion and compact reference states under the [plan](../evidence/NOTE2-08.json). No gate credit.
