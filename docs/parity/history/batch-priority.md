# Priority on a mixed Mac selection

2027-01-02 · [TASK3-01](../groups/TASK3.md#task3-01) · [Provisional plan](../evidence/TASK3-01.json) · [Design](../design/shared.md#mixed-selection-and-priority) · [Reproduce](../../spec/testing/lists.md#change-priority-on-a-mixed-selection)

macOS 27.0.1 arm64, Xcode 27.3, Swift 6.4.4, [pinned service](../README.md#pinned-inputs), separate disposable accounts. Tested trees from the staged candidate.

| Directory | Git tree |
| --- | --- |
| Sources | `f98114feed45dbede85e269413aa9a8f0b1a52de` |
| Tests | `3cabb24edac96b9015dfde290979afad876e1e79` |
| scripts | `75d3b7e888b55e25a7637acdef0688fdf713d2ae` |

## Reference

TickTick 8.2.20 (922) was closed. Checked the signed-in account and empty private Inbox with completed items visible. Folded navigation. Created QA7KM3 Calls and QA7KM3 Channel once each and verified Channel above Calls, both undated. Converted Calls to a note. The [mixed panel and Task menu](../design/shared.md#mixed-selection-and-priority) retained the pair on Medium and reset. Cancel cleared both highlights. Verified the two titles and selected count before Delete. Both were visible in recoverable Trash. Restored the empty Inbox, checked Lists and Filters collapsed and Tags and Calendar Subscription expanded after relaunch, then quit. No durable reference IDs, independent remote confirmation, matched pairs or scores.

## Checks

- [Shared tests](../../../Tests/TaskovskySyncTests/BatchPriorityTests.swift) verified eligible IDs, disabled and unchanged selections, archived ownership, changed generation, paused and legacy snapshots, a stale peer and exact open, completed and abandoned payloads.
- [Mac test](../../../Tests/TaskovskyMacTests/BatchPriorityTests.swift) checked invalid text, range and disjoint selection, cancellation, stale input and a lost response after offline relaunch. Verified identical request retry, empty queue and a fresh download. A separate reader required exactly B-channel and B-done at Medium and all seven complete records. English light and dark and Russian dark renders covered 1440, 1024, 581 and 400 pt across the set. Checked the count, disabled conversion, selected note, orange flag, pending indicators and the narrow toolbar.
- Pinned archive passed six contract and 34 service tests. The Mac and iOS codec harnesses passed with 30 codec and 74 semantic cases. The synthetic comparator detected the shifted control.
- Built and verified the signed app with strict deep signature checks. On a fresh profile Shift-Down and Command-click both selected the task and note. The count included both and conversion was disabled. Escape returned focus to Priority. Cancel cleared the pair. The independent reader found zero changes. On reselection, arrows and Return applied Medium to the task alone. Both rows stayed selected. Clicking the flag row reopened the picker on Medium. Escape and Task → Set No Priority left focus on Priority. The reader verified one revision after Medium and two after reset. Detail showed None after relaunch. Signed out, quit and verified all seven full records again.
- A second signed profile applied Medium from the task’s context menu and None from the selected note’s menu. The pair remained selected and focus stayed on the note. The independent reader found only the two expected task revisions, with all seven records intact.
- The iPhone simulator app and both test bundles built. On iPhone 17 with iOS 27, 310 sync tests including live replay, 211 contracts and eight navigation tests passed. The [drawer](phone-navigation.md) still reported missing activation points. Tested shared sources `b931394d0a525128df556ff5c96f8031c6c8ad02` and sync tests `b35bae029fec02aff4c398d4c834ee12261df085`.
- Full Mac run passed 1,412 XCTest cases and 49 Swift Testing cases. The only skipped case, authenticated proxy restart, passed separately with one replay. All 44 independent readbacks passed. Repeated the hosted priority run with a separate fixture and checked its seven records and two revisions.

## Findings

- A late refresh error could hide the newer selection warning. Held the failed refresh until after the stale operation. Reproduced the overwrite, then verified the warning survives with the [revision guard](../../../Sources/Taskovsky/MacAccount.swift#L4070).
- Priority could lose focus after committing from the popover. Restored focus when the operation finishes and verified on the signed build. An early arrow during presentation did not move selection. Recheck rapid input during the transition. A name-only test lookup started a second local build. Closed it without editing and used the absolute QA bundle path.
- An earlier full run saw zero replies where one was required during nested tag replay. The [test](../../../Tests/TaskovskyMacTests/MacAccountTests.swift#L8628) now waits for the pending offline refresh before connecting and dropping a response. Kept both the reply count and exact request assertions.
- Adjacent selected rows in the Mac renders had separately rounded corners. The observed TickTick highlight was continuous. The wide Mac panel still lacks Date, destination and the disabled Merge cell. Compare again after those controls and the selection background are in place.
- No matched pairs, approved exceptions, Windows run or gate credit. Review the mixed flag with the owner if TickTick continues to expose priority only in the Task menu. Check the long-scroll anchor, wide and compact placement, reduced motion, customized shortcuts and disabled Merge alongside the remaining [batch actions](../groups/TASK3.md#task3-01).

## Range selection

2027-01-02 · Follow-up to `1520f65` on the same Mac and service. Tested Sources `a4b9365590b604540dd3952124066a8499ad2405` and Tests `cc8fa655148add04de34be9982cd61754852ff09`. No shared or phone changes. The [plan](../evidence/TASK3-01.json) adds long-scroll states. The previous [TickTick observation](../design/shared.md#mixed-selection-and-priority) covers the adjacent pair only.

- [Range boundaries](../../../Tests/TaskovskyMacTests/BatchPriorityTests.swift) passed with an intervening heading, unselected task and shared row with the same ID. [Completed pages](../../../Tests/TaskovskyMacTests/MacAccountTests.swift#L1872) kept all 55 keys and the original anchor offscreen, narrowed the range back to two, cleared it and loaded the final page with Space. All 61 offline records kept their versions and payloads.
- At 1440 pt light and 581 pt dark the task and note had one continuous highlight. At 400 pt Russian dark the selected completed task had a separate highlight. In the 1024 pt scroll views the same count remained visible above receipts 57 and 03 at opposite ends. The heading and footer stayed outside the highlight. The priority replay reader verified two edits and seven full records.
- Packaged and verified the strict deep signature. On a fresh synthetic profile loaded 55 completions. Shift-Down selected 57 and 56. Scrolled until 57 was outside the visible list. Shift-click on 03 showed 55 selected and focused 03. Scrolled back and Shift-clicked 56. Only 57 and 56 stayed selected. Cancel cleared both highlights with focus on 56. Relaunch showed the first five completions without a selection. An independent reader verified no revisions, unchanged cursor and all 61 records after quitting and again after sign-out.
- Full Mac suite passed 1,413 XCTest and 49 Swift Testing cases. The one skipped proxy case passed separately. All 44 external readbacks passed. The synthetic comparison detected a 180-pixel shift in 6,000 pixels and passed the color boundary check.

No live TickTick session for this follow-up. No matched pairs, Windows run or new gate credit. Retry the reference scroll when a long, recoverable completed range is available. Date, destination and Merge remain open.
