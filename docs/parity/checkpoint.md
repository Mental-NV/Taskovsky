# Current checkpoint

[Session instructions](goal.md) · [Dependencies](roadmap.md) · [Tracker](tracker.md) · [Audit rules](verification.md#count-and-resume)

**2027-01-02 · [Advance or delay a selection](history/batch-shift.md)**

Verified mixed-zone shifts, overflow rejection, eight-second Undo and nine revisions with replay. [Date and Clear](history/batch-dates.md) and [priority](history/batch-priority.md) share selection rules. Signed-app date checks, full phone compatibility, matched comparisons and gate credit remain open.

## Phase 0 readiness

| Prerequisite | Last observation and retry |
| --- | --- |
| Mac and service | The pinned disposable listener returned HTTP 200. Shift and lost-reply checks used synthetic accounts. Rebuild at the candidate and verify a fresh [service and fixture](../spec/testing/fixtures.md) before live tests. |
| Windows interoperability | Blocked on a Windows x64 desktop with .NET Framework 4.6.2 targeting pack, Windows SDK 10.0.26100.0 and VS 2022 C++ x64 tools for SmartDate. Run the pinned executable against a disposable service in both authorship directions for [EXIT-05](groups/EXIT.md#exit-05--verify-compatibility-and-replay-for-changed-durable-families). |
| Isolated TickTick visual comparison | Native app discovery timed out before launch. Last connected run on [8.2.20 (922)](history/batch-priority.md#reference). When the driver lists native apps again, recheck build, account, Inbox, expanded sidebar and private destination [before input](ticktick-qa.md#connected-reference-session). The installed helper passed [1× and 2× self-tests](history/visual-qa.md#two-display-check). [Folding navigation](history/visual-qa.md#folded-inbox) cleared unrelated counters. The reference [open picker](history/inbox-repeat.md) remains blocked on lossless opaque acquisition. |

## Next verification

Try [TIME1-01](groups/TIME1.md#time1-01) for [EXIT-01 and EXIT-02](groups/EXIT.md) first. Recheck the [separate diagnostic build](history/opacity.md#retry) after macOS grants it Screen Recording. Locate nonopaque pixels on the complete three-window scene. Require opaque raw acquisition without postprocessing. Repeat [fresh pairs](ticktick-qa.md#comparison-pilot) under the [frozen plan](history/visual-qa.md#date-pilot-scope) when the complete picker captures intact. Verify the 3 pt row and 7 pt title differences, rail, date anchor, focus, fonts, timing, locale, clock, bounds and scale. Use Window → Main Window for TickTick activation and the lower right corner for height. Avoid dragging the lists pane.

## Next independent Mac action

Continue [TASK3-01](groups/TASK3.md#task3-01) with [TASK3-02](groups/TASK3.md#task3-02). Implement Merge for two ordinary tasks. Disable it on mixed selections. Check deduplication, default Cancel, focus, parent defaults, preserved child IDs and lost-reply replay. Revisit linked Calendar activity editors in their owning phases.

## Open issues

- **Replay** · [Upcoming Tasks](history/display.md#findings), [Calendar event](history/clocks.md#findings), Arrange, list sorting and [nested tags](history/batch-priority.md#findings) had intermittent reconnect failures. Tests now check the offline refresh before reconnecting. If repeated, retain synthetic request order, outstanding records and refresh timing.
- **iPhone** · The [drawer checks](history/phone-navigation.md) reached Inbox and Today by touch. XCTest reported no activation point for either on iOS 27. Recheck default activation on a device and on the next runtime. Check [highlight and Board](history/blocks.md#iphone-diagnostics) separately. Keep the [original skip and navigation failures](history/conversion.md#findings) and [earlier 26.5 run](history/agenda.md) separate. The [26.5 scheme](history/blocks.md#checks) passed on the spelling tree. Repeat mobile qualification on the final candidate.
- **Defect** · [Cross-build startup](history/overflow.md#findings) waited in a Keychain read after ad hoc re-signing. Retest two builds signed with the same stable identity on a disposable profile. Check for a macOS prompt and verify explicit recovery without losing pending work.
- **Mixed dates** · Once native input returns, check the [signed app](../spec/testing/lists.md#set-and-clear-dates-on-a-mixed-selection) and [reference controls](design/shared.md#dates-on-a-mixed-selection) separately. Repeat both [shift routes](design/shared.md#advance-or-delay). Keep the new states blocked until observed.
- **Reference access** · [Calendar](design/calendar.md), [repeat and scope](design/scheduling.md), [Matrix](design/matrix.md), [filters](design/filters.md), [notes](design/shared.md#notes-in-a-personal-list), the [mixed priority picker](design/shared.md#mixed-selection-and-priority) and the [separate editor](design/writing.md#writing-views) need owner review. [Retry](ticktick-qa.md#resolve-an-unavailable-state) when private data and the relevant interactive controls are accessible.
