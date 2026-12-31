# TEAM2 · Team work

P2 · Phase 7 · Fixture Sharing · [Tracker](../tracker.md#team2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/TEAM2.md)

Route shared edits through scoped commands. Show authorized tasks in existing navigation, capture, search, filters and reports. Keep actor, role, assignment and notification state separate.

**Windows and Core** · [SharedTaskWindow.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Sharing/SharedTaskWindow.xaml.cs) · [InviteMembersWindow.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Sharing/InviteMembersWindow.xaml.cs) · [Shell.Sharing.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Sharing.cs) · [GlobalCaptureWindow.Tools.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/GlobalCaptureWindow.Tools.cs) · [Replica.SharedReview.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.SharedReview.cs) · [TaskovskyProfile.Sharing.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskovskyProfile.Sharing.cs)

**Account integration points** · [AccountResultsView.swift](../../../Sources/Taskovsky/AccountResultsView.swift) · [AccountSmartLists.swift](../../../Sources/Taskovsky/AccountSmartLists.swift) · [SharedReview.swift](../../../Sources/TaskovskySync/SharedReview.swift) · [AccountSearch.swift](../../../Sources/TaskovskySync/AccountSearch.swift)

Preserve scoped task identity through shared commands and access loss.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [TaskDetail.swift](../../../Sources/Taskovsky/TaskDetail.swift) · [QuickEntry.swift](../../../Sources/Taskovsky/QuickEntry.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="team2-01"></a>

### TEAM2-01 · Assign a member from a shared task or Quick Add

Assign an eligible member via detail, inline and global capture. Reject viewer or removed assignments. Replay offline capture with a file and recurrence. Verify assignee and current task ID through advancement.

Windows · `shared-inline-member-picker` · `shared-inline-member-picker-100`

<a id="team2-02"></a>

### TEAM2-02 · Open a shared task from a notification and enforce revoked access

Open a notification, follow its task and download the allowed file. Mark read and compare badge. Revoke membership, refresh and retry deep links and file access, including cached views.

**Capture needed.** Record the synthetic TaskovskyNet route and outcome. Capture the matching TickTick and Mac states or document the missing comparison and retry condition.

<a id="team2-03"></a>

### TEAM2-03 · Select invitees in the native team dialog

Select invitees from recent and grouped choices by keyboard and pointer. Cancel and reopen. Compare checked state, deduplication and the submitted recipients with the resulting invitations.

**Capture needed.** Record the synthetic TaskovskyNet route and outcome. Capture the matching TickTick and Mac states or document the missing comparison and retry condition.
