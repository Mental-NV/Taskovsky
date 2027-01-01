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

Use [both setups](../evidence/REPEAT2-01.json). The [Windows desktop case](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L12985-L13069) stages a weekday ordinal first, then saves Monthly by workday with count three. It skips the first generated occurrence, restores on another profile and completes the second. Exercise future Skip first on a separate series. For that path the second occurrence must disappear before advancing the first. Compare the third nominal date and verify zero history from both operations.

| Pinned action | Active Mac owner and effect |
| --- | --- |
| [Quick Repeat](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.QuickAdd.cs#L140-L154), [date picker](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDatePicker.Options.cs#L200-L217), [global capture](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/GlobalCaptureWindow.xaml.cs#L130-L147) and [RepeatDialog.OnApply](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/RepeatDialog.xaml.cs#L272-L365) | [AccountCaptureField](../../../Sources/Taskovsky/AccountCaptureField.swift), [AccountCaptureDate](../../../Sources/Taskovsky/AccountCaptureDate.swift) and [AccountTaskDate](../../../Sources/Taskovsky/AccountTaskDate.swift) open [AccountRepeatPanel](../../../Sources/Taskovsky/AccountRepeat.swift). Keep the rule staged. Cancel the child, cancel the outer date and verify title focus and unchanged series. Preserve the chosen workday when editing the ending. |
| [Quick Add save](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.QuickAdd.cs#L564-L589) and [StartTaskRepeat](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Series.cs#L23-L46) call [RecurringSeries.Create](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/RecurringSeries.cs#L36-L64) | MacAccount.add or save the existing task date through AccountClient → [PersonalSync](../../../Sources/TaskovskySync/PersonalSync.swift). Submit a series put or a linked startTaskRepeat. Use the account week start with [Sunday fallback](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/ReminderSchedule.cs#L43-L44). Keep shared capture, template and file checks with their respective groups. |
| [PatternDates](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/RecurringSeries.Pattern.cs#L77-L122) and [ExpandMonthlyWorkdays](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/CalendarRecurrence.cs#L89-L131) | [PersonalTaskRepeat](../../../Sources/TaskovskySync/PersonalTaskRepeat.swift) calculates the first or last weekday in the anchor month. Use it only if strictly later than the origin. Keep the original interval when stepping across months, with the nominal wall time and inclusive ending. |
| [Date shortcut](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDatePicker.xaml.cs#L102-L109), [summary and permissions](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.xaml.cs#L217-L233), [OnSkipOccurrence](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.xaml.cs#L480-L489) | [AccountPanel](../../../Sources/Taskovsky/AccountPanel.swift) date menu for the current head and [AccountWeekView](../../../Sources/Taskovsky/AccountWeekView.swift) future detail call [MacAccount.skipOccurrence](../../../Sources/Taskovsky/MacAccount.swift). Keep future blocks in Calendar only. Do not offer completion there. Dismiss with Escape without writing. Reject unsaved edits. |
| [Replica.SkipOccurrence](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Series.cs#L64-L78), [Skip and Advance](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/RecurringSeries.cs#L149-L202) and [ResolveOccurrence](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.Series.cs#L21-L69) | [PersonalOccurrenceSkip](../../../Sources/TaskovskySync/PersonalOccurrenceSkip.swift) checks session ownership, generation, full source, date, active list, linked head, index and exclusions. Queue one versioned series request. Keep a future exclusion sorted. Skip through it on advance and remove consumed exclusions. Change the physical task only for a linked current head. Check the [independent reader](../../../scripts/check-parity-repeat.mjs) after replay. |
| [RepeatDialog initial choices](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/RepeatDialog.xaml.cs#L56-L104), [visibility, validation and apply](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/RepeatDialog.xaml.cs#L249-L365) | The Quick Add, date and task routes pass the origin to [AccountRepeatEditor](../../../Sources/Taskovsky/AccountRepeat.swift). [AccountPatternPicker](../../../Sources/Taskovsky/AccountPatternPicker.swift) stages month dates, weekday position and explicit dates. Check empty choices, invalid date moves, cancellation and restored endings. |
| [ValidPattern and RuleText](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/RecurringSeries.Pattern.cs#L17-L73), [IsScheduled and MatchesWeekday](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/CalendarRecurrence.cs#L545-L600) | [PersonalRepeatSelection](../../../Sources/TaskovskySync/PersonalRepeatSelection.swift) checks exclusive shapes and computes ordinal positions, clipped monthly days and exact yearly dates. [AccountCalendar](../../../Sources/TaskovskySync/AccountCalendar.swift) shares the task evaluator. No extra record for a collision or missing date. |
| [Schedule](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/RecurringSeries.cs#L64-L88), [custom dates](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/RecurringSeries.Pattern.cs#L77-L100) and [ResolveOccurrence](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.Series.cs#L21-L69) | [Mac account test](../../../Tests/TaskovskyMacTests/CalendarPatternTests.swift) saves four generated rules and a linked date set. Compare seven skips and one completion, the next visible dates, full linked payload and recovered receipts with [the reader](../../../scripts/check-parity-repeat.mjs). |

See [Mac control observations](../mac-design.md#task-series-and-skip) and [candidate checks](../phase-0.md#workday-repeats-and-skip). See also [calendar choices](../mac-design.md#task-repeat-dates-and-positions) and [pattern verification](../phase-0.md#calendar-patterns). Keep both setups open for complete UI comparison and Windows readback.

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
