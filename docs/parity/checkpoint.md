# Current checkpoint

[Session instructions](goal.md) · [Dependencies](roadmap.md) · [Tracker](tracker.md) · [Audit rules](verification.md#count-and-resume)

**2027-01-01 · Phase 3 · [CAL2-01](groups/CAL2.md#cal2-01)**

Latest verified product action [b8c5382](https://github.com/Mental-NV/Taskovsky/commit/b8c5382d3eb1eeb099f1b9580dce03d4f619671d) covers Calendar countdown visibility, dated detail, keyboard return, relaunch and unchanged account data. [d79437e](https://github.com/Mental-NV/Taskovsky/commit/d79437e108310c222dd7eb5b412d1956a7070b32) added the Visual QA helper. Run the audit for current totals. Neither checkpoint qualifies a visual pair.

## Phase 0 readiness

| Prerequisite | Last observation and retry |
| --- | --- |
| Mac and service | Signed countdown checks and independent readback passed on disposable data. The disposable listener returned HTTP 200 at the documentation check. Rebuild at the candidate and verify a fresh [service and fixture](../spec/testing/fixtures.md) before live tests. |
| Windows interoperability | Blocked on a Windows x64 desktop with .NET Framework 4.6.2 targeting pack, Windows SDK 10.0.26100.0 and VS 2022 C++ x64 tools for SmartDate. Run the pinned executable against a disposable service in both authorship directions for [EXIT-05](groups/EXIT.md#exit-05--verify-compatibility-and-replay-for-changed-durable-families). |
| Isolated TickTick visual comparison | Connected QA is authorized and previously exercised. Recheck build, account, Inbox, expanded sidebar and private destination [each session](ticktick-qa.md#connected-reference-session). The installed helper has [verified Screen Recording access at 2×](history/visual-qa.md). Matched capture remains unproven. |

## Next verification

Try [TIME1-01](groups/TIME1.md#time1-01) for [EXIT-01 and EXIT-02](groups/EXIT.md) first. Check `scripts/visual-qa.sh status` and actual client bounds including the picker, focus, counts, clock, locale and display scale. Review and freeze the [pilot plan](evidence/TIME1-01.json) before capture. Run [two fresh pairs per configuration](ticktick-qa.md#comparison-pilot) with keyboard return and the shifted-control test. English light 1440 × 900 and Russian light 1024 × 768 require native 1× and 2×. Only 2× was attached at the last check. Retry 1× with a suitable display.

## Next independent Mac action

Resume [Agenda layers](groups/CAL2.md#cal2-01). Inspect local stash `57ed1fa` based on `b8c5382` if present. The draft compiled in debug only. Read its declaration with `git diff 57ed1fa^1 57ed1fa -- docs/parity/phase-0.md`. Review the patch before reuse. Check it separately with `git diff 57ed1fa^1 57ed1fa -- Sources Tests | git apply --check`. Leave the retired journal in history.

Verify Completed, Habits and Focus visibility and open today’s reminder, yesterday’s check-in and a focus record by exact ID and date. Check restart and no writes. Use a separate fresh account for check-in, undo, stale records and lost replies. Keep Month as a control. Revisit phase 5 editors and CAL2-02 display tabs.

## Open issues

- **Defect** · Investigate the [cross-build startup stall](history/README.md#matrix-task-creation) with a consistent signing identity and a disposable profile.
- **Reference access** · [Calendar](design/calendar.md), [repeat and scope](design/scheduling.md), [Matrix](design/matrix.md) and [filters](design/filters.md) need owner review. [Retry](ticktick-qa.md#resolve-an-unavailable-state) when private data and the relevant interactive controls are accessible.
