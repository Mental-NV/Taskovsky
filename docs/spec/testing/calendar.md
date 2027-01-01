# Test cases · Calendar and overlays

[Fixture setup](fixtures.md) · [Recipes](README.md) · [CAL1](../../parity/groups/CAL1.md) · [CAL2](../../parity/groups/CAL2.md)

## Sidebar

For the sidebar use the separate `mini` copy of `--timeline`. Browse from November 2026 into January, select December 1 in the spillover row and return to November 29. Hide Inbox, check both dots disappear, restore all, hide all and reopen offline with only Inbox hidden. Check that the calendar visibility settings produce no server changes.

## Preferences

Use `--calendar-preferences` with the March 21, 2026 Nowruz task. Start the week on Saturday and select Persian Calendar. With week numbers on, March 21 shows a week number in Month and Far in the English task picker. March 22 shows 2 in Month. Reopen offline and lose the first successful sync reply. Verify both preference records, the original task and the absence of a remote week-number switch. Regenerate the packed calendar data using `python3 scripts/generate-calendar-tables.py` with .NET 10 and the pinned sibling checkout.

## Single events

Use `--events` for the separate single-event account. Open the lamp event, check a no-op save, reject a reversed range and change it to December 2–3 without its reminder. Create an all-day event and a timed event. Snooze, reopen and dismiss. Move the timed event from 10:00 to 11:00. Drop the first sync reply, restart and verify the same request and receipt, two new IDs and the absence of the old snooze.

## Move and resize

The duplicate run uses a second `--timeline` account under `placement`. Resize the pier interval to 11:45, cancel another resize, extend the tide bar through Monday and move the gauge to Wednesday at 15:00. Hold the radio task at the day edge through a page change. Cancel, repeat and release, then check vertical scrolling, offline reopen and exactly four changed schedules.

## Arrange

Use `--arrange` to schedule Check the desk at 08:15 on Monday, November 30, 2026. Cancel a second drag and restore the first schedule offline. Sync before dragging the first task to the tray, reopen offline and sync again. Check version 3 and the original payload including Markdown and tags.

## Boundary and overflow

Use `--timeline` for the Sunday-first November 29 through December 1 boundary. Verify two overlapping floating tasks, two all-day dates, an unscheduled task, Calendar mode persistence and a single offline title change with original Markdown. In the same fixture, open November from Year, check December 1 in the spillover week, resize until November 29 shows overflow, and reopen Agenda offline with November 30 selected. Verify an empty day and unchanged record images.

## Future dates

Use `--future` for Calendar previews. Check the March 13–14, 2027 New York transition with a synthetic notification center, toggle visibility and verify a single advance with no stored previews.

## Calendar overlays

For [Month](../../../Tests/TaskovskyMacTests/CalendarOverlayTests.swift) and [Agenda](../../../Tests/TaskovskyMacTests/CalendarActivityTests.swift), use `--duplicate` or seed these private children under `TASKOVSKY_DISPOSABLE_FIXTURE`. Use a fresh root for each replay run. Keep the device civil date stable between seeding and testing.

| Child and seed option | Expected result |
| --- | --- |
| `calendar-layers --calendar-layers` | On November 29, 2026 hiding a countdown keeps the same-ID task. |
| `calendar-activity --calendar-activity` | Today’s 08:35 habit, yesterday’s check-in, a focus minute and a countdown have independent targets. Toggle in both controls. Open with pointer and keyboard. Cancel a log, close, relaunch and check choices and focus. |
| `calendar-check-in --calendar-activity` | Reject an invalid log. Check in, reject a stale selection, undo, restart offline and replay a lost receipt. Only today’s check-in advances through versions 1 and 2. |

For [display options](../../../Tests/TaskovskyMacTests/CalendarDisplayTests.swift), also seed `calendar-display --calendar-display`. Start on Thursday of the fixture week. Hide Harbor inspections, restore it and hide Pilot notes. Enable completed, dated steps and future occurrences. Hide weekends and children. Check both same-ID steps, their distinct owners, tag fallback, Modern, By priority, task icons and restart. Restore Pilot notes. In `calendar-layers`, check all tabs at compact width, Escape focus and the live countdown target. Test interrupted preference writes only on a disposable profile. The [shared cases](../../../Tests/TaskovskySyncTests/AccountCalendarDisplayTests.swift) include an interior weekend and both civil date limits.

