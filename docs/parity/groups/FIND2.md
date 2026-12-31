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
