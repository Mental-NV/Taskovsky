# NAV2 · Smart lists

P1 · Phase 3 · Fixture Inbox and task editors · [Tracker](../tracker.md#nav2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/NAV2.md)

Resolve Inbox by account inboxId. Recompute counts and memberships on local day, zone, access and projection changes. Keep local presentation apart from viewSort. Link assigned items with their list-qualified keys.

**Windows and Core** · [Shell.SmartLists.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.SmartLists.cs) · [Shell.SmartNavigation.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.SmartNavigation.cs) · [Shell.SmartBoard.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.SmartBoard.cs) · [Shell.ViewOrder.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.ViewOrder.cs) · [Shell.CompletedPages.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.CompletedPages.cs) · [ViewIdentity.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/ViewIdentity.cs)

**Account path** · [AccountSmartLists.swift](../../../Sources/Taskovsky/AccountSmartLists.swift) · [AccountSmartPreferences.swift](../../../Sources/Taskovsky/AccountSmartPreferences.swift) · [AccountEmptyList.swift](../../../Sources/Taskovsky/AccountEmptyList.swift) · [PersonalSmartLists.swift](../../../Sources/TaskovskySync/PersonalSmartLists.swift) · [PersonalSmartOrder.swift](../../../Sources/TaskovskySync/PersonalSmartOrder.swift) · [SharedReview.swift](../../../Sources/TaskovskySync/SharedReview.swift)

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [SettingsView.swift](../../../Sources/Taskovsky/SettingsView.swift) · [TaskDestination.swift](../../../Sources/TaskovskyDomain/TaskDestination.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="nav2-01"></a>

### NAV2-01 · Distinguish dated, completed and abandoned smart-list results

At midnight compare IDs for Inbox, All, Today, Tomorrow, Next 7 Days, Completed, Won’t Do and Trash. Include overdue, hidden, archived and checked items.

Windows · `smart-tomorrow-task`

<a id="nav2-02"></a>

### NAV2-02 · Pin and hide a smart list and restore its scoped sort

Pin, hide and restore a smart list, reorder rows and change its scoped sort. Reopen and check counts, visibility and independence from a project’s order.

<details><summary>4 Windows case keys</summary>

`smart-completed-pinned-100` · `smart-completed-pinned-compact-100` · `smart-completed-pinned-125` · `smart-completed-pinned-compact-125`

</details>

<a id="nav2-03"></a>

### NAV2-03 · Show only authorized tasks in Assigned to Me

Use duplicate task IDs in joined lists. Change an assignment then remove membership. Confirm Assigned to Me, counts and navigation reflect only authorized scoped identities.

Windows · `assigned-two-scopes`

<a id="nav2-04"></a>

### NAV2-04 · Replace the default capture list when hiding Inbox

Set Inbox as default and attempt Hide. Cancel first. Choose another default, hide Inbox and capture. Verify destination and that the server Inbox still exists.

Windows · `smart-inbox-replacement` · `smart-inbox-replacement-compact-100` · `smart-inbox-replacement-100`
