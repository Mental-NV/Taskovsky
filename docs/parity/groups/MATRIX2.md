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

Use [the two setups](../evidence/MATRIX2-02.json) and [pinned folded branch](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L3142-L3213). Start in level four. Configure level one for Dockyard, Tide log, Task and Next Week. Use Manual order. Configure level three for notes in Inspections, with priority All. Preserve an extra Inventory tag on the child and use Port log as a separate merge target in the service test.

| Pinned behavior | Active Mac route |
| --- | --- |
| [TreeRows and OnFold](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L150-L169) form a tree from one quadrant. [BindDrag, Allowed, WithChildren and PlanMove](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixActions.cs#L24-L153) distinguish visible selection, implied descendants and destination order. | [AccountMatrixView](../../../Sources/Taskovsky/AccountMatrixView.swift) uses per-account folded IDs. [AccountMatrixDrop](../../../Sources/Taskovsky/AccountMatrixDrop.swift) hit-tests clipped targets and handles Escape, exit and release. [PersonalMatrix.transfer](../../../Sources/TaskovskySync/PersonalMatrixTransfer.swift) includes immediate children even under a selected folded root. Another folded member stops recursion. |
| [Apply](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixRules.cs#L78-L129), [DefaultOffset](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixDates.cs#L35-L55), [Destination and MovingAncestor](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixWorkspace.cs#L51-L70), [Reschedule](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarTask.cs#L95-L148) and [SetItemType](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskTemplates.cs#L64-L91) infer only fields needed to satisfy the destination. | The shared transfer uses [scope and rank rules](../../../Sources/TaskovskySync/PersonalMatrix.swift) and [calendar-day placement](../../../Sources/TaskovskySync/PersonalTaskDate.swift). Preserve a matching task. Reject impossible conditions and protected type conversions. Retain the original parent if an ancestor moves to the new list. Only Manual or an existing display order saves ranks. |
| [CommitMatrixChange](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L246-L281) stages task edits by depth and then settings. [EditOccurrence](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Series.cs#L44-L60) accepts only completion through this route. [Related effects](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L573-L652) mirror the [server subtree update](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.cs#L273-L312). | [MacAccount.changeMatrix](../../../Sources/Taskovsky/MacAccount.swift) → [AccountClient.applyMatrix](../../../Sources/TaskovskySync/AccountClient.swift) → [ProfileReplica.applyMatrix](../../../Sources/TaskovskySync/PersonalSync.swift). Recompute the proposal inside the transaction. Use [PersonalTaskMove](../../../Sources/TaskovskySync/PersonalTaskMove.swift) to project related descendants. Publish a selected child against its confirmed post-move version. Reject field-changing occurrence moves before writing. |
| [MergeTag](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/MatrixScope.cs#L38-L54) and [server retirement](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.Tags.cs#L14-L73) update referenced Matrix scopes. | Existing tag menu → MacAccount.confirmTagMerge → [PersonalTagMerge](../../../Sources/TaskovskySync/PersonalTagMerge.swift). Retire the source with one command and verify the same quadrant members after sync. |

See [interaction review](../mac-design.md#matrix-branch-transfer) and [service evidence](../phase-0.md#matrix-branch-transfer). Keep the separate [mixed-selection rejection case](#matrix2-04) open.

Windows · `matrix-custom-list-condition` · `matrix-custom-list-condition-100`

<a id="matrix2-03"></a>

### MATRIX2-03 · Collapse a group and swap two quadrant headers

Collapse No Date, drag one header over another and reopen. Verify section visibility and quadrant position without changing task data or exchanging stored scopes.

Use the [two setups](../evidence/MATRIX2-03.json) and [desktop exercise](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L3268-L3291). Verify both sequences. Collapse and reopen No Date, then hold the first heading over the fourth. Escape must leave both positions and the current disclosure unchanged. Now swap the cards, collapse No Date on the relocated card and restart. Expect 4, 2, 3, 1 with the groups expanded. Drag the two headings again to restore the initial order. Exercise compact, same-card, outside and stale cases separately.

| Pinned path | Active Mac owner and effects |
| --- | --- |
| [MatrixDateGroup](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml#L35-L57) binds the toggle to a new expanded group. [Refresh and TreeRows](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L82-L165) rebuild the cards on settings changes. | AccountPanel → [AccountMatrixView](../../../Sources/Taskovsky/AccountMatrixView.swift) → MatrixSectionDisclosure. Keep per-level sections on the mounted grid. Hide their rows from the keyboard, selection and drop sites. Show the group count. Expansion changes neither the task fold set nor the outbox. Rebuilt cards and reopened windows start expanded. |
| [BuildCard](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L184-L224) separates the heading from Add and More. [BindDrag, Allowed and Drop](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixActions.cs#L23-L108) accept any other card. | [MatrixDragInput and AccountMatrixDrop](../../../Sources/Taskovsky/AccountMatrixDrop.swift) use heading coordinates, exclude the two buttons and keep the whole destination card active. No task plan or insertion marker. Cancel outside, on Escape or on loss of window focus. Accessible header actions use the same level IDs. |
| [SaveRules](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/MatrixPane.xaml.cs#L304-L318) calls [CommitMatrixChange](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L246-L281) with zero task edits. [Payloads](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L188-L194) checks singleton identity, options and new references. | [MacAccount.changeMatrix](../../../Sources/Taskovsky/MacAccount.swift) → [AccountClient.applyMatrix](../../../Sources/TaskovskySync/AccountClient.swift) → [ProfileReplica.applyMatrix](../../../Sources/TaskovskySync/PersonalSync.swift). [PersonalMatrixRules.swap](../../../Sources/TaskovskySync/PersonalMatrix.swift) swaps two intact objects located by level. Reject a stale base, unavailable capability or invalid pair. On v1 rules are read-only. On v2 save locally. On v3 queue only the settings. |

See [Mac interactions](../mac-design.md#matrix-group-and-position) and [test evidence](../phase-0.md#matrix-group-and-position).

Windows · `matrix-swapped-collapsed` · `matrix-swapped-collapsed-100`

<a id="matrix2-04"></a>

### MATRIX2-04 · Reject an unsatisfiable or cancelled multi-task drop

Drag a mixed selection to an unsatisfiable rule, then Escape a valid target. Compare prohibited and valid indicators. Neither attempt changes fields, selection IDs or rank.

Windows · `matrix-incompatible-drag-held` · `matrix-incompatible-drag-held-100`
