# Calendar time zones · 2027-01-01

[CAL2-03](../groups/CAL2.md#cal2-03) · [Test recipe](../../spec/testing/calendar.md#additional-clocks) · [History](README.md)

## Candidate

Base `67e68e1`, [pinned TaskovskyNet](../README.md#pinned-inputs) unchanged. Tested on macOS 27.0.1 arm64, Xcode 27.3, Swift 6.4.4, .NET 10.0.404 and Node 26.14.0. The input trees exclude later documentation edits.

| Directory | Git tree |
| --- | --- |
| Sources | `4ba6f2f9f37cd8b2709efdd2c8cbab34257c27c5` |
| Tests | `e533ad667bdf9409988a71fee69f45dd872fe057` |
| scripts | `49d8ffa533b15f8b623ef1321fda6ab9445e62c4` |

## Verification

The checks used fresh fixtures. The Mac resolves all 597 names in NodaTime 3.2.2. Checked exclusions, order, invalid IDs, bounds, gaps, folds, offset changes, the first and last civil dates and the original editing zone. November Week retained its clocks offline, kept the prior saved file after a failed write and started with defaults on a separate profile. Independent readback confirmed the original cursor and all 47 records.

In Multi-day, Escape preserved the March 7 handover. A second drag moved it to March 8 at 11–12 device time. Retained the New York zone, unsupported content, priority, tags and focus estimate. Hid and restored the ordered clocks across restart, then removed the first. Dropped a successful reply and retried the identical request. A new client and the independent reader confirmed one task revision across 43 records.

On the signed release build, typed both city names, used Tab and Space to add and reorder, then hid both clocks with the keyboard. Reopened the sheet, moved Los Angeles down, made the rulers visible, removed Los Angeles and saved. Relaunch restored only New York and the local clock. Escape discarded Tokyo and returned focus to Filters. Independent readback again found zero changes across 47 records. At an ordering boundary the focused button becomes disabled. Tab then goes to visibility. The AppKit test traverses the native key loop at the popup and table boundaries.

The uninterrupted Mac run on a fresh duplicate fixture passed 1,364 XCTest cases and 49 Swift Testing cases. The one skipped opt-in proxy test passed separately, confirming a lost success and one replay after restart. All 30 independent service checks passed.

The signed package and deep strict signature verification passed. The six focused tests passed, including the keyboard and drag cases. Two fresh Arrange and keyboard runs passed. Inspected the AppKit Week, narrow rulers, Russian editor, failed save, drag preview, Escape and final placement. All 30 Python tests and the comparator self-test passed.

The pinned archive produced 30 codec and 74 semantic cases. The Apple codec test passed on Mac and iOS 26.5. Six contract tests and 34 disposable service tests passed. These do not exercise the Windows executable.

The iOS simulator build passed. On iPhone 17 with iOS 27.0, 211 MobileContracts, 281 sync tests including live checks and seven focused navigation tests passed. After changing the Year test, reran the four earlier navigation misses together on iOS 27.0. All passed. Board and Year also passed together on 26.5. Stopped the older iOS 27 run after 303 passes and four failures. A new full run started with these phone inputs. Broad navigation remains unproven.

## Findings

- In the first signed build, Calendar shortcuts consumed letters typed in Search. Suspend them while the filter sheets or mini calendar are open. AppKit typed m, w and 5 into Search and cancelled. Week, offset and clocks stayed unchanged. The next build exposed a second issue. Space reached the checkbox and move buttons without acting. Explicit keyboard activation fixed both on the signed build.
- A ruler width change cancelled the next gesture. Identical hover and idle frames exposed the missing preview. Restrict cancellation to an active drag. At 400 × 600 with four zones and Arrange open the first guide appeared again. Pan to reach outer clocks.
- In earlier signed runs checked noon labels, compact and zoomed Week, hidden order after restart, local and duplicate exclusions, alias lookup and the disabled fifth addition. All 47 records and the cursor were unchanged. A test missed a late search field editor. Wait for actual responder readiness.
- The first Calendar event and sort-order replay attempts made no write on the drop transport. A later client uploaded the queue. Arrange retained a pending write and the original version. As with [Upcoming Tasks](display.md#findings), sync can coalesce during a restored window’s refresh. The original failures lack enough tracing to confirm the cause. Isolate test transports and verify the pending queue and offline refresh before reconnecting. Check the actual writes and replies. The event, Upcoming Tasks and clock cases passed three fresh isolated runs. Arrange and sort order each passed twice.
- During window manipulation, the existing date test missed Return in the reminder editor after cancelling invalid input. No reminder was added and the snooze editor could not open. Two isolated reruns passed unchanged. Keep desktop interaction separate while running keyboard tests. Cause unproven.
- In the [previous build](display.md) on iOS 27, Board missed the note refusal once in three repeats. Held the short drag over the target and asserted the exact refusal and visible note. Board and the unchanged timed Calendar drop after Undo then passed four times each. The timed miss remains unexplained. The system color picker missed Sliders once and passed unchanged in isolation.
- Year failed twice on iOS 27. November 9 at y = 801–817 overlapped the floating Calendar tab at y = 779–827 despite reporting as hittable. Scroll the cell above the controls and verify clearance. Two fresh repeats passed. The older iOS 26.5 build passed all four original checks.
- The [Calendar reference](../design/calendar.md#additional-time-zones) needs owner review. All 47 [planned states](../evidence/CAL2-03.json) remain blocked. No matched score or gate credit. Check motion, device time-zone rules and Windows offsets, especially where laws have changed.
