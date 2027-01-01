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

Combine folder, list, tag presence, rolling dates, priority, type, keyword, status and assignee. Clear one clause and verify endpoint IDs after the day changes.

The [Windows folder test](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L2488-L2549) selects Field inspections, Without tags and Duration. Its [sibling case](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L2604-L2638) removes one inherited list, adds Inbox and checks the IDs. The [Mac plan](../evidence/FIND2-02.json) uses dedicated day-boundary tasks. **All** clears one category. Two or more values in a category produce **any**. The Normal editor always combines categories with **all**. A top-level OR belongs to Advanced.

| Pinned handler and effect | Signed-in Mac route |
| --- | --- |
| [BuildNormal and Choices](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterWindow.xaml.cs#L142-L251) keep status when seeded, omit unavailable fields and clear complete sets of priorities or types. [PickValues](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterChoices.cs#L46-L143) stages choices until OK. | AccountSidebar or Search → MacAccount.newFilter → [NormalFilterFields](../../../Sources/Taskovsky/NormalFilterFields.swift) and FilterSelectionDraft. Reuse the Search calendar for a fixed span. Cancel the popover separately from the sheet. |
| [PickLists](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterChoices.cs#L146-L216) inherits a folder’s current children. Clearing one retains all siblings explicitly. [ReviewEntities](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.SharedReview.cs#L49-L78) includes shared projections. The [server](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/SharedLists.cs#L100-L111) exposes the original folder to the source owner only. | [FilterChoices](../../../Sources/TaskovskySync/FilterSelection.swift) orders live rows, shows the mixed state and emits the referenced IDs. [SharedReview](../../../Sources/TaskovskySync/SharedReview.swift) caches only the supplied group ID. Refresh older caches before expecting a shared child under a folder. |
| [NormalClauses](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterDraft.cs#L33-L65) follows field order. [Core](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/FilterConditions.cs#L14-L58), [wire validation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Wire.cs#L139-L145) and [server checks](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L368-L383) enforce limits and references. | [PersonalFilterRule](../../../Sources/TaskovskySync/PersonalFilter.swift) → [Contract](../../../Sources/TaskovskySync/Contract.swift) and ProfileReplica.saveFilter. Recheck references inside each group before writing. No mutation for cancellation. |
| [TaskSearch](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskSearch.cs#L66-L153) evaluates live eligible rows. [LastDay](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarTask.cs#L33-L42) excludes a timed span’s midnight end. | [AccountNavigation](../../../Sources/Taskovsky/AccountNavigation.swift) resolves the saved ID against [AccountSearch](../../../Sources/TaskovskySync/AccountSearch.swift). AccountPanel calls MacAccount.refreshHistoryClock on day and zone changes. Remove a selection that left the results. |

Check direct Save separately from [Preview](#find2-04) and editing existing rules. The [design note](../mac-design.md#normal-filter-conditions) distinguishes the connected observation from the provisional picker design.

<details><summary>4 Windows case keys</summary>

`filter-folder-selected` · `filter-folder-selected-100` · `filter-folder-selected-125` · `filter-folder-selected-compact-100`

</details>

<a id="find2-03"></a>

### FIND2-03 · Save a nested Advanced rule including negation

Nest AND, OR and NOT, remove a group and cancel. Enforce six levels and 32 nodes. Save and reopen with a shared assignee. Revoke access and compare results.

Use the [Advanced plan](../evidence/FIND2-03.json), [Mac controls](../mac-design.md#advanced-filter-cards) and [action tests](../../../Tests/TaskovskyMacTests/SavedFilterTests.swift). Reproduce the [Windows action](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L2899-L2926) with a fresh Advanced filter. Enter Check and Open, choose AND, add No priority, choose OR and exclude the last card. Reopen, remove the nested group and press Escape. The saved definition must still contain the group.

| Pinned handler and effect | Signed-in Mac route |
| --- | --- |
| [Sidebar Edit](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Sidebar.cs#L59-L77) and [ChangeFilter](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Tasks.cs#L592-L629) check the detail editor and reopen the selected record. [SavedFilterWindow](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterWindow.xaml.cs#L40-L81) reuses ID and rank. | [Sidebar menu](../../../Sources/Taskovsky/AccountListViews.swift) or [results pencil](../../../Sources/Taskovsky/AccountResultsView.swift) → [MacAccount.editFilter](../../../Sources/Taskovsky/MacAccount.swift). Re-resolve after saving a detail. Use the active account, session, generation and capabilities. |
| [Switch and TryQuery](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterDraft.cs#L20-L108) retain separate modes and group accumulated clauses at operator changes. [BuildCards and EditCard](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterChoices.cs#L217-L286) toggle negation and replace or remove children. | [AccountFilterEditor](../../../Sources/Taskovsky/AccountSavedFilterSheet.swift) → [AdvancedFilterFields and FilterCardPicker](../../../Sources/Taskovsky/AdvancedFilterFields.swift) → [AdvancedFilter](../../../Sources/TaskovskySync/AdvancedFilter.swift). Use the same category choices as Normal. Preserve explicit priority and type sets in Advanced. |
| [ValidRule and Examples](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterWindow.xaml.cs#L115-L143) and [FilterConditions](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/FilterConditions.cs) validate the tree. [PutIfUnchanged](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L366-L422) checks the latest visible payload. [Payloads](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L368-L383) and [team checks](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L237-L250) validate new references. | [PersonalFilterDraft](../../../Sources/TaskovskySync/PersonalFilter.swift) → [AccountClient.saveFilter](../../../Sources/TaskovskySync/AccountClient.swift) → [ProfileReplica.saveFilter](../../../Sources/TaskovskySync/PersonalSync.swift). Keep the latest confirmed version and local predecessor. On mismatch park the attempted payload with both images. |
| [TaskSearch.Matches](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskSearch.cs#L76-L123) evaluates joined and personal scopes against visible rows. | [AccountSearch](../../../Sources/TaskovskySync/AccountSearch.swift) uses the same indexed records and atom tests for both modes. [SharedReview](../../../Sources/TaskovskySync/SharedReview.swift) supplies current members and assignees. Remove unavailable rows before applying NOT. |

See [candidate evidence](../phase-0.md#advanced-filter-cards). Keep preview, deletion, the legacy dialog and Windows interoperability separately open.

<details><summary>4 Windows case keys</summary>

`filter-advanced` · `ru-filter-advanced` · `filter-advanced-100` · `ru-filter-advanced-100`

</details>

<a id="find2-04"></a>

### FIND2-04 · Preview results by list and return to the unsaved draft

Preview populated, empty and shared scopes grouped by list. Return without saving and retain the expression, focus and name. Never expose a revoked row.

Use the [preview plan](../evidence/FIND2-04.json) and [Mac adaptation](../mac-design.md#saved-filter-preview). Follow the [pinned Preview test](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L2842-L2868) with Harbor review and the empty-result keyword Unlisted antenna model. Check the [Mac action tests](../../../Tests/TaskovskyMacTests/FilterPreviewTests.swift) and [live removal test](../../../Tests/TaskovskyMacTests/SavedFilterTests.swift) separately.

| Pinned handler and effect | Signed-in Mac route |
| --- | --- |
| [ValidRule and OnPreview](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterWindow.xaml.cs#L119-L133) require a valid expression. The [dialog loop](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterWindow.xaml.cs#L40-L72) retains the original draft and checks its name after Preview requests Save. | [AccountSavedFilterSheet](../../../Sources/Taskovsky/AccountSavedFilterSheet.swift) → [MacAccount.previewFilter](../../../Sources/Taskovsky/MacAccount.swift). Check editor ownership, account session and capabilities. Retain each mode separately on return. |
| [RefreshReview and Render](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterPreview.xaml.cs#L25-L106) read current rows and hide completed according to list settings. [TaskSearch.Results and Ranked](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskSearch.cs#L147-L182) use active records and a neutral text rank. | [AccountSearch.preview](../../../Sources/TaskovskySync/AccountSearch.swift) uses the saved results predicate, list order and Search ordering. Group and nest only matching rows in the same list. Recompute on workspace refresh, including [joined review changes](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.SharedReview.cs#L39-L73). |
| [AddRow and Toggle](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterPreview.xaml.cs#L39-L64) toggle a header or parent with a click, Space or Return, keep the count and restore focus. [CancelPreview](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterPreview.xaml) and OnSave close only the preview. | [AccountFilterPreview](../../../Sources/Taskovsky/AccountFilterPreview.swift) keeps project and scoped task folds separately. Escape or Cancel restores name focus. Save uses MacAccount.saveFilter → AccountClient and the validation, predecessor and conflict handling in [FIND2-03](#find2-03). |

See [candidate evidence](../phase-0.md#saved-filter-preview). Keep the TickTick comparison, fresh Windows readback and reference focus timings open.

<details><summary>8 Windows case keys</summary>

`filter-preview-all` · `ru-filter-preview-all` · `filter-preview-empty` · `ru-filter-preview-empty` · `filter-preview-all-100` · `ru-filter-preview-all-100` · `filter-preview-empty-100` · `ru-filter-preview-empty-100`

</details>

<a id="find2-05"></a>

### FIND2-05 · Delete a saved filter and preserve it on Escape

Escape from deletion and reopen the same filter, then confirm. Remove only that filter from the sidebar and projections. Keep every task and unrelated saved rule.

Start from the [two deletion cases](../evidence/FIND2-05.json). Exercise [Harbor notes](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L2706-L2724) and [Station review](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L2553-L2578). Check Escape and pointer Cancel, then Return, fresh results in All stations and the unrelated filter’s sort order.

| Pinned handler and effect | Signed-in Mac route |
| --- | --- |
| [OnSidebarFilterPointer and SidebarDeleteFilter](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Sidebar.cs#L65-L86) bind the intended row, require filterEditor and save the open editor. [ConfirmationDialog](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ConfirmationDialog.xaml.cs#L10-L30) names the rule and accepts Return by default. | [AccountSidebar](../../../Sources/Taskovsky/AccountListViews.swift) → [MacAccount.requestFilterRemoval](../../../Sources/Taskovsky/MacAccount.swift) → [confirmation sheet](../../../Sources/Taskovsky/AccountFilterRemoval.swift). Save task detail first. Escape and Cancel retain the filter. See [Mac gestures](../mac-design.md#saved-filter-deletion). |
| [Delete](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L233) calls Edit with a null payload. [Local effects](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L588-L609) retire only the matching filter viewSort. [Apply](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.cs#L341-L357) checks the base version, [AffectedImages](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.cs#L272-L320) tombstones that view, and [WriteGroup](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.cs#L378-L382) commits both together. | [PersonalFilterRemoval](../../../Sources/TaskovskySync/PersonalFilter.swift) checks the definition, generation and active session. [AccountClient](../../../Sources/TaskovskySync/AccountClient.swift) checks the capability. [ProfileReplica.deleteFilter](../../../Sources/TaskovskySync/PersonalSync.swift) rechecks the effective image, chains the predecessor and predicts the view removal in the same transaction. |
| [ChangeView](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Tasks.cs#L25-L42) leaves the active filter for the project view. [Refresh](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.xaml.cs#L409-L433) falls back to Inbox or a replacement if hidden. ActivityEdited schedules sync. | [AccountNavigation.reconcileFilter](../../../Sources/Taskovsky/AccountNavigation.swift) clears saved results and selection only when the rule disappears. Preserve another active route. Refresh the sidebar and picker from the effective workspace. Schedule sync after local commit. |

Check the [Mac tests](../../../Tests/TaskovskyMacTests/FilterRemovalTests.swift), [replica tests](../../../Tests/TaskovskySyncTests/ReplicaTests.swift) and [candidate history](../phase-0.md#saved-filter-deletion).

Windows · `delete-saved-filter-confirmation` · `filter-delete-100`
