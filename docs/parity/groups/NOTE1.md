# NOTE1 · Notes and list types

P1 · Phase 4 · Fixture Inbox and task editors · [Tracker](../tracker.md#note1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/NOTE1.md)

Keep one task entity with itemType. Match Windows conversion rules even when local Swift previously preserved different fields. Reuse the reading and writing surfaces and hide task-only actions as appropriate.

**Windows and Core** · [TaskDetail.Menu.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Menu.cs) · [TaskDetail.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.xaml.cs) · [Shell.QuickAdd.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.QuickAdd.cs) · [EditProjectDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/EditProjectDialog.xaml) · [TaskTemplates.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskTemplates.cs)

**Account integration points** · [AccountCaptureField.swift](../../../Sources/Taskovsky/AccountCaptureField.swift) · [AccountListSheet.swift](../../../Sources/Taskovsky/AccountListSheet.swift) · [CaptureDraft.swift](../../../Sources/TaskovskySync/CaptureDraft.swift) · [PersonalTaskText.swift](../../../Sources/TaskovskySync/PersonalTaskText.swift)

Verify item type and conversion effects independently of local note editing.

**Other Apple references** · [TaskDetail.swift](../../../Sources/Taskovsky/TaskDetail.swift) · [QuickEntry.swift](../../../Sources/Taskovsky/QuickEntry.swift) · [TaskLifecycle.swift](../../../Sources/TaskovskyDomain/TaskLifecycle.swift)

## Acceptance on Mac

[Acceptance rules](../verification.md#five-gates-per-mac-workflow) · [Apple baseline](../../spec/README.md) · [Design](../design/shared.md)

<a id="note1-01"></a>

### NOTE1-01 · Capture a note in a note list and move it to a mixed list

Capture into a note list, move to mixed and inspect available commands. Validate that an incompatible destination cannot silently coerce the item.

[Plan](../evidence/NOTE1-01.json) · [Composer and move](../design/shared.md#notes-in-a-personal-list)

| Pinned handler and effect | Mac account route |
| --- | --- |
| [QuickChoices](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.QuickAdd.cs#L52-L72) and [selected destination](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.QuickAdd.cs#L531-L566) omit the Priority command for notes. [SetItemType](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskTemplates.cs#L64-L87) clears task-only values. | [Inline field](../../../Sources/Taskovsky/AccountCaptureField.swift), [new item](../../../Sources/Taskovsky/AccountComposer.swift) and [board](../../../Sources/Taskovsky/AccountBoard.swift) use the accepted list or current list. [PersonalSync](../../../Sources/TaskovskySync/PersonalSync.swift) rechecks the list and sets itemType at creation. |
| [OnDetailMove](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Reading.cs#L295-L324) → [MoveReadingTask](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.TaskActions.cs#L292-L370) → [MoveTaskToList](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskHierarchy.cs#L100-L123) moves the original key. [Wire](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Wire.cs#L187) and [server validation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L50) apply. | [DetailMove](../../../Sources/Taskovsky/AccountTaskProperties.swift) → [moveTask or confirmTaskMove](../../../Sources/Taskovsky/MacAccount.swift) → [PersonalTaskMove](../../../Sources/TaskovskySync/PersonalTaskMove.swift). Require an active list and matching section. Preserve type and unrelated fields. Follow Open list. |
| [Note-specific actions](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.TaskActions.cs#L153-L221) and [reading controls](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Reading.cs#L166-L194) belong to the item type. | Check [row](../../../Sources/Taskovsky/AccountListViews.swift), [detail](../../../Sources/Taskovsky/AccountPanel.swift) and [board](../../../Sources/Taskovsky/AccountBoard.swift). Set Reminder stays available. Completion, priority, progress and checklist belong to tasks. Conversion has its own [workflow](#note1-02). |

<details><summary>4 Windows case keys</summary>

`note-selected-mixed-list` · `note-selected-mixed-list-100` · `note-card-mixed-board-100` · `note-card-mixed-board`

</details>

<a id="note1-02"></a>

### NOTE1-02 · Convert a task to a note and back with the same identity

Convert a closed task with priority, progress, dated steps and reminders. Verify open status, zero progress and priority, ordered step text in content, cleared checklist, retained start only and valid anchors. Convert back under the same ID.

Windows · `task-note-switch-menu` · `task-note-switch-menu-100`

<a id="note1-03"></a>

### NOTE1-03 · Filter a mixed collection by item type

Use equal titles for a note and task in one mixed list. Switch List and Board. Preview and save a note-only filter, Escape and reopen. Check the intended ID exclusively.

Windows · `mixed-list-note-type` · `mixed-list-note-type-100`
