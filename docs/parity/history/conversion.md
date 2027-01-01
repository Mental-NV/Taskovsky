# Task and note conversion

2027-01-01 · [NOTE1-02](../groups/NOTE1.md#note1-02) · [Plan](../evidence/NOTE1-02.json) · [Test recipe](../../spec/testing/lists.md#convert-a-task-and-undo)

Product based on `fd4517673c35dad854af30e940d483c1c14a58e0` with the [TaskovskyNet pin](../README.md#pinned-inputs) unchanged. The intervening [utility](opacity.md) and workflow removal did not change product sources. macOS 27.0.1 arm64, Xcode 27.3, Swift 6.4.4, .NET 10.0.404 and Node 26.14.0.

| Directory | Tested Git tree |
| --- | --- |
| Sources | `10c6fc7006b8f866f91a4a66eb63cb42acb45c53` |
| Tests before the two navigation harness changes | `8c2f842edd8a7e5f9a11dcead5812cd7b183f7f6` |
| scripts | `ca9345592baf8436d6a901bc59f12b82d805fa66` |
| Sources/TaskovskySync | `71feaa7a9dc336028d1f81eb8666d288f7359d03` |

## Verification

- [Shared tests](../../../Tests/TaskovskySyncTests/TaskConversionTests.swift) checked stable tied ranks, exact Markdown, CRLF and Unicode, start-only reminders and obsolete snoozes. A changed peer or oversized note rejected the whole group.
- [Mac regression](../../../Tests/TaskovskyMacTests/NoteConversionTests.swift) covered invalid and valid drafts, a completed task in More, Undo, an obsolete notice after another conversion, reverse conversion, mixed and nested selection refusal, batch Cancel and Undo. Restarted offline, dropped a successful reply and verified the identical retry and clean download. [Independent reader](../../../scripts/check-parity-notes.mjs) found nine expected revisions and fifteen complete records.
- Signed packaged app, separate synthetic account. Command-click showed two selected items. Cancel cleared both. Right-click placed Convert above Delete. Escape and Cancel wrote nothing. More converted Water samples. Verified one revision before and after restart. The same note reopened selected with read-only Markdown and ordered step titles. Right-click conversion back changed only type. Tab reached the batch tile and Escape cleared selection. Independent check after sign-out found exactly two revisions and all fifteen images.
- Inspected seven private AppKit frames at widths 400, 581 and 1140 pt across English and Russian, light and dark. The count, blue action, Cancel and Undo fit. Animation suppression in the hosted view does not verify system Reduce Motion.
- Mac package passed strict deep signature verification. Fresh run passed 1,375 XCTest and 49 Swift Testing cases. The opt-in proxy skip passed separately. All 34 independent readers passed. Thirty script tests and comparator self-test passed.
- Fresh pinned archive produced 30 codec and 74 semantic cases. The Apple codec harness passed on Mac and iOS 27. Six contract tests and 34 disposable service cases passed. Simulator test bundles compiled. iOS 27 passed 285 sync tests including live replay, 211 MobileContracts and seven of eight selected navigation tests.

## iPhone reruns

- iOS 26.5 full scheme on the same shared and mobile sources passed 211 contracts and 280 of 282 navigation tests. The note capture notice expired behind detail. On the rich description transfer the first Select All left only a caret. The destination retained its own text. Seven failed assertions. Unchanged, capture passed alone and the clipboard failure repeated.
- Tapping before Select All still failed. Use an arrow key to enter keyboard navigation. Check that Inline is enabled before both clipboard commands. For capture, check the control immediately before starting the polling interval. Kept the saved text, rich preview, recovery, Undo, Redo and notice assertions. [Both tests](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift) passed twice together on iOS 26.5. The new Tests tree is `96fc49036a4a90006cfe2262b415ba13dfcf990b`. No iPhone app changes. Repeat the full suite and check iOS 27 before claiming compatibility.

## Findings

- The service correctly rejected a completed task on initial creation. The seed now completes it with a separate update before the baseline snapshot.
- iOS 27 missed the Board refusal in the focused run and one of four unchanged repeats. The note lifted and returned without showing the notice. A longer diagonal test drag in a disposable copy passed four runs and missed the notice again alongside the other tests. Kept the original gesture. A diagnostic copy mounted the destination but recorded no hover or drop callback on a failed first drag. A longer hold passed selected and isolated repeats, then failed again with navigation tests. The unchanged gesture passed on iOS 26.5. The [earlier clocks build](clocks.md) finished with 211 contract passes and 270 of 282 navigation passes, 19 failed assertions across 12 tests. No credit transferred.
- [Reference controls](../design/shared.md#task-and-note-conversion) were observed for open tasks only. No matched comparison, timed expiry, full accessibility review, Windows run or release gate claimed.
