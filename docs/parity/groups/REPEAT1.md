# REPEAT1 · Recurring tasks

P0 · Phase 2 · Fixture Calendar and scheduling · [Tracker](../tracker.md#repeat1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/REPEAT1.md)

Replace local successor creation for account data with the server series model. Distinguish generated heads, linked physical tasks and resolved history. Never promote a projected future date into an ordinary task by repainting.

**Windows and Core** · [RepeatDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/RepeatDialog.xaml) · [Shell.QuickAdd.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.QuickAdd.cs) · [TaskDetail.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.xaml.cs) · [Replica.Series.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Series.cs) · [RecurringSeries.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/RecurringSeries.cs) · [RecurringSeries.Projections.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/RecurringSeries.Projections.cs) · [ReminderSchedule.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/ReminderSchedule.cs)

**Account path** · [AccountRepeat.swift](../../../Sources/Taskovsky/AccountRepeat.swift) · [AccountRepeatEnding.swift](../../../Sources/Taskovsky/AccountRepeatEnding.swift) · [PersonalTaskRepeat.swift](../../../Sources/TaskovskySync/PersonalTaskRepeat.swift)

**Other Apple references** · [QuickEntry.swift](../../../Sources/Taskovsky/QuickEntry.swift) · [ScheduleEditor.swift](../../../Sources/Taskovsky/ScheduleEditor.swift) · [CustomRecurrence.swift](../../../Sources/TaskovskyDomain/CustomRecurrence.swift) · [TaskLifecycle.swift](../../../Sources/TaskovskyDomain/TaskLifecycle.swift) · [TaskCalendarProjection.swift](../../../Sources/TaskovskyDomain/TaskCalendarProjection.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="repeat1-01"></a>

### REPEAT1-01 · Create a daily or weekly series in Quick Add and advance it once

Capture a daily interval with count and a weekly rule without end. Complete offline, drop the reply and restart. Compare exactly one history item, next nominal date and remaining count.

Windows · `quick-repeat-count` · `quick-repeat-count-100`

<a id="repeat1-02"></a>

### REPEAT1-02 · Attach a repeat rule to an existing task

Attach a two-date rule to a task with a child, link, comment and attachment. Advance through the final occurrence. Verify the original task ID, surviving associations and terminal status.

Windows · `existing-task-repeat` · `existing-task-repeat-100`

<a id="repeat1-03"></a>

### REPEAT1-03 · Preview future occurrences while only the current alarm fires

Show and hide future dates. Open a preview, advance the current head across DST and recheck. The current alarm alone is armed and the preview creates no stored task.

Windows · `calendar-future-detail` · `calendar-future-detail-100`
