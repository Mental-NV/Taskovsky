# Inline styles in task and note descriptions

2027-01-02 · [NOTE2-06](../groups/NOTE2.md#note2-06) · [Recipe](../../spec/testing/lists.md#toggle-inline-styles) · [Plan](../evidence/NOTE2-06.json)

macOS 27.0.1 arm64, Swift 6.4.4, Xcode 27.3, Node 26.14.0 and .NET 10.0.404. Unchanged [TaskovskyNet pin](../README.md#pinned-inputs). [Connected reference](../design/writing.md#inline-styles) on 8.2.20 (922). Verified one private note in recoverable Trash. Empty Inbox and initial disclosures verified after relaunch. No saved TickTick frames.

| Directory | Tested Git tree |
| --- | --- |
| Sources | `3d1bca6d3adad7de1baf98ddd28b5ac3d5c37c8f` |
| Tests | `26f2e6565e972efc5ad97dbea1d25a53ed5b81a6` |
| scripts | `cd8b1bb78cb29d055dbe9a6de8feaf76af648762` |

## Checks

- [Shared tests](../../../Tests/TaskovskySyncTests/MarkdownFormatTests.swift) exercised six commands, empty selections, composed letters, surrogate pairs, CRLF, nested styles, literal code and protected syntax. [Link tests](../../../Tests/TaskovskySyncTests/MarkdownLinkTests.swift) covered inert addresses in code and a readable label.
- [Hosted editor](../../../Tests/TaskovskyMacTests/AccountInlineWritingTests.swift) passed all six toggles with Undo, Redo and removal, stale and read-only refusals, next letter, Escape, a slash replacement, local save and Undo after save. Verified offline restart, lost success reply, identical retry and fresh download. [Independent reader](../../../scripts/check-parity-notes.mjs) confirmed one revision and eight complete records.
- Reviewed monospaced code and selected highlight at 1140 pt English light. The inactive line and compact toolbar fit at 400 and 581 pt Russian dark. Hosted selection was gray in the non-key test window. The six hosted frames were byte-identical after the accessibility change.
- Verified the signed Mac package with strict deep signature checks. Selected all on Range highlight and confirmed the protected note remained read-only. Combined toolbar clicks and keyboard shortcuts on Salinity log, including Undo, Redo, removal and Escape from Shift-F10. The highlight survived restart. Readback matched exactly 13 revisions across eight records before restart and after sign-out.
- The pinned archive passed six contract checks and 34 service tests. Verified the Swift codec harness on Mac and iOS 27 with 30 codec and 74 semantic vectors. The comparator self-test detected 180 of 6,000 changed pixels.
- Full Mac rerun passed 1,398 XCTest cases and 49 Swift Testing cases. The skipped proxy restart case passed separately. All 41 independent readbacks and 30 Python tests passed.

## Findings

- Redo initially collapsed the range at offset 19. Pressing Bold again inserted another four stars. Register both selections around the source edit so the last callback restores the correct selection in either direction.
- A fixed strip crowded the right edge at 400 pt. Fit the buttons to the available width and put excess styles in More. AppKit painted the inactive highlight past the text, then one marker pair too far right even when the glyph origin was correct. Invalidate layout and display when hiding syntax and check both ends of the painted range visually.
- The checklist symbol announced a selected button even on plain text. Hide the symbol from accessibility and expose the command with an explicit label. In the rebuilt app only Highlight reported selection on the saved highlight. The plain note announced no selected command.
- A first full run timed out during [recurrence sign-in](../../../Tests/TaskovskyMacTests/MacAccountTests.swift#L3056) with two failed assertions. The same test passed separately in 2.165 s. Independent readback verified four groups and eight complete records. The full rerun on a fresh fixture passed this case in 1.708 s with the original timeout.

## iPhone checks

The same shared tree `5ff35858796be0477b9402139b9ca69a8848210a` compiled for iPhone with both test bundles. iOS 27 passed 211 contracts and 13 rich-description navigation tests. The focused run preceded the Mac glyph and accessibility corrections. The iOS sync suite passed 300 tests including live replay. The [earlier navigation issues](writing-views.md#iphone-diagnostics) require separate checks, including the highlight selection handle. The iOS 26.5 full scheme used an [earlier tree](spelling.md). It passed all four duration endpoint cases, schedule tabs, duration moves, archive, parent tag, reminder presets and highlight before this checkpoint. The scheme was still in progress.

On the same iPhone 17 simulator model with iOS 27 and no region override, the [time wheel](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L9531) accepted 15 starting at 13. End then failed at y −64.3 pt. Cancel failed at y −107 pt in the [endpoint edit](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L9469). The four [reminder dates](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L9745-L9749) showed the expected days and times with the day first. Month-first string assertions failed. The earlier US English run exposed a separate 12-hour wheel and AM label assumption. Recheck both clock formats and require all [duration popup](../../../Sources/TaskovskyMobile/PhoneScheduleSheet.swift#L166-L169) controls within the display before testing staged changes, cancellation and commit.

## Still open

Verify the single-line reference selection, compact overflow and alternate menus. Recheck composition, reduced motion, VoiceOver, both Windows directions and paired visual states. The plan has 247 direct and 313 blocked configurations. No native exemptions, paired measurements or gate credit.
