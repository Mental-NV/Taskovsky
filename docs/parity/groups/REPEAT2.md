# REPEAT2 · Full repeat editor

P1 · Phase 3 · Fixture Calendar and scheduling · [Tracker](../tracker.md#repeat2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/REPEAT2.md)

Use the shared civil evaluator for task rules and a separate owned-event exception model. Scope choices precede writes. Preserve the current ordinal and distinguish omitted and explicit null rule.

**Windows and Core** · [RepeatDialog.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/RepeatDialog.xaml.cs) · [OccurrenceScopeDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/OccurrenceScopeDialog.xaml) · [RecurringSeries.Pattern.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/RecurringSeries.Pattern.cs) · [RecurringSeries.Edits.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/RecurringSeries.Edits.cs) · [CalendarRecurrence.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/CalendarRecurrence.cs) · [OwnedEvents.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/OwnedEvents.cs)

**Account integration points** · [AccountRepeatEnding.swift](../../../Sources/Taskovsky/AccountRepeatEnding.swift) · [AccountEventEditor.swift](../../../Sources/Taskovsky/AccountEventEditor.swift) · [PersonalTaskRepeat.swift](../../../Sources/TaskovskySync/PersonalTaskRepeat.swift) · [PersonalCalendarEvent.swift](../../../Sources/TaskovskySync/PersonalCalendarEvent.swift)

Check the scope of the existing basic task series and single-event editors before adding advanced series changes.

**Other Apple references** · [CustomRecurrenceEditor.swift](../../../Sources/Taskovsky/CustomRecurrenceEditor.swift) · [ScheduleEditor.swift](../../../Sources/Taskovsky/ScheduleEditor.swift) · [CustomRecurrence.swift](../../../Sources/TaskovskyDomain/CustomRecurrence.swift) · [ScheduleDraft.swift](../../../Sources/TaskovskyDomain/ScheduleDraft.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="repeat2-01"></a>

### REPEAT2-01 · Save a last-workday pattern and skip one occurrence

Use last workday, ordinal weekday, leap day, short month and custom dates. Skip a future index, then current. Compare nominal dates, exclusion removal and zero completed tasks from skips.

Windows · `repeat-last-workday` · `repeat-last-workday-100`

<a id="repeat2-02"></a>

### REPEAT2-02 · Change the repeat anchor and ending

Change scheduled and completion anchors, interval, count, inclusive until and no end. Complete near midnight and in a DST fold. Compare final visible index and time.

Windows · `repeat-completion-until` · `repeat-completion-until-100`

<a id="repeat2-03"></a>

### REPEAT2-03 · Skip, detach or split a task occurrence

Cancel scope, detach this, split future and change all unfinished occurrences on separate fixtures. Retry after reply loss. Keep prior completed and skipped identities stable.

Windows · `repeat-task-occurrence-scope` · `repeat-task-occurrence-scope-100`

<a id="repeat2-04"></a>

### REPEAT2-04 · Edit the scope of an owned recurring Calendar event

For an owned event exercise one, future and series changes, archive, stop and restore where offered. Verify segments, overrides and untouched earlier event indices on the same event.

<details><summary>4 Windows case keys</summary>

`owned-event-after-archive-100` · `owned-event-after-archive-compact-100` · `owned-event-after-archive-125` · `owned-event-after-archive-compact-125`

</details>
