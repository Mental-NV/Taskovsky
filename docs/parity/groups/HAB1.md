# HAB1 · Habit definition

P1 · Phase 5 · Fixture Habits and countdowns · [Tracker](../tracker.md#hab1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/HAB1.md)

Add habit definitions and an ordered account section preference. Share civil-date eligibility between strip, detail, Calendar and delivery. Preserve stored quantity units and scale without binary rounding.

**Windows and Core** · [HabitEditor.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Habits/HabitEditor.xaml) · [HabitEditor.Options.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Habits/HabitEditor.Options.cs) · [HabitIcons.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Habits/HabitIcons.cs) · [DesktopReminders.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/DesktopReminders.cs) · [HabitTracking.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/HabitTracking.cs) · [HabitOrganization.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/HabitOrganization.cs) · [Replica.HabitSections.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.HabitSections.cs)

**Account integration points** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountRecords.swift](../../../Sources/TaskovskySync/AccountRecords.swift) · [ProfileReplica.swift](../../../Sources/TaskovskySync/ProfileReplica.swift)

Project habit definitions and check-ins from the active profile.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [MacReminderCoordinator.swift](../../../Sources/TaskovskyCore/MacReminderCoordinator.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="hab1-01"></a>

### HAB1-01 · Create an interval habit in a new section

Create a section, start an interval habit and Escape. Retain the committed section only. Save a three-day habit there and replay after losing the response.

<details><summary>4 Windows case keys</summary>

`planning-habit-editor` · `ru-planning-habit-editor` · `planning-habit-editor-100` · `ru-planning-habit-editor-100`

</details>

<a id="hab1-02"></a>

### HAB1-02 · Set weekday, weekly quota or interval frequency

Change between weekdays, weekly quota and interval. Verify start, goal date, interval boundaries and eligible dates after reopen in the habit zone.

Windows · `habit-weekly-quota` · `habit-weekly-quota-100`

<a id="hab1-03"></a>

### HAB1-03 · Define a measured or yes/no habit with an icon

Select stock icons and save both a fractional measured goal with units and a yes/no goal. Check preview, exact stored quantities and reopened controls.

Windows · `habit-fractional-goal` · `habit-fractional-goal-100`

<a id="hab1-04"></a>

### HAB1-04 · Schedule habit reminders and suppress closed days

Set multiple reminders. Complete an eligible day, skip another and archive. Verify the remaining scheduled and delivered reminders across restart and restore.

Windows · `habit-two-reminders` · `habit-two-reminders-100`
