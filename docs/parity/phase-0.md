# Phase 0 evidence

[Roadmap](roadmap.md) · [Verification](verification.md) · [Shared checks](groups/EXIT.md)

## Baseline and disposable service

On 2026-12-20 Apple `main` at `8abfe1f` included `ffa49681`. TaskovskyNet `master` matched `b4c6ce0533d97a83ac60b3f542e4bbab5270cf59`. All reference builds, generated files and service state used a private temporary archive of that commit. Local logs are under `build/parity/8abfe1f/`. These prerequisite results confer no release credit.

| Check | Observation |
| --- | --- |
| Apple silicon, macOS 27.0.1, Xcode 27.3, Swift 6.4.4 | Mac package passed 942 XCTest cases and 49 Swift Testing cases. The locally signed app built. |
| iPhone 17, iOS 27.0 simulator | Compile-only script built the app and both test bundles. 210 MobileContracts tests passed. See the separate baseline failures below. |
| Pinned vectors | Both the Mac and iOS reference harness passed 30 shape and 74 semantic cases. |
| .NET SDK 10.0.404, PostgreSQL 18.7, Node 26.14.0 | Server built in locked mode, migrated and reported ready. Six contract tests and all 34 tests across the six serial integration suites passed. |
| Windows build and visual proof | No Windows desktop here. Locked restore on macOS reported NU1004 for Windows without a RID and Core with win-x64. Retry on Windows x64 with .NET Framework 4.6.2 targeting pack, Windows SDK 10.0.26100.0 and VS 2022 C++ x64 tools required by SmartDate. Run the normal pinned executable twice per configuration. No reference frames or pixel scores. |

There was no Docker engine for `postgres.ps1`. A fresh native PostgreSQL 18 cluster used SCRAM on 127.0.0.1 port 55432, a private socket directory and a new taskovsky_dev database. The unchanged `src/Server/tools/fixture.ps1` ran migrate and serve on port 55433 with test-only register, login and loginIp limits of 500. No default-throttle coverage is claimed.

## Recreate the synthetic account

