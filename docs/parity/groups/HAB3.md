# HAB3 · Habit management and export

P2 · Phase 6 · Fixture Habits and countdowns · [Tracker](../tracker.md#hab3) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/HAB3.md)

Provide local layout settings and workbook output via a native save panel. Keep account section order, archive flags, history and Focus links consistent with the replica.

**Windows and Core** · [HabitManagement.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Habits/HabitManagement.cs) · [HabitWorkbook.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Habits/HabitWorkbook.cs) · [HabitPane.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Habits/HabitPane.xaml.cs) · [HabitOrganization.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/HabitOrganization.cs) · [Replica.HabitSections.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.HabitSections.cs)

**Account integration points** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountRecords.swift](../../../Sources/TaskovskySync/AccountRecords.swift) · [ProfileReplica.swift](../../../Sources/TaskovskySync/ProfileReplica.swift)

Scope archive, removal and export to the active account.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [SettingsView.swift](../../../Sources/Taskovsky/SettingsView.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="hab3-01"></a>

### HAB3-01 · Switch between habit list and card layouts

Change list to cards, open collection actions, select a habit and reopen offline. Verify saved layout and equivalent order, commands and check-in counts.

<details><summary>12 Windows case keys</summary>

`planning-habits-card-mode` · `ru-planning-habits-card-mode` · `planning-habits-collection-popup` · `ru-planning-habits-collection-popup` · `planning-habits-archived` · `ru-planning-habits-archived` · `planning-habits-card-mode-100` · `ru-planning-habits-card-mode-100` · `planning-habits-collection-popup-100` · `ru-planning-habits-collection-popup-100` · `planning-habits-archived-100` · `ru-planning-habits-archived-100`

</details>

<a id="hab3-02"></a>

### HAB3-02 · Move a habit between sections and restore it after archiving

Move between populated sections, modify section order, archive and restore. Verify identity, eligibility, reminders and surviving memberships after a fresh download.

Windows · `habit-populated-section-commands` · `habit-populated-section-commands-100`

<a id="hab3-03"></a>

### HAB3-03 · Export corrected habit history to a workbook

Export corrected measured and yes/no history. Open the workbook independently and check sheet names, dates, units and values. Cancel export with no partial file or check-in mutation.

Windows · `habit-populated-export-command` · `habit-populated-export-command-100`

<a id="hab3-04"></a>

### HAB3-04 · Delete a habit that has linked Focus history

Cancel then delete a habit with linked Focus history. Drop a reply and replay. Check removed check-ins, cleared link and one retained readable history entry with unchanged seconds.

<details><summary>4 Windows case keys</summary>

`habit-detail-delete-confirmation` · `habit-detail-delete-confirmation-100` · `habit-detail-delete-confirmation-compact` · `habit-detail-delete-confirmation-compact-100`

</details>
