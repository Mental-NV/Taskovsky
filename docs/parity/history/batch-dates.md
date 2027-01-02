# Dates on a mixed Mac selection

2027-01-02 · [TASK3-01](../groups/TASK3.md#task3-01) · [Plan](../evidence/TASK3-01.json) · [Controls](../design/shared.md#dates-on-a-mixed-selection) · [Reproduce](../../spec/testing/lists.md#set-and-clear-dates-on-a-mixed-selection)

macOS 27.0.1 arm64, Xcode 27.3, Swift 6.4.4 and the [pinned service](../README.md#pinned-inputs). Separate synthetic profiles. Staged candidate trees below.

| Directory | Git tree |
| --- | --- |
| Sources | `c7fe72e4d79ef6e63c114771fce7d47973bc2128` |
| Tests | `3a27f511ebafa778e8447f01ef492f0355c96409` |
| scripts | `3f69d84b263f27385660f904d0b8896ec3a015f0` |

## Checks

- [Shared tests](../../../Tests/TaskovskySyncTests/BatchPriorityTests.swift) checked mixed eligibility, overnight, due-only, gap and year-limit schedules. A stale Clear and an overflowing move left the replica and outbox intact.
- [Hosted Mac tests](../../../Tests/TaskovskyMacTests/BatchDateTests.swift) clicked Due Date, moved with arrows, pressed Escape and reopened with Space on today. Checked day click and Return, three quick choices, Clear, cancellation and selection interruption. Verified offline relaunch and identical retry after losing the save response. A fresh account download and separate service reader confirmed the final payloads. The reader required two all-day saves followed by three clears, including the completed task’s reminder. All four full records matched.
- Reviewed 300 pt pickers in English light and Russian dark, and selected lists at 1440, 1024, 581 and 400 pt across the set. Checked day focus, shared date, count, pending indicators and compact controls. The comparator self-test detected 180 changed pixels in 6,000 and passed the RGB boundary.
- The full Mac run passed 1,417 XCTest cases and 49 Swift Testing cases. The only skip, authenticated proxy restart, passed separately with exactly one replay. All 45 independent readbacks passed. Built the Mac app and verified its deep signature in strict mode.
- Pinned archive passed six contract and 34 server tests. The Mac and iOS codec harnesses passed with 30 codec and 74 semantic cases.
- Built the iPhone simulator app and test bundles. On iPhone 17 with iOS 27, 312 sync tests including live replay, 211 contracts and seven targeted navigation tests passed. Shared sources `3eda481385bfa9386d98bd031a67bc50f70396b7` and sync tests `15bf7bab4f223ec88576496ab6c2989b7867f7dd`.

## Findings

- Reopening with Space published state during a SwiftUI update. Deferred that command to the main actor and repeated both dismissals without a warning. A rounded rectangle left visible ticks around the focused day. Rechecked a circular outline in both appearances.
- Native app discovery timed out before launch. No TickTick records created. Retry the [connected procedure](../ticktick-qa.md#connected-reference-session) and signed-app shortcuts, menus and focus when the native driver lists apps. The hosted test checked Space after Escape in the parent window. Foreground key-window behavior remains unproven. No matched pairs, Windows run or gate credit.
