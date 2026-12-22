# Build and test

## Mac

From the repository root, run

```sh
swift test --disable-sandbox
./scripts/build-app.sh
```

For interactive checks, use a disposable workspace. The [fixture script](../../scripts/seed-qa-fixture.py) replaces the QA workspace and settings. Launch a separate instance so a running app cannot absorb the launch request.

```sh
python3 scripts/seed-qa-fixture.py
open -n build/Taskovsky.app --args --workspace /tmp/TaskovskyQA/workspace.json
```

For [Mac account tests](../parity/phase-0.md), add `--account` to an isolated `--workspace` launch to start at account entry. The device ID, marker and profiles live alongside the named file in a separate directory with the suffix `.account`. A saved account resumes on the next isolated launch for that same path. Sign out to remove the session credential. If you saved a manual proxy, clear all five fields in HTTP proxy mode, select No proxy and save at that origin before removing the disposable directory.

For the combined replica and Mac account suite, run [the seed script](../../scripts/seed-parity-fixture.mjs) with a new private directory outside the checkout and `--duplicate` against the pinned disposable service on 127.0.0.1 port 55433. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to that directory. The script seeds independent synthetic accounts for copy replay, search, task dates, repeating tasks, ordinary Mac tests, board capture, checklist transfer, section moves and grouped drops. The Assigned to Me test creates a separate owner and viewer. Use the same task ID in two joined lists and the personal Inbox. Confirm reassignment, membership loss with the order sheet open, and offline readback without a write to either joined list. The `pins` subdirectory or `--pins` starts with Completed empty. Pin it, sort by title, lose the accepted reply, unpin and pin again offline, move Trash before it, hide and restore Completed, then reopen. Check both pins, the saved sort, two completed IDs in manual order after moving a task, and the original project order. The `smart` subdirectory or `--smart` alone adds a default list, bottom overdue placement, hidden and archived examples, and tasks around midnight on November 29–30, 2026. Compare the eight views on each side, undo completion, capture on Tomorrow and drop the first accepted reply. Check that the restored default-list task has the November 30 date and the buoy description and other fields are unchanged. The `ending` subdirectory holds a separate base seed. In Quick Add start November 29, 2026. Reject 0, 10001 and November 28, cancel the ending edit, then apply a count of 2. Only November 30 is marked. Add a weekly rule through December 6. Reopen offline and lose a reply while advancing. Verify the weekly series finishes with two history rows, a null cursor and no third date. Check the original data and the daily rule independently. The `repeat` subdirectory holds an independent base seed. The Quick Add case creates daily and weekly series there, then drops a successful completion response before replay. For the sidebar use the separate `mini` copy of `--timeline`. Browse from November 2026 into January, select December 1 in the spillover row and return to November 29. Hide Inbox, check both dots disappear, restore all, hide all and reopen offline with only Inbox hidden. Check that the calendar visibility settings produce no server changes. Use `--calendar-preferences` with the March 21, 2026 Nowruz task. Start the week on Saturday and select Persian Calendar. With week numbers on, March 21 shows a week number in Month and Far in the English task picker. March 22 shows 2 in Month. Reopen offline and lose the first successful sync reply. Verify both preference records, the original task and the absence of a remote week-number switch. Regenerate the packed calendar data using `python3 scripts/generate-calendar-tables.py` with .NET 10 and the pinned sibling checkout. Use `--events` for the separate single-event account. Open the lamp event, check a no-op save, reject a reversed range and change it to December 2–3 without its reminder. Create an all-day event and a timed event. Snooze, reopen and dismiss. Move the timed event from 10:00 to 11:00. Drop the first sync reply, restart and verify the same request and receipt, two new IDs and the absence of the old snooze. The duplicate run uses a second `--timeline` account under `placement`. Resize the pier interval to 11:45, cancel another resize, extend the tide bar through Monday and move the gauge to Wednesday at 15:00. Hold the radio task at the day edge through a page change. Cancel, repeat and release, then check vertical scrolling, offline reopen and exactly four changed schedules. Use `--arrange` to schedule Check the desk at 08:15 on Monday, November 30, 2026. Cancel a second drag and restore the first schedule offline. Sync before dragging the first task to the tray, reopen offline and sync again. Check version 3 and the original payload including Markdown and tags. Use `--timeline` for the Sunday-first November 29 through December 1 boundary. Verify two overlapping floating tasks, two all-day dates, an unscheduled task, Calendar mode persistence and a single offline title change with original Markdown. In the same fixture, open November from Year, check December 1 in the spillover week, resize until November 29 shows overflow, and reopen Agenda offline with November 30 selected. Verify an empty day and unchanged record images. Use `--future` for Calendar previews. Check the March 13–14, 2027 New York transition with a synthetic notification center, toggle visibility and verify a single advance with no stored previews. Use `--linked` for the separate `linked` seed with a child, Markdown link, checklist, comment and two-chunk attachment. Start a counted series offline, advance once before sync, drop the start response, replay after reopening, then close the original and read back the bytes from a second device. Use `--search` by itself for the search fixture with tied titles, a protected description and two date boundaries. For the `range` copy of `--dates`, use R-night. Change 12:45 AM to 01:15 after an invalid 27:15, cancel a start edit and the outer date panel, then save an end of 1:15 AM. Check the original 11:30 PM start and next-day end in Agenda, offline restart, lost reply, replay and the all-day range after Delete on Time. Expect two committed revisions and all other records unchanged. Use `--dates` for the year-end range, default duration, note, protected description, New York daylight saving transition, all-day interval, floating due-only task and individual reminder edits. The reminder cases include a protected task with a sibling rule, an overnight task with two possible anchors and a four-rule alert owner. Delivery tests inject the clock and a notification center. Isolated app launches do not contact the user’s system center. Verify system authorization, background alerts, lock-screen privacy and sound separately on a disposable signed installation. Start each run with a fresh seed so the board rank changes cannot alter the list copy counts. Keep the credentials outside test reports. The [joined search fixture](../../Tests/TaskovskyMacTests/SharedSearchFixture.swift) creates its own owner and reader on the same disposable service for each run. Both lists use one task ID. Exercise assignment, comments, files, offline restart, a role change and removal at both points in the refresh.

