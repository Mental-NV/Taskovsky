# Repeating date cancellation after Inbox changes

2027-01-01 · [TIME1-01](../groups/TIME1.md#time1-01) · [EXIT-01 and EXIT-02](../groups/EXIT.md) · Candidate `8404d7d20e2eb5a6713a27f37674be51874a2809` · TaskovskyNet `b4c6ce0533d97a83ac60b3f542e4bbab5270cf59`. See [build verification](inbox-layout.md#verification) and [earlier comparison](date-pilot.md#diagnostics).

## English light at 1440 × 900, 1×

Two fresh paired runs of `task-date` on macOS 27.0.1 arm64 in Europe/Moscow, using [the same plan](../evidence/TIME1-01.json) and comparator. TickTick 8.2.20 (922) at (1712, 30), signed Mac app at (1715, 30). Full matching point and pixel dimensions including the 66 × 20 companion, no masks. Checked permissions and metadata against each of ten owner-only PNGs. Private index SHA256 `90a5a8b053741911abdb856d6c73cc191e85fa1299b0400fd1e0cd0462ff32ee`.

| State | Run 1 differing | Run 2 differing | Pixels per run | Lower similarity |
| --- | ---: | ---: | ---: | ---: |
| Before | 19,763 | 19,910 | 1,296,000 | 98.46% |
| After Escape | 18,867 | 18,959 | 1,296,000 | 98.54% |

**Measured failures** · The input now spans y = 58–95 and the first row 104–143 in both clients. At y = 121 selection ends at x = 810 in TickTick and 807 on Mac. Detail title ink begins at 850 and 843 respectively. The row and title differences exceed 2 pt in all four pairs. The reference also shows a line at y = 183. The date glyph begins at x = 890 versus 877, with different spacing, size and adjacent controls. Rail, detail placeholder, shortcuts and status controls still differ. Keep the profile cue out of Taskovsky and retain the full raw difference.

**Picker blocked** · The installed helper refused both complete reference scenes after settling, including the 340 × 586 window at (2557, 42). Transparency persisted despite [synthetic success](inbox-layout.md#capture-investigation). Both 362 × 495 candidate panels at (2445, 76) captured. No picker score. Diagnose alpha locations and the acquisition path under a controlled test before another real pair. Require all windows at original resolution and opaque from acquisition. No design approval or gate credit. Russian, other bounds and scales, timing, motion, fonts, offline and Windows remain unproven here.

## Interaction and recovery

- Both fresh Inbox pairs used newly marked undated Birch then Cedar, mapped to separate synthetic profiles with keys `harbor-birch` and `harbor-cedar`. TickTick exposed no durable IDs. Checked an empty Inbox including completed items before seeding Cedar then Birch. Kept the composer focused, lists folded and Birch selected. TickTick’s Window → Main Window restored activation when the helper rejected a background window. Rechecked automatic section expansion after sync.
- After ten previous-month actions, selected March 3, 2026. The Mac focused calendar value and selected button agreed. The reference reported a table. Escape left both undated. Both reference runs reported window focus, then Tab reached the rail table. On Mac focus returned to Due Date. Tab reached the checklist switch, Shift-Tab returned and Space reopened January. Preserve the [pinned focus effect](../design/scheduling.md#date-cancellation).
- Verified restart, original cursor and complete service images in independent sessions. Both Mac profiles had three confirmed records and zero drafts, overlays or queued mutations. Signed out and checked both active markers were absent.
- Rechecked the authorized account, Inbox and sidebar after each restart. Verified each selected title before moving only the four trial records to recoverable Trash, checked their presence there and restored the empty Inbox, sidebar order, counts and expansion. Quit TickTick on its original display at the trial's starting size of 1440 × 702. The [older width](date-pilot.md#results-and-cleanup) remains unrestored. No database or sync setting changes. Remote TickTick delivery untested.
