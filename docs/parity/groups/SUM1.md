# SUM1 · Work summary

P2 · Phase 6 · Fixture Summary and printing · [Tracker](../tracker.md#sum1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/SUM1.md)

Build one editable report from projected IDs and inclusive dates. Preserve named summaryTemplates and shared scope. Use the same edited Markdown for preview, output and inserted note.

**Windows and Core** · [WorkSummaryPane.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Reports/WorkSummaryPane.xaml) · [WorkSummary.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Reports/WorkSummary.cs) · [WorkSummaryPane.Export.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Reports/WorkSummaryPane.Export.cs) · [WorkSummaryPane.Templates.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Reports/WorkSummaryPane.Templates.cs) · [SummaryTemplates.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/SummaryTemplates.cs)

**Account integration points** · [AccountResultsView.swift](../../../Sources/Taskovsky/AccountResultsView.swift) · [AccountComposer.swift](../../../Sources/Taskovsky/AccountComposer.swift) · [AccountSearch.swift](../../../Sources/TaskovskySync/AccountSearch.swift) · [SharedReview.swift](../../../Sources/TaskovskySync/SharedReview.swift)

Check authorization again before creating an output note.

**Other Apple references** · [SummaryView.swift](../../../Sources/Taskovsky/SummaryView.swift) · [SummaryReport.swift](../../../Sources/TaskovskyDomain/SummaryReport.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="sum1-01"></a>

### SUM1-01 · Filter and group a work summary with nested tasks

Include an undated child, completed root and excluded priority. Vary date, list, folder, tag, grouping, field and habit or event controls. Compare actual IDs, order and counts.

<details><summary>4 Windows case keys</summary>

`summary-populated-nested-task` · `summary-populated-compact` · `summary-populated-nested-task-100` · `summary-populated-compact-100`

</details>

<a id="sum1-02"></a>

### SUM1-02 · Save report options as a named template

Save a named template with a shared assignee. Restore offline, then revoke membership. Re-evaluate visible rows without silently replacing saved scope with all tasks.

<details><summary>8 Windows case keys</summary>

`summary-saved-display-options` · `summary-template-compact` · `summary-saved-display-options-100` · `summary-template-compact-100` · `summary-template-selected-100` · `summary-template-selected` · `summary-template-selected-compact-100` · `summary-template-selected-compact`

</details>

<a id="sum1-03"></a>

### SUM1-03 · Copy, export and insert the same report in a note

Edit the report. Copy Markdown, plain text and rich text, export PNG and insert in a note. Compare content, cancel a save and verify the note on another profile.

Windows · `summary-insert-in-note` · `summary-insert-in-note-compact-100` · `summary-insert-in-note-100`
