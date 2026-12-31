# TASK3 · Multi-select

P1 · Phase 4 · Fixture Inbox and task editors · [Tracker](../tracker.md#task3) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/TASK3.md)

Preserve anchor and extended selection across scroll. Recompute eligibility for each action. Deduplicate selected descendants before branch commands and commit related local changes together.

**Windows and Core** · [Shell.Batch.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Batch.cs) · [TaskBatchPanel.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskBatchPanel.xaml) · [Shell.HierarchyDrag.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.HierarchyDrag.cs) · [Shell.Board.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Board.cs) · [MatrixActions.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixActions.cs) · [TaskBatch.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskBatch.cs)

**Account integration points** · [AccountTaskMove.swift](../../../Sources/Taskovsky/AccountTaskMove.swift) · [AccountTaskCopy.swift](../../../Sources/Taskovsky/AccountTaskCopy.swift) · [AccountCompletion.swift](../../../Sources/Taskovsky/AccountCompletion.swift) · [PersonalTaskBranch.swift](../../../Sources/TaskovskySync/PersonalTaskBranch.swift) · [PersonalTaskMove.swift](../../../Sources/TaskovskySync/PersonalTaskMove.swift) · [PersonalTaskCopy.swift](../../../Sources/TaskovskySync/PersonalTaskCopy.swift)

Validate the whole selection before extending single-task actions to batch commands.

**Other Apple references** · [TaskBatchSheet.swift](../../../Sources/Taskovsky/TaskBatchSheet.swift) · [TaskTextBatchSheet.swift](../../../Sources/Taskovsky/TaskTextBatchSheet.swift) · [DragReorder.swift](../../../Sources/Taskovsky/DragReorder.swift) · [TaskBatchEdit.swift](../../../Sources/TaskovskyDomain/TaskBatchEdit.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="task3-01"></a>

### TASK3-01 · Apply a batch action only to eligible selected rows

Combine open, closed and ineligible selections. Invoke a batch action, inspect count and disabled actions and verify only eligible IDs changed.

Windows · `batch-mixed-selection` · `batch-mixed-selection-compact-100` · `batch-mixed-selection-100`

<a id="task3-02"></a>

### TASK3-02 · Duplicate, merge and undo batch completion or deletion

Duplicate and merge two ordinary tasks. Cancel once, confirm on a second fixture. Compare surviving and copied IDs, children, content, Undo of completion and deletion after reconnect.

Windows · `batch-merge-two-tasks` · `batch-merge-two-tasks-100`

<a id="task3-03"></a>

### TASK3-03 · Move a selected pair while preserving its children

Drag two roots including one selected child. Keep subtree and sibling order, reject an invalid parent and test cross-list destination. Lose the response and verify no duplicate branch.

Windows · `hierarchy-selected-branch-drag` · `hierarchy-selected-branch-drag-compact-100` · `hierarchy-selected-branch-drag-100`

<a id="task3-04"></a>

### TASK3-04 · Expose the correct batch commands on Board and Matrix

Select equivalent mixed cards in Board and Matrix. Compare enabled actions and date change. Cancel, then commit and inspect each detail by ID.

Windows · `matrix-mixed-selection-commands` · `matrix-mixed-selection-commands-100`
