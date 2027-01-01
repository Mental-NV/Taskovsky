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

For [Calendar layers](../../../Tests/TaskovskyMacTests/CalendarOverlayTests.swift) seed the private child directories `calendar-layers` with `--calendar-layers` and `calendar-activity` with `--calendar-activity`, or use `--duplicate`. The first has the November 29 Month fixture. The second uses local today and yesterday for Agenda. Several kinds share an entity ID. Check visibility, scoped selection and restart, then run `node scripts/check-parity-calendar.mjs <child-directory>` on each account. It compares the cursor, empty changes and every entity by kind and ID. The [countdown tests](../../../Tests/TaskovskySyncTests/AccountCountdownTests.swift) use the digest of all moving holiday dates from the pinned Core calculator for 1901 through 2101.
