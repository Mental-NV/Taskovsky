# SET1 · Defaults and shortcuts

P1 · Phase 5 · Fixture Settings and accounts · [Tracker](../tracker.md#set1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/SET1.md)

Adapt Settings to Mac menus without losing category order or keyboard routes. Drive visible changes from profile defaults and account preferences according to the data map. Reserve OS shortcuts and keep labels consistent.

**Windows and Core** · [WorkspaceSettingsWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/WorkspaceSettingsWindow.xaml) · [Shell.WorkspaceSettings.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.WorkspaceSettings.cs) · [Shell.DisplaySettings.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.DisplaySettings.cs) · [Shell.CaptureDefaults.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.CaptureDefaults.cs) · [Shell.CaptureRecognition.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.CaptureRecognition.cs) · [GlobalShortcuts.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/GlobalShortcuts.cs) · [WorkspaceShortcuts.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/WorkspaceShortcuts.cs)

**Account path** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountDefaultsSheet.swift](../../../Sources/Taskovsky/AccountDefaultsSheet.swift) · [AccountListDisplay.swift](../../../Sources/Taskovsky/AccountListDisplay.swift) · [CaptureDefaults.swift](../../../Sources/TaskovskySync/CaptureDefaults.swift)

**Other Apple references** · [SettingsView.swift](../../../Sources/Taskovsky/SettingsView.swift) · [QuickEntry.swift](../../../Sources/Taskovsky/QuickEntry.swift) · [App.swift](../../../Sources/Taskovsky/App.swift) · [URLTitle.swift](../../../Sources/TaskovskyCore/URLTitle.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="set1-01"></a>

### SET1-01 · Open Settings from the keyboard and change application language

Open from avatar, G then S and the Mac Settings command. Visit each implemented category, cancel then accept a language change and reopen offline. Verify localized menus and dates.

<details><summary>12 Windows case keys</summary>

`settings-more` · `settings-more-100` · `settings-more-ru-100` · `settings-more-ru` · `settings-more-language-open-100` · `settings-more-language-open` · `ru-more-language-open-100` · `ru-more-language-open` · `settings-more-language-open-keyboard-100` · `settings-more-language-open-keyboard` · `ru-more-language-open-keyboard-100` · `ru-more-language-open-keyboard`

</details>

<a id="set1-02"></a>

### SET1-02 · Apply and reset new-task defaults

Change destination, insertion point, overdue placement, date mode, duration, priority, tags and reminders. Capture, reset and inspect the next item and its rank.

Windows · `task-defaults-reminder` · `task-defaults-reminder-100`

<a id="set1-03"></a>

### SET1-03 · Restore functional display choices on the default theme

Change font, reading size, sidebar counts, list colors, completed strike-through and 12 or 24-hour display. Return to a long dated task and reopen the profile.

<details><summary>4 Windows case keys</summary>

`settings-appearance` · `settings-dates` · `settings-appearance-100` · `settings-dates-100`

</details>

<a id="set1-04"></a>

### SET1-04 · Change feature rail order and smart-list visibility

Toggle and reorder optional features among fixed rail entries. Change smart-list visibility and switch layouts. Interrupt upload, reopen and check both local and synchronized choices.

<details><summary>6 Windows case keys</summary>

`settings-features` · `settings-smart` · `settings-features-100` · `settings-smart-100` · `habit-view-settings-100` · `habit-view-settings`

</details>

<a id="set1-05"></a>

### SET1-05 · Set a global shortcut and reject a duplicate assignment

Register global capture, reject duplicate, reserved and unavailable combinations and invoke while unfocused. Verify menu bar and in-app labels, then reset and unregister on sign-out.

Windows · `global-shortcut-conflict` · `global-shortcut-conflict-100`

<a id="set1-06"></a>

### SET1-06 · Change smart recognition for new captures

Use a fixed bilingual input. Toggle recognition language, date and tag text retention and URL title parsing. Compare tokens and stored fields. A late title fetch must leave a newer edit alone.

Windows · `capture-recognition-settings` · `capture-recognition-settings-100`
