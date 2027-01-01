# Date cancellation in the folded Inbox

2027-01-01 · [TIME1-01](../groups/TIME1.md#time1-01) · [EXIT-01 and EXIT-02](../groups/EXIT.md) · Candidate `f27bada33e2eb4da75db949dab3023dab9ce40de` · TaskovskyNet `b4c6ce0533d97a83ac60b3f542e4bbab5270cf59`.

Used the [frozen plan](visual-qa.md#date-pilot-scope), case `task-date`. Two fresh connected runs on TickTick 8.2.20 (922) and two isolated signed Mac profiles on a disposable v3 service. macOS 27.0.1 arm64, English light, Europe/Moscow, January 1, 2027. Both full windows at (1715, 30), 1440 × 900 at 1×. Folded lists, visible rail, no masks. Retained each 66 × 20 screen-control companion. No Premium cue in Taskovsky.

## Diagnostics

The [comparator](../../../scripts/compare-parity.swift) self-test passed. Verified the ten saved PNGs against their metadata and checked their private permissions. Each complete pair compared 1,296,000 pixels. The owner-only diagnostic index has SHA256 `230c527ccc013d47ec2c70a6640481eba07fed83d15dfb931b1ede2aaf25b423`. No approved review or gate credit.

| State | Run 1 differing | Run 2 differing | Minimum similarity |
| --- | ---: | ---: | ---: |
| Before | 51,435 | 49,993 | 96.03% |
| After Escape | 50,714 | 49,225 | 96.08% |

**Measured failures.** Both states fell below 98% in both runs. At x = 400 the Add task field began at y = 58 in TickTick and 96 in Taskovsky. The selected row began at 104 and 147 respectively in every pair. Both shifts exceed 2 pt. The Mac row uses a button, a circular completion control and a blue selection. TickTick exposes a row with a title field, rounded square and neutral selection. The date control also sits lower on Mac.

**Open picker unmeasured.** Both reference runs showed March 3 highlighted after ten previous-month actions. The [utility](../../../Tools/TaskovskyVisualQA/Sources/TaskovskyVisualQA/Capture.swift) included the entire 340 × 586 panel at (2560, 42) but [rejected transparency](../../../Tools/TaskovskyVisualQA/Sources/TaskovskyVisualQA/Evidence.swift), including on retry. Both 362 × 495 candidate panels at (2473, 104) captured successfully. Reproduce with a translucent child over an opaque app window. Require lossless opaque acquisition of the whole scene without replacing pixels, dropping panels or changing masks. Use fresh fixtures to repeat.

## Results and cleanup

- Verified an empty private Inbox, sidebar expansion and marker uniqueness. Added Cedar then Birch. Verified Birch first, selected at the top with no date. Mapped fresh titles to separate Mac accounts and IDs `harbor-birch` and `harbor-cedar`. TickTick exposed no durable IDs. Rechecked actual content after activation. Sidebar groups can expand even with navigation folded.
- Staged March 3, 2026, pressed Escape and tested Tab. Reopening showed January. See [keyboard differences](../design/scheduling.md#date-cancellation). After restart both Mac profiles had three confirmed entities and zero queued mutations, drafts or overlays. Independent sessions verified identical payloads, generation, cursor and zero changes. Signed out both profiles.
- Verified both titles after each reference relaunch. Rechecked each selected detail and moved only those four records to recoverable Trash. Verified all four there. Restored empty Inbox, smart-list order, expanded sections and built-in display. Quit TickTick. The window remained at (30, 33) 1440 × 702 after edge resizing instead of (61, 33) 1337 × 702. Avoid drags in the lists pane. No test of remote TickTick delivery.
- Still open are the distinct shifted-control test on an actual Mac view, opaque reference picker, repeatable reference focus, fonts, timing, remaining sizes, 2×, Russian, offline and the full workflow. The [pilot](../ticktick-qa.md#comparison-pilot) does not cover the year-end case or Windows interoperability.
