# Test cases · Dates, times and reminders

[Fixture setup](fixtures.md) · [Recipes](README.md) · [TIME1](../../parity/groups/TIME1.md)

## Overnight range

For the `range` copy of `--dates`, use R-night. Change 12:45 AM to 01:15 after an invalid 27:15, cancel a start edit and the outer date panel, then save an end of 1:15 AM. Check the original 11:30 PM start and next-day end in Agenda, offline restart, lost reply, replay and the all-day range after Delete on Time. Expect two committed revisions and all other records unchanged.

## Dates and alerts

Use `--dates` for the year-end range, default duration, note, protected description, New York daylight saving transition, all-day interval, floating due-only task and individual reminder edits. The reminder cases include a protected task with a sibling rule, an overnight task with two possible anchors and a four-rule alert owner. Delivery tests inject the clock and a notification center. Isolated app launches do not contact the user’s system center. Verify system authorization, background alerts, lock-screen privacy and sound separately on a disposable signed installation.
