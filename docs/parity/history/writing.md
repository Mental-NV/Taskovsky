# Bold and slash headings

2027-01-01 · [NOTE2-01](../groups/NOTE2.md#note2-01) · [Test recipe](../../spec/testing/lists.md#bold-and-slash-headings) · [Plan](../evidence/NOTE2-01.json)

macOS 27.0.1 arm64, Swift 6.4.4, Xcode 27.3, Node 26.14.0 and .NET 10.0.404. Unchanged [TaskovskyNet pin](../README.md#pinned-inputs). Follows [note filters](note-filter.md).

| Directory | Tested Git tree |
| --- | --- |
| Sources | `9e9fc00d1573df6b51f37c56b6f32c230e99a9ec` |
| Tests before the [phone input changes](conversion.md#iphone-reruns) | `5119859bb6707727e3e0cd2589c63897549476f0` |
| scripts | `916478e4cfd138a4b50f7e20ad1bba385dd771ba` |
| Sources/TaskovskySync | `3d38815f9d52be41a8a186a86b4286cd18d8f58c` |

## Checks

- [Connected TickTick trial](../design/writing.md) on 8.2.20 (922). Verified recoverable removal and the restored Inbox after relaunch. Kept the original Markdown in the Mac account. No matched measurements.
- [Shared tests](../../../Tests/TaskovskySyncTests/MarkdownFormatTests.swift) and [Mac regression](../../../Tests/TaskovskyMacTests/AccountWritingTests.swift) covered UTF-16 coordinates, invalid boundaries, mixed endings, toggling, caret, slash substitution, stale selection, focus and Undo after save. Restarted offline, dropped the receipt, replayed the same mutation and downloaded a fresh image. [Independent check](../../../scripts/check-parity-notes.mjs) found exactly one revision and two full records. Inspected four frames, including selection, English light and Russian dark compact at 400 and 581 pt.
- Signed Mac run on a separate synthetic account. Selected Logbook, opened Format and clicked Bold. Undo and Redo each saved. Slash showed six heading levels and Bold to accessibility. Escape retained the slash. Removed it, chose Heading 2 after typing slash again, entered Readings and relaunched into the selected task. Checked ⌘B, ⌥⌘2 and Escape before autosave. Verified seven revisions and both complete images after sign-out.
- After the selection fix, rebuilt, verified the deep signature and downloaded the same account into a new workspace. ⌘↑ then ⇧⌘→ selected exactly eleven code units. Bold and Escape left the heading intact. A slash after text and a pasted slash at the start stayed literal. Checked the context Format menu. After sign-out the server still had the same seven revisions.
- Mac suite passed 1,381 XCTest cases and 49 Swift Testing cases. The skipped opt-in proxy test passed separately. All 36 independent service readers, 30 script tests and comparator self-test passed.
- Pinned archive generated 30 codec and 74 semantic cases. Apple codec harness passed on Mac and iOS 27. Six contract and 34 service cases passed. iPhone simulator build compiled the app and both test bundles. All 289 iOS 27 sync tests passed, including four service tests. The iPhone build also included the capture test timing trial (Tests tree `7c9a0f5ddd903b58c17f4b5a34c7a6fc2370f8e2`).

## Findings

- A Swift range conversion accepted a split combining sequence. Check composed boundaries explicitly. The initial strip could drop focus. It now returns focus to the body. TextKit extended the first line selection into the hidden heading prefix. Resolve keyboard movement and deletion against the source, then reapply styling.
- Accessibility repeated the stars around bold text in the signed editor. The stored value was correct. Check spoken output separately. The slash menu did not appear in the main window capture. Full panel capture, system Reduce Motion, Windows readback and all release gates remain open.
