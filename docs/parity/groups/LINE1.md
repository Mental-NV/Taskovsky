# LINE1 · Project Timeline

P1 · Phase 3 · Fixture Planning layouts · [Tracker](../tracker.md#line1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/LINE1.md)

Synchronize the label lane, vertical scroll and date axis. Measure the lane, scale spacing and Arrange breakpoint in TickTick. Retain the Windows 160 pt lane, day widths 48, 23, 12 and 4 for Days through Years and the 799/800 host boundary as regression cases for narrow and side-by-side layouts.

**Windows and Core** · [Shell.Timeline.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Timeline.cs) · [Shell.Sections.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Sections.cs) · [Shell.Layout.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Layout.cs) · [ListSections.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/ListSections.cs)

**Apple starting points** · [DesktopTaskTimeline.swift](../../../Sources/Taskovsky/DesktopTaskTimeline.swift) · [TaskTimelineView.swift](../../../Sources/Taskovsky/TaskTimelineView.swift) · [TaskTimeline.swift](../../../Sources/TaskovskyDomain/TaskTimeline.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Compare Mac UI and UX with [local TickTick](../ticktick-qa.md). Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="line1-01"></a>

### LINE1-01 · Schedule a Timeline task from the arrange tray

Filter the tray, place an undated task on a date and cancel the next placement. Check the old and new tray contents, date and stable ID after returning to the project.

Windows · `timeline-scheduled-from-arrange` · `timeline-scheduled-from-arrange-100`

<a id="line1-02"></a>

### LINE1-02 · Navigate and change Timeline scales

Use both header and navigation controls. Change all four scales, cross a month boundary and jump to Today. Verify anchor date, headers and label alignment.

Windows · `timeline-day-month-boundary` · `timeline-day-month-boundary-100`

<a id="line1-03"></a>

### LINE1-03 · Group and color Timeline task blocks

Group the same rows and switch color among list, tag and priority. Check week marks, completed and checklist visibility and settings on reopen.

Windows · `timeline-display-settings` · `timeline-display-settings-100`

<a id="line1-04"></a>

### LINE1-04 · Move and resize a block at the viewport edge

Move and end-resize both floating and inline blocks at the viewport edge. Keep label and ruler synchronized during scroll. Cancel and commit separately. Verify duration, section and date.

Windows · `timeline-held-end-resize` · `timeline-held-end-resize-100` · `timeline-held-end-resize-compact-100`
