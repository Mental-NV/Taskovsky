# CAL3 · Course detail

P2 · Phase 6 · Fixture Calendar and scheduling · [Tracker](../tracker.md#cal3) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/CAL3.md)

Add course detail to owned events with timetables. Retain course configuration, occurrence index and archived indexes on full event saves. Use the existing navigation and alarm projection.

**Windows and Core** · [CourseDetails.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CourseDetails.cs) · [CalendarCourses.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarCourses.cs) · [CalendarSidebar.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Calendar/CalendarSidebar.cs) · [OwnedEvents.Calendar.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/OwnedEvents.Calendar.cs) · [OwnedEvents.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/OwnedEvents.cs)

**Account integration points** · [AccountEventEditor.swift](../../../Sources/Taskovsky/AccountEventEditor.swift) · [AccountWeekView.swift](../../../Sources/Taskovsky/AccountWeekView.swift) · [PersonalCalendarEvent.swift](../../../Sources/TaskovskySync/PersonalCalendarEvent.swift) · [AccountCalendar.swift](../../../Sources/TaskovskySync/AccountCalendar.swift)

Check course and lesson rules separately from single events.

**Other Apple references** · [CalendarPanels.swift](../../../Sources/Taskovsky/CalendarPanels.swift) · [TaskCalendarWorkspace.swift](../../../Sources/Taskovsky/TaskCalendarWorkspace.swift) · [MacReminderCoordinator.swift](../../../Sources/TaskovskyCore/MacReminderCoordinator.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="cal3-01"></a>

### CAL3-01 · Open course detail and move between lessons

Enter a scheduled lesson from Calendar, Today and Board. Traverse adjacent lessons by key, comparing week number, room, teacher and time. Return to the correct source row.

<details><summary>8 Windows case keys</summary>

`course-two-lesson-blocks` · `course-two-lesson-blocks-100` · `course-today-list-100` · `course-today-list-125` · `course-today-list-compact-100` · `course-today-board-100` · `course-today-board-125` · `course-today-board-compact-100`

</details>

<a id="cal3-02"></a>

### CAL3-02 · Archive a class or a course and suppress its alarm

Archive one class and later the whole course on separate fixtures. Check Tomorrow, Calendar and exactly one alarm per live lesson after restart. Restore and compare archived indices.

Windows · `course-archive-scope` · `course-archive-scope-100` · `course-archive-future-pointer-100`
