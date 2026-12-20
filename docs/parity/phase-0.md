# Phase 0 evidence

[Roadmap](roadmap.md) · [Verification](verification.md) · [Shared checks](groups/EXIT.md)

## Baseline and disposable service

On 2026-12-20 Apple `main` at `8abfe1f` included `ffa49681`. TaskovskyNet `master` matched `b4c6ce0533d97a83ac60b3f542e4bbab5270cf59`. All reference builds, generated files and service state used a private temporary archive of that commit. Local logs are under `build/parity/8abfe1f/`. These prerequisite results confer no release credit.

| Check | Observation |
| --- | --- |
| Apple silicon, macOS 27.0.1, Xcode 27.3, Swift 6.4.4 | Mac package passed 942 XCTest cases and 49 Swift Testing cases. The locally signed app built. |
| iPhone 17, iOS 27.0 simulator | Compile-only script built the app and both test bundles. 210 MobileContracts tests passed. MobileNavigation started separately and remains uncredited pending the complete result. |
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
