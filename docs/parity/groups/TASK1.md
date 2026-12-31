# TASK1 · Task and checklist

P0 · Phase 1 · Fixture Inbox and task editors · [Tracker](../tracker.md#task1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/TASK1.md)

Use full task replacements through the shared command layer. Keep embedded checklist entries, Markdown checkboxes and child records distinct. Render priority, status, progress and Trash independently.

**Windows and Core** · [TaskDetail.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.xaml) · [TaskDetail.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.xaml.cs) · [TaskDetail.Checklists.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Checklists.cs) · [TaskDetail.Menu.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Menu.cs) · [Shell.TaskActions.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.TaskActions.cs) · [TaskProgressRing.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskProgressRing.cs) · [TaskChecklistTransfer.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskChecklistTransfer.cs)

**Account path** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountTaskProperties.swift](../../../Sources/Taskovsky/AccountTaskProperties.swift) · [AccountChecklistView.swift](../../../Sources/Taskovsky/AccountChecklistView.swift) · [AccountTaskTrash.swift](../../../Sources/Taskovsky/AccountTaskTrash.swift) · [PersonalTaskCompletion.swift](../../../Sources/TaskovskySync/PersonalTaskCompletion.swift) · [PersonalTaskChange.swift](../../../Sources/TaskovskySync/PersonalTaskChange.swift) · [PersonalChecklist.swift](../../../Sources/TaskovskySync/PersonalChecklist.swift) · [PersonalTaskLifecycle.swift](../../../Sources/TaskovskySync/PersonalTaskLifecycle.swift)

**Other Apple references** · [TaskDetail.swift](../../../Sources/Taskovsky/TaskDetail.swift) · [TaskRow.swift](../../../Sources/Taskovsky/TaskRow.swift) · [TaskProgressControl.swift](../../../Sources/Taskovsky/TaskProgressControl.swift) · [ChecklistRowEditing.swift](../../../Sources/Taskovsky/ChecklistRowEditing.swift) · [TaskLifecycle.swift](../../../Sources/TaskovskyDomain/TaskLifecycle.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="task1-01"></a>

### TASK1-01 · Edit a selected task and preserve its detail after completion and Undo

Edit the selected title and body in docked and compact detail. Complete then Undo. Check header, footer, focus, stored Markdown and canceled draft after reopen.

<details><summary>13 Windows case keys</summary>

`inbox-selected` · `task-completion-edited-125` · `task-completion-done-125` · `task-completion-reopened-125` · `task-completion-compact-edited-125` · `task-completion-compact-done-125` · `task-completion-compact-reopened-125` · `task-completion-edited-100` · `task-completion-done-100` · `task-completion-reopened-100` · `task-completion-compact-edited-100` · `task-completion-compact-done-100` · `task-completion-compact-reopened-100`

</details>

<a id="task1-02"></a>

### TASK1-02 · Set priority and reject invalid progress

Try priorities 0, 1, 3 and 5. Reject progress outside 0–100. Check manual and checklist-derived display, including 100% on an open task, in list and detail.

<details><summary>9 Windows case keys</summary>

`task-priority` · `task-progress-wide` · `task-progress-compact` · `task-priority-wide` · `task-priority-compact` · `task-progress-wide-100` · `task-progress-compact-100` · `task-priority-wide-100` · `task-priority-compact-100`

</details>

<a id="task1-03"></a>

### TASK1-03 · Move, copy and pin a task from its action menus

From row and detail pin, cancel a destination, then move into a named section. Follow the feedback. Copy separately and compare new IDs, pin state, descendants and originals.

<details><summary>8 Windows case keys</summary>

`task-more` · `task-more-compact` · `task-row-actions-wide` · `task-row-actions-compact` · `task-row-actions-wide-100` · `task-row-actions-compact-100` · `task-more-wide-100` · `task-more-compact-100`

</details>

<a id="task1-04"></a>

### TASK1-04 · Complete, abandon, restore and purge a task

Exercise complete, completion-time correction, Won’t Do, reopen, Trash and restore. Cancel purge with default Cancel, then confirm on a second trashed item. Check Undo where offered, history and permanent absence.

<details><summary>6 Windows case keys</summary>

`closed-status-choice` · `task-purge-confirmation` · `task-completion-date-history-context` · `closed-status-choice-100` · `task-purge-confirmation-100` · `task-completion-date-history-context-100`

</details>

<a id="task1-05"></a>

### TASK1-05 · Edit, check and reorder checklist entries

Edit and check two steps, drag the second above the first, then cancel another move. Preserve IDs and dates, with progress derived from the new checked count.

Windows · `checklist-checked-row` · `checklist-checked-row-100`

<a id="task1-06"></a>

### TASK1-06 · Switch between description and checklist in detail

Convert multiline body to steps, edit one and return to description. Compare line breaks and check state against Windows. Reopen a deliberately empty checklist in checklist mode.

Windows · `checklist-convert-action` · `checklist-convert-action-100` · `checklist-restored-description-100`

<a id="task1-07"></a>

### TASK1-07 · Drop a task onto a checklist row

Drag a task branch onto each half of a checklist row. Reject self or subtree, cancel then confirm. Verify stable inserted order, the original branch in Trash and no duplication on retry.

Windows · `checklist-drop-confirmation`

<a id="task1-08"></a>

### TASK1-08 · Set and clear the date of a checklist entry

Set a date then a time on one step. Reopen, clear it and check its alarm no longer fires. Keep the sibling’s identity, date and check state.

Windows · `checklist-item-time-control` · `checklist-item-time-control-100`
