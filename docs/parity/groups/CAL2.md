# CAL2 · Calendar display and detail

P1 · Phase 3 · Fixture Calendar and scheduling · [Tracker](../tracker.md#cal2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/CAL2.md)

Join visible overlays by scoped identity. Keep visibility, coloring and display zones local. Separate task previews from owned event detail and its archive semantics.

**Windows and Core** · [CalendarDisplayOptions.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarDisplayOptions.cs) · [CalendarSidebar.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarSidebar.cs) · [CalendarTimeZones.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarTimeZones.cs) · [CalendarViews.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarViews.cs) · [CalendarCourses.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarCourses.cs) · [OwnedEvents.Calendar.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/OwnedEvents.Calendar.cs)

**Account path** · [AccountCalendarSettings.swift](../../../Sources/Taskovsky/AccountCalendarSettings.swift) · [AccountCalendarSidebar.swift](../../../Sources/Taskovsky/AccountCalendarSidebar.swift) · [AccountCalendarOverview.swift](../../../Sources/Taskovsky/AccountCalendarOverview.swift) · [AccountCalendarPreference.swift](../../../Sources/TaskovskySync/AccountCalendarPreference.swift) · [AccountMiniCalendar.swift](../../../Sources/TaskovskySync/AccountMiniCalendar.swift)

**Other Apple references** · [CalendarAppearance.swift](../../../Sources/Taskovsky/CalendarAppearance.swift) · [CalendarTimeZoneSettings.swift](../../../Sources/Taskovsky/CalendarTimeZoneSettings.swift) · [CalendarPanels.swift](../../../Sources/Taskovsky/CalendarPanels.swift) · [CalendarFilterSelection.swift](../../../Sources/TaskovskyDomain/CalendarFilterSelection.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="cal2-01"></a>

### CAL2-01 · Show or hide a countdown and open its detail from Calendar

Seed a habit with reminder and check-in, a countdown and a focus record. Toggle each layer and activate its supported detail. Hidden layers leave no hit targets or duplicate occurrences.

Windows · `calendar-local-overlay-controls` · `calendar-local-overlay-controls-100`

<a id="cal2-02"></a>

### CAL2-02 · Apply Calendar visibility and item-display choices

Toggle list sources, completed rows, weekends, children, steps and future repeats. Compare filtered IDs, line wrapping, icons and colors before and after relaunch.

Windows · `calendar-item-icon-choices` · `calendar-item-icon-choices-100`

<a id="cal2-03"></a>

### CAL2-03 · Display a second local time zone

Add a second time-zone gutter, reorder and remove it. Cross a DST boundary. Check labels share the same instant, no schedule changed, and local visibility survives.

Windows · `calendar-week-second-zone` · `calendar-week-second-zone-100` · `calendar-week-second-zone-compact-100`

<a id="cal2-04"></a>

### CAL2-04 · Open event details, overflow and archive from Calendar

Open a crowded cell’s overflow and choose an event by ID. Archive, verify absence and restore. Check detail anchoring and keyboard focus back in the originating cell.

Windows · `calendar-month-event-overflow` · `calendar-month-event-overflow-100`
