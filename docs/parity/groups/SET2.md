# SET2 · Notifications and privacy

P2 · Phase 6 · Fixture Settings and accounts · [Tracker](../tracker.md#set2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/SET2.md)

Use a local app lock separate from service credentials. Apply covers atomically across windows, widgets per setting, previews and secondary surfaces. Gate commands while locked. Support offline unlock.

**Windows and Core** · [LocalPrivacy.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Privacy/LocalPrivacy.cs) · [LockCover.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Privacy/LockCover.cs) · [PrivacyWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Privacy/PrivacyWindow.xaml) · [Shell.Privacy.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Privacy.cs) · [DesktopReminders.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/DesktopReminders.cs)

**Account integration points** · [AccountTaskAlarms.swift](../../../Sources/Taskovsky/AccountTaskAlarms.swift) · [AccountChecklistAlarms.swift](../../../Sources/Taskovsky/AccountChecklistAlarms.swift) · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [PersonalTaskAlert.swift](../../../Sources/TaskovskySync/PersonalTaskAlert.swift) · [AccountClient.swift](../../../Sources/TaskovskySync/AccountClient.swift)

Check lock and privacy independently from foreground alert delivery.

**Other Apple references** · [SettingsView.swift](../../../Sources/Taskovsky/SettingsView.swift) · [App.swift](../../../Sources/Taskovsky/App.swift) · [MacReminderCoordinator.swift](../../../Sources/TaskovskyCore/MacReminderCoordinator.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="set2-01"></a>

### SET2-01 · Lock and unlock the workspace without exposing the current draft

Enable local password, manual, shortcut, minimize and idle triggers. Check a live editor and widgets, wrong password and restart offline. Unlock locally to the original draft.

<details><summary>4 Windows case keys</summary>

`locked-workspace-invalid-entry` · `locked-workspace-invalid-entry-100` · `locked-workspace-ready-100` · `locked-workspace-ready`

</details>

<a id="set2-02"></a>

### SET2-02 · Hide the content of a reminder while locked

Deliver a reminder while locked with content hidden. Verify privacy and sound choices, then unlock, act on the current item, inspect completion feedback and Undo without duplicate delivery.

Windows · `privacy-reminder-detail` · `privacy-reminder-detail-100`
