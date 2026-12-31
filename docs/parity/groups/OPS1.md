# OPS1 · Windows maintenance surfaces

P3 · Phase 8 · Fixture Settings and accounts · [Tracker](../tracker.md#ops1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/OPS1.md)

Translate maintenance surfaces to About, service check and Mac recovery. Show installed build and workspace compatibility. Keep reports restricted to local version, state and counts. No installer, updater service or remote diagnostic submission.

**Windows and Core** · [MaintenanceWindow.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/MaintenanceWindow.xaml.cs) · [ApplicationFailureWindow.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ApplicationFailureWindow.xaml.cs) · [Shell.Maintenance.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Maintenance.cs) · [App.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/App.xaml.cs) · [TaskovskyProfile.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskovskyProfile.cs)

**Account integration points** · [MacAccount.swift](../../../Sources/Taskovsky/MacAccount.swift) · [ConnectionSheet.swift](../../../Sources/Taskovsky/ConnectionSheet.swift) · [AccountClient.swift](../../../Sources/TaskovskySync/AccountClient.swift) · [ParkedDraft.swift](../../../Sources/TaskovskySync/ParkedDraft.swift) · [ServerTransport.swift](../../../Sources/TaskovskySync/ServerTransport.swift)

Separate connection readiness from interrupted-session recovery.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [DesktopNotice.swift](../../../Sources/Taskovsky/DesktopNotice.swift) · [IsolatedLaunch.swift](../../../Sources/TaskovskyCore/IsolatedLaunch.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="ops1-01"></a>

### OPS1-01 · Read the installed version’s release notes and retain dismissal

Read installed release notes, dismiss, restart and reopen About. Check version-specific dismissal, keyboard exit and the update-required state on unsupported workspace input.

**Capture needed.** Record the synthetic TaskovskyNet route and outcome. Capture the matching TickTick and Mac states or document the missing comparison and retry condition.

<a id="ops1-02"></a>

### OPS1-02 · Cancel a readiness check and distinguish maintenance from offline

Start readiness check, cancel and retry. Distinguish ready, unavailable or maintenance, unreachable transport and canceled state. Confirm the profile and queue remain intact.

<details><summary>4 Windows case keys</summary>

`maintenance-offline-workspace` · `maintenance-offline-workspace-compact` · `maintenance-offline-workspace-100` · `maintenance-offline-workspace-compact-100`

</details>

<a id="ops1-03"></a>

### OPS1-03 · Recover the same profile after an unexpected application error

Trigger a controlled application failure with a draft and pending edit. Inspect and copy redacted diagnostics. Exercise Exit and Restart, recover the same profile and verify one applied edit.

Windows · `unexpected-error-restart` · `unexpected-error-restart-100`
