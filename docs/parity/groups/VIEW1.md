# VIEW1 · List layout

P1 · Phase 3 · Fixture Inbox and task editors · [Tracker](../tracker.md#view1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/VIEW1.md)

Use column for persisted sections in List and Board. Route structural commands through server stamps. Bind viewSort to view and target, and keep profile display settings local unless the schema supplies the field.

**Windows and Core** · [Shell.Sections.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Sections.cs) · [SectionDeletionWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/SectionDeletionWindow.xaml) · [Shell.ListMenus.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.ListMenus.cs) · [Shell.ViewOrder.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.ViewOrder.cs) · [Shell.DisplaySettings.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.DisplaySettings.cs) · [ListSections.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/ListSections.cs) · [ViewIdentity.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/ViewIdentity.cs)

**Account path** · [AccountTaskSections.swift](../../../Sources/Taskovsky/AccountTaskSections.swift) · [AccountSectionTransfer.swift](../../../Sources/Taskovsky/AccountSectionTransfer.swift) · [AccountSectionRemoval.swift](../../../Sources/Taskovsky/AccountSectionRemoval.swift) · [AccountListDisplay.swift](../../../Sources/Taskovsky/AccountListDisplay.swift) · [PersonalListSection.swift](../../../Sources/TaskovskySync/PersonalListSection.swift) · [PersonalSectionTransfer.swift](../../../Sources/TaskovskySync/PersonalSectionTransfer.swift) · [PersonalSectionRemoval.swift](../../../Sources/TaskovskySync/PersonalSectionRemoval.swift) · [PersonalViewOrderDraft.swift](../../../Sources/TaskovskySync/PersonalViewOrderDraft.swift)

**Other Apple references** · [TaskSectionControls.swift](../../../Sources/Taskovsky/TaskSectionControls.swift) · [App.swift](../../../Sources/Taskovsky/App.swift) · [ListLayoutManager.swift](../../../Sources/TaskovskyCore/ListLayoutManager.swift) · [TaskSections.swift](../../../Sources/TaskovskyDomain/TaskSections.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="view1-01"></a>

### VIEW1-01 · Create, fold and rename a section in List view

Create a section, reject blank rename, fold and unfold a populated group. Verify name, ID, order and preserved rows when returning from another layout.

<details><summary>6 Windows case keys</summary>

`list-section-name-editor` · `list-section-name-editor-100` · `list-section-actions-in-workspace` · `list-section-created-compact-125` · `list-section-actions-in-workspace-100` · `list-section-created-compact-100`

</details>

<a id="view1-02"></a>

### VIEW1-02 · Transfer or remove a section with contained tasks

Search the destination, cancel then transfer a populated section. Exercise move, trashOpen and trashAll separately. Check pinned, completed and descendant exceptions against Board. Reject stale membership.

Windows · `list-section-destination` · `list-section-destination-100`

<a id="view1-03"></a>

### VIEW1-03 · Retain scoped sort and task order after reopening

Set manual tie order and alternate ascending and descending. Reset. Verify independent Today grouping, order and civil-date captions across restart, retry and clean download.

Windows · `inbox-sort` · `inbox-sort-100`

<a id="view1-04"></a>

### VIEW1-04 · Restore list presentation and switch Inbox layouts

Toggle completed rows, body preview, metadata, counts, strike-through and colors. Load another completed page. Switch Inbox between List, Board and Timeline and reopen with its supported layout.

<details><summary>7 Windows case keys</summary>

`list-completed-body-preview` · `list-completed-first-page` · `list-completed-next-page` · `list-completed-first-page-100` · `list-completed-next-page-100` · `list-completed-color-strike-100` · `list-completed-color-strike`

</details>
