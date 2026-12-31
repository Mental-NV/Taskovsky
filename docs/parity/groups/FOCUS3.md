# FOCUS3 · Desktop focus modes

P2 · Phase 6 · Fixture Focus · [Tracker](../tracker.md#focus3) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/FOCUS3.md)

Render main, mini, full-screen, beside-task and independent modes over the same timer. Window transitions change presentation only. Observe lock, reduced motion and display removal.

**Windows and Core** · [FocusModePane.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Focus/FocusModePane.cs) · [FocusForms.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Focus/FocusForms.cs) · [Shell.Focus.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Focus.cs) · [Shell.SecondaryWindows.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.SecondaryWindows.cs)

**Account integration points** · [AccountWindow.swift](../../../Sources/Taskovsky/AccountWindow.swift) · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountRecords.swift](../../../Sources/TaskovskySync/AccountRecords.swift) · [ProfileReplica.swift](../../../Sources/TaskovskySync/ProfileReplica.swift)

Bind secondary windows to one profile and timer.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [WindowChrome.swift](../../../Sources/Taskovsky/WindowChrome.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="focus3-01"></a>

### FOCUS3-01 · Move a timer between main and mini views

Transition main to round and rectangular mini in ready, running, paused and break states. Exercise hover, More and keyboard. Reopen and verify one running identity.

<details><summary>6 Windows case keys</summary>

`focus-mini` · `focus-mini-paused` · `focus-mini-long-break-offered` · `focus-mini-long-break-offered-100` · `focus-mini-running-2459-125` · `focus-mini-running-2459-100`

</details>

<a id="focus3-02"></a>

### FOCUS3-02 · Resume in full-screen or beside-task mode

Switch full-screen and beside-task while running and paused. Follow the linked task and Escape. Check controls, clock continuity and one completion at the deadline.

Windows · `focus-full-paused` · `focus-full-paused-100`

<a id="focus3-03"></a>

### FOCUS3-03 · Control a timer from the independent Focus window

Open the independent Focus window. Pause and resume, close and return focus. Main state matches the independent controls and continues after closing.

<details><summary>4 Windows case keys</summary>

`independent-focus-paused` · `independent-focus-paused-compact` · `independent-focus-paused-100` · `independent-focus-paused-compact-100`

</details>
