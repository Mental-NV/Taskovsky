# GUIDE1 · First run and help

P3 · Phase 8 · Fixture Settings and accounts · [Tracker](../tracker.md#guide1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/GUIDE1.md)

Introduce account entry before bootstrap. Keep the desktop guide separate from the legacy starter workspace. Save selected starter lists as normal account records, with local coach dismissal.

**Windows and Core** · [WorkspaceGuide.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Guide/WorkspaceGuide.xaml.cs) · [Shell.Guide.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Guide.cs) · [Shell.Settings.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Settings.cs) · [Shell.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.xaml.cs) · [TaskovskyProfile.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskovskyProfile.cs)

**Account integration points** · [MacAccount.swift](../../../Sources/Taskovsky/MacAccount.swift) · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountShell.swift](../../../Sources/Taskovsky/AccountShell.swift) · [AccountClient.swift](../../../Sources/TaskovskySync/AccountClient.swift) · [AccountCredentials.swift](../../../Sources/TaskovskySync/AccountCredentials.swift)

Follow account entry through authentication and bootstrap before extending onboarding.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [SettingsView.swift](../../../Sources/Taskovsky/SettingsView.swift) · [TaskStore.swift](../../../Sources/TaskovskyCore/TaskStore.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="guide1-01"></a>

### GUIDE1-01 · Select or skip first-run features and starter lists

Register and step back and forward through feature and list selection. Skip on another account. Verify ordered rail, list icons and no duplicate starters on fresh login.

Windows · `starter-list-chooser`

<a id="guide1-02"></a>

### GUIDE1-02 · Open contextual help, coaches and workspace tips

Exercise first-use and empty prompts, Calendar tip, dismissal and supported reopen. Enter Help, shortcuts and About and restore focus to the originating surface.

<details><summary>6 Windows case keys</summary>

`help-keyboard-shortcuts-100` · `help-keyboard-shortcuts-compact-100` · `account-signed-in-settings-compact-125` · `account-signed-in-settings-125` · `help-keyboard-shortcuts-125` · `help-keyboard-shortcuts-compact-125`

</details>

<a id="guide1-03"></a>

### GUIDE1-03 · Manage the local account session from sign-in and account settings

Enter server, register and sign in. Cancel switch, change server, sign out offline and reauthenticate. Cancel then confirm deletion of a disposable account. Verify isolation and pending work in another profile.

<details><summary>7 Windows case keys</summary>

`account-signed-in-settings-100` · `account-signed-in-settings-compact-100` · `U09/base/38b36ed69ca3684cc2ffdb79bed42ee505a8fb3f6241fa231f98cfb894e38a4f/signed-out server entry` · `U09/scaled/38b36ed69ca3684cc2ffdb79bed42ee505a8fb3f6241fa231f98cfb894e38a4f/signed-out server entry` · `U09/compact/38b36ed69ca3684cc2ffdb79bed42ee505a8fb3f6241fa231f98cfb894e38a4f/signed-out server entry` · `account-signed-in-settings-125` · `account-signed-in-settings-compact-125`

</details>
