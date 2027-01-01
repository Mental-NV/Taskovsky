# LINE1 · Project Timeline

P1 · Phase 3 · Fixture Planning layouts · [Tracker](../tracker.md#line1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/LINE1.md)

Synchronize the label lane, vertical scroll and date axis. Measure the lane, scale spacing and Arrange breakpoint in TickTick. Retain the Windows 160 pt lane, day widths 48, 23, 12 and 4 for Days through Years and the 799/800 host boundary as regression cases for narrow and side-by-side layouts.

**Windows and Core** · [Shell.Timeline.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Timeline.cs) · [Shell.Sections.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Sections.cs) · [Shell.Layout.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Layout.cs) · [ListSections.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/ListSections.cs)

**Account path** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountProjectTimeline.swift](../../../Sources/Taskovsky/AccountProjectTimeline.swift) · [AccountNavigation.swift](../../../Sources/Taskovsky/AccountNavigation.swift) · [MacAccount.swift](../../../Sources/Taskovsky/MacAccount.swift) · [PersonalProjectTimeline.swift](../../../Sources/TaskovskySync/PersonalProjectTimeline.swift) · [PersonalLists.swift](../../../Sources/TaskovskySync/PersonalLists.swift)

**Other Apple references** · [DesktopTaskTimeline.swift](../../../Sources/Taskovsky/DesktopTaskTimeline.swift) · [TaskTimelineView.swift](../../../Sources/Taskovsky/TaskTimelineView.swift) · [TaskTimeline.swift](../../../Sources/TaskovskyDomain/TaskTimeline.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="line1-01"></a>

### LINE1-01 · Schedule a Timeline task from the arrange tray

Follow `FilterUnscheduled`, `BindDrag` and `Target` in Shell.Timeline.cs through [CalendarTask.Reschedule](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarTask.cs#L95) and [Replica.PutTaskSelection](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L242). The [Windows scenario](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L6527-L6605) covers last-item placement and cancellation with a filter. [CheckTaskSelection](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskBatch.cs#L106) rechecks the selected image. The [server validator](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L127-L179) checks schedule fields and reminder anchors.

| Handler | Signed-in Mac owner and effect |
| --- | --- |
| `FilterUnscheduled` | `AccountPanel` opens `AccountProjectTimeline` for the selected project. Keep the query, counts, filtered state and post-drop empty message in this view. |
| `BindDrag`, `Preview`, `DateAt` | [TimelineGesture and AccountTimelineDrop](../../../Sources/Taskovsky/AccountTimelineDrop.swift) use panel coordinates, pinned labels and the current scroll offset. Preview and edge scrolling make no writes. Escape suppresses movement through release. |
| `Target`, `Reschedule` | `MacAccount.placeOnTimeline` checks the visible task, active dates and viewport. [PersonalTaskChange.timelinePlacement](../../../Sources/TaskovskySync/PersonalTaskChange.swift) replaces only the schedule on the captured personal task. |
| `PutTaskSelection`, refresh and sync | [AccountClient.changeTask](../../../Sources/TaskovskySync/AccountClient.swift) checks the session. [ProfileReplica.replaceTask](../../../Sources/TaskovskySync/PersonalSync.swift) checks the generation, live project and task before enqueueing one dependent put. `MacAccount.writeTask` refreshes the view and schedules sync. |

Start with [the provisional plan](../evidence/LINE1-01.json). Filter two undated tasks down to one. Drop the match on a known date. Confirm the same task and project, an all-day start, no unintended due endpoint and preserved unrelated fields. Distinguish a filter with no matches from an empty tray after scheduling the last item. Clear the filter, start a second placement and press Escape. The schedule and queue must stay unchanged on cancellation or a stale drop. Verify offline reopen, lost reply, single replay and independent readback. Extend the [hosted layout](../../../Tests/TaskovskyMacTests/MacAccountTests.swift) and [replica](../../../Tests/TaskovskySyncTests/ReplicaTests.swift) tests.

[Hosted input and replay](../phase-0.md#timeline-tray-placement) cover the Mac action. Still check packaged input, keyboard focus after release, the pinned Windows round trip and [reference states](../mac-design.md#timeline-tray). Return to the project and compare the tray, label and bar against the saved schedule.

Windows · `timeline-scheduled-from-arrange` · `timeline-scheduled-from-arrange-100`

<a id="line1-02"></a>

### LINE1-02 · Navigate and change Timeline scales

Use both header and navigation controls. Change all four scales, cross a month boundary and jump to Today. Verify anchor date, headers and label alignment.

Trace [Shell.Timeline](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Timeline.cs#L412-L505) and [the Windows scenario](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L6445-L6525). Use the [provisional plan](../evidence/LINE1-02.json) and [Mac observations](../mac-design.md#timeline-navigation).

| Pinned handler and effect | Signed-in Mac route |
| --- | --- |
| `UpdateRange`, resize and `scale.SelectionChanged` keep the first visible day. | `AccountPanel` → `AccountProjectTimeline` measures one scroller. Preserve fractional Days offset on resize and pass the visible date to [AccountChoiceField](../../../Sources/Taskovsky/AccountChoiceField.swift) changes. |
| `Jump`, the range calendar and `Navigate` page from the visible date or reset to local Today. | `toolbar` → [AccountDatePicker](../../../Sources/Taskovsky/AccountWeekView.swift) or `stepButton` → `MacAccount.setProjectViewport`. Cancel restores the range. Clamp at civil bounds as in [MonthGeometry](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/MonthGeometry.cs#L16-L20). |
| `Draw`, `ShowTimelineDisplay` and `Persist` select ticks, full date tips and optional month labels. | `axis` and `setTimelineWeekdays` use the account week start and profile-local `AccountNavigation`. No server handler or mutation. Track the other display choices under LINE1-03. |

[Hosted tests](../../../Tests/TaskovskyMacTests/ProjectTimelineNavigationTests.swift) cover native keyboard commands and both month leads. The [display checks](../phase-0.md#timeline-display) exercise grouping after scrolling. Still verify packaged hover beyond the text.

Windows · `timeline-day-month-boundary` · `timeline-day-month-boundary-100`

<a id="line1-03"></a>

### LINE1-03 · Group and color Timeline task blocks

Group the same rows and switch color among list, tag and priority. Check week marks, completed and checklist visibility and settings on reopen.

Use the [display plan](../evidence/LINE1-03.json), [design observations](../mac-design.md#timeline-display) and [hosted tests](../../../Tests/TaskovskyMacTests/ProjectTimelineDisplayTests.swift). Trace [BuildTimeline](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Timeline.cs#L313-L397) and the [restart assertions](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L6606-L6634).

| Handler and expected effect | Active Mac route |
| --- | --- |
| `Option`, `Draw`, `Section` and `FirstTag` regroup the current page and Arrange tray. | `AccountPanel` → `AccountProjectTimeline.toolbar` → `MacAccount.setTimelineDisplay` → `AccountNavigation.timelinePage`. [PersonalProjectTimeline](../../../Sources/TaskovskySync/PersonalProjectTimeline.swift) resolves tags and orders columns, tasks and entries. Only the date header, blank dates and task rows accept placements. |
| `ShowTimelineDisplay`, `ApplyDisplay`, `ColorFor` and `Persist` apply choices immediately. Escape closes without reverting them. | [Display sheet](../../../Sources/Taskovsky/AccountTimelineDisplay.swift) → guarded Mac account setters → profile-local navigation keyed by project. Week ticks use the account week start and local calendar rule. No service operation. |
| [CalendarTask](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarTask.cs#L10-L60) creates a separate bar for each eligible date. `Open` selects the owner. | `blockRow` opens the task through `AccountPanel` detail. `MacAccount.changeCompletedView` filters tasks and entries together. The projection retains each selectable task once. |
| [PlanningSectionHeading](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Sections.cs#L299-L370) also exposes section changes. | `groupHeading` → `MacAccount.editTimelineSection` and `removeTimelineSection`. Reuse [section naming](VIEW1.md#view1-01) and [column deletion](BOARD1.md#board1-03) with explicit Timeline layout checks. There is no transfer action here. |

[SaveListSection](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Projects.cs#L188-L219) → [PersonalListSection](../../../Sources/TaskovskySync/PersonalListSection.swift) → `AccountClient.saveSection` → `ProfileReplica.saveSection`. Validate the trimmed name and current column. Reserve a rank for an insert and queue the column put after any rebalance. Check the server’s v3 payload and reference validation through [Sync](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.cs).

[DeleteSection](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Sections.cs#L271-L291) passes `fromList=false`. [SectionDeletionWindow](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/SectionDeletionWindow.xaml.cs#L14-L34) selects move or trashBoard. The Mac uses [the removal sheet](../../../Sources/Taskovsky/AccountSectionRemoval.swift) for populated sections and [PersonalSectionRemoval](../../../Sources/TaskovskySync/PersonalSectionRemoval.swift) with `.timeline`. Match [RemoveListSection](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Projects.cs#L243-L264) through `AccountClient.removeSection` → [ProfileReplica.removeSection](../../../Sources/TaskovskySync/PersonalSync.swift). Check [RemoveSection](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.Sections.cs#L8-L31) version, member stamp and destination checks. Repeat the [window and replay test](../../../Tests/TaskovskyMacTests/ProjectTimelineSectionTests.swift).

Windows · `timeline-display-settings` · `timeline-display-settings-100`

<a id="line1-04"></a>

### LINE1-04 · Move and resize a block at the viewport edge

Move and end-resize both floating and inline blocks at the viewport edge. Keep label and ruler synchronized during scroll. Cancel and commit separately. Verify duration, section and date.

Use the [provisional plan](../evidence/LINE1-04.json), [observed project controls](../mac-design.md#timeline-blocks) and [hosted test](../../../Tests/TaskovskyMacTests/ProjectTimelineBlockTests.swift). Follow [the Windows scenario](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L6636-L6730) on an active personal project. Use a floating range, an all-day task and dated checklist rows. Reject stale, paused, archived and foreign workspaces.

| Pinned handler and effect | Signed-in Mac route |
| --- | --- |
| [Draw and CanMove](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Timeline.cs#L319-L399) expose a task caption and 8-point end handle. A checklist caption only opens the owner. | AccountPanel → AccountProjectTimeline.blockRow → [TimelineGesture](../../../Sources/Taskovsky/AccountTimelineDrop.swift). Keep the pinned caption as a second way to open detail. |
| [BindDrag, DateAt, Preview and Target](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Timeline.cs#L115-L258) subtract the grabbed day, scroll at the edge and update the preview. | AccountTimelineDrop.Grid → PersonalProjectTimeline.Placement.range → AccountProjectTimeline.feedback. Include hidden days of a clipped span. Clear feedback and suppress release on Escape or interruption. Reject a heading or pinned lane. |
| [CalendarTask.Reschedule](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarTask.cs#L95-L148) uses dayLane and keepTime. Clamp an earlier end, retain a due-only move and preserve the editing zone. | MacAccount.placeOnTimeline → PersonalTaskChange.timelinePlacement → [PersonalTaskDate.place](../../../Sources/TaskovskySync/PersonalTaskDate.swift) with calendarDay. Compare dates, reminders and the full remaining payload. |
| [PutTaskSelection](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L242-L260) checks the original and skips an identical result. [Server payload validation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L127-L179) checks endpoints and reminder anchors. | AccountClient.changeTask → ProfileReplica.changeTask → replaceTask. Recheck captured project, generation, session and task before writing. Verify dependent puts by [replay and fresh device](../../../scripts/check-parity-timeline.mjs). |

**Open dependency** · StageTaskSelection sends a series instance through EditOccurrence. The personal replacement guard excludes occurrences and linked heads. Retry that route when [occurrence editing](REPEAT2.md#repeat2-03) preserves scope and dependencies. Never substitute an ordinary task put.

Windows · `timeline-held-end-resize` · `timeline-held-end-resize-100` · `timeline-held-end-resize-compact-100`
