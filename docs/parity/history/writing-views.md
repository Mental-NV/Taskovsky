# Writing in immersive and separate views

2027-01-02 · [NOTE2-05](../groups/NOTE2.md#note2-05) · [Window tests](../../spec/testing/lists.md#write-in-immersive-and-separate-views) · [Plan](../evidence/NOTE2-05.json)

macOS 27.0.1 arm64, Swift 6.4.4, Xcode 27.3, Node 26.14.0 and .NET 10.0.404. Unchanged [pinned service](../README.md#pinned-inputs). [Connected trial](../design/writing.md#writing-views) on 8.2.20 (922) with one marked private task converted to a note. Verified recoverable Trash, empty Inbox and sidebar disclosures on relaunch. No saved reference images.

| Directory | Tested Git tree |
| --- | --- |
| Sources | `ae238f545bfd69c364ff308179091a5080e7f474` |
| Tests | `907a56a8018e9b7458670d435e5b280bb80638ca` |
| scripts | `a9f5b88d17e6886badd0be0238ec291106271497` |

## Checks

- [Hosted regression](../../../Tests/TaskovskyMacTests/AccountWritingViewTests.swift) passed. Checked source selection, Undo and Redo, resize, Escape, window reuse, invalid title on open, close and quit, cancellation, separate drafts, profile placement and Board ownership. A concurrent losing edit survived in Parked drafts. Confirmed offline relaunch, a dropped reply, retry and a fresh download. [Independent readback](../../../scripts/check-parity-notes.mjs) verified three revisions and ten complete records.
- Reviewed seven Mac frames. English light covered the selection, narrow return, error, detached edit and saved note. Russian dark covered the final checked line in both modes at 400 × 400. All seven PNGs were identical after the accessibility correction.
- Verified the packaged app with strict deep signature checks. The selection survived entry into immersive writing and the accessibility tree excluded background rows. Escape returned focus to the body. Shift-F10 exposed the separate editor on both More and the row. ⌘W refused a blank title. Cancel restored it. A valid close saved the appended line. Checked Board return and protected text. Both edited notes reopened up to date after quitting. Independent readback matched before relaunch and after sign-out.
- Full Mac suite passed 1,394 XCTest cases and 49 Swift Testing cases. The skipped proxy restart test passed separately. All 40 independent fixture checks passed. The [plan](../evidence/NOTE2-05.json) has 184 direct and 390 blocked configurations. No paired measurements.

## Findings

- The first compact test addressed an old editor after resizing hid detail. Reopen the row and assert the owning window first. The independent reader initially expected a single Logbook revision. The source save before opening produced an additional required revision.
- The final checkbox cleared the toolbar in immersive mode but disappeared below the compact viewport on return. Bound editor height to the visible area and verify the insertion rectangle on entry and exit. AppKit removed 32 pt of caption height and disabled the standard close control on the Board sheet. Size its content and route ⌘W through draft validation.
- Moving the overlay above the rail shifted the checklist drag coordinates. The [400 pt grip check](../../../Tests/TaskovskyMacTests/MacAccountTests.swift#L582-L603) reported an exposed edge of 64 pt instead of 40. Restore the list-relative origin. Keep the main detail available after closing a Board sheet for the remaining task actions.
- On the first signed trial, disabled task rows remained in the accessibility tree while the page was open. Removed the background list and kept the editor mounted. The first full run also missed the [range clock field](../../../Tests/TaskovskyMacTests/MacAccountTests.swift#L7945). It passed separately. If it recurs, capture the active responder at each clock transition.

## iPhone diagnostics

No shared or mobile change. The earlier [link](task-links.md) test tree `9b8c8f463e73b4082b217a4a1a8c9ba477de03b6` completed 211 iOS 27 contracts. Twelve of 29 navigation cases failed with 18 assertions. With the [spelling](spelling.md) mobile sources and explicit US English, three of 13 passed including capture, clipboard and skip. Ten failed with 14 assertions. Duration controls were missing or above the viewport. The [wheel](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L9531) expected 15 with only 1–12 offered. [Reminder labels](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L9745-L9749) included AM. Archive, tag parent and highlight failures remain. Recheck the drawer separately. The full iOS 26.5 run was still in progress at this checkpoint. The drawer and first duration case passed there.

## Still open

- TickTick exposed a sticky command. A corresponding detached editor remains unresolved. Require the equivalent control or a documented design review before native classification. The checked suffix and Escape differ in the observed reference. Recheck alternate routes, composition, VoiceOver, reduced motion, Windows interoperability and matched captures. No gate credit.
