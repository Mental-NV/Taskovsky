# BOARD1 · Kanban

P1 · Phase 3 · Fixture Planning layouts · [Tracker](../tracker.md#board1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/BOARD1.md)

Replace fixed status buckets for project boards with project columns, Unassigned, columnId and cardOrder. Keep smart-board grouping separate. Use a shared scrolling viewport for both axes across columns.

**Windows and Core** · [Shell.Board.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Board.cs) · [Shell.SmartBoard.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.SmartBoard.cs) · [Shell.Layout.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Layout.cs) · [BoardDisplayWindow.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/BoardDisplayWindow.xaml.cs) · [BoardCaptureBox.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/BoardCaptureBox.xaml) · [ListSections.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/ListSections.cs)

**Account path** · [AccountBoard.swift](../../../Sources/Taskovsky/AccountBoard.swift) · [AccountBoardDrop.swift](../../../Sources/Taskovsky/AccountBoardDrop.swift) · [AccountBoardDisplay.swift](../../../Sources/Taskovsky/AccountBoardDisplay.swift) · [PersonalBoard.swift](../../../Sources/TaskovskySync/PersonalBoard.swift) · [PersonalBoardMove.swift](../../../Sources/TaskovskySync/PersonalBoardMove.swift)

**Other Apple references** · [BoardDisplaySettings.swift](../../../Sources/Taskovsky/BoardDisplaySettings.swift) · [App.swift](../../../Sources/Taskovsky/App.swift) · [BoardProjection.swift](../../../Sources/TaskovskyDomain/BoardProjection.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="board1-01"></a>

### BOARD1-01 · Insert a card between two ranks in a column

Insert between two existing ranks, save, reopen and rename. Verify the input position, stable neighbors and card ID after another client downloads it.

<details><summary>6 Windows case keys</summary>

`board-card-inline-insertion` · `board-inserted-card-detail` · `board-card-inline-insertion-100` · `board-inserted-card-detail-compact-125` · `board-inserted-card-detail-100` · `board-inserted-card-detail-compact-100`

</details>

<a id="board1-02"></a>

### BOARD1-02 · Move a card between columns

Drag across a column boundary and near its scroll edge. Compare placeholder and before or after indicators, Escape and a successful release. Verify column and manual rank after relaunch.

Windows · `board-cross-column-drag` · `board-cross-column-drag-100`

<a id="board1-03"></a>

### BOARD1-03 · Rename, delete or transfer a populated column

Rename a populated column, search destinations and cancel. Exercise move and removal policies with pinned, closed and nested cards. Preserve eligible descendants and source exceptions.

Windows · `board-column-destination` · `board-column-destination-100`

<a id="board1-04"></a>

### BOARD1-04 · Persist board display options

Switch among all three column widths, Task Time or Countdown and input visibility. Reopen and compare title wraps, badges, date and capture control. Keep these options local. Use Windows widths 242, 282 and 342 as regression cases and measure the Mac layout in TickTick.

Windows · `board-display-options` · `board-display-options-100`