The pinned server limits session refreshes to 30 per IP per minute. For a combined live run, allow a minute after earlier account tests, run the proxy test and wait about 30 seconds before starting the fresh combined suite. If HTTP 429 occurs, check the service log for rate limiting, allow the refresh window to reset and repeat on new data. The live Mac account tests can exhaust this window on their own. For a paced repeat keep the same fresh fixture for both commands, use complementary filters and compare the combined case names with the original run.

```sh
part='MacAccountTests.test(S|T|U|W)'
swift test --disable-sandbox --skip "$part" &&
    sleep 65 &&
    swift test --disable-sandbox --filter "$part"
```

Run [the proxy test](../../scripts/test-parity-proxy.mjs) with `node scripts/test-parity-proxy.mjs` on macOS only against the disposable fixture on 127.0.0.1 port 55433. It reads the pinned fault proxy from the adjacent TaskovskyNet checkout, starts it on a free loopback port and runs the opt-in Swift test with temporary credentials.

[`--workspace`](../../Sources/TaskovskyCore/IsolatedLaunch.swift) redirects data files. [Recent search terms](../../Sources/Taskovsky/SearchView.swift) still use standard preferences. Use synthetic data and avoid clearing personal search history.

## iPhone

Open the [Xcode project](../../TaskovskyMobile.xcodeproj), choose the `TaskovskyMobile` scheme and an installed iPhone simulator. Use Product → Test to run the scheme’s tests. For manual Debug checks, pass `--qa-session` followed by a fresh UUID from `uuidgen`. Reuse that UUID to check relaunch with the same [test data](../../Tests/Fixtures/Mobile/README.md).

To compile the app and test bundles on an Apple silicon Mac without running them, use a fresh output directory.

```sh
./scripts/build-ios-simulator-ci.sh "$(mktemp -d)"
```

<a id="ci-002"></a>

## Continuous integration

The [workflow](../../.github/workflows/macos-ci.yml) tests and packages the Mac app and compiles the iPhone simulator targets. It does not run iPhone tests or exercise the UI. Pull requests and pushes to `main` that only touch `docs/` or the root README skip automatic runs. A skipped workflow supplies no test result.
