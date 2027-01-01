# FIND2 · Saved filters

P1 · Phase 3 · Fixture Sidebar and search · [Tracker](../tracker.md#find2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/FIND2.md)

Use one predicate evaluator for editor preview, saved results and smart scopes over eligible live rows. Preserve mode and referenced IDs through edits. Respect filterEditor and teamFilters.

**Windows and Core** · [SavedFilterWindow.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterWindow.xaml.cs) · [SavedFilterPreview.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterPreview.xaml.cs) · [SavedFilterDraft.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterDraft.cs) · [FilterDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/FilterDialog.xaml) · [FilterDialog.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/FilterDialog.xaml.cs) · [Shell.Sidebar.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Sidebar.cs) · [FilterConditions.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/FilterConditions.cs) · [Replica.SharedReview.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.SharedReview.cs)

**Account integration points** · [AccountSearchSheet.swift](../../../Sources/Taskovsky/AccountSearchSheet.swift) · [AccountResultsView.swift](../../../Sources/Taskovsky/AccountResultsView.swift) · [AccountSearchFilters.swift](../../../Sources/TaskovskySync/AccountSearchFilters.swift) · [SharedReview.swift](../../../Sources/TaskovskySync/SharedReview.swift)

Reuse existing search criteria where equivalent. Saved definitions and team writes need separate verification.

**Other Apple references** · [FilterEditor.swift](../../../Sources/Taskovsky/FilterEditor.swift) · [FilterRuleEdit.swift](../../../Sources/TaskovskyDomain/FilterRuleEdit.swift) · [SavedFilterChange.swift](../../../Sources/TaskovskyDomain/SavedFilterChange.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="find2-01"></a>

### FIND2-01 · Save a named Normal filter with no conditions

From Search and the compact sidebar open Normal with name focus. Reject blank and duplicate names. Save an icon and empty all-match filter. Verify stable identity and all eligible matches.

Use the [provisional states](../evidence/FIND2-01.json), [reference observations](../mac-design.md#saved-filter-editor) and [Mac action test](../../../Tests/TaskovskyMacTests/SavedFilterTests.swift). Exercise the same IDs as the [pinned scenario](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L2840-L2876) on an offline synthetic account. Use the empty definition from the sidebar. From full Search, start with criteria and clear them inside the editor.

| Pinned handler and effect | Signed-in Mac route |
| --- | --- |
| [Sidebar add](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Sidebar.cs#L96-L107) and [ChangeFilter](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Tasks.cs#L592-L629) close a valid detail and open a fresh editor. | [AccountSidebar](../../../Sources/Taskovsky/AccountListViews.swift) → MacAccount.newFilter. Guard profile, session, generation, pending detail and filterEditor. |
| [Search enablement and results](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.xaml.cs#L510-L555) and [OnSaveResultFilter](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Tasks.cs#L256-L261) require at least one criterion. [WithKeyword](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskSearch.cs#L155-L162) supplies the initial name. | [AccountResultsView](../../../Sources/Taskovsky/AccountResultsView.swift) → MacAccount.newFilter(fromSearch:) retains the query and applied facets. Keep the Search dialog’s Apply command separate. |
| [Edit, NameMessage and OnIcon](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterWindow.xaml.cs#L24-L107) and [TryQuery](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterDraft.cs#L83-L109) prefix the icon, trim the name and save Normal with all clauses. | [AccountSavedFilterSheet](../../../Sources/Taskovsky/AccountSavedFilterSheet.swift) → AccountListIconPicker and AccountSearchFacets → [PersonalFilterDraft](../../../Sources/TaskovskySync/PersonalFilter.swift). Cancel leaves no filter. |
| [Replica.Put](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L366-L416), [FilterConditions.Valid](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/FilterConditions.cs#L29-L47) and [server rules](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L368-L383) validate mode, names and references. | [AccountClient.saveFilter](../../../Sources/TaskovskySync/AccountClient.swift) checks capabilities, [ProfileReplica.saveFilter](../../../Sources/TaskovskySync/PersonalSync.swift) repeats validation in the write transaction. One personal v3 put per creation. |
| [WorkspaceSearchWindow](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/WorkspaceSearchWindow.xaml.cs#L114-L133) and [commands](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Commands.cs#L111-L116) open an existing filter. [TaskSearch.Matches](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskSearch.cs#L76-L122) accepts an empty conjunction. | AccountPicker → MacAccount.showFilter → AccountNavigation.filterID → [AccountSearch](../../../Sources/TaskovskySync/AccountSearch.swift). Respect completed visibility, joined permissions, project archival and Trash. Restore the ID and selected task only while available. |

Keep the legacy dialog path separate when filterEditor is absent. The current Mac creation route requires the capability. Next verify team changes during editing and readback from Windows. Revisit multi-value and nested rules in FIND2-02 and FIND2-03 and the Preview save path in FIND2-04.

<details><summary>8 Windows case keys</summary>

`filter-new` · `ru-filter-new` · `filter-named` · `ru-filter-named` · `filter-new-100` · `filter-named-100` · `ru-filter-new-100` · `ru-filter-named-100`

</details>

<a id="find2-02"></a>

### FIND2-02 · Save a Normal filter scoped by folder, tag presence and rolling date

Combine folder, list, tag presence, rolling dates, priority, type, keyword, status and assignee. Change all to any, clear one clause and verify endpoint IDs after the day changes.

<details><summary>4 Windows case keys</summary>

`filter-folder-selected` · `filter-folder-selected-100` · `filter-folder-selected-125` · `filter-folder-selected-compact-100`

</details>

<a id="find2-03"></a>

### FIND2-03 · Save a nested Advanced rule including negation

Nest AND, OR and NOT, remove a group and cancel. Enforce six levels and 32 nodes. Save and reopen with a shared assignee. Revoke access and compare results.

<details><summary>4 Windows case keys</summary>

`filter-advanced` · `ru-filter-advanced` · `filter-advanced-100` · `ru-filter-advanced-100`

</details>

<a id="find2-04"></a>

### FIND2-04 · Preview results by list and return to the unsaved draft

Preview populated, empty and shared scopes grouped by list. Return without saving and retain the expression, focus and name. Never expose a revoked row.

<details><summary>8 Windows case keys</summary>

`filter-preview-all` · `ru-filter-preview-all` · `filter-preview-empty` · `ru-filter-preview-empty` · `filter-preview-all-100` · `ru-filter-preview-all-100` · `filter-preview-empty-100` · `ru-filter-preview-empty-100`

</details>

<a id="find2-05"></a>

### FIND2-05 · Delete a saved filter and preserve it on Escape

Escape from deletion and reopen the same filter, then confirm. Remove only that filter from the sidebar and projections. Keep every task and unrelated saved rule.

Windows · `delete-saved-filter-confirmation` · `filter-delete-100`
