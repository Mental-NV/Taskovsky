# NAV1 · Shell and navigation

P0 · Phase 1 · Fixture Inbox and task editors · [Tracker](../tracker.md#nav1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/NAV1.md)

Use the TickTick split view as the Mac layout reference for TaskovskyNet v3 navigation. Store selected route, scoped task, folded IDs, scroll anchor and ratios locally per profile. Project every window from one session.

**Windows and Core** · [Shell.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.xaml) · [Shell.Frame.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Frame.cs) · [Shell.Tasks.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Tasks.cs) · [Shell.Settings.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Settings.cs) · [Shell.Commands.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Commands.cs) · [CommandMenuWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/CommandMenuWindow.xaml)

**Account path** · [AccountShell.swift](../../../Sources/Taskovsky/AccountShell.swift) · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountNavigation.swift](../../../Sources/Taskovsky/AccountNavigation.swift) · [AccountWindow.swift](../../../Sources/Taskovsky/AccountWindow.swift) · [PersonalLists.swift](../../../Sources/TaskovskySync/PersonalLists.swift)

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [WindowChrome.swift](../../../Sources/Taskovsky/WindowChrome.swift) · [WindowFloor.swift](../../../Sources/Taskovsky/WindowFloor.swift) · [PanelDivider.swift](../../../Sources/Taskovsky/PanelDivider.swift) · [ResponsiveLayout.swift](../../../Sources/TaskovskyCore/ResponsiveLayout.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="nav1-01"></a>

### NAV1-01 · Reopen the selected list, task and folded branch

With a long nested list, fold one branch, select another and quit off the top. Reopen offline to the same scope, selection and fold. Remove that row elsewhere and restore a valid neighbor without jumping accounts.

<details><summary>17 Windows case keys</summary>

`inbox-default` · `nav-reopen-wide-folded` · `nav-reopen-wide-scrolled` · `nav-reopen-compact-folded` · `nav-reopen-compact-scrolled` · `ru-nav-reopen-wide-folded` · `ru-nav-reopen-wide-scrolled` · `ru-nav-reopen-compact-folded` · `ru-nav-reopen-compact-scrolled` · `nav-reopen-wide-folded-100` · `nav-reopen-wide-scrolled-100` · `nav-reopen-compact-folded-100` · `nav-reopen-compact-scrolled-100` · `ru-nav-reopen-wide-folded-100` · `ru-nav-reopen-wide-scrolled-100` · `ru-nav-reopen-compact-folded-100` · `ru-nav-reopen-compact-scrolled-100`

</details>

<a id="nav1-02"></a>

### NAV1-02 · Open the Command Menu and navigate to Calendar by keyboard

Open with ⌘K, filter to Calendar, exercise no match, arrows, Return and pointer. Escape returns focus to the invoker. Activation lands on Calendar once.

<details><summary>28 Windows case keys</summary>

`command-default` · `ru-command-default` · `command-calendar` · `command-no-match` · `command-wide-default-125` · `command-wide-calendar-125` · `command-wide-no-match-125` · `command-compact-default-125` · `command-compact-calendar-125` · `command-compact-no-match-125` · `ru-command-wide-default-125` · `ru-command-wide-calendar-125` · `ru-command-wide-no-match-125` · `ru-command-compact-default-125` · `ru-command-compact-calendar-125` · `ru-command-compact-no-match-125` · `command-wide-default-100` · `command-wide-calendar-100` · `command-wide-no-match-100` · `command-compact-default-100` · `command-compact-calendar-100` · `command-compact-no-match-100` · `ru-command-wide-default-100` · `ru-command-wide-calendar-100` · `ru-command-wide-no-match-100` · `ru-command-compact-default-100` · `ru-command-compact-calendar-100` · `ru-command-compact-no-match-100`

</details>

<a id="nav1-03"></a>

### NAV1-03 · Keep task selection when the detail pane folds

Shrink through the measured detail breakpoint while editing a title, reopen the selected row and widen again. Repeat at 945/946 pt. Maintain the saved text, one editor and selection. Hold an invalid draft in place on save failure.

<details><summary>16 Windows case keys</summary>

`layout-medium-folded` · `layout-medium-detail` · `layout-compact-folded` · `layout-compact-detail` · `layout-medium-folded-100` · `layout-medium-detail-100` · `layout-compact-folded-100` · `layout-compact-detail-100` · `layout-medium-folded-timed-125` · `layout-medium-detail-timed-125` · `layout-compact-folded-timed-125` · `layout-compact-detail-timed-125` · `layout-medium-folded-timed-100` · `layout-medium-detail-timed-100` · `layout-compact-folded-timed-100` · `layout-compact-detail-timed-100`

</details>

<a id="nav1-04"></a>

### NAV1-04 · Open and dismiss the compact sidebar

In compact mode open the sidebar from the header, navigate with Tab and dismiss by Escape or outside click. Widen past the measured breakpoint and restore the remembered fold. Keep selection and scroll. Also exercise 581/582 pt.

<details><summary>4 Windows case keys</summary>

`layout-compact-navigation` · `layout-compact-navigation-125` · `layout-sidebar-composed-125` · `layout-sidebar-composed-100`

</details>

<a id="nav1-05"></a>

### NAV1-05 · Restore the shell from launch, loading and tray entry

Compare loading rail, first usable frame, minimize, Dock and menu bar restore. Repeated activation brings forward the existing profile window with correct avatar and sync state.

<details><summary>8 Windows case keys</summary>

`workspace-tray-restored` · `workspace-startup-loading-100` · `workspace-startup-ready-100` · `workspace-startup-ready-compact-100` · `workspace-tray-restored-100` · `workspace-startup-loading-125` · `workspace-startup-ready-125` · `workspace-startup-ready-compact-125`

</details>
