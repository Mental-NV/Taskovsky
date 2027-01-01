# Test cases · Repeating tasks and events

[Fixture setup](fixtures.md) · [Recipes](README.md) · [REPEAT1](../../parity/groups/REPEAT1.md) · [REPEAT2](../../parity/groups/REPEAT2.md)

## Endings

The `ending` subdirectory holds a separate base seed. In Quick Add start November 29, 2026. Reject 0, 10001 and November 28, cancel the ending edit, then apply a count of 2. Only November 30 is marked. Add a weekly rule through December 6. Reopen offline and lose a reply while advancing. Verify the weekly series finishes with two history rows, a null cursor and no third date. Check the original data and the daily rule independently.

## Quick Add

The `repeat` subdirectory holds an independent base seed. The Quick Add case creates daily and weekly series there, then drops a successful completion response before replay.

## Linked series

Use `--linked` for the separate `linked` seed with a child, Markdown link, checklist, comment and two-chunk attachment. Start a counted series offline, advance once before sync, drop the start response, replay after reopening, then close the original and read back the bytes from a second device.

## Workdays and Skip

For workday series and Skip, seed a fresh `repeat-skip` child using `--repeat-skip` or use `--duplicate`. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to the parent. Run `testWorkdayTaskCreation`, `PersonalTaskRepeatTests` and `testSkipOccurrence`. Check `node scripts/check-parity-repeat.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/repeat-skip"`. Use a separate signed app fixture for manual checks. For the generated harbor series, run the reader with `--future` after skipping January 29 and `--both` after also skipping January 28. Use `--current` on a separate fresh fixture if skipping January 28 first.

## Calendar patterns

For [calendar pattern tests](../../../Tests/TaskovskyMacTests/CalendarPatternTests.swift), seed a fresh `repeat-patterns` child using `--repeat-patterns` or use `--duplicate`. Run `swift test --disable-sandbox --filter 'testCalendarPattern|PersonalTaskRepeatTests'` with the fixture parent set. Check `node scripts/check-parity-repeat.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/repeat-patterns" --patterns`. The separate `--leap` check uses a signed-app profile with Leap day maintenance starting January 1, 2027, yearly February 29 with count four and the current occurrence skipped once.

## Repeat anchors

For [anchor and ending tests](../../../Tests/TaskovskyMacTests/RepeatAnchorTests.swift), seed a fresh `repeat-anchors` child with `--repeat-anchors` or use `--duplicate`. Run `swift test --disable-sandbox --filter 'testRepeatAnchor|PersonalTaskRepeatTests'` with the fixture parent set. Check `node scripts/check-parity-repeat.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/repeat-anchors" --anchors`. For a separate signed-app profile choose Daily by completion for Read the tide recorder, set the inclusive limit to tomorrow, save, complete once and use `--until`. Run the interactive steps on the same local day and zone. Fixed-instant tests exercise the midnight and offset boundaries.

## Occurrence scope

For [occurrence scope tests](../../../Tests/TaskovskyMacTests/OccurrenceScopeTests.swift), seed the `repeat-scope` child with `--repeat-scope` or use `--duplicate`. Run `swift test --disable-sandbox --filter 'testOccurrenceScope|testOccurrenceEdit'` with the fixture parent set. Verify `node scripts/check-parity-repeat.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/repeat-scope" --scope`. Use another disposable account for `--detach`. In the signed app rename the current Inspect ferry mooring occurrence to Inspect only the Friday mooring, apply This occurrence, sync and compare the saved head and detached task.

## Owned events

For [owned Calendar events](../../../Tests/TaskovskyMacTests/OwnedEventTests.swift), use two separate private child accounts, `owned-event` and `owned-event-drag`. Seed both with `--owned-event` or use the complete `--duplicate` fixture. Run `swift test --disable-sandbox --filter testOwnedEvent` with the fixture root in `TASKOVSKY_DISPOSABLE_FIXTURE`. Run [check-parity-repeat.mjs](../../../scripts/check-parity-repeat.mjs) with each child directory followed by `--event` or `--event-drag` respectively. Expect five changes on the archive, restore and three-scope path and three on the move, stop and delete path. Compare every version and unchanged record.
