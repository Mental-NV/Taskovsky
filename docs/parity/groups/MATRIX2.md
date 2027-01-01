# MATRIX2 · Matrix customization and drag

P1 · Phase 3 · Fixture Planning layouts · [Tracker](../tracker.md#matrix2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/MATRIX2.md)

Add a quadrant editor, header drag and branch drop proposals. Compute all field and rank effects against the live scope before committing. Retain order per level and grouping under matrixPresentation.

**Windows and Core** · [QuadrantEditor.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/QuadrantEditor.xaml) · [MatrixPresentation.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPresentation.cs) · [MatrixSection.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixSection.cs) · [MatrixActions.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixActions.cs) · [MatrixScope.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/MatrixScope.cs)

**Account integration points** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountBranchDrop.swift](../../../Sources/Taskovsky/AccountBranchDrop.swift) · [PersonalTaskGroup.swift](../../../Sources/TaskovskySync/PersonalTaskGroup.swift) · [AccountSearchFilters.swift](../../../Sources/TaskovskySync/AccountSearchFilters.swift)

Use the existing drop validation and filter types only where Matrix rules agree.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [DragReorder.swift](../../../Sources/Taskovsky/DragReorder.swift) · [TaskBatchEdit.swift](../../../Sources/TaskovskyDomain/TaskBatchEdit.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="matrix2-01"></a>

### MATRIX2-01 · Save a quadrant name and emoji and preserve them on Cancel

Clear the name to disable Save. Edit emoji, Today, scope and reset, then Escape. Reopen to original values. Save a second edit and compare stable level and filter.

Start [the four setups](../evidence/MATRIX2-01.json) with the first quadrant open. For [the editing sequence](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L3577-L3603) use the fourth level. Save ⚓ and Later at the dock. Cancel a second edit and check the saved values. On a fresh synthetic service also check the [scope controls](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L3153-L3183) with Harbor, hidden Dock rounds, Waterfront and the previously saved Date order.

| Pinned behavior | Active Mac route |
| --- | --- |
| [ShowQuadrantMenu](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L362-L368) opens [EditQuadrant](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixActions.cs#L16-L21). Only confirmation calls [SaveRules](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L304-L317). | [AccountMatrixOptions](../../../Sources/Taskovsky/AccountMatrixOptions.swift) → [MacAccount.editQuadrant](../../../Sources/Taskovsky/MacAccount.swift) → [AccountPanel](../../../Sources/Taskovsky/AccountPanel.swift) sheet. Save commits the draft for that level. Cancel and Escape dismiss it. |
| [Editor controls](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/QuadrantEditor.xaml#L9-L51), [validation and Restore](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/QuadrantEditor.xaml.cs#L95-L136), [icon picker](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ProjectIconPicker.xaml.cs#L192-L216) and [defaults](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixRules.cs#L48-L75). | [AccountMatrixEditSheet](../../../Sources/Taskovsky/AccountMatrixEditSheet.swift) uses a single-line name field and the list icon picker. [PersonalMatrixEdit](../../../Sources/TaskovskySync/PersonalMatrixEdit.swift) checks the trimmed name with the emoji. Restore keeps rank and presentation. Only explicit picks enter device-local recents, including picks in a cancelled edit. |
| [Workspace choices](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixWorkspace.cs#L18-L29), [nested confirmation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/QuadrantEditor.xaml.cs#L137-L221), [duration and Save](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/QuadrantEditor.xaml.cs#L222-L272) and [filter capability](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.SharedReview.cs#L8-L25). | PersonalMatrixChoices shows included lists separately, keeps historical missing selections and applies each popup on OK. Date includes basic choices on older accounts. Gate extra presets, bounds, lists, tags and types on matrixFilters. Keep an existing scope when cleared. |
| [CommitMatrixChange](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L242-L281), [reference validation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L416-L421), [scope](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/MatrixScope.cs#L6-L38), [service checks](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.cs#L329-L356) and [payload limits](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L188-L194). | [AccountClient](../../../Sources/TaskovskySync/AccountClient.swift) → [ProfileReplica.applyMatrix](../../../Sources/TaskovskySync/PersonalSync.swift). Recheck the session, generation, schema, support, settings and newly selected records. Schema 2 stays local. Schema 3 serializes the whole settings record with its base version. |

See [observations and open review](../mac-design.md#matrix-editor) and [candidate evidence](../phase-0.md#matrix-editor). The independent reader does not establish Windows interoperability.

<details><summary>4 Windows case keys</summary>

`planning-quadrant-editor` · `ru-planning-quadrant-editor` · `planning-quadrant-editor-100` · `ru-planning-quadrant-editor-100`

</details>

<a id="matrix2-02"></a>

### MATRIX2-02 · Move a folded branch into a custom quadrant

Target a quadrant with folder, tag, type and date conditions. Move a folded branch, inspect implied updates to eligible descendants, hidden-list behavior, rank and membership after tag merge.

Windows · `matrix-custom-list-condition` · `matrix-custom-list-condition-100`

<a id="matrix2-03"></a>

### MATRIX2-03 · Collapse a group and swap two quadrant headers

Collapse No Date, drag one header over another and reopen. Verify section visibility and quadrant position without changing task data or exchanging stored scopes.

Windows · `matrix-swapped-collapsed` · `matrix-swapped-collapsed-100`

<a id="matrix2-04"></a>

### MATRIX2-04 · Reject an unsatisfiable or cancelled multi-task drop

Drag a mixed selection to an unsatisfiable rule, then Escape a valid target. Compare prohibited and valid indicators. Neither attempt changes fields, selection IDs or rank.

Windows · `matrix-incompatible-drag-held` · `matrix-incompatible-drag-held-100`
