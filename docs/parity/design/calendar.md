# Calendar

[Design index](README.md) · [Reference sessions](../ticktick-qa.md) · [Measurement rules](../verification.md#measurement-rules)

## Owned Calendar event scope

**2027-01-01 · [REPEAT2-04](../groups/REPEAT2.md#repeat2-04)** · TickTick 8.2.20 (922), English. List → Open Calendar showed the January 2027 heading. The adjacent toolbar buttons had no accessible event labels. File still offered Add Task, Search and Sync. The Window and Task menus exposed no owned event scope command. Checked keyboard and menu navigation.

**Provisional controls** · Keep Calendar in the rail and the active month above the rows. Show one event row per occurrence, with its own keyboard target. Open the existing event sheet from the row. Reuse the date editor’s Repeat pattern, a scope sheet with a staged return to Save, row actions and Calendar filters for archive and recovery. No subscription UI.

**Project owner review open** · Check the actual Agenda selector, private event creation, Repeat, scope choices, archive and recovery with comparable private dates. The accessibility surface did not identify a safe private event destination. An external calendar is outside this test. Retry with the owner when the private route and its controls are observable. Check keyboard return and motion in both languages. Keep [all four setups](../evidence/REPEAT2-04.json) blocked until reviewed and captured under the pilot.

## Calendar overlays

**2027-01-01 · [CAL2-01](../groups/CAL2.md#cal2-01)** · TickTick 8.2.20 (922), English. The List menu offered Calendar, Habit and Pomodoro. Opening Calendar displayed January 2027 with adjacent toolbar buttons lacking accessible labels. Tab left focus on the table. Window, Task and File offered no identifiable Calendar overlay switches. Opened Habit and Pomodoro from List. The latter showed its heading. Neither route exposed an identified Calendar layer or a private countdown destination.

**Mac adaptation pending review** · Use the Calendar rail selection, month heading and toolbar. Share five immediate visibility switches between Calendar filters and the display sheet. In the expanded display sheet, focus the Visibility tab first. Tab cycles through controls and Escape closes. Use separate keyboard targets and hints for same-title entries. Show countdown detail with a scrollable remark, habit detail on the selected owner day and focus history by record ID. Keep the Calendar behind the sheets for keyboard return. Stack habit actions when their translations exceed the row width. Omit paid cues.

**Project owner review open** · Recheck the interactive toolbar, private countdown, dated habit, focus record, layer switches, keyboard return, geometry and motion with the owner when these controls and comparable private data can be identified. Recheck both languages. Keep [both setups](../evidence/CAL2-01.json) blocked pending that access and the lossless pilot.

## Calendar display options

**2027-01-01 · [CAL2-02](../groups/CAL2.md#cal2-02)** · In TickTick 8.2.20 (922), List → Open Calendar showed the current month. Tab left focus on the table. The toolbar and Task menu did not identify switches for weekends, steps, appearance or icons. App Settings exposed Smart Lists and Appearance, including theme badges. Those settings did not establish an equivalent Calendar control.

**Pending owner review** · Calendar filters opens the [display sheet](../../../Sources/Taskovsky/AccountCalendarVisibility.swift). Use a compact sheet with keyboard-selectable Visibility, Appearance and Item icons tabs, immediately saved choices, accessible checkboxes and a fixed Close button. Restore focus to Filters on Escape. Use the same keyboard-accessible Mac choice fields as Timeline. Use SF Symbols for task, checklist, event, note, habit, focus and course. For countdowns use [system glyphs](../../../Sources/Taskovsky/CalendarCountdownGlyph.swift) keyed by the pinned catalog, the Mac app icon for `countdown_taskovsky` and literal text for custom icons. Omit upgrade cues. Recheck the [planned states](../evidence/CAL2-02.json) when the corresponding controls and private display data can be identified.

## Additional time zones

**2027-01-01 · [CAL2-03](../groups/CAL2.md#cal2-03)** · On relaunch in TickTick 8.2.20 (922) the Inbox was empty. Expanded sidebar headings and unrelated smart-list counts were visible. Settings → Date & Time described a time zone for tasks. List → Open Calendar opened January 2027. Tab stayed on the table. Neither the toolbar nor the Window or Task menu identified an additional time ruler. Restored Inbox and the prior sidebar state, checked them and quit. No preference or record changes and no saved frames.

**Pending owner review** · Map the pinned CalendarTimeZones dialog to a Mac sheet from Calendar filters. Keep the local ID, ordered selection, bounded moves, search, visibility and explicit Save or Cancel. Use a leading ruler in Day, Multi-day and Week with the local clock next to the grid. Allow the outer 56 pt columns to pan when pinning them would leave less than 110 pt for the day. Follow the Mac hour cycle independently of the interface language. Show the editing zone in task help. Keep the [planned states](../evidence/CAL2-03.json) blocked until the equivalent ruler and picker can be identified in a private reference setup and reviewed. No paid cues.

## Month overflow

**2027-01-01 · [CAL2-04](../groups/CAL2.md#cal2-04)** · TickTick 8.2.20 (922) opened Calendar from List. January 2027 appeared above the view. Neither Tab nor the File, Task and Window menus identified an owned event destination, overflow or event archive. File offered Add Task. No external calendar or unrelated record was opened or edited. Returned to the empty Inbox and verified the original sidebar order after relaunch.

**Pending owner review** · Use the Calendar heading, compact day control and local popover pattern. Include a localized date, scrollable rows and a visible keyboard selection. Retain the active Mac event sheet and restore focus to its originating day. Keep the event archive under Filters. Omit subscription cues. Retry the [blocked comparisons](../evidence/CAL2-04.json) when the owner can identify a private owned-event route and a safely populated Month. Verify actual keyboard order, placement, dismissal and motion before review.
