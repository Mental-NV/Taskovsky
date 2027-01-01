# Test cases · Timeline

[Fixture setup](fixtures.md) · [Recipes](README.md) · [LINE1](../../parity/groups/LINE1.md)

## Placement

For Timeline placement, use a fresh `timeline-tray` child seeded with `--layouts` or `--duplicate` on its parent. Use the same two environment variables as for Inbox layouts. Run `swift test --disable-sandbox --filter testTimelineTray`. Inspect a held edge, a filtered header drop, Escape followed by movement, a rejected label drop and the last task dropped on a row. Compare the v3 snapshot from another device with `populated.json`. Expect Inbox layout Timeline and all-day starts on March 3 and 4, 2026 for `L-check` and `L-meter`. These three reach version 2. All five other entities remain unchanged. Use separate accounts for this test and layout switching.

## Navigation

For Timeline navigation, use a fresh `timeline-navigation` child seeded with `--layouts` or take it from `--duplicate`. With the same fixture and capture environment run `swift test --disable-sandbox --filter testProjectTimelineNavigation`. Exercise the [window test](../../../Tests/TaskovskyMacTests/ProjectTimelineNavigationTests.swift) on a signed-in synthetic account. Check fractional scroll through resize, first visible day through zoom, keyboard paging, picker Escape then Space, both March–April boundary views, weekday preference persistence and the Today reset. On a second device compare all eight v3 images to the seed. Only the setup change to Inbox layout should advance its version to 2.

## Display

For Timeline display, seed a new `timeline-display` child with `--timeline-display` or run `--duplicate` on a fresh parent. Set the fixture variable to the parent and point the capture variable at an empty directory. Run `swift test --disable-sandbox --filter testProjectTimelineDisplay`. Check the [window actions](../../../Tests/TaskovskyMacTests/ProjectTimelineDisplayTests.swift), priority order, first tag, empty sections, calendar week boundaries, keyboard focus, completed visibility, checklist ownership and profile restart. Run `node scripts/check-parity-timeline.mjs display "$TASKOVSKY_DISPOSABLE_FIXTURE/timeline-display"` after this test. The [reader](../../../scripts/check-parity-timeline.mjs) compares all nine v3 entities with the seed, allowing only the setup layout update. Use modes `tray` and `navigation` with their own fixture children after the corresponding tests.

## Section edits

For Timeline section edits, use `--timeline-sections` with the `timeline-sections` child or take it from a new `--duplicate` parent. With the same fixture and capture environment run `swift test --disable-sandbox --filter testProjectTimelineSection`. Verify a double-click, cancellation, invalid input, inserts, a cancelled delete, an empty deletion, moving completed work and trashing pinned and completed items. Test stale layout and invalid targets. After offline reopen and dropped-response replay run `node scripts/check-parity-timeline.mjs sections "$TASKOVSKY_DISPOSABLE_FIXTURE/timeline-sections"`. Compare the full payloads, ranks, versions and active column membership from the new device.

## Scheduled bars

For scheduled Timeline bars, seed a fresh `timeline-blocks` child with `--timeline-blocks` or use a new `--duplicate` parent. With the same environment run `swift test --disable-sandbox --filter testProjectTimelineBlock`. Check the day grip, clamping, pinned labels, held scroll, cancellation and restart at both tray widths. After replay run `node scripts/check-parity-timeline.mjs blocks "$TASKOVSKY_DISPOSABLE_FIXTURE/timeline-blocks"`. Both edited tasks must reach version 3 with only the expected date changes. Compare all nine records.
