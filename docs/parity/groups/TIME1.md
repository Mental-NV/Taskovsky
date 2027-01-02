# TIME1 · Date/time and reminders

P0 · Phase 2 · Fixture Calendar and scheduling · [Tracker](../tracker.md#time1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/TIME1.md)

Stage edits in the owner’s calendar and zone. Bind reminder delivery to the committed projection. Connect the existing planner to real Mac delivery and local receipts. A popup dismissal cannot fabricate a cleared date.

**Windows and Core** · [TaskDatePicker.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDatePicker.xaml) · [TaskDatePicker.Options.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDatePicker.Options.cs) · [ScheduleDatePicker.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ScheduleDatePicker.xaml) · [ScheduleAdjustmentDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ScheduleAdjustmentDialog.xaml) · [ReminderDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ReminderDialog.xaml) · [ZonePickerDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ZonePickerDialog.xaml) · [DesktopReminders.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/DesktopReminders.cs) · [ReminderOccurrence.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/ReminderOccurrence.cs)

**Account path** · [AccountTaskDate.swift](../../../Sources/Taskovsky/AccountTaskDate.swift) · [AccountTaskZone.swift](../../../Sources/Taskovsky/AccountTaskZone.swift) · [AccountTaskReminder.swift](../../../Sources/Taskovsky/AccountTaskReminder.swift) · [AccountTaskAdjustment.swift](../../../Sources/Taskovsky/AccountTaskAdjustment.swift) · [PersonalTaskDate.swift](../../../Sources/TaskovskySync/PersonalTaskDate.swift) · [PersonalTaskAdjustment.swift](../../../Sources/TaskovskySync/PersonalTaskAdjustment.swift) · [PersonalTaskReminder.swift](../../../Sources/TaskovskySync/PersonalTaskReminder.swift)

**Other Apple references** · [ScheduleEditor.swift](../../../Sources/Taskovsky/ScheduleEditor.swift) · [ScheduleTimeActivation.swift](../../../Sources/Taskovsky/ScheduleTimeActivation.swift) · [MacReminderCoordinator.swift](../../../Sources/TaskovskyCore/MacReminderCoordinator.swift) · [ScheduleDraft.swift](../../../Sources/TaskovskyDomain/ScheduleDraft.swift) · [LocalReminderPlan.swift](../../../Sources/TaskovskyDomain/LocalReminderPlan.swift)

## Acceptance on Mac

[Acceptance rules](../verification.md#five-gates-per-mac-workflow) · [Dates and reminders](../../spec/scheduling.md) · [Tests](../../spec/testing/dates.md) · [Design](../design/scheduling.md)

<a id="time1-01"></a>

### TIME1-01 · Stage, clear or cancel a task date from its anchored popup

Open the anchored date popup near a display edge. Navigate across New Year, Tab both ways, Escape and verify focus and original value. Apply Tomorrow and Clear separately.

The [connected trial](../history/README.md#connected-ticktick-pilot) found differences in shortcut labels, selected-day shape and the action row. Use the [English and Russian measurement plan](../evidence/TIME1-01.json) and [design notes](../design/scheduling.md#date-cancellation) for the next capture. Verify the actual Mac focus target and preserve Escape even if the reference has no visible Cancel button. Complete the year-end case and remaining configurations separately.

| Pinned handler | Active account route and effect |
| --- | --- |
| [OnDetailDate and EditReadingDate](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Reading.cs#L453-L499) | [DetailDate](../../../Sources/Taskovsky/AccountTaskDate.swift) → [chooseTaskDate](../../../Sources/Taskovsky/MacAccount.swift). Open the current editable personal task and isolate the draft. |
| [Pick, QuickDate](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDatePicker.xaml.cs#L277-L288), [Clear, Tab and Escape](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDatePicker.xaml.cs#L355-L405) | [AccountTaskDatePanel](../../../Sources/Taskovsky/AccountTaskDate.swift) → select the day without saving. Restore focus on Escape. Tomorrow applies immediately. OK applies the selected day. Clear removes the schedule and reminders. |
| [SaveReadingEdit](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Reading.cs#L476-L483) and [schedule validation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L126) | [saveTaskDate](../../../Sources/Taskovsky/MacAccount.swift) → [PersonalTaskChange](../../../Sources/TaskovskySync/PersonalTaskChange.swift). Check selection, session, generation and edit permission before queuing. Reject stale data and preserve unrelated fields. |

The [pilot scope](../history/visual-qa.md#date-pilot-scope) covers three states. Keep the remaining workflow checks open. Verify pointer and keyboard routes separately.

Windows · `task-date` · `task-date-year-end-100`

<a id="time1-02"></a>

### TIME1-02 · Save a time and duration across a civil-day boundary

Set a floating interval across midnight. Change to timed, all-day and back, including a default duration. Compare inclusive endpoints in detail and Calendar after restart.

Windows · `schedule-cross-midnight` · `schedule-cross-midnight-100`

<a id="time1-03"></a>

### TIME1-03 · Advance or delay a task and change its time zone

Advance and delay across a DST transition. Search and select another zone. Reopen to compare both wall times, offsets and resulting instants, including the end day.

Windows · `batch-zoned-shift-workspace` · `batch-zoned-shift-workspace-100`

[Batch implementation](TASK3.md#task3-01) · [Controls](../design/shared.md#advance-or-delay) · [Plan](../evidence/TIME1-03.json) · [Tests](../../spec/testing/dates.md#advance-or-delay-a-selection)

Keep [individual zone selection](../../../Sources/Taskovsky/AccountTaskZone.swift) separate from the shared zone label. The [zoned pair](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L15880-L15953) needs both launch routes, Cancel, focus return, a shared zone label and exact Undo. The [mixed-zone test](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L15954-L15989) selects through the end and counts three dated rows among four. Reject a delay past year 9999, then verify the advance in each saved zone and preserve the undated row.

<a id="time1-04"></a>

### TIME1-04 · Set, snooze or skip an individual reminder

Use timed and all-day custom offsets. Snooze one reminder and skip another, restart and change anchors. Verify one delivery per eligible key and silence after clear, completion or deletion.

<details><summary>4 Windows case keys</summary>

`schedule-custom-all-day-reminder` · `schedule-custom-timed-reminder` · `schedule-custom-timed-reminder-100` · `schedule-custom-all-day-reminder-100`

</details>
