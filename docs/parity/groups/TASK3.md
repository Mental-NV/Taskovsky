# TASK3 · Multi-select

P1 · Phase 4 · Fixture Inbox and task editors · [Tracker](../tracker.md#task3) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/TASK3.md)

Preserve anchor and extended selection across scroll. Recompute eligibility for each action. Deduplicate selected descendants before branch commands and commit related local changes together.

**Windows and Core** · [Shell.Batch.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Batch.cs) · [TaskBatchPanel.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskBatchPanel.xaml) · [Shell.HierarchyDrag.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.HierarchyDrag.cs) · [Shell.Board.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Board.cs) · [MatrixActions.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixActions.cs) · [TaskBatch.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskBatch.cs)

**Account integration points** · [AccountTaskMove.swift](../../../Sources/Taskovsky/AccountTaskMove.swift) · [AccountTaskCopy.swift](../../../Sources/Taskovsky/AccountTaskCopy.swift) · [AccountCompletion.swift](../../../Sources/Taskovsky/AccountCompletion.swift) · [PersonalTaskBranch.swift](../../../Sources/TaskovskySync/PersonalTaskBranch.swift) · [PersonalTaskMove.swift](../../../Sources/TaskovskySync/PersonalTaskMove.swift) · [PersonalTaskCopy.swift](../../../Sources/TaskovskySync/PersonalTaskCopy.swift)

Validate the whole selection before extending single-task actions to batch commands.

**Other Apple references** · [TaskBatchSheet.swift](../../../Sources/Taskovsky/TaskBatchSheet.swift) · [TaskTextBatchSheet.swift](../../../Sources/Taskovsky/TaskTextBatchSheet.swift) · [DragReorder.swift](../../../Sources/Taskovsky/DragReorder.swift) · [TaskBatchEdit.swift](../../../Sources/TaskovskyDomain/TaskBatchEdit.swift)

## Acceptance on Mac

[Acceptance rules](../verification.md#five-gates-per-mac-workflow) · [Apple baseline](../../spec/README.md) · [Design](../design/shared.md)

<a id="task3-01"></a>

### TASK3-01 · Apply a batch action only to eligible selected rows

Combine open, closed and ineligible selections. Invoke a batch action, inspect count and disabled actions and verify only eligible IDs changed.

Windows · `batch-mixed-selection` · `batch-mixed-selection-compact-100` · `batch-mixed-selection-100`

**Priority** · [Plan](../evidence/TASK3-01.json) · [Mac design](../design/shared.md#mixed-selection-and-priority)

- [Extended selection](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.xaml.cs#L376) and [list detail switching](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Tasks.cs#L293-L328) → [Mac range anchor](../../../Sources/Taskovsky/MacAccount.swift#L1469) and [visible elements](../../../Sources/Taskovsky/AccountListViews.swift#L542). The list owns the highlight. Scroll or cancel without a service mutation. Verify offscreen identities with [completed pages](../../spec/testing/lists.md).
- [Mixed fixture](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L14521-L14555) and [panel eligibility](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskBatchPanel.xaml.cs#L128-L178) → [list selection](../../../Sources/Taskovsky/AccountListViews.swift#L812-L910) → [count and properties](../../../Sources/Taskovsky/AccountTaskTags.swift#L137). Include the note in the count. Apply Medium only to the task, reset it, then Cancel.
- [Menu](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Batch.cs#L21-L42), [shortcuts](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Commands.cs#L172-L183) and [Priority](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Batch.cs#L95-L166) → [Task menu, row menu and flag](../../../Sources/Taskovsky/AccountBatchPriority.swift) → [MacAccount](../../../Sources/Taskovsky/MacAccount.swift#L1558-L1567). The [four bindings](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/WorkspaceShortcuts.cs#L26-L28) start empty. Revisit customization with settings.
- [Prune](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/ReminderOccurrence.cs#L26-L30), [selection check](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskBatch.cs#L106-L112), [transaction](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L242-L259) and [server validation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L48-L69) → [shared selection](../../../Sources/TaskovskySync/PersonalBatchSelection.swift) → [session](../../../Sources/TaskovskySync/AccountClient.swift#L543-L550) → [local transaction](../../../Sources/TaskovskySync/PersonalSync.swift#L244-L264). Check every changed ID against the [task contract](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L127-L142).

**Date and Clear** · [Design](../design/shared.md#dates-on-a-mixed-selection) · [Replay checks](../../spec/testing/lists.md#set-and-clear-dates-on-a-mixed-selection)

- [Panel](../../../Sources/Taskovsky/AccountTaskTags.swift#L149-L206), [Task and row menus](../../../Sources/Taskovsky/AccountBatchPriority.swift) and [shortcut equivalents](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/WorkspaceShortcuts.cs#L24-L26) → [Due Date](../../../Sources/Taskovsky/AccountBatchDate.swift) → [MacAccount](../../../Sources/Taskovsky/MacAccount.swift#L1514-L1556). Start on today, keep navigation local and discard on Escape or a new selection. Confirm once through the [shared transaction](../../../Sources/TaskovskySync/PersonalSync.swift#L244-L264) above. Check the [selection and endpoint rules](../../../Sources/TaskovskySync/PersonalBatchSelection.swift) before any write.

- [Date and Clear](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Batch.cs#L170-L198) apply to ordinary writable tasks **and notes**. [SetBatchDate](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Batch.cs#L288-L315) moves both endpoints by the same civil-day delta from [start or due-only in the saved zone](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/RecurringSeries.Edits.cs#L118-L137). Test a range spanning midnight. [List grouping](../../../Sources/TaskovskySync/PersonalTaskGroup.swift#L69) anchors at the due end. Undated items get an all-day start. Clear removes the schedule and reminders. [Next week](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Commands.cs#L171-L191) adds seven days.

**Advance or delay** · [Acceptance cases](TIME1.md#time1-03) · [Mac controls](../design/shared.md#advance-or-delay) · [Replay](../../spec/testing/dates.md#advance-or-delay-a-selection)

- [Direct and Date routes](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Batch.cs#L170-L198) → [selection panel](../../../Sources/Taskovsky/AccountTaskTags.swift) or [Date commands](../../../Sources/Taskovsky/AccountBatchDate.swift) → [MacAccount](../../../Sources/Taskovsky/MacAccount.swift#L1520-L1548). Check the whole selection for the dedicated button. Count only dated ordinary items in the editor.
- [Anchoring, presets and common zone](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ScheduleAdjustmentDialog.xaml.cs#L33-L110) → [shared Mac form](../../../Sources/Taskovsky/AccountTaskAdjustment.swift) and [batch preview](../../../Sources/Taskovsky/AccountBatchShift.swift). [Apply](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ScheduleAdjustmentDialog.xaml.cs#L229-L242) → [frozen before and after payloads](../../../Sources/TaskovskySync/PersonalBatchShift.swift) → [active session](../../../Sources/TaskovskySync/AccountClient.swift#L551) → [local transaction](../../../Sources/TaskovskySync/PersonalSync.swift#L248). Reuse the task contract above. The [Undo notice](../../../Sources/Taskovsky/AccountCompletion.swift) lasts eight seconds. [Dispatch](../../../Sources/Taskovsky/MacAccount.swift#L1609-L1648) restores the affected visible selection.

- [Shift](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskBatchPanel.xaml.cs#L134-L152) has a separate button for all-task selections with a date. The Date menu can shift just the dated subset of a mixed group. Check [preview, units and overflow](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ScheduleAdjustmentDialog.xaml.cs#L118-L242). A reversed interval after a clock change must reject the entire shift. Setting a calendar day instead clamps the end to the start. Only shift offers [Undo](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Batch.cs#L53-L82) here. Validate the after-images before restoring and reselect the surviving IDs.

<a id="task3-02"></a>

### TASK3-02 · Duplicate, merge and undo batch completion or deletion

Duplicate and merge two ordinary tasks. Cancel once, confirm on a second fixture. Compare surviving and copied IDs, children, content, Undo of completion and deletion after reconnect.

Windows · `batch-merge-two-tasks` · `batch-merge-two-tasks-100`

**Open Merge route** · [Eligibility](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskBatchPanel.xaml.cs#L133-L158) requires every selected row to be an ordinary writable task. Check the disabled control on a [mixed pair](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L14540-L14561) and focus after [compact cancellation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L14613-L14619). [Confirmation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Batch.cs#L248-L271) counts the [deduplicated tree](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskBatch.cs#L8-L32), defaults to Cancel and restores the source on dismissal. On confirmation check [MergeSelection](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskBatch.cs#L78-L105), including the first task’s project, order and column, user defaults, Today and Tomorrow. Verify every tree member becomes a direct child of the new task and focus moves to that parent. Preserve IDs and unrelated fields. Check [reconnect](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L14734-L14750) separately.

<a id="task3-03"></a>

### TASK3-03 · Move a selected pair while preserving its children

Drag two roots including one selected child. Keep subtree and sibling order, reject an invalid parent and test cross-list destination. Lose the response and verify no duplicate branch.

Windows · `hierarchy-selected-branch-drag` · `hierarchy-selected-branch-drag-compact-100` · `hierarchy-selected-branch-drag-100`

<a id="task3-04"></a>

### TASK3-04 · Expose the correct batch commands on Board and Matrix

Select equivalent mixed cards in Board and Matrix. Compare enabled actions and date change. Cancel, then commit and inspect each detail by ID.

Windows · `matrix-mixed-selection-commands` · `matrix-mixed-selection-commands-100`
