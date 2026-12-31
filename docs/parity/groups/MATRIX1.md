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

<details><summary>4 Windows case keys</summary>

`planning-matrix` · `ru-planning-matrix` · `matrix-rule-wide-simple-100` · `matrix-rule-wide-complex-100`

</details>

<a id="matrix1-02"></a>

### MATRIX1-02 · Create and complete a task inside a quadrant

Create from a quadrant, validate derived fields, edit and complete. Verify the same ID in Tasks and the correct visibility when completed rows are hidden or shown.

<details><summary>5 Windows case keys</summary>

`planning-matrix-options` · `ru-planning-matrix-options` · `planning-quadrant-menu-popup` · `ru-planning-quadrant-menu-popup` · `matrix-compact-completed-row-125`

</details>

<a id="matrix1-03"></a>

### MATRIX1-03 · Keep separate sort and drag order for each grouping

Switch Date, Project, Tag, Priority and None. Rearrange in Tag, change grouping and return. Verify the order for that quadrant and combination alone survives reset of another.

Windows · `matrix-populated-group-menu` · `matrix-populated-group-menu-125` · `matrix-tag-groups-125`
