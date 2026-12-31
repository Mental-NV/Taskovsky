# CAL1 · Calendar navigation and scheduling

P0 · Phase 2 · Fixture Calendar and scheduling · [Tracker](../tracker.md#cal1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/CAL1.md)

Keep the seven existing renderers where they match. Feed tasks, owned events and computed occurrences through a common projection and use one validated schedule command. Keep an existing-task editor open if commit fails.

**Windows and Core** · [CalendarPane.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarPane.cs) · [CalendarViews.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarViews.cs) · [CalendarGestures.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarGestures.cs) · [CalendarArrange.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarArrange.cs) · [CalendarTask.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarTask.cs) · [AlternateCalendar.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/AlternateCalendar.cs) · [OwnedEvents.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/OwnedEvents.cs)

**Account path** · [AccountWeekView.swift](../../../Sources/Taskovsky/AccountWeekView.swift) · [AccountCalendarOverview.swift](../../../Sources/Taskovsky/AccountCalendarOverview.swift) · [AccountArrangeTray.swift](../../../Sources/Taskovsky/AccountArrangeTray.swift) · [AccountArrangePointer.swift](../../../Sources/Taskovsky/AccountArrangePointer.swift) · [AccountEventEditor.swift](../../../Sources/Taskovsky/AccountEventEditor.swift) · [AccountCalendar.swift](../../../Sources/TaskovskySync/AccountCalendar.swift) · [AccountArrange.swift](../../../Sources/TaskovskySync/AccountArrange.swift) · [PersonalCalendarEvent.swift](../../../Sources/TaskovskySync/PersonalCalendarEvent.swift)

**Other Apple references** · [TaskCalendarWorkspace.swift](../../../Sources/Taskovsky/TaskCalendarWorkspace.swift) · [CalendarGrid.swift](../../../Sources/Taskovsky/CalendarGrid.swift) · [CalendarViews.swift](../../../Sources/Taskovsky/CalendarViews.swift) · [CalendarPanels.swift](../../../Sources/Taskovsky/CalendarPanels.swift) · [CalendarScheduling.swift](../../../Sources/TaskovskyDomain/CalendarScheduling.swift) · [CalendarCardLayout.swift](../../../Sources/TaskovskyCore/CalendarCardLayout.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="cal1-01"></a>

### CAL1-01 · Navigate Day, Week and MultiDay at the selected date

Navigate Day, Week and MultiDay through Previous, Next, Today and jump. Return from task detail to the same day. Compare first weekday, header, time gutter and all-day band.

Windows · `calendar-week-timed-all-day`

<a id="cal1-02"></a>

### CAL1-02 · Navigate Month, MultiWeek, Year and Agenda

Drill from Year to Month. Cross a month boundary in MultiWeek and switch to Agenda. Compare selected day, spillover, headings, item ordering and retained scroll.

Windows · `calendar-month-boundary` · `calendar-month-boundary-100`

<a id="cal1-03"></a>

### CAL1-03 · Schedule an unscheduled task from the arrange tray

Filter Arrange, drag an unscheduled task into a slot and cancel a second drag. Unschedule the first. Confirm the same ID moves between tray and grid after offline reopen.

Windows · `calendar-arrange-drag` · `calendar-arrange-drag-100`

<a id="cal1-04"></a>

### CAL1-04 · Move and resize timed and all-day entries

Move and resize overlapping timed and all-day entries. Test edge navigation, quarter-hour rounding, lane conversion, midnight, DST, Escape and a failed save. Check identity, anchors, zone and duration.

Windows · `calendar-overlap-resize`

<a id="cal1-05"></a>

### CAL1-05 · Create or reschedule an owned Calendar event

Create owned timed and all-day events. Snooze and dismiss, then move a timed event. Retain the event ID across views and suppress stale snoozes.

Windows · `calendar-event-detail-reminder` · `calendar-event-detail-all-day` · `calendar-event-detail-reminder-compact`

<a id="cal1-06"></a>

### CAL1-06 · Respect the first weekday, week numbers and alternate calendar

Change the first weekday, week numbers and alternate calendar. Compare the same boundary dates in the picker and header after reopen in both locales. Stored Gregorian dates stay unchanged.

<details><summary>6 Windows case keys</summary>

`calendar-mini-week-numbers` · `ru-calendar-mini-week-numbers` · `calendar-mini-week-numbers-100` · `ru-calendar-mini-week-numbers-100` · `calendar-mini-week-numbers-compact` · `ru-calendar-mini-week-numbers-compact`

</details>
