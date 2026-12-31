# HAB2 · Check-ins and review

P1 · Phase 5 · Fixture Habits and countdowns · [Tracker](../tracker.md#hab2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/HAB2.md)

Add the seven-day interaction and history detail. Use deterministic habit and civil-date check-in IDs. Refresh strip, month, charts and widgets from one corrected history.

**Windows and Core** · [HabitPane.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Habits/HabitPane.xaml.cs) · [HabitDetail.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Habits/HabitDetail.cs) · [HabitTracking.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/HabitTracking.cs) · [WorkspaceActivity.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/WorkspaceActivity.cs)

**Account integration points** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountRecords.swift](../../../Sources/TaskovskySync/AccountRecords.swift) · [AccountWallTime.swift](../../../Sources/TaskovskySync/AccountWallTime.swift)

Derive day boundaries from the stored habit zone.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [CalendarPanels.swift](../../../Sources/Taskovsky/CalendarPanels.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="hab2-01"></a>

### HAB2-01 · Select and clear a day on the seven-day strip

Select a day, check in, clear and navigate across a week boundary. Reopen the same date. Check completion indicator, retained zero-value identity and no duplicate check-in.

<details><summary>8 Windows case keys</summary>

`planning-habits` · `ru-planning-habits` · `planning-habits-date` · `ru-planning-habits-date` · `planning-habits-100` · `planning-habits-date-100` · `ru-planning-habits-100` · `ru-planning-habits-date-100`

</details>

<a id="hab2-02"></a>

### HAB2-02 · Record, backdate and correct a measured check-in

Log a fractional quantity, backdate, correct it and cancel a further change. Preserve the original goal and date, including after a goal change and retry.

Windows · `corrected-habit-checkin` · `corrected-habit-checkin-100`

<a id="hab2-03"></a>

### HAB2-03 · Read month progress, streaks and completed cycles

Seed missed, skipped, fulfilled and corrected days. Check completed cycles, current and longest streaks against TaskovskyNet across the period boundary. Compare month cells and chart interactions with TickTick.

Windows · `habit-month-populated` · `habit-month-populated-100`
