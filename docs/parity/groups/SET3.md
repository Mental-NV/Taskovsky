# SET3 · Connection settings

P3 · Phase 8 · Fixture Settings and accounts · [Tracker](../tracker.md#set3) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/SET3.md)

Implement origin-specific none, system and manual modes. Use a profile-scoped transport and Keychain for secrets. Serialize client replacement with refresh and sync. Never silently bypass a selected proxy.

**Windows and Core** · [NetworkWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/NetworkWindow.xaml) · [NetworkWindow.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/NetworkWindow.xaml.cs) · [Shell.WorkspaceSettings.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.WorkspaceSettings.cs) · [TaskovskyProfile.Network.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskovskyProfile.Network.cs) · [LoopbackProxyHandler.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/LoopbackProxyHandler.cs)

**Account path** · [ConnectionSheet.swift](../../../Sources/Taskovsky/ConnectionSheet.swift) · [MacAccount.swift](../../../Sources/Taskovsky/MacAccount.swift) · [ConnectionSettings.swift](../../../Sources/TaskovskySync/ConnectionSettings.swift) · [ProxyTransport.swift](../../../Sources/TaskovskySync/ProxyTransport.swift) · [ServerTransport.swift](../../../Sources/TaskovskySync/ServerTransport.swift)

**Other Apple references** · [SettingsView.swift](../../../Sources/Taskovsky/SettingsView.swift) · [App.swift](../../../Sources/Taskovsky/App.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="set3-01"></a>

### SET3-01 · Cancel or apply the selected proxy mode

Open settings and edit proxy mode. Cancel restores the active connection. Apply a valid configuration, test readiness, relaunch and verify selection and origin isolation.

Windows · `connection-mode-selector` · `connection-mode-selector-100`

<a id="set3-02"></a>

### SET3-02 · Reconnect through an authenticated proxy without losing a queued task

Reject bad host, port and credentials. Sign in through an authenticated proxy, interrupt connectivity and restart with a pending task. Reconnect and verify one accepted write and no credentials sent to another origin.

Windows · `manual-proxy-form` · `manual-proxy-form-100` · `manual-proxy-form-compact-100`