Start the [isolated fixture](verification.md#commands-for-implementation-changes) on the ports above. Only run the [seeder](../../scripts/seed-parity-fixture.mjs) against this disposable service. It creates a new random account and device, uses the real Inbox and saves private credentials and snapshots in a new directory outside the checkout. Never publish those files. Dispose of the entire test deployment and private directory after testing.

```sh
qa=$(mktemp -d)
node scripts/seed-parity-fixture.mjs "$qa/account"
```

The seeder read v1, upgraded through v2 and v3, replayed the first batch, checked rejection of an unknown field on all 19 personal kinds and compared a second device snapshot. Two fresh runs each returned 41 images. Reusing an output directory failed before registration. The script uses HTTP directly. Windows and Apple authorship remain unproven.

For EXIT-01 and EXIT-02 use en-US and ru-RU, light appearance, America/New_York, presentation clock 2026-03-02 09:00 local and real authentication time. Select A-board, A-root and fold its five-level branch locally. Check A-note with the same title, A-Inbox in the service Inbox, A-line, A-range, A-due, A-slot0 and A-slot1. The generated A-daily has a skipped index and a split at index 3. The split successor uses a fixed UUID as required by EditOccurrence. A-evening links A-journal. Other fixtures include a paused timer, overnight history, a course and a two-chunk comment file. No UI clock, folds or display configuration have been applied by the seeder. Fixture B, restores and performance runs remain open.

## Personal replica

Fixture milestone `f64fac9` is on main. The next change adds [TaskovskySync](../../Sources/TaskovskySync) to Core and the phone link graph. The app stores still serve only their existing local documents. The [generator](../../scripts/generate-sync-contract.py) reads the three schema files from Git objects at the pin. The [test vectors](../../Tests/TaskovskySyncTests/Fixtures/vectors.json) contain the generated cases followed by the semantic cases. Snapshot fixtures use synthetic data with the opaque cursor, generation and Inbox ID replaced by fixed test values.

Recreate the disposable account above, then run the following from the Mac repository. The service test changes this account. Without the fixture environment variable that one test skips. The [iOS harness](../../scripts/test-sync-ios.sh) isolates the package from the AppKit executable because the generated TaskovskySync product scheme has no test action.

```sh
python3 scripts/generate-sync-contract.py
git diff --exit-code -- Sources/TaskovskySync/PinnedContract.swift
TASKOVSKY_DISPOSABLE_FIXTURE="$qa/account" swift test --disable-sandbox
SIMULATOR_UDID="$SIMULATOR_UDID" scripts/test-sync-ios.sh
```

- [Codec checks](../../Tests/TaskovskySyncTests/ContractTests.swift) cover all 104 reference vectors, all 19 kinds, version isolation, unknown fields, optional data, scope, command envelopes, exact text, negative numbers and origins.
- [SQLite checks](../../Tests/TaskovskySyncTests/ReplicaTests.swift) cover staged pages, restart, duplicate and unexpected continuations, unknown-field pause, Inbox identity, backup, rollback, parked conflicts, generation replacement and receipts ahead of the cursor.
- [Live test](../../Tests/TaskovskySyncTests/ServiceTests.swift) used the same PostgreSQL service. Reopening after enqueue and discarding the first successful reply yielded byte-identical retry and one new task. Another Swift device edited it. A stale title change parked a draft and a fresh device read version 2. Two 100-write batches and a subsequent write crossed a 200-image boundary. A new profile fetched the paged snapshot. All prior payloads survived the initial title round trip.
- Scope is a plain unscheduled personal Inbox create and an isolated title replacement, one pending put per record. The actor still needs session ownership and a worker. Consecutive edits of a queued item, full cross-field validation, rank rebalancing, recovery UI, system termination, real restore and Windows round trips remain open. A database reopen here used another SQLite connection. No native offline restart or visual score is claimed.

Local evidence under `build/parity/engine/` includes 1,003 passing Mac tests with the live fixture enabled, a signed release app, iPhone compile-only build, 210 MobileContracts tests and both RootLabelRemoval navigation tests passing on iPhone 17 Pro Max with iOS 26.5. The separate iOS harness passed 11 offline tests and skipped the opt-in PostgreSQL test. The full iPhone 16 Pro navigation run started on the earlier engine build, before a payload-handling refactor. It is outside this library result and remains unverified. No iPhone UI code changed.

## Mac account entry and Inbox

Base commit `3c79046`. This is a phase 0 dependency for [GUIDE1-03](groups/GUIDE1.md#guide1-03), [SET3](groups/SET3.md), [OPS1-02](groups/OPS1.md#ops1-02) and [CAP1](groups/CAP1.md). All workflow gates remain open. Native logs, test output and hosted AppKit captures are under `build/parity/entry/` outside the baseline.

The reference routes are `client/Windows/Shell.xaml` AccountPanel, `Shell.xaml.cs` OnAuthenticate, `Shell.Settings.cs` RunAccountCommand, `Shell.Maintenance.cs` CheckWorkspaceConnection and `client/Core/TaskovskyProfile.cs` SignIn, Resume, Snapshot and CloseAsync. Capture follows `Shell.CaptureDefaults.cs` and `Replica.CaptureDefaults.cs` for priority and placement. On Mac a fresh installation starts at sign-in. Settings and the File menu provide entry from a local document. Open Local Workspace explicitly returns to the local adapter. Keychain holds the refresh secret. Local JSON documents, account databases and isolated QA paths are separate. The Mac adaptation uses a native password field and alerts, a signed-in account menu and Settings. Raw Markdown is readable. The complete task shell and rich editor are still pending.

Use the earlier fixture instructions and a new absolute file path. With `--workspace "$qa/mac/workspace.json" --account` the isolated release app starts at account entry without creating the local document. Omit `--account` to test an existing local file or a saved account. The live tests create synthetic accounts, including a v1 account for testing both explicit upgrades. Use a fresh seeder output for each full Mac run. Optional `TASKOVSKY_ACCOUNT_CAPTURES` points at an existing empty folder for PNGs. The Mac tests also use throwaway Keychain entries. On the simulator the sync harness skips live service tests.

### Native observations

The isolated app used English controls on macOS, normal system time and a disposable HTTP relay on 127.0.0.1 port 55435 to the pinned fixture. No Windows captures, masks or score. Across the entry builds the following were observed.

- Tab moved from server through email to password. Return with a short password showed validation and returned focus to the cleared secure field. While the registration request was held, the form disabled its inputs. Escape canceled with no active marker. Retry created a v3 account with an empty service Inbox.
- Undo cleared unsubmitted text. Return saved a Unicode task offline. Detail opened and Escape dismissed it. The saved outbox had a 572-byte frozen write. After forced process termination and relaunch without `--account`, the same ID was pending and readable offline.
- The relay discarded the first successful write response after HTTP 200. Manual retry sent the same mutation hash. The outbox emptied. Another HTTP device read exactly one task at version 1 in the assigned Inbox. It replaced the content at version 2. Mac pulled the raw Markdown with Cyrillic, emoji and exact CRLF and LF. The first manual test request lacked `dependsOn` and correctly returned 400. The corrected request included the empty array. This is HTTP authorship. Windows read and edit are unproven.
- Escape canceled a switch. Offline sign-out cleared the marker and retained a second queued task. Returning to the local document left its original bytes unchanged.
- After sign-in from local Settings the same second ID reached the server, leaving zero queued writes. Online sign-out from Settings revoked the session with 204. The File menu and new-item commands returned in local mode. Automation exposed the Sign in item but could not activate that menu item (invalid accessibility element, -10005). Retest by hand or with a working application menu driver.
- The readiness route displayed checking, Cancel, Retry, unavailable on a simulated 503, no connection on a dropped transport and ready when the relay recovered. In the final keyboard check, focus moved to Cancel. Space canceled and moved focus to Retry, Return repeated the request and Escape dismissed the status and restored focus to Check connection. [Tests](../../Tests/TaskovskySyncTests/AccountClientTests.swift) also cover malformed readiness data, interleaved session attempts, offline cache, Keychain rotation, duplicate registration, wrong password, upgrades and a stale session after switching users.

### Checks and next steps

[Mac account tests](../../Tests/TaskovskyMacTests/MacAccountTests.swift) resize a hosted view through 1140, 946, 945, 582, 581 and 400 points at 2×. The 400-point case is square. The 581-point case uses dark appearance. Inspecting the compact captures caught a horizontal rule through the overlay, fixed by using a vertical leading border. Relaunch also exposed a missing File menu after switching to local mode. The command groups now observe the workspace change. Native text Undo was exercised before submission. Undo of a committed account edit, explicit reduced-motion testing, 1× and paired visual comparisons are open.

With fresh synthetic data, 965 XCTest cases and 49 Swift Testing cases passed on Mac, including the live account and replay tests. The release build passed strict signature verification. The iPhone compile-only build passed, as did the iPhone 17 Pro Max iOS 26.5 run with 210 MobileContracts tests and two RootLabelRemoval navigation tests. The iOS sync harness passed 14 offline tests with four live cases skipped. The full navigation suite remains unverified on this revision. No iPhone view or Windows or server file changed.

Next work includes the origin-specific connection settings, alternate-server session tests, native two-profile tests and Windows authorship. Retry Windows when the environment listed above is available. The limited Inbox lists active open roots and saves a plain unscheduled task. It has no full navigation rail, advanced capture, edit history, recovery UI, guide, proxy selection, deletion or sharing UI. The sharing overview supplies the capture placement capability only. Keep these workflows open.

## Recovery drill

The [recovery checker](../../scripts/check-parity-recovery.mjs) tests the pinned HTTP service. It only uses the loopback fixture at 55433. The three commands below are separate steps. Keep the credentials, tokens, private snapshots and invite data in the disposable directory. Do not run on a shared or live deployment.

1. Run `node scripts/check-parity-recovery.mjs seed "$qa/drill"` with a new directory. This creates fixture A and five separate users. Two lists contain the same task ID. The fixture includes removal of the writer from one list, a pending invitation, a rotated link and denied writes. An existing directory and an unsupported phase both failed before registration.
2. Restart the API and PostgreSQL using the original test volume. Run `node scripts/check-parity-recovery.mjs restart "$qa/drill"` before taking the recovery backup. This compares all the images, reads both attachment chunks, checks the digest and compares the sharing records. Keep the returned session active in the backup.
3. Follow the pinned [restore procedure](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/ops/README.md#backup-and-restore) using a second disposable volume. On this Mac the archive tool encrypted a tar stream of a cleanly stopped PostgreSQL 18.7 cluster. The backup key, cursor key and deletion markers stayed outside it. Restart the source for the uncertain write, then fence and stop the source. Restore the authenticated archive into a new private directory. Start the target cluster without client traffic. Run `fixture.ps1 fence`, `restore` and `unfence` against the target before starting the API.
4. Run `node scripts/check-parity-recovery.mjs restore "$qa/drill"`. On 2026-12-20 the source readiness check returned 503 while fenced. The restored API became ready. Access and refresh returned 401 for the backed-up session. After login the old cursor returned 410 with `sync_generation_changed`. The new generation differed, all 41 images and the sequence matched, and both attachment chunks (262,144 and 37 bytes), series history, shared task identities, membership and role checks passed.

**Mac observation on `859a3b2168fe95481f1da52f3a5b88253e24a59e`.** A separate signed-in account created a third task after the backup. The relay dropped a successful HTTP response. An independent device found all three on the source, then only the two backed-up records after restore. The Mac kept the uncertain task visible while requesting sign-in. Reauthentication staged the new snapshot. SQLite retained the old generation, title and 587 frozen bytes in one draft with reason `sync_generation_changed`. The initial pull sent zero mutations. The next Mac capture reached version 1 on a fresh HTTP device, with the previous two IDs unchanged and the uncertain ID absent. The queue was empty. Local evidence is under `build/parity/recovery/`.

**Observations on this build.** The Mac showed a draft count with incorrect singular grammar and no way to inspect saved fields. Sign in again opened a switch-account confirmation. This was an intermediate personal Inbox test. Final-candidate data, Windows authorship and readback, phone pull and paired desktop proof remain open. Retry [EXIT-06](groups/EXIT.md#exit-06--restore-the-final-data-set-and-perform-a-new-write) when the reference desktop and both Apple account clients are available.

## Parked drafts

The recovery drill on `859a3b2` and checker on `b5e507b` supplied the synthetic profile. The pinned `client/Windows/Shell.xaml` DraftButton and `Shell.Tasks.cs` OnDrafts select one parked item, show its reason, timestamp and read-only saved content and expand the full saved fields. The [Mac sheet](../../Sources/Taskovsky/ParkedDraftSheet.swift) uses a picker, native text selection and a disclosure. The [shared reader](../../Sources/TaskovskySync/ParkedDraft.swift) loads saved data without applying the current write schema. It checks session ownership before and after loading. No automatic replay, merge or discard action.

The SQLite format advances from 1 to 2 with a backup and one transaction. Existing drafts retain their prior bytes with no fabricated creation time. New drafts record UTC and retain available accepted sequence and version. This is separate from the server contract version. A test opens a v1 database with duplicate titles, exact mixed-newline Markdown and frozen requests and checks the backup, order, byte identity, second restart and empty queue. A conflict test checks the base, original intended text and receipt. The reauthentication alert now says Sign in again. A second login on the same synthetic device invalidated the Mac session. The app disabled sync and displayed Sign in again in both Settings and its confirmation.

On macOS the real pre-migration profile from the drill contained a single generation-change draft with empty body. Its picker title, reason, blank saved content and expanded original task and frozen fields were present. Selecting text, Escape, Return to reopen and Close worked. Focus returned to Parked drafts. The same draft opened offline after restart, then disappeared from view on sign-out. The concatenated desired image and frozen bytes had the same digest before migration and after both opens. There were no pending edits. Hosted light 540 × 420 and dark 340 × 280 checks used a separate nonempty Unicode Markdown draft. Windows comparison, 1×, reduced motion and complete recovery after app failure remain open.

Switching from the relay origin to the direct origin with the same server account returned the three matching task IDs and no local draft. SQLite showed one draft only in the source origin, no pending writes and no draft in the target. The script and Settings checks used disposable credentials throughout.

Local evidence under `build/parity/drafts/` includes the release build log, hosted captures and test logs. The Mac release app built and passed strict signature verification. Mac tests passed 967 XCTest and 49 Swift Testing cases. The phone compile-only build, 210 contract tests and two RootLabelRemoval navigation tests passed. The iOS sync harness passed 15 offline tests and skipped four live cases. See the navigation failures below.

## Baseline failures

The iPhone 17 baseline run on iOS 27.0 was stopped after it reported failures in Calendar Arrange child scheduling, drag and undo, both date grids, side-panel dismissal and the Calendar fold cutoffs test. On iPhone 17 Pro Max with iOS 26.5, the first two passed in isolation. The date-grid retry could not find the target date in Month. Reproduce on the same QA cases and inspect the hit regions, dates and accessibility tree before assigning a cause. Keep these distinct from sync results and do not grant I10.

An iPhone 16 Pro iOS 26.5 full run started on the earlier engine build also failed in `testCalendarFoldCutoffsDragAndPreferenceSurviveRelaunch` (missing `calendarHourBand-early`) and `testCalendarSkipOccurrenceStagesAdvancesUndoesAndSurvivesRelaunch` (missing `calendarSkipOccurrence`). Later failures in the same run include `testCalendarTimedStartHandleKeepsDueAndRestoresOnUndo` `testCalendarWeekOverviewDetailFilterAndRelaunch` and `testCaptureStyledTemplateProtectsBodyAndInstantiates`. These are navigation failures, separate from the package and contract checks. Retry the specific cases in isolation, then rerun the full navigation suite on the candidate.

On iPhone 17 Pro Max iOS 26.5 a targeted retry with the draft build passed Week overview and styled template capture. The fold, skip and timed start tests failed. A separate rebuild from the clean `8abfe1f` archive on that same simulator failed in all three at the same lines (5229, 4516–4517 and 4242). The fold controls now live in the Calendar hours popover and the hour label also matches a date button. Investigate the canceled skip and the five-second notice separately. No iPhone release credit.
