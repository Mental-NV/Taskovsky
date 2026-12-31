# FOCUS2 · History and statistics

P2 · Phase 6 · Fixture Focus · [Tracker](../tracker.md#focus2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/FOCUS2.md)

Add local history review and statistics over focusRecord. Keep origin, mode and stable links across edits. Recompute totals and segments after correction. Use only Taskovsky-linked records.

**Windows and Core** · [FocusHistoryWindow.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Focus/FocusHistoryWindow.cs) · [FocusEntryDialog.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Focus/FocusEntryDialog.cs) · [TaskFocusDialog.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Focus/TaskFocusDialog.cs) · [ActivityWindow.Time.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ActivityWindow.Time.cs) · [WorkspaceActivity.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/WorkspaceActivity.cs)

**Account integration points** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountRecords.swift](../../../Sources/TaskovskySync/AccountRecords.swift) · [AccountWallTime.swift](../../../Sources/TaskovskySync/AccountWallTime.swift)

Use recorded intervals and civil times for history and corrections.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [TaskDetail.swift](../../../Sources/Taskovsky/TaskDetail.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="focus2-01"></a>

### FOCUS2-01 · Correct, filter and batch-edit Focus history

Add a manual entry, change duration, filter by task and habit, load more and retarget a batch. Cancel then confirm deletion. Check empty state and totals.

<details><summary>4 Windows case keys</summary>

`focus-manual-record-100` · `focus-manual-record` · `focus-manual-applied-interval-100` · `focus-manual-applied-interval`

</details>

<a id="focus2-02"></a>

### FOCUS2-02 · Read Focus daily timeline and statistics across midnight

Seed entries either side of midnight and one spanning it. Navigate days, correct an entry and compare timeline segments, daily totals and timer statistics.

<details><summary>10 Windows case keys</summary>

`focus-daily-midnight` · `focus-daily-midnight-100` · `focus-daily-midnight-compact` · `focus-daily-midnight-compact-100` · `focus-daily-midnight-24-hour-compact` · `focus-daily-midnight-24-hour-compact-100` · `focus-daily-midnight-24-hour-wide-100` · `focus-daily-midnight-24-hour-wide` · `focus-empty-week-compact-100` · `focus-empty-week-compact`

</details>

<a id="focus2-03"></a>

### FOCUS2-03 · Reconcile a task’s Focus detail and list summary

Open a task’s Focus detail from a list, edit the associated history and return. Reconcile corrected minutes, estimates, badges and list total without duplicate time.

Windows · `focus-task-summary`
