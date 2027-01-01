# Folded Inbox geometry

2027-01-01 · [TIME1-01](../groups/TIME1.md#time1-01) · [Plan](../evidence/TIME1-01.json) · [AppKit checks](../../spec/testing/dates.md#folded-inbox)

Based on `39b595f8ccda6eddea3b1d660923331ee5bbbe8c` with the [TaskovskyNet pin](../README.md#pinned-inputs) unchanged. macOS 27.0.1 arm64, Xcode 27.3, Swift 6.4.4, Node 26.14.0 and the disposable v3 service on .NET 10.0.404.

| Directory | Git tree |
| --- | --- |
| Sources | `5b5df4f081efb96b5e1e5dd087b829301af65948` |
| Tests | `f6e75ed575074fe1e562e64d715ddc9f66762afe` |
| scripts | `5c6986d5bb5472dedbb5c646b39740f5c72b643e` |

## Diagnostics

The [previous pairs](date-pilot.md#diagnostics) failed at both the field and the row. On the unchanged app, a titled AppKit host measured center y positions of 119.5, 171.25 and 65.25 for the field, first completion control and detail completion control. The host had more title-bar space than the signed app. Both widths and the state after Escape failed.

The [new regression](../../../Tests/TaskovskyMacTests/InboxDateLayoutTests.swift) checked those centers against 77, 124 and 32 pt, both completion controls at x = 102, and 40 pt between rows. Passed at 1440 and 1024 pt and after Escape. The second test verified a compact dark window at 581 pt. A synthetic local alert moved the field down and dismissal restored it. The display-edge date cancellation test also passed. An independent reader verified zero edits to either task or the Inbox and rejected the Calendar overflow fixture.

The first signed iteration verified the blue input outline, neutral row, Due Date, March 3 selection, Escape, Tab to checklist, Shift-Tab back and Space reopening January 2027. Retained the folded sidebar and selected Birch after relaunch. The reserved branch column still pushed the title to the right. Accessibility reported Saturday while the selected day was March 3. Moved the grip into the margin for flat lists and exposed the date grid with its own value.

The next signed build showed the folded Inbox with the two square completion controls and the blue focus border on Add task. Due Date opened January 2027. After ten previous-month actions and selecting March 3, the accessibility tree reported the focused Calendar group with value 2026-03-03. Right Arrow moved the value to March 4 while March 3 remained selected. Left Arrow returned to March 3. Escape restored focus to Due Date. Tab reached the checklist switch and Shift-Tab returned. Space reopened January. Another Escape discarded the draft. After relaunch the same undated Birch remained selected above Cedar. Opened the branch handle and verified Escape restored focus and order. Signed out both disposable profiles, verified removal of active markers and independently checked unchanged records and cursor.

## Compact layout and recovery

The first full run failed [the grip test](../../../Tests/TaskovskyMacTests/MacAccountTests.swift) at 400 pt. A private render confirmed that the detail overlay covered the branch grip's center. Changed the compact leading inset to 14 pt and added checks for both edges of the grip inside the exposed area. The focused rerun and visual inspection passed at 400 and 1140 pt.

In the rebuilt signed app a third fresh account repeated the January → March 3 → Escape → Tab → Shift-Tab → Space → Escape check at 1440 × 900. Edge dragging did not change the width. Relaunched at 400 × 600 by changing the initial frame in that disposable profile only. The folded list restored Birch above Cedar. Opening Birch and Due Date showed the complete picker with the Calendar group focused on January 1, 2027. Escape returned to Due Date. Restored the saved frame, verified the undated selection after restart, signed out and verified no active marker. Independent reads confirmed the three original records and cursor.

## Capture investigation

Exercised [the capture code](../../../Tools/TaskovskyVisualQA/Sources/TaskovskyVisualQA/Capture.swift) with three synthetic windows belonging to the test process. Matched the 1440 × 900 parent, 66 × 20 companion and 340 × 586 picker at the relative offsets of the [earlier run](date-pilot.md#diagnostics). Checked a translucent panel and a popover material over white on both displays. Excluded a 250 ms setup with incorrect window sizes. After 900 ms and exact bounds checks all four scenes passed the opacity, color sampling and PNG round-trip checks. With a titled parent in the utility’s returned window order, both 1× scenes passed. The 2× display constrained the titled window to 1440 × 862. Both 2× titled scenes were rejected before capture. The real panel still needs a fresh trial. The installed utility was unchanged.

## Verification

The rebuilt Mac package passed strict deep signature verification. The Swift build and fresh disposable suite passed 1,370 XCTest cases and 49 Swift Testing cases. The single opt-in proxy skip passed separately after dropping one successful reply and verifying exactly one replay after restart. All 33 independent service checks passed. The 30 script tests, comparator self-test, documentation and routine parity checks passed.

## Findings

- AppKit tests and signed observations are diagnostic. No new TickTick images, comparison scores, motion qualification, VoiceOver run or Windows execution. The [open picker](date-pilot.md#diagnostics) requires an opaque original including the complete window set. Check horizontal bounds, heading, date button, separators, field focus, shortcuts and remaining differences on new pairs. No change to the frozen plan.
- No shared source or iPhone change. On the [earlier phone build](clocks.md), the iOS 27 navigation run had [drawer, duration, archive and tag failures](notes.md#findings). Reminder presets reported the four expected dates at 9:00 with day-first labels where the assertions required month-first. The rich highlight test failed its geometry assertion. Two further date and duration navigation cases failed. Reproduce the locale and frames before assigning a cause. Full run pending.
