# Current checkpoint

[Session instructions](goal.md) · [Dependencies](roadmap.md) · [Tracker](tracker.md) · [Audit rules](verification.md#count-and-resume)

**2027-01-01 · [TIME1-01 English repeat](history/inbox-repeat.md)**

Two new pairs at 1440 × 900, 1× measured at least 98.46% before and 98.54% after Escape. Row and detail geometry still failed. The complete reference picker still has transparency. Mac cancellation and restart produced zero writes. Last independent action was [note capture and move](history/notes.md). No gate credit.

## Phase 0 readiness

| Prerequisite | Last observation and retry |
| --- | --- |
| Mac and service | The pinned disposable listener returned HTTP 200. Two-task Inbox and note replay used separate synthetic accounts. Rebuild at the candidate and verify a fresh [service and fixture](../spec/testing/fixtures.md) before live tests. |
| Windows interoperability | Blocked on a Windows x64 desktop with .NET Framework 4.6.2 targeting pack, Windows SDK 10.0.26100.0 and VS 2022 C++ x64 tools for SmartDate. Run the pinned executable against a disposable service in both authorship directions for [EXIT-05](groups/EXIT.md#exit-05--verify-compatibility-and-replay-for-changed-durable-families). |
| Isolated TickTick visual comparison | Connected access verified on 8.2.20 (922). Recheck build, account, Inbox, expanded sidebar and private destination [each session](ticktick-qa.md#connected-reference-session). The installed helper passed [1× and 2× self-tests](history/visual-qa.md#two-display-check). [Folding navigation](history/visual-qa.md#folded-inbox) cleared unrelated counters. The reference [open picker](history/inbox-repeat.md) remains blocked on lossless opaque acquisition. |

## Next verification

Try [TIME1-01](groups/TIME1.md#time1-01) for [EXIT-01 and EXIT-02](groups/EXIT.md) first. A [three-window simulation](history/inbox-layout.md#capture-investigation) passed. The [real picker](history/inbox-repeat.md) still failed twice. Locate nonopaque pixels in controlled capture diagnostics. Require opaque raw acquisition without postprocessing. Repeat [fresh pairs](ticktick-qa.md#comparison-pilot) under the [frozen plan](history/visual-qa.md#date-pilot-scope) when the complete picker captures intact. Verify the 3 pt row and 7 pt title differences, rail, date anchor, focus, fonts, timing, locale, clock, bounds and scale. Use Window → Main Window for TickTick activation and the lower right corner for height. Avoid dragging the lists pane.

## Next independent Mac action

Continue phase 4 with [NOTE1-02](groups/NOTE1.md#note1-02). Trace detail, row and batch conversion and Undo. Check ordered step titles, original Markdown, start and reminder anchors, same identity, restart and replay. Reuse the shared Matrix conversion rule where it matches Core. Revisit linked Calendar activity editors in their owning phases.

## Open issues

- **Replay** · [Upcoming Tasks](history/display.md#findings), [Calendar event](history/clocks.md#findings), Arrange and list sorting had intermittent reconnect failures. Tests now check the offline refresh before reconnecting. If repeated, retain synthetic request order, outstanding records and refresh timing.
- **iPhone** · The [iOS 27 run](history/inbox-layout.md#findings) has unresolved drawer, duration, archive, tag picker, reminder formatting, highlight and skip failures. The skip test failed its “Nov 16” text check at [line 3564](../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L3564). Review the final result and reproduce on both simulators. Keep the [earlier misses](history/clocks.md#findings) and [26.5 run](history/agenda.md) separate.
- **Defect** · [Cross-build startup](history/overflow.md#findings) waited in a Keychain read after ad hoc re-signing. Retest two builds signed with the same stable identity on a disposable profile. Check for a macOS prompt and verify explicit recovery without losing pending work.
- **Reference access** · [Calendar](design/calendar.md), [repeat and scope](design/scheduling.md), [Matrix](design/matrix.md), [filters](design/filters.md) and [notes](design/shared.md#notes-in-a-personal-list) need owner review. [Retry](ticktick-qa.md#resolve-an-unavailable-state) when private data and the relevant interactive controls are accessible.
