# FOCUS1 · Timer and breaks

P1 · Phase 5 · Fixture Focus · [Tracker](../tracker.md#focus1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/FOCUS1.md)

Add a timer projection with persisted anchors and one active run per account. Recompute elapsed time from anchors on wake. Never write a tick per second. No live control handoff between devices.

**Windows and Core** · [FocusPane.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Focus/FocusPane.xaml.cs) · [FocusSession.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Focus/FocusSession.cs) · [FocusPane.Presets.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Focus/FocusPane.Presets.cs) · [FocusEndSounds.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Focus/FocusEndSounds.cs) · [WorkspaceActivity.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/WorkspaceActivity.cs)

**Account integration points** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [MacAccount.swift](../../../Sources/Taskovsky/MacAccount.swift) · [AccountRecords.swift](../../../Sources/TaskovskySync/AccountRecords.swift) · [ProfileReplica.swift](../../../Sources/TaskovskySync/ProfileReplica.swift)

Separate persisted run anchors from local presentation ticks.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [TaskDetail.swift](../../../Sources/Taskovsky/TaskDetail.swift) · [SettingsView.swift](../../../Sources/Taskovsky/SettingsView.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="focus1-01"></a>

### FOCUS1-01 · Run, pause, resume and finish a Pomodoro on one PC

Link a 26-minute Pomodoro to a task and set an estimate and daily goal. Pause offline, relaunch, resume, finish and replay. Paused seconds are excluded and exactly one history row appears.

Windows · `focus-ready` · `focus-ready-100`

<a id="focus1-02"></a>

### FOCUS1-02 · Take or abandon a break and select the end sound

Run short and long breaks, choose and preview an end tone, test overdue and automatic transitions. Abandon and exercise available Undo. No work record is created for a break or abandoned run.

Windows · `focus-long-break-ready` · `focus-long-break-ready-100`

<a id="focus1-03"></a>

### FOCUS1-03 · Retain a named timer and its linked history after replay

Choose named Pomodoro and Stopwatch presets, color, icon and duration. Archive, restore and cancel deletion. Finish a linked run, replay and verify its task or habit and history.

Windows · `focus-linked-timer-editor` · `focus-linked-timer-editor-100`
