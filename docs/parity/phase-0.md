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

## Baseline failures

The iPhone 17 baseline run on iOS 27.0 was stopped after it reported failures in Calendar Arrange child scheduling, drag and undo, both date grids, side-panel dismissal and the Calendar fold cutoffs test. On iPhone 17 Pro Max with iOS 26.5, the first two passed in isolation. The date-grid retry could not find the target date in Month. Reproduce on the same QA cases and inspect the hit regions, dates and accessibility tree before assigning a cause. Keep these distinct from sync results and do not grant I10.
