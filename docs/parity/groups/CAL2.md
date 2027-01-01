# CAL2 · Calendar display and detail

P1 · Phase 3 · Fixture Calendar and scheduling · [Tracker](../tracker.md#cal2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/CAL2.md)

Join visible overlays by scoped identity. Keep visibility, coloring and display zones local. Separate task previews from owned event detail and its archive semantics.

**Windows and Core** · [CalendarDisplayOptions.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarDisplayOptions.cs) · [CalendarSidebar.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarSidebar.cs) · [CalendarTimeZones.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarTimeZones.cs) · [CalendarViews.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarViews.cs) · [CalendarCourses.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarCourses.cs) · [OwnedEvents.Calendar.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/OwnedEvents.Calendar.cs)

**Account path** · [AccountCalendarSettings.swift](../../../Sources/Taskovsky/AccountCalendarSettings.swift) · [AccountCalendarSidebar.swift](../../../Sources/Taskovsky/AccountCalendarSidebar.swift) · [AccountCalendarOverview.swift](../../../Sources/Taskovsky/AccountCalendarOverview.swift) · [AccountCalendarPreference.swift](../../../Sources/TaskovskySync/AccountCalendarPreference.swift) · [AccountMiniCalendar.swift](../../../Sources/TaskovskySync/AccountMiniCalendar.swift)

**Other Apple references** · [CalendarAppearance.swift](../../../Sources/Taskovsky/CalendarAppearance.swift) · [CalendarTimeZoneSettings.swift](../../../Sources/Taskovsky/CalendarTimeZoneSettings.swift) · [CalendarPanels.swift](../../../Sources/Taskovsky/CalendarPanels.swift) · [CalendarFilterSelection.swift](../../../Sources/TaskovskyDomain/CalendarFilterSelection.swift)

## Acceptance on Mac

[Acceptance rules](../verification.md#five-gates-per-mac-workflow) · [Calendar and owned events](../../spec/calendar.md) · [Tests](../../spec/testing/calendar.md) · [Design](../design/calendar.md)

<a id="cal2-01"></a>

### CAL2-01 · Show or hide a countdown and open its detail from Calendar

Seed a habit with reminder and check-in, a countdown and a focus record. Toggle each layer and activate its supported detail. Hidden layers leave no hit targets or duplicate occurrences.

Use [both setups](../evidence/CAL2-01.json) and the [Calendar observation](../design/calendar.md#calendar-overlays). The [first Windows test](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L13290-L13347) puts Harbor light test and Check the desk on November 29, 2026. Open Month and toggle the countdown in filters and display options. Confirm the task stays. Check initial states, compact focus and Escape, then open detail by the countdown key. Retest icon choices under [CAL2-02](#cal2-02). The [second test](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L13348-L13395) uses today in Agenda and yesterday’s check-in.

| Pinned handler | Mac account route and expected effect |
| --- | --- |
| [CalendarPane filters](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarPane.cs#L225-L244) and [SetDisplayToggle](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarDisplayOptions.cs#L98-L123) | [AccountWeekView](../../../Sources/Taskovsky/AccountWeekView.swift) → Calendar filters → Show countdowns or Calendar display options → Visibility. [MacAccount](../../../Sources/Taskovsky/MacAccount.swift) checks the active session and v3, then saves [account navigation](../../../Sources/Taskovsky/AccountNavigation.swift) immediately. Default on. Escape retains the saved choice. |
| [ScheduledCalendarItems](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarPane.cs#L340-L367), [sidebar markers](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarSidebar.cs#L161-L170) and [CalendarTask](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarTask.cs#L17-L30) | [AccountCalendarPage](../../../Sources/TaskovskySync/AccountCalendar.swift) uses one entry per visible countdown date. [Mini calendar](../../../Sources/TaskovskySync/AccountMiniCalendar.swift) shares visibility and excludes courses. Hidden rows have no target. A task and a countdown may share the same ID. Only the task can be dragged. |
| [CountdownDates](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/CountdownDates.cs#L25-L115) and [CountdownHoliday](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/CountdownHoliday.cs#L21-L74) | [AccountCountdown](../../../Sources/TaskovskySync/AccountCountdown.swift) separates all-day occurrences from the live current target. Apply civil-day recurrence, owner-zone boundaries, leap dates, moving holidays, elapsed time, count direction, day one and birthday age. |
| [Open](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarPane.cs#L418-L425), [OpenCountdownDetail](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ActivityWindow.cs#L18-L24) and [LoadItem and Paint](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Countdown/CountdownDetail.xaml.cs#L24-L47) | Active Calendar → select a bar with click, Return or Space → flush the previous task draft → revalidate the source, range and occurrence → [detail](../../../Sources/Taskovsky/AccountCountdownPanel.swift). Check title, [summary](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Countdown/CountdownPane.xaml.cs#L57-L72), target, age, zone, remark and close. Opening and dismissing issue no countdown write. |
| [Server payload rules](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L28-L34) and [relationships](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L290-L318) | Seed [synthetic records](../../../scripts/seed-parity-fixture.mjs) on the disposable service. The [independent reader](../../../scripts/check-parity-calendar.mjs) checks the cursor and complete records by kind and ID. Neither reader establishes Windows interoperability. |
| [AddActivityOverlays](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarPane.cs#L399-L417) and [CalendarItems](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/HabitTracking.cs#L181-L202) | [Calendar filters](../../../Sources/Taskovsky/AccountCalendarFilters.swift) and Visibility use the same profile choices. [Activity layers](../../../Sources/TaskovskySync/AccountCalendarActivity.swift) resolve completed tasks, habit dates and focus intervals. Omit habit and focus markers in the sidebar. |
| [OpenCalendarActivity](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Habits.cs#L18-L30) and [History](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ActivityWindow.Time.cs#L47-L69) | MacAccount flushes the task editor and checks the session, range, layer, day and image. [Detail](../../../Sources/Taskovsky/AccountActivityPanel.swift) opens the selected habit day or exact focus ID without a write. |
| [Day commands](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Habits/HabitDetail.cs#L31-L41), [QuickCheck and ChangeRecord](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Habits/HabitDetail.cs#L191-L235), [Record](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/HabitTracking.cs#L95-L105) and [server checks](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L312-L320) | [PersonalHabitDay](../../../Sources/TaskovskySync/PersonalHabitDay.swift) checks dates, quantities, log, source and previous payload. [PersonalSync](../../../Sources/TaskovskySync/PersonalSync.swift) queues one private day key, keeps its original goal and unit, and replays the same request after a lost reply. |

**Remaining work** · Recheck the full habit destination and statistics with [HAB2](HAB2.md), focus history editing with [FOCUS2](FOCUS2.md) and countdown commands with [COUNT1](COUNT1.md). Complete display tabs and appearance under [CAL2-02](#cal2-02).

Windows · `calendar-local-overlay-controls` · `calendar-local-overlay-controls-100`

<a id="cal2-02"></a>

### CAL2-02 · Apply Calendar visibility and item-display choices

Toggle list sources, completed rows, weekends, children, steps and future repeats. Compare filtered IDs, line wrapping, icons and colors before and after relaunch.

[Source and visibility test](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L13225-L13287) · Start in Week. Filter each list independently. Turn on completed tasks, dated steps and future repeats. Turn off weekends and subtasks. Choose the task icon, Modern and By priority. Check the same targets and persisted choices after restart. Restoring the second list restores only its matching rows.

[Month icon test](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L13310-L13345) · Use November 29 from CAL2-01. Open [DisplayOptions](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarDisplayOptions.cs#L67-L122) through Calendar filters. Check icon defaults, all six exercised kinds and the seventh Course control at compact size. Test arrow keys across tabs, Escape back to Filters and a live countdown target. [ScheduledCalendarItems](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarPane.cs#L343-L367) owns eligibility. [TaskBar](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarGestures.cs#L181-L207) and [overflow](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarViews.cs#L451-L477) apply display choices. Keep every setting in the active profile and verify no service writes.

Windows · `calendar-item-icon-choices` · `calendar-item-icon-choices-100`

<a id="cal2-03"></a>

### CAL2-03 · Display a second local time zone

Add a second time-zone gutter, reorder and remove it. Cross a DST boundary. Check labels share the same instant, no schedule changed, and local visibility survives.

Windows · `calendar-week-second-zone` · `calendar-week-second-zone-100` · `calendar-week-second-zone-compact-100`

<a id="cal2-04"></a>

### CAL2-04 · Open event details, overflow and archive from Calendar

Open a crowded cell’s overflow and choose an event by ID. Archive, verify absence and restore. Check detail anchoring and keyboard focus back in the originating cell.

Windows · `calendar-month-event-overflow` · `calendar-month-event-overflow-100`
