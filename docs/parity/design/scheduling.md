# Date picker and task repeats

[Design index](README.md) · [Reference sessions](../ticktick-qa.md) · [Measurement rules](../verification.md#measurement-rules)

## Date cancellation

**Inbox geometry** · [TIME1-01](../groups/TIME1.md#time1-01), `task-date`, [existing direct plan](../evidence/TIME1-01.json). The two English 1440 × 900 reference starts show the folded Inbox field from y = 58 to 96 and the neutral selected row from 104 to 144. The detail completion control sits around y = 32 beside Due Date. The first row’s rounded square spans x = 95–109 and the title begins near x = 117. Keep the drag grip accessible in the left gutter and reserve a disclosure column for branches. Use a circular day selection when the cell has one line. Preserve the wider two-line cell for the secondary calendar. Use the available full-height list area while keeping traffic lights, alarms, resize handles and task commands usable. Retain the labeled date action, keyboard access and pinned cancellation effect. No Premium targets.

For Mac diagnostics use fresh Birch and Cedar in Inbox and no date. Check the quick entry field, row, detail header and picker anchor together in a titled window, through resize and after staging March 3 and pressing Escape. Preserve the selected ID, other task, cursor and empty queue. Check the next key, invalid or stale targets and restart separately. Keep these checks separate from fresh direct pairs. The [open reference picker](../history/date-pilot.md#diagnostics) still requires opaque acquisition.

For [TIME1-01](../groups/TIME1.md#time1-01), the hosted Mac panel had labeled shortcuts, wider day selection and an additional Cancel button. These are differences to review. Preserve accessible shortcut names if labels become icons. Decide the visible Cancel affordance separately from the ability to cancel. Check the [capture editor](../../../Sources/Taskovsky/AccountCaptureDate.swift) separately because its draft owner and save path differ.

The [pinned Windows handler](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDatePicker.xaml.cs#L376-L383) closes the popup and restores anchor focus. Keep [MacAccount.cancelTaskDate](../../../Sources/Taskovsky/MacAccount.swift) returning to DetailDate. In [two packaged runs](../history/date-pilot.md) Tab reached DetailChecklist and Space on the restored anchor reopened January. The revised [Mac date grid](../../../Sources/Taskovsky/AccountTaskDate.swift) reported the actual keyboard date in [two fresh trials](../history/inbox-repeat.md#interaction-and-recovery).

TickTick 8.2.20 (922) exposed a table in the picker. After Escape the first run reported the selected row and the next Tab exposed title selection. The second reported the window and Tab reached a table. Both [repeat runs](../history/inbox-repeat.md) reached the rail table on Tab. Treat the distinct Mac return to the date button as a deliberate adaptation to the pinned command. Use the reference's higher Due Date placement and compact grid as comparison targets. Retain the cancellation effect and accessible commands.

## Task series and Skip

**2027-01-01 · [REPEAT2-01](../groups/REPEAT2.md#repeat2-01)** · TickTick 8.2.20 (922), English. A single marked private Inbox task exposed Due Date between the completion control and priority flag. The dialog had Date and Duration tabs, four shortcuts, a month grid, Time, Reminder and Repeat with a disclosure arrow, then Clear and OK. The Task menu included Set Date. In the detail date table, Down traversed the rows to Repeat. Return dismissed the date panel. Activating the Repeat text and pressing Escape left the date dialog open. The next Escape returned to the selected task. The pointer probe assigned February 1 to the marked row.

**Mac adaptation** · Keep the date editor’s Repeat row. Use a compact sheet for monthly workday, interval and ending controls. The current series date opens a Mac menu with Skip. Put the future action beside the ordinal in the Calendar popover. The current and future actions call the same series command. Keep the title and body read-only on the preview. Observe both dismissal paths independently. Omit all subscription cues.

**Project owner review open** · Nested monthly choices and an equivalent Skip control were not exposed through accessibility. Recheck the interactive picker, the row menu and keyboard with equivalent private series on this build. Verify locale, content geometry, text wrapping, focus return, both appearances and reduced motion. The private dialog view included the surrounding window, so do not assume a dialog-only frame. No reference frames retained, no measurements or native exceptions. Revisit the [blocked configurations](../evidence/REPEAT2-01.json) under the [escalation procedure](../ticktick-qa.md#resolve-an-unavailable-state).

## Task repeat dates and positions

**2027-01-01 · [REPEAT2-01](../groups/REPEAT2.md#repeat2-01)** · TickTick 8.2.20 (922), English, connected. The due-date table exposed Time, Reminder and Repeat. Down reached the Repeat row. Its image, Right, Space and a row click did not expose identifiable month choices in the accessibility tree. Escape returned to the same marked task. Checked the row context menu separately.

**Provisional Mac controls** · [AccountPatternPicker](../../../Sources/Taskovsky/AccountPatternPicker.swift) stays in the repeat sheet with the ending below the choices. Reuse the start day, account weekday order and independent month navigation for additional dates. Use the existing date grid’s arrow and page keys with Space to toggle. Keep the start distinct from additional occurrences. Empty choices display an inline error. Use explicit Last and signed weekday positions. Changing to Yearly switches an unavailable workday choice to By date. Keep the monthly workday action and all available variants free of Premium cues.

**Project owner review open** · Compare the actual nested picker in both languages, selected and disabled dates, repeated controls, keyboard, scrolling, reduced motion and focus return on equivalent private series when interactive access permits. The [plan](../evidence/REPEAT2-01.json) remains blocked pending that review and lossless capture. Follow [unavailable-state escalation](../ticktick-qa.md#resolve-an-unavailable-state).

## Task repeat anchors

**2027-01-01 · [REPEAT2-02](../groups/REPEAT2.md#repeat2-02)** · TickTick 8.2.20 (922), English, connected. Task → Set Date did not expose a separate dialog in this attempt. The task detail header did. In Duration, the Start and End times were one hour apart. All Day preceded On time and Repeat. Down reached the Repeat row. Clicking Repeat and using Space and Right yielded no identifiable nested anchor choices. Escape returned to the selected task.

**Provisional controls** · Keep Repeat below the reminder row. Use a compact picker for the scheduled or completion date, account-ordered weekday buttons and a separate ending action below Repeat. Show “after completion” in the date row and keep the summary’s occurrence number. The two fixed weekday sets use a disabled scheduled anchor. Hide inapplicable choices. No subscription cues.

**Project owner review open** · Check anchor labels, nested ending calendar, keyboard return, disabled states, spacing, focus and motion in both languages on comparable records. The [plan](../evidence/REPEAT2-02.json) stays blocked under the [unavailable-state procedure](../ticktick-qa.md#resolve-an-unavailable-state) until the controls can be inspected and lossless matched capture works.

## Task occurrence scope

**2027-01-01 · [REPEAT2-03](../groups/REPEAT2.md#repeat2-03)** · TickTick 8.2.20 (922), English, normal sync. A private Inbox task retained the daily expression in its title. The Task menu exposed Set Date, Clear Date and shortcuts including Set Tomorrow. Set Tomorrow produced a date beside the task. This did not establish that a rule had been created. The date label opened a dialog with Time, Reminder and Repeat in order. Pointer, Space and Right did not expose nested choices. Down selected the Repeat row and Return closed the dialog with the task title focused and the date unchanged. No verified scope prompt.

**Provisional Mac adaptation** · Use the visible date and the Calendar preview to reach occurrence edits. Keep scope choices together, describe a changed start with the old and new local dates and return focus to the invoking action on Cancel. Use only choices available under the TaskovskyNet rule. Omit subscription cues.

**Project owner review open** · [Both setups](../evidence/REPEAT2-03.json) need a confirmed private repeating fixture, interactive scope choices, focus and geometry checks, and lossless matched capture. Revisit with the project owner under the [unavailable-state procedure](../ticktick-qa.md#resolve-an-unavailable-state).
