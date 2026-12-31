# TASK2 · Parents and subtasks

P0 · Phase 1 · Fixture Inbox and task editors · [Tracker](../tracker.md#task2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/TASK2.md)

Resolve roots once, including folded descendants. Validate the complete proposed graph against the current projection. Store parentId and siblingOrder, and recalculate section and project ownership with the move.

**Windows and Core** · [Shell.Hierarchy.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Hierarchy.cs) · [Shell.HierarchyDrag.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.HierarchyDrag.cs) · [TaskDetail.Parent.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Parent.cs) · [WorkspaceSearchWindow.Parents.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/WorkspaceSearchWindow.Parents.cs) · [TaskHierarchy.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskHierarchy.cs) · [TaskBranchSelection.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskBranchSelection.cs)

**Account path** · [AccountRelativeField.swift](../../../Sources/Taskovsky/AccountRelativeField.swift) · [AccountBranchDrop.swift](../../../Sources/Taskovsky/AccountBranchDrop.swift) · [AccountParentPicker.swift](../../../Sources/Taskovsky/AccountParentPicker.swift) · [PersonalRelativeTask.swift](../../../Sources/TaskovskySync/PersonalRelativeTask.swift) · [PersonalParentLink.swift](../../../Sources/TaskovskySync/PersonalParentLink.swift) · [PersonalTaskBranch.swift](../../../Sources/TaskovskySync/PersonalTaskBranch.swift) · [PersonalTaskGroup.swift](../../../Sources/TaskovskySync/PersonalTaskGroup.swift)

**Other Apple references** · [DragReorder.swift](../../../Sources/Taskovsky/DragReorder.swift) · [TaskDetail.swift](../../../Sources/Taskovsky/TaskDetail.swift) · [InboxPinnedHierarchy.swift](../../../Sources/Taskovsky/InboxPinnedHierarchy.swift) · [DragPayloads.swift](../../../Sources/TaskovskyCore/DragPayloads.swift) · [TaskLifecycle.swift](../../../Sources/TaskovskyDomain/TaskLifecycle.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="task2-01"></a>

### TASK2-01 · Create siblings and children and follow the parent breadcrumb

Create a sibling and child from the row and detail routes. Follow the parent breadcrumb, fold and reopen. Verify adjacent rank, parent identity and independent completion.

Windows · `hierarchy-expanded` · `hierarchy-expanded-100`

<a id="task2-02"></a>

### TASK2-02 · Drag to reparent, outdent or cancel a branch

Move a folded branch before, inside and after another row. Outdent once. Cancel the next drag and try a cycle. Check guides, unchanged rejected graph and reloaded order.

<details><summary>10 Windows case keys</summary>

`hierarchy-handle` · `hierarchy-preview` · `hierarchy-outdent` · `hierarchy-cancelled` · `hierarchy-after-escape` · `hierarchy-handle-100` · `hierarchy-preview-100` · `hierarchy-outdent-100` · `hierarchy-cancelled-100` · `hierarchy-after-escape-100`

</details>

<a id="task2-03"></a>

### TASK2-03 · Link a parent across lists and handle the fifth-level limit

Search a different list for a parent. Test five levels and overflow. Cancel flattening, then confirm where offered to make excess descendants siblings at level five. Verify moved list and IDs.

<details><summary>8 Windows case keys</summary>

`hierarchy-parent-start` · `hierarchy-parent-excluded` · `parent-five-level-confirm` · `ru-parent-five-level-confirm` · `hierarchy-parent-start-100` · `hierarchy-parent-excluded-100` · `parent-five-level-confirm-100` · `ru-parent-five-level-confirm-100`

</details>

<a id="task2-04"></a>

### TASK2-04 · Drop a branch into a sorted group or across a section boundary

Drag over sorted group and section boundaries. Compare legal targets, field changes and insertion line. Verify child relationships and that sorting cannot silently write an unrelated manual order.

Windows · `sorted-section-drag` · `sorted-section-drag-100`
