# FIND1 · Search

P0 · Phase 1 · Fixture Sidebar and search · [Tracker](../tracker.md#find1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/FIND1.md)

Search the effective local projection. Scope history by profile instead of global defaults. Keep the query and selected scoped ID across quick and full results, including permission refresh.

**Windows and Core** · [WorkspaceSearchWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/WorkspaceSearchWindow.xaml) · [WorkspaceSearchWindow.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/WorkspaceSearchWindow.xaml.cs) · [TaskSearch.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskSearch.cs) · [SearchHighlightText.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/SearchHighlightText.cs) · [Shell.CompletedPages.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.CompletedPages.cs)

**Account path** · [AccountSearchSheet.swift](../../../Sources/Taskovsky/AccountSearchSheet.swift) · [AccountResultsView.swift](../../../Sources/Taskovsky/AccountResultsView.swift) · [AccountSearch.swift](../../../Sources/TaskovskySync/AccountSearch.swift) · [AccountSearchFilters.swift](../../../Sources/TaskovskySync/AccountSearchFilters.swift) · [SharedReview.swift](../../../Sources/TaskovskySync/SharedReview.swift)

**Other Apple references** · [SearchView.swift](../../../Sources/Taskovsky/SearchView.swift) · [SearchCustomDatePicker.swift](../../../Sources/Taskovsky/SearchCustomDatePicker.swift) · [SearchTagPicker.swift](../../../Sources/Taskovsky/SearchTagPicker.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="find1-01"></a>

### FIND1-01 · Open Search and reach full results from the no-match state

Use ⌘F, type an absent term and enter full results from the empty prompt. Back out, recall and clear the query. Empty results never open a previous task.

<details><summary>12 Windows case keys</summary>

`search-empty` · `ru-search-empty` · `search-no-match` · `ru-search-no-match` · `search-empty-100` · `search-no-match-100` · `ru-search-empty-100` · `ru-search-no-match-100` · `search-history-recalled-100` · `search-history-cleared-100` · `search-history-recalled-125` · `search-history-cleared-125`

</details>

<a id="find1-02"></a>

### FIND1-02 · Open a result or its owning list from grouped suggestions

Use identical titles in different lists. Traverse grouped suggestions by key and pointer. Open the chosen task and use its list action. Verify the two routes and highlight ranges.

<details><summary>5 Windows case keys</summary>

`search-result` · `search-result-100` · `ru-search-result-100` · `search-excerpts-100` · `search-excerpts-125`

</details>

<a id="find1-03"></a>

### FIND1-03 · Narrow full results using facets and retain the selected task

Combine list, tag, priority, status and assignee facets. Narrow and clear, preserving a still-visible selection. Revoke a shared membership and verify IDs, tie order and enabled commands.

Windows · `search-full-selected-result` · `search-full-selected-result-compact`

<a id="find1-04"></a>

### FIND1-04 · Search by time span and revisit search history

Set one date boundary, then both, including items on both endpoints. Clear the range, revisit a keyword and clear history offline. Check ordering after restart and account switch.

**Capture needed.** Record the synthetic TaskovskyNet route and outcome. Capture the matching TickTick and Mac states or document the missing comparison and retry condition.
