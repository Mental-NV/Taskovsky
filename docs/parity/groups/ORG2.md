# ORG2 · Tags

P1 · Phase 3 · Fixture Sidebar and search · [Tracker](../tracker.md#org2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/ORG2.md)

Bind stable tag IDs, two-level hierarchy, color and manual order. Resolve parent membership by union. Use mergeTag for retirement so nested references follow the service.

**Windows and Core** · [TagEditorDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TagEditorDialog.xaml) · [MergeTagDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/MergeTagDialog.xaml) · [Shell.SidebarTags.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.SidebarTags.cs) · [TaskDetail.Tags.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Tags.cs) · [Replica.Tags.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Tags.cs) · [TagOrganization.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TagOrganization.cs)

**Account path** · [AccountTagSheet.swift](../../../Sources/Taskovsky/AccountTagSheet.swift) · [AccountTagMerge.swift](../../../Sources/Taskovsky/AccountTagMerge.swift) · [AccountTaskTags.swift](../../../Sources/Taskovsky/AccountTaskTags.swift) · [PersonalTag.swift](../../../Sources/TaskovskySync/PersonalTag.swift) · [PersonalTagMerge.swift](../../../Sources/TaskovskySync/PersonalTagMerge.swift) · [PersonalTaskTags.swift](../../../Sources/TaskovskySync/PersonalTaskTags.swift)

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [TaskRowTagMenu.swift](../../../Sources/Taskovsky/TaskRowTagMenu.swift) · [TagOrganization.swift](../../../Sources/TaskovskyDomain/TagOrganization.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="org2-01"></a>

### ORG2-01 · Create and edit a nested colored tag

Create a parent and colored child. Check duplicate and invalid names, illegal depth, cancel and palette. A task with both appears once when browsing the parent.

Windows · `nested-colored-tag-editor` · `nested-colored-tag-editor-100`

<a id="org2-02"></a>

### ORG2-02 · Assign and create tags through pickers and batch selection

Search and create in the picker, assign to two tasks and remove from one. Compare partial selection state and list and board badges after reload.

Windows · `task-tag-picker-search`

<a id="org2-03"></a>

### ORG2-03 · Merge two tags without stale references

Cancel then confirm source into target. Verify child reparenting, task memberships, recurring template, nested filter and retired view state on replay. Preserve destination order.

Windows · `tag-merge-confirmation` · `tag-merge-confirmation-100`

<a id="org2-04"></a>

### ORG2-04 · Delete or reorder a tag in the sidebar

Reorder two siblings. Confirm deletion of one child. Keep the other child, its parent and unrelated task memberships, including after a new download.

Windows · `sidebar-child-tag-menu` · `sidebar-child-tag-menu-100`
