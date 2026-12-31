# NOTE1 · Notes and list types

P1 · Phase 4 · Fixture Inbox and task editors · [Tracker](../tracker.md#note1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/NOTE1.md)

Keep one task entity with itemType. Match Windows conversion rules even when local Swift previously preserved different fields. Reuse the reading and writing surfaces and hide task-only actions as appropriate.

**Windows and Core** · [TaskDetail.Menu.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Menu.cs) · [TaskDetail.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.xaml.cs) · [Shell.QuickAdd.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.QuickAdd.cs) · [EditProjectDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/EditProjectDialog.xaml) · [TaskTemplates.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskTemplates.cs)

**Account integration points** · [AccountCaptureField.swift](../../../Sources/Taskovsky/AccountCaptureField.swift) · [AccountListSheet.swift](../../../Sources/Taskovsky/AccountListSheet.swift) · [CaptureDraft.swift](../../../Sources/TaskovskySync/CaptureDraft.swift) · [PersonalTaskText.swift](../../../Sources/TaskovskySync/PersonalTaskText.swift)

Verify item type and conversion effects independently of local note editing.

**Other Apple references** · [TaskDetail.swift](../../../Sources/Taskovsky/TaskDetail.swift) · [QuickEntry.swift](../../../Sources/Taskovsky/QuickEntry.swift) · [TaskLifecycle.swift](../../../Sources/TaskovskyDomain/TaskLifecycle.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="note1-01"></a>

### NOTE1-01 · Capture a note in a note list and move it to a mixed list

Capture into a note list, move to mixed and inspect available commands. Validate that an incompatible destination cannot silently coerce the item.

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
