# TEAM1 · First-party list sharing

P2 · Phase 7 · Fixture Sharing · [Tracker](../tracker.md#team1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/TEAM1.md)

Add first-party sharing to an existing list and a shared overview. Use separate membership and shared command storage. Fetch current rights and revoke inaccessible views, file bytes and derived results together.

**Windows and Core** · [SharingWindow.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Sharing/SharingWindow.xaml.cs) · [InviteLinkWindow.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Sharing/InviteLinkWindow.xaml.cs) · [JoinListWindow.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Sharing/JoinListWindow.xaml.cs) · [Shell.Sharing.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Sharing.cs) · [Replica.Sharing.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Sharing.cs) · [TaskovskyProfile.Sharing.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskovskyProfile.Sharing.cs)

**Apple starting points** · [App.swift](../../../Sources/Taskovsky/App.swift) · [ListEditorPreview.swift](../../../Sources/Taskovsky/ListEditorPreview.swift)

## Acceptance on Mac

Run these checks with the [desktop rules](../desktop.md) and [verification matrix](../verification.md). Case names identify Windows setup and states. Recapture the running TaskovskyNet client for comparison.

<a id="team1-01"></a>

### TEAM1-01 · Promote an existing list and invite named recipients

Flush a populated list and its files. Cancel promotion, then invite recent, typed and unknown recipients. Test partial and all failures, retry and stable task and file IDs in the resulting scope.

**Capture needed.** Seed this state in TaskovskyNet and record the Windows route and outcome before measuring the Mac version.

<a id="team1-02"></a>

### TEAM1-02 · Request access by link and grant comment permission on approval

Create a link requiring approval. Preview, request, withdraw, deny and approve with separate accounts. Check comment role. Rotate or disable and verify stale-token failure and cleared requests.

**Capture needed.** Seed this state in TaskovskyNet and record the Windows route and outcome before measuring the Mac version.

<a id="team1-03"></a>

### TEAM1-03 · Change role, transfer ownership and remove access

Exercise owner, write, comment and read actions. Change role, cancel and confirm ownership transfer, then leave or remove a member. Verify list and file denial after refresh.

**Capture needed.** Seed this state in TaskovskyNet and record the Windows route and outcome before measuring the Mac version.