Run `node scripts/check-parity-calendar.mjs <child-directory>` for each read-only account. Append `--habit-replay` only for `calendar-check-in`. Compare every entity, change group and sequence. The [activity tests](../../../Tests/TaskovskySyncTests/AccountCalendarActivityTests.swift) cover calendars, reminders and quantities. The [countdown tests](../../../Tests/TaskovskySyncTests/AccountCountdownTests.swift) check moving holidays against the pinned Core digest for 1901 through 2101.

## Additional clocks

Run the [projection tests](../../../Tests/TaskovskySyncTests/AccountCalendarZoneTests.swift) and [Mac account tests](../../../Tests/TaskovskyMacTests/CalendarZoneTests.swift) with a fresh duplicate fixture. For isolated runs, seed both child directories under the same fixture root.

| Directory and seed switch | Test | Independent readback switch |
| --- | --- | --- |
| `calendar-clocks --timeline` | November 29, 2026. Add New York, check December heading, four items, order, alignment, 510 × 600 and 1440 × 900 layouts, midnight scroll, Arrange, Escape, stale session, failed save and restart. | `--clocks` |
| `calendar-zones --calendar-zones` | March 7, 2026. Move Los Angeles before New York. Cancel the offline handover drag, then drop on March 8 at 11. Check the one-hour duration, editing caption, March 9 noon, hidden order after restart and removal. Lose a reply and retry. | `--zone-replay` |

Run `node scripts/check-parity-calendar.mjs <child-directory> <switch>` with the same device zone used for seeding. Require an unchanged cursor for the first account and exactly one task revision for the second. Compare complete payloads, including unsupported formatting and unrelated records.

## Month overflow

Seed the [disposable service](fixtures.md) in two directories. Use `--calendar-overflow` for the [two AppKit tests](../../../Tests/TaskovskyMacTests/CalendarOverflowTests.swift) and `--calendar-overflow-today` for the signed app. Run the following commands with a new `qa` directory. In the combined suite, `--duplicate` already seeds the first account.

```sh
node scripts/seed-parity-fixture.mjs "$qa/calendar-overflow" --calendar-overflow
node scripts/check-parity-calendar.mjs "$qa/calendar-overflow" --overflow
TASKOVSKY_DISPOSABLE_FIXTURE="$qa" swift test --disable-sandbox --filter testMonthOverflow
node scripts/check-parity-calendar.mjs "$qa/calendar-overflow" --restored
```

For the signed account use the same reader on its separate directory. Run `--overflow` before any change, `--archived` after sync and `--restored` after the second sync. Require exactly zero, one and two revisions respectively and check all 14 records.

On November 29, 2026, then on the current date, place twelve ordered all-day events in Month. The first two share the title Daily briefing. Harbor check 2 through 11 follow. Include the Inspection log list. Check the complete [plan](../../parity/evidence/CAL2-04.json) at the right edge, at 510 × 600 and after resizing.

1. Open More. Check date, hidden count, all twelve IDs, order, default icon absence and Escape. Enable the event icon in Display and reopen. Select the second briefing, change its title and cancel. No task or event changes.
2. Reopen with Return, check first focus, move down eleven times, verify scrolling and open Harbor check 11. Close and check Return reopens the same day. Check focus and clipping in both languages.
3. Archive only the second briefing. Check the first stays visible, the selected ID disappears and the archive persists offline. Reject stale data and paused writes. Drop a successful response, retry the same request and inspect the service independently.
4. Use a fresh client to open Filters → Archived Calendar items. Close unchanged, reopen, restore the selected record and check the empty state. Verify the original schedule and identity, the explicit false archive flag, unchanged neighbors and the restored Month order after relaunch.
