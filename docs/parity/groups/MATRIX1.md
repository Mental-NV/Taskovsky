# MATRIX1 · Eisenhower Matrix

P1 · Phase 3 · Fixture Planning layouts · [Tracker](../tracker.md#matrix1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/MATRIX1.md)

Add a two-by-two Matrix with quadrant headers, local scroll positions and inline capture over existing task identities. Apply stored matrixSettings, civil-day boundaries and scoped order before rendering.

**Windows and Core** · [MatrixPane.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml) · [MatrixWorkspace.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixWorkspace.cs) · [MatrixRules.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixRules.cs) · [MatrixDates.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixDates.cs) · [MatrixActions.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixActions.cs) · [MatrixScope.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/MatrixScope.cs)

**Account integration points** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountCaptureField.swift](../../../Sources/Taskovsky/AccountCaptureField.swift) · [PersonalLists.swift](../../../Sources/TaskovskySync/PersonalLists.swift) · [AccountRecords.swift](../../../Sources/TaskovskySync/AccountRecords.swift)

Use scoped task identities and capture commands for quadrant actions.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [TaskDestination.swift](../../../Sources/TaskovskyDomain/TaskDestination.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="matrix1-01"></a>

### MATRIX1-01 · Open the four quadrants and classify scheduled and unscheduled tasks

Use all priority bands, overdue, today, future and undated tasks. Toggle Simple and Complex in wide and compact windows. Compare exact quadrant membership and order after offline and clean reopen.

Use [the four declared cases](../evidence/MATRIX1-01.json) with the [six relative dates and priorities](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L3468-L3531). Check the same identities before and after Complex → Simple → Complex, two completed toggles, offline restore, a dropped reply and a fresh online reader. Opening, dismissing menus, selecting and folding must leave the workspace unchanged.

| Pinned handler and effect | Signed-in Mac route |
| --- | --- |
| [ApplyFeatureRail](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Guide.cs#L68-L97) reads desktopFeatures. [OnMatrix](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Matrix.cs#L13-L23) saves the open editor. | The [account rail](../../../Sources/Taskovsky/AccountPanel.swift) checks the v3 preference. [MacAccount.showMatrix](../../../Sources/Taskovsky/MacAccount.swift) saves pending detail and switches [local navigation](../../../Sources/Taskovsky/AccountNavigation.swift) for that account and generation. |
| [Refresh and TreeRows](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L82-L164) use [planning heads](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Series.cs#L9-L23), [date ranges](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixDates.cs), [presentation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPresentation.cs) and [root sections](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixSection.cs). | [PersonalMatrix](../../../Sources/TaskovskySync/PersonalMatrix.swift) reads personal planning records and the civil clock. A matching child stays with its parent in the parent’s section. Each quadrant owns its scroll view. [Selection, disclosure and Return](../../../Sources/Taskovsky/AccountMatrixView.swift) adapt [keyboard and detail actions](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L230-L302). |
| [Rail presets](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.IndependentViews.cs#L63-L73) and [Show Completed](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L335-L361) call [SaveRules](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L304-L317). | Secondary-click the rail icon for Simple or Complex. Use the heading menu to toggle completed tasks. PersonalMatrixRules retains the original settings and reads [capabilities](../../../Sources/TaskovskySync/AccountClient.swift) even offline. |
| [Wire shape](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Wire.cs#L146-L152), [CommitMatrixChange](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L260-L281) and [server domain checks](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L188-L194) protect the singleton, optional fields and references. | [Contract](../../../Sources/TaskovskySync/Contract.swift) checks levels and order keys. [ProfileReplica.applyMatrix](../../../Sources/TaskovskySync/PersonalSync.swift) compares the base, skips identical settings and queues one versioned put after its predecessor. Keep the server authoritative for rejection. |

See the [design record](../mac-design.md#matrix-presets), [Mac action test](../../../Tests/TaskovskyMacTests/MatrixTests.swift), [shared tests](../../../Tests/TaskovskySyncTests/ReplicaTests.swift) and [checkpoint](../phase-0.md#matrix-presets). Follow the [older account check](../phase-0.md#matrix-upgrade) before the independent window tests.

#### Older accounts

| Pinned handler and effect | Signed-in Mac route |
| --- | --- |
| [UpdateWorkspaceFrame](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Frame.cs#L18-L24) and [ApplyFeatureRail](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Guide.cs#L76-L85) show Matrix before v3. [OnMenu](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L335-L349) includes presets. [CommitMatrixChange](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L260-L281) blocks v1 writes and keeps v2 rules local. | [AccountPanel](../../../Sources/Taskovsky/AccountPanel.swift) and [AccountMatrixView](../../../Sources/Taskovsky/AccountMatrixView.swift) keep the rail route and disable unavailable rule writes. [PersonalSync](../../../Sources/TaskovskySync/PersonalSync.swift) checks profile, schema, generation and exact prior rules. [ProfileDatabase](../../../Sources/TaskovskySync/ProfileDatabase.swift) owns the local v2 setting. |
| [Settings confirmation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Settings.cs#L322-L355) calls [Synchronize](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskovskyProfile.cs#L367-L422), [Upgrade](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.cs#L29-L70) and [Migrate](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixRules.cs#L26-L30). A reserved task ID blocks v3. Existing Matrix settings take precedence. | The account menu opens the upgrade alert. [MacAccount.upgrade](../../../Sources/Taskovsky/MacAccount.swift) saves open detail. [AccountClient](../../../Sources/TaskovskySync/AccountClient.swift) drains, backs up and requests a single upgrade. [Snapshot installation](../../../Sources/TaskovskySync/ProfileReplica.swift) can stage one settings create with the explicit v2 intent. A passive refresh leaves local preferences off the server. |

Use separate older profiles. Check the disabled v1 command, v2 local reopen on this and a second device, canceled upgrade, reserved-ID rejection, interrupted upgrade, repeat, preexisting v3 settings and all original images on independent readback. See the [legacy design record](../mac-design.md#matrix-upgrade).

<details><summary>4 Windows case keys</summary>

`planning-matrix` · `ru-planning-matrix` · `matrix-rule-wide-simple-100` · `matrix-rule-wide-complex-100`

</details>

<a id="matrix1-02"></a>

### MATRIX1-02 · Create and complete a task inside a quadrant

Create from a quadrant, validate derived fields, edit and complete. Verify the same ID in Tasks and the correct visibility when completed rows are hidden or shown.

Follow the [five cases](../evidence/MATRIX1-02.json). Use the [compact sequence](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L3534-L3578) with Check the desk as a control. Cancel Discarded harbour draft, reject blank and overlong input, then create Call harbormaster. Rename it Call harbor control. Complete it, hide and show it. Confirm its ID after offline restart, a dropped success, retry, a clean device and navigation to Inbox. Preserve the control’s exact description.

| Pinned handler and effect | Signed-in Mac route |
| --- | --- |
| [BuildCard](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L184-L221) focuses the card field. Escape cancels, Return trims a nonblank title. Only success or cancellation clears it. | [AccountPanel](../../../Sources/Taskovsky/AccountPanel.swift) scopes the grid to the session and generation. [AccountMatrixView](../../../Sources/Taskovsky/AccountMatrixView.swift) keeps each draft in its card. AppKit restores Add focus. |
| [CreateTask](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L264-L278) uses [Destination](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixWorkspace.cs#L52-L61), [NewTask and SetItemType](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskTemplates.cs#L40-L84), [default priority](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Settings.cs#L24-L26), [Apply](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixRules.cs#L92-L127) and [date choice](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixDates.cs#L47-L57). | [MacAccount.createMatrixTask](../../../Sources/Taskovsky/MacAccount.swift) passes the account clock and original rules to [AccountClient](../../../Sources/TaskovskySync/AccountClient.swift). [PersonalMatrix.create](../../../Sources/TaskovskySync/PersonalMatrix.swift) derives the fields and rechecks membership. [ProfileReplica](../../../Sources/TaskovskySync/PersonalSync.swift) checks the current rules and stages one new personal task in the same transaction. |
| [OpenTask and OnComplete](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L280-L302) invoke [detail commit](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.xaml.cs#L428-L451) or [WithCompletion](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Tasks.cs#L580-L589). [Selection validation and staging](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L232-L259) handle [occurrences](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Series.cs#L44-L64) separately. | The trailing inspector saves through MacAccount.saveDetail. The [row button](../../../Sources/Taskovsky/AccountCompletion.swift) uses [task completion](../../../Sources/TaskovskySync/PersonalTaskCompletion.swift) or the current occurrence command. Notes have no completion button. The heading menu changes visibility through the [settings route](#matrix1-01). |
| [Sync](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.cs#L329-L356) checks the operation, base version, linked series and [payload constraints](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L48-L66). | ProfileReplica rejects obsolete edits, chains pending versions and preserves the first request through replay. Verify with the [Mac test](../../../Tests/TaskovskyMacTests/MatrixTests.swift) and [independent reader](../../../scripts/check-parity-matrix.mjs). |

See [design review](../mac-design.md#matrix-task-creation) and [results](../phase-0.md#matrix-task-creation). The quadrant options setups also need [grouping](#matrix1-03) and the [quadrant editor](MATRIX2.md). Keep these setups open until those actions and the corresponding menus are verified.

<details><summary>5 Windows case keys</summary>

`planning-matrix-options` · `ru-planning-matrix-options` · `planning-quadrant-menu-popup` · `ru-planning-quadrant-menu-popup` · `matrix-compact-completed-row-125`

</details>

<a id="matrix1-03"></a>

### MATRIX1-03 · Keep separate sort and drag order for each grouping

Switch Date, Project, Tag, Priority and None. Rearrange in Tag, change grouping and return. Verify the order for that quadrant and combination alone survives reset of another.

Windows · `matrix-populated-group-menu` · `matrix-populated-group-menu-125` · `matrix-tag-groups-125`
