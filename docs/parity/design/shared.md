# Shared controls

[Design index](README.md) · [Reference sessions](../ticktick-qa.md) · [Measurement rules](../verification.md#measurement-rules)

## Shared controls

The [live trial](../history/README.md#connected-ticktick-pilot) used TickTick 8.2.20 (922) in English. The [prepared Inbox](../history/README.md#connected-inbox-readiness) showed that collapsing navigation hides the sidebar while the profile rail remains. Check newly expanded sections after relaunch. These observations supply no qualified frame measurements.

| Control and Mac owner | Observed in TickTick | Next check |
| --- | --- | --- |
| Navigation · [AccountSidebar](../../../Sources/Taskovsky/AccountListViews.swift) and [shell](../../../Sources/Taskovsky/AccountShell.swift) | A rail and a separate sidebar outline. Inbox has a count. Lists and tags expand. A crown appears by the profile. | Omit the crown and its focus target. Measure rail, outline spacing, section disclosure, separator drag limits and compact behavior under [NAV1](../groups/NAV1.md). |
| Task row · [AccountPanel](../../../Sources/Taskovsky/AccountPanel.swift) | Inbox has an Add task field and rows containing a button and title field. | Measure row height, title baseline, completion target, indentation, selection and keyboard navigation with synthetic rows. Verify task identity after reordering. |
| Detail header · [AccountPanel](../../../Sources/Taskovsky/AccountPanel.swift) | Selecting a task permits opening Due Date from detail. The same task remained selected after Escape. | Check anchor bounds, text truncation, compact overlay, focus return and the next Space or Tab. |
| Date popover · [AccountTaskDatePanel](../../../Sources/Taskovsky/AccountTaskDate.swift) | Date and Duration above four icon shortcuts, six calendar weeks, circular day selection, Time, Reminder, Repeat, then Clear and OK. | Measure placement, icon targets, selected day, footer spacing and dismissal. Check both display edges, year change, localized names and keyboard access. |

## Task and note conversion

2027-01-01 · [NOTE1-02](../groups/NOTE1.md#note1-02) · On fresh undated tasks in the [folded Inbox](../history/inbox-repeat.md), TickTick 8.2.20 (922) placed Convert to Note just after Open as Sticky Note, before Print in the detail footer’s More menu and before Delete on right-click. Escape dismissed the menu. Command-clicking the second row showed a count at upper left and Cancel at upper right, with properties above a two-column grid. A blue conversion icon appeared above the label to the right of Duplicate. Cancel cleared selection and both tasks remained. No conversion submitted in these observations. Check closed tasks, conversion, feedback, reverse action and mixed eligibility separately.

On Mac use the footer More menu and place conversion before Delete in row and card menus. In [multi-selection](../../../Sources/Taskovsky/AccountTaskTags.swift), show the count and Cancel above Tags and a blue conversion button. Use just the icons with accessible labels and help in the narrow toolbar. Offer [Undo](../../../Sources/Taskovsky/AccountCompletion.swift) for eight seconds. Keep eligibility and recovery under [TaskovskyNet rules](../groups/NOTE1.md#note1-02). No sticky note, paid cue or placeholder for an unsupported command. Check [unobserved states](../evidence/NOTE1-02.json) before direct comparison.

## Mixed selection and priority

2027-01-02 · [TASK3-01](../groups/TASK3.md#task3-01) · TickTick 8.2.20 (922), English light, folded Inbox. Command-click added a note to the selected task. Both 40 pt rows shared a continuous highlight. The count’s blue number and Cancel sat above a pale group with Due Date, Inbox and Tags. Merge and Convert to Note were dim in the two-column grid. The panel and right-click menu omitted Priority. The Task menu offered Set No, Low, Medium and High Priority. Medium turned the task checkbox orange. The note glyph and selection stayed in place. None restored gray. Cancel cleared both highlights.

Round just the outside corners of each selected range in the [Mac list](../../../Sources/Taskovsky/AccountListViews.swift#L542). Stop at a heading, draft or unselected row. Preserve each row’s focus and hit target. Keep the selection anchor when a row scrolls out of the viewport.

Use the [Task menu and flag](../../../Sources/Taskovsky/AccountBatchPriority.swift). TaskovskyNet also requires the panel button and selected-row menu. Reuse the detail flag’s red, orange, blue and hollow choices and keyboard navigation. Keep the count independent of writable IDs. At narrow widths keep the labeled flag accessible beside Tags in the selection bar. Keep [mixed picker placement](../evidence/TASK3-01.json) open for review. Omit crowns, paid cues and unrelated commands.

## Dates on a mixed selection

[TASK3-01](../groups/TASK3.md#task3-01) · The [observed selection](#mixed-selection-and-priority) put Due Date first. The single-item popover above supplies the six-week grid, circular day selection, icon shortcuts, Clear and OK. The interactive mixed picker still needs direct observation. Retry with the private task and note in the [plan](../evidence/TASK3-01.json) when native input is available. Check positioning, dismissal, initial day on reopen, focus and whether both highlights persist after clearing.

**Provisional Mac controls** · Anchor the [picker](../../../Sources/Taskovsky/AccountBatchDate.swift) to the pale group’s calendar row or its compact icon. Show a shared start in blue when all eligible schedules agree. Open on today. Use the account’s first weekday, and allow room for an additional calendar line. Use labeled icons for Today, Tomorrow and Next Week (+7 days), plus an explicit Cancel. Omit time editing, repeat, unsupported shortcuts and paid cues here. Escape returns to the calendar button. Keep Task and context menus accessible separately. None of these adaptations grants a visual exception.

## Advance or delay

[TIME1-03](../groups/TIME1.md#time1-03) · [TASK3-01](../groups/TASK3.md#task3-01) · [Provisional plan](../evidence/TIME1-03.json)

Keep the [observed mixed panel](#mixed-selection-and-priority) as the starting point. The dedicated shift command, editor and Undo have no verified TickTick counterpart yet. Retry after native input returns. Inspect the task pair and a group with a note, check Due Date, discover available units and test cancellation. Use private, recoverable records. Keep extreme dates on the disposable service. Escalate any control still missing under the [review procedure](../ticktick-qa.md#resolve-an-unavailable-state).

Anchor the [Mac shift editor](../../../Sources/Taskovsky/AccountBatchShift.swift) at Due Date or its own arrow button. Use segmented direction and the same preset, amount and unit controls as task detail. Show a shared zone only when every dated item uses the same instant zone. Use one endpoint preview or a count of dated rows. When space runs out, keep the count and Cancel above the compact actions. Keep Undo near the selected rows. Omit paid cues. These choices are provisional.

## Notes in a personal list

2027-01-01 · [NOTE1-01](../groups/NOTE1.md#note1-01) · TickTick 8.2.20 (922) opened to an empty private Inbox. File offered Add Task, Search and Sync. Focusing Add task revealed a blue border with a plus on the left, a calendar and chevron on the right. The empty Inbox menus, sidebar header and composer did not establish how to create and safely remove a private note list. No item submitted. Verified original Inbox, section expansion and order, then quit.

Reuse the single-line composer. Label it for the effective type and keep date access. Use the selected list name in detail for a direct move or section picker. Keep a note glyph in List and Board and omit task-only commands. This is a provisional Mac adaptation. No paid UI or inferred TickTick-only action. Keep [note states](../evidence/NOTE1-01.json) blocked until private note and mixed destinations with recoverable cleanup are available for direct comparison. Escalate persistent gaps to the project owner.
