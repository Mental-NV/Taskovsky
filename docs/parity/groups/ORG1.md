# ORG1 · Lists and folders

P0 · Phase 1 · Fixture Sidebar and search · [Tracker](../tracker.md#org1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/ORG1.md)

Bind folders to listGroup and lists to project. Respect the permanent server Inbox. Keep fold local. Duplicate from a single consistent subtree with remapped references, including series and eligible files.

**Windows and Core** · [Shell.Projects.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Projects.cs) · [Shell.Folders.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Folders.cs) · [Shell.Sidebar.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Sidebar.cs) · [EditProjectDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/EditProjectDialog.xaml) · [ProjectIconPicker.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ProjectIconPicker.xaml) · [DuplicateProjectDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/DuplicateProjectDialog.xaml) · [Replica.Projects.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Projects.cs)

**Account path** · [AccountListSheet.swift](../../../Sources/Taskovsky/AccountListSheet.swift) · [AccountListIconPicker.swift](../../../Sources/Taskovsky/AccountListIconPicker.swift) · [AccountCopySheet.swift](../../../Sources/Taskovsky/AccountCopySheet.swift) · [AccountArchiveSheet.swift](../../../Sources/Taskovsky/AccountArchiveSheet.swift) · [PersonalListChange.swift](../../../Sources/TaskovskySync/PersonalListChange.swift) · [PersonalListCopy.swift](../../../Sources/TaskovskySync/PersonalListCopy.swift) · [PersonalListMove.swift](../../../Sources/TaskovskySync/PersonalListMove.swift)

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [ListEditorPreview.swift](../../../Sources/Taskovsky/ListEditorPreview.swift) · [ListOrganization.swift](../../../Sources/TaskovskyDomain/ListOrganization.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="org1-01"></a>

### ORG1-01 · Create a list in a folder with its chosen type and layout

Create a list in a folder as task, note and mixed. Choose each enabled layout, collide with an existing name and correct it without losing settings. Reopen by ID.

<details><summary>20 Windows case keys</summary>

`project-create` · `ru-project-create` · `project-create-named` · `ru-project-create-named` · `project-create-board` · `ru-project-create-board` · `project-create-timeline` · `ru-project-create-timeline` · `project-duplicate` · `project-in-folder` · `project-create-100` · `project-create-named-100` · `project-create-board-100` · `project-create-timeline-100` · `project-duplicate-100` · `project-in-folder-100` · `ru-project-create-100` · `ru-project-create-named-100` · `ru-project-create-board-100` · `ru-project-create-timeline-100`

</details>

<a id="org1-02"></a>

### ORG1-02 · Choose and retain a list icon

Search icons, switch category and skin tone, use recent and random choices, then reset. Return to name focus, save a multi-scalar icon and compare a second profile.

<details><summary>4 Windows case keys</summary>

`project-icons` · `project-icon-search` · `project-icons-100` · `project-icon-search-100`

</details>

<a id="org1-03"></a>

### ORG1-03 · Create a folder from the list editor

Create a folder inside the list editor. Reject blank, Escape once, then Return to save. Select the new folder immediately and resolve its ID before sending the list.

<details><summary>12 Windows case keys</summary>

`project-folder-create` · `ru-project-folder-create` · `project-folder-name` · `ru-project-folder-name` · `project-folder-required` · `ru-project-folder-required` · `project-folder-create-100` · `project-folder-name-100` · `project-folder-required-100` · `ru-project-folder-create-100` · `ru-project-folder-name-100` · `ru-project-folder-required-100`

</details>

<a id="org1-04"></a>

### ORG1-04 · Reorder, regroup and remove folders without losing tasks

Drag a list out and back, reorder two folders and delete a populated folder. Preserve list IDs, task memberships and relative list order. Retire only the folder’s view state.

Windows · `sidebar-expanded-folder` · `sidebar-expanded-folder-100`

<a id="org1-05"></a>

### ORG1-05 · Duplicate a list with each completion policy

In the duplicate dialog compare incomplete only, all retaining status and all reset. Check placement, independent IDs, section and child links, file ownership and next repeats. Include the Windows 550 pt width as a layout test.

Windows · `duplicate-list-in-workspace` · `duplicate-list-in-workspace-100`

<a id="org1-06"></a>

### ORG1-06 · Manage archived, pinned and default lists from the sidebar

Pin, set default, archive and restore through the sidebar. Check capture fallback, suppression and return of eligible rows. Cancel removal before confirming an eligible empty list.

<details><summary>4 Windows case keys</summary>

`sidebar-archive-in-workspace` · `sidebar-archive-in-workspace-100` · `sidebar-delete-empty-list` · `sidebar-delete-empty-list-100`

</details>
