# DESK1 · Desktop tools

P2 · Phase 6 · Fixture Desktop windows · [Tracker](../tracker.md#desk1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/DESK1.md)

Use AppKit windows and panels scoped by profile, route and item. Share one store and undo policy. Keep bounds, pin, fold and restoration local. Clamp restored frames to a connected display.

**Windows and Core** · [Shell.Stickies.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Stickies.cs) · [StickyTaskPane.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/StickyTaskPane.xaml) · [Shell.TaskWindows.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.TaskWindows.cs) · [Shell.IndependentViews.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.IndependentViews.cs) · [Shell.SecondaryWindows.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.SecondaryWindows.cs)

**Account integration points** · [AccountWindow.swift](../../../Sources/Taskovsky/AccountWindow.swift) · [AccountShell.swift](../../../Sources/Taskovsky/AccountShell.swift) · [AccountClient.swift](../../../Sources/TaskovskySync/AccountClient.swift) · [ProfileReplica.swift](../../../Sources/TaskovskySync/ProfileReplica.swift)

Share the active account session across detached windows.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [WindowChrome.swift](../../../Sources/Taskovsky/WindowChrome.swift) · [TaskDetail.swift](../../../Sources/Taskovsky/TaskDetail.swift) · [TaskCalendarWorkspace.swift](../../../Sources/Taskovsky/TaskCalendarWorkspace.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="desk1-01"></a>

### DESK1-01 · Reopen a pinned sticky note with its saved text and bounds

Open note and task stickies. Edit text, change color, fold and pin. Reopen the linked task, relaunch with saved bounds, then close and verify closure persists.

Windows · `pinned-sticky-task-link` · `pinned-sticky-task-link-100`

<a id="desk1-02"></a>

### DESK1-02 · Retain an independent task list and Calendar across restart

Open a list and Calendar independently. Change scope, resize and edit in each. Restart and check separate selections and frames, one underlying record and return to the main window.

<details><summary>5 Windows case keys</summary>

`detached-list-beside-workspace` · `detached-list-beside-workspace-100` · `detached-list-compact-owner-100` · `independent-calendar-agenda-100` · `independent-calendar-agenda`

</details>

<a id="desk1-03"></a>

### DESK1-03 · Open Matrix, Habits and a named countdown independently

Launch Matrix, Habits and a named countdown independently. Compare title, target, selection, update propagation, close and focus restoration. Switch account and verify surfaces close.

<details><summary>7 Windows case keys</summary>

`independent-matrix-window` · `independent-matrix-compact-125` · `independent-habits-compact-125` · `independent-matrix-compact-100` · `independent-habits-compact-100` · `independent-countdowns-compact-100` · `independent-countdowns-compact`

</details>
