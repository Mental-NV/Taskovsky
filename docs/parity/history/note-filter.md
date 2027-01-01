# Filtering a mixed list by type

2027-01-01 · [NOTE1-03](../groups/NOTE1.md#note1-03) · [Test recipe](../../spec/testing/filters.md#same-title-tasks-and-notes) · [Plan](../evidence/NOTE1-03.json)

macOS 27.0.1 arm64, Swift 6.4.4, Xcode 27.3, Node 26.14.0, .NET 10.0.404 and the unchanged [pin](../README.md#pinned-inputs). Follows [conversion](conversion.md). The GitHub workflow removal did not change the product.

| Directory | Tested Git tree |
| --- | --- |
| Sources | `5446dcacc64b59a1561e58eb47c2c0294061df61` |
| Tests before the [phone input changes](conversion.md#iphone-reruns) | `680b577b29bb6ecf0cc538c62e518d044af3a6bf` |
| scripts | `b28d0951782f866391fa8636add8626d8b578a42` |

## Checks

- [Mac regression](../../../Tests/TaskovskyMacTests/NoteFilterTests.swift) verified the two equal titles in List and Board. Only N-radio can complete. Invalid and abandoned drafts did not save. Previewed the task, both matches and the note. Escape restored the sheet and text focus. Saved the note rule offline, restarted, lost the receipt, retried the same mutation and downloaded through a fresh session.
- Inspected nine private Mac frames. The note glyph and task control distinguished the rows. Checked light and dark appearances, English and Russian, 368 and 510 pt sheets and 400, 581 and 1140 pt windows. No paired measurements.
- Signed package on a separate disposable profile. List → Board → List preserved Note and Task accessibility values. Filters plus focused the name. OK returned to Lists. Escape from Type discarded a staged Note choice. Space reopened it, OK applied Note, Preview showed just N-station. Down entered the result. Escape kept the name and both conditions. Saved, opened Note title with Return, cancelled editing, relaunched into the same selection and cancelled deletion with Escape. Verified focus on the filter, then returned to Inbox and signed out.
- [Independent service reads](../../../scripts/check-parity-notes.mjs) checked both accounts. Two layout changes followed by one normal filter with all-match list and type conditions. Eleven complete records, no changed task or note bytes. Strict deep signature check, 1,376 XCTest passes and 49 Swift Testing passes. One proxy skip passed separately. All 35 independent readers, 30 script tests and comparator self-test passed.

## Findings

- The old result detail called a note title Task title. The active list, card and result now expose type to accessibility independently of title.
- The signed app did not report a focused accessibility element after preview Escape. The preview help repeated the title. Recheck with VoiceOver. System Reduce Motion, connected private filter comparison and Windows execution are open. These Mac-only changes add no iPhone or release credit.
