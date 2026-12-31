# PRINT1 · Printing

P2 · Phase 6 · Fixture Summary and printing · [Tracker](../tracker.md#print1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/PRINT1.md)

Keep Taskovsky preview and pagination ahead of the native print panel. Snapshot projected content at preview time. Use NSPrintOperation and Save as PDF for the local queue. No inherited exception for Mac verification.

**Windows and Core** · [PrintPreviewWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Reports/PrintPreviewWindow.xaml) · [PrintPreviewWindow.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Reports/PrintPreviewWindow.xaml.cs) · [TaskPrint.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Reports/TaskPrint.cs) · [ReportDocument.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Reports/ReportDocument.cs) · [CalendarPrint.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarPrint.cs) · [Shell.Reports.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Reports.cs)

**Account integration points** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountWeekView.swift](../../../Sources/Taskovsky/AccountWeekView.swift) · [PersonalLists.swift](../../../Sources/TaskovskySync/PersonalLists.swift) · [AccountCalendar.swift](../../../Sources/TaskovskySync/AccountCalendar.swift)

Use the same scoped records for preview and final output.

**Other Apple references** · [TaskDetail.swift](../../../Sources/Taskovsky/TaskDetail.swift) · [SummaryView.swift](../../../Sources/Taskovsky/SummaryView.swift) · [TaskCalendarWorkspace.swift](../../../Sources/Taskovsky/TaskCalendarWorkspace.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="print1-01"></a>

### PRINT1-01 · Print a selected task page to the local PDF queue

Print selected detail in portrait A4. Test zoom, range, invalid copies, one-up and two-up, cancel and save PDF. Inspect physical page boxes, wrapping and order.

<details><summary>12 Windows case keys</summary>

`task-detail-two-page-preview` · `task-detail-two-page-preview-100` · `task-detail-one-page-preview-100` · `task-print-read-first-page-100` · `task-detail-one-page-compact-100` · `task-detail-two-page-compact-100` · `task-print-read-first-page-compact-100` · `task-detail-one-page-preview` · `task-print-read-first-page` · `task-detail-one-page-compact` · `task-detail-two-page-compact` · `task-print-read-first-page-compact`

</details>

<a id="print1-02"></a>

### PRINT1-02 · Preview list and summary pagination

Use a long list and grouped summary. Change paper, range, landscape and zoom. Match page breaks and heading repetition. Last-page content survives PDF output without clipping.

<details><summary>4 Windows case keys</summary>

`summary-print-landscape-preview` · `summary-print-landscape-preview-100` · `list-print-preview-100` · `list-print-preview`

</details>

<a id="print1-03"></a>

### PRINT1-03 · Preview Day, Week and Month Calendar printouts

Compare Day, Week and Month previews with overlaps and overflow. Verify dates, all-day rows, printed span and layout after changing orientation. Cancel leaves Calendar unchanged.

<details><summary>20 Windows case keys</summary>

`calendar-month-print-preview` · `calendar-month-print-preview-100` · `calendar-day-print-wide-100` · `calendar-day-print-wide` · `calendar-week-print-wide-100` · `calendar-week-print-wide` · `calendar-month-print-compact-100` · `calendar-month-print-compact` · `calendar-week-print-compact-100` · `calendar-week-print-compact` · `calendar-day-print-compact-100` · `calendar-day-print-compact` · `calendar-week-print-compact-bottom-100` · `calendar-week-print-wide-bottom-100` · `calendar-week-print-compact-bottom` · `calendar-week-print-wide-bottom` · `calendar-day-print-compact-bottom-100` · `calendar-day-print-compact-bottom` · `calendar-day-print-wide-bottom-100` · `calendar-day-print-wide-bottom`

</details>
