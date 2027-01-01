# Current checkpoint

[Session instructions](goal.md) · [Dependencies](roadmap.md) · [Tracker](tracker.md) · [Audit rules](verification.md#count-and-resume)

**2027-01-01 · [Date pilot scope](history/visual-qa.md#date-pilot-scope) and [CAL2-04](groups/CAL2.md#cal2-04)**

[Month overflow](history/overflow.md) covers same-title events, return to the originating day, archive, restart and restore. Identify the tested code by the Git trees in the history entry. Run the audit for current totals.

## Phase 0 readiness

| Prerequisite | Last observation and retry |
| --- | --- |
| Mac and service | The pinned disposable listener returned HTTP 200. Calendar reads and replay use separate synthetic accounts. Rebuild at the candidate and verify a fresh [service and fixture](../spec/testing/fixtures.md) before live tests. |
| Windows interoperability | Blocked on a Windows x64 desktop with .NET Framework 4.6.2 targeting pack, Windows SDK 10.0.26100.0 and VS 2022 C++ x64 tools for SmartDate. Run the pinned executable against a disposable service in both authorship directions for [EXIT-05](groups/EXIT.md#exit-05--verify-compatibility-and-replay-for-changed-durable-families). |
| Isolated TickTick visual comparison | Connected access verified on 8.2.20 (922). Recheck build, account, Inbox, expanded sidebar and private destination [each session](ticktick-qa.md#connected-reference-session). The installed helper passed [1× and 2× self-tests](history/visual-qa.md#two-display-check). [Folding navigation](history/visual-qa.md#folded-inbox) cleared unrelated counters. Verify actual picker bounds and clock before capture. |

## Next verification

Try [TIME1-01](groups/TIME1.md#time1-01) for [EXIT-01 and EXIT-02](groups/EXIT.md) first. Check `scripts/visual-qa.sh status` and actual client bounds including the picker, focus, counts, clock, locale and display scale. Verify the [frozen plan digest](history/visual-qa.md#date-pilot-scope) on the tested commit before capture. Run [two fresh pairs per configuration](ticktick-qa.md#comparison-pilot) with keyboard return and the shifted-control test. English light 1440 × 900 and Russian light 1024 × 768 require native 1× and 2×. Use the control beside Inbox to hide the whole lists pane in both apps. A [window trial](history/visual-qa.md#folded-inbox) fit compact at 2×. The 66 × 20 companion overlaps the screen-control badge. Verify its identity and full picker bounds on both clients without exclusions. Check the wide English configurations for EXIT-01. Avoid dragging the lists pane. Keep existing data intact.

## Next independent Mac action

Begin phase 4 with [NOTE1-01](groups/NOTE1.md#note1-01). Trace capture in a note list, move to a mixed list, verify detail and board commands, and reject incompatible destinations without coercion. Check rich text, identity, reload and lost-reply recovery. Revisit linked Calendar activity editors in their owning phases.

## Open issues

- **Replay** · [Upcoming Tasks](history/display.md#findings), [Calendar event](history/clocks.md#findings), Arrange and list sorting had intermittent reconnect failures. Tests now check the offline refresh before reconnecting. If repeated, retain synthetic request order, outstanding records and refresh timing.
- **iPhone** · An earlier iOS 27 run missed [two drags, custom color and Year preview](history/clocks.md#findings). Focused reruns passed. The current iOS 27 run passed the timed drop after Undo. Finish the full navigation suite.
- **Defect** · [Cross-build startup](history/overflow.md#findings) waited in a Keychain read after ad hoc re-signing. Retest two builds signed with the same stable identity on a disposable profile. Check for a macOS prompt and verify explicit recovery without losing pending work.
- **Reference access** · [Calendar](design/calendar.md), [repeat and scope](design/scheduling.md), [Matrix](design/matrix.md) and [filters](design/filters.md) need owner review. [Retry](ticktick-qa.md#resolve-an-unavailable-state) when private data and the relevant interactive controls are accessible.
