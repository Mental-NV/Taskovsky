# Test cases · Dates, times and reminders

[Fixture setup](fixtures.md) · [Recipes](README.md) · [TIME1](../../parity/groups/TIME1.md)

## Advance or delay a selection

For [TIME1-03](../../parity/groups/TIME1.md#time1-03) seed a fresh `batch-shift` child with `--batch-shift` or `--duplicate`. Point `TASKOVSKY_DISPOSABLE_FIXTURE` at the parent and `TASKOVSKY_ACCOUNT_CAPTURES` at an empty private directory. Check zero writes with `node scripts/check-parity-notes.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/batch-shift" --shift-initial`. Run `swift test --disable-sandbox --filter testBatchShift`.

Check the New York pair in Inspection log. Cancel, delay by one day from Due Date, Undo and repeat from the dedicated button. Check the original snooze after Undo. In Inbox select all four, reject Delay across the end of year 9999 and advance by one day. Repeat the reader with `--shift-replay`. Expect nine revisions and eight complete records after offline restart, a lost response and retry. Check the two different UTC movements, all-day endpoints and untouched undated row.

## Folded Inbox

Use a fresh `date-pilot` child seeded with `--date-pilot` or the child from `--duplicate`. Point `TASKOVSKY_DISPOSABLE_FIXTURE` at its parent. Run [testFoldedInboxDateGeometryAndEscape](../../../Tests/TaskovskyMacTests/InboxDateLayoutTests.swift). Check the first two tasks in order, input, completion targets and detail header in a titled window at 1440 and 1024 pt. Stage March 3, 2026, press Escape and recheck the geometry, selection and payloads. Verify zero writes with `node scripts/check-parity-calendar.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/date-pilot" --date-pilot`. Keep the generated marker private and verify uniqueness before any connected reference session. This diagnostic alone earns no score.

Use a fresh `dates` child with `--dates` for `testInboxHeaderStaysBelowAnActiveReminder`. At 581 pt in dark appearance, a local R-bell alert moves the composer down. Dismiss it and check the original position and unchanged outbox.

## Date button displacement

For [EXIT-01](../../parity/groups/EXIT.md) use a fresh `dates` child seeded with `--dates`. Host the actual [DetailDate control](../../../Sources/Taskovsky/AccountTaskDate.swift) for D-range in a disposable window. Capture the complete view, move the control 12 pt to the right without resizing, capture again and verify unchanged selection, payload and pending set. Require different opaque images at the same native size and rejection by the 2 pt geometry check. This negative control is separate from the [direct pairs](../../parity/history/date-pilot.md).

Run [testDateButtonDisplacement](../../../Tests/TaskovskyMacTests/DateButtonGeometryTests.swift) on macOS 14.4 or later with [fixture setup](fixtures.md) and an empty private output directory. Set `TASKOVSKY_ACCOUNT_CAPTURES` to that directory. Verify `date-shift.json` against both PNGs, then use the [comparator](../../../scripts/compare-parity.swift) and [geometry checker](../../../scripts/parity_visual.py). Keep control edges in points and image sizes in pixels for the [shift record](../../parity/evidence.md#record-a-reviewed-result).

For the unmeasured staged state first exercise an opaque test window with a translucent child. Allow only the test process's own two windows. A missing panel, transparency, changed bounds or refusal to acquire the scene blocks the diagnostic. Never replace an original with a composited image.

## Overnight range

For the `range` copy of `--dates`, use R-night. Change 12:45 AM to 01:15 after an invalid 27:15, cancel a start edit and the outer date panel, then save an end of 1:15 AM. Check the original 11:30 PM start and next-day end in Agenda, offline restart, lost reply, replay and the all-day range after Delete on Time. Expect two committed revisions and all other records unchanged.

## Dates and alerts

Use `--dates` for the year-end range, default duration, note, protected description, New York daylight saving transition, all-day interval, floating due-only task and individual reminder edits. The reminder cases include a protected task with a sibling rule, an overnight task with two possible anchors and a four-rule alert owner. Delivery tests inject the clock and a notification center. Isolated app launches do not contact the user’s system center. Verify system authorization, background alerts, lock-screen privacy and sound separately on a disposable signed installation.
