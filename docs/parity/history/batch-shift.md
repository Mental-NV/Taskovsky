# Advance or delay a Mac selection

2027-01-02 · [TIME1-03](../groups/TIME1.md#time1-03) · [TASK3-01](../groups/TASK3.md#task3-01) · [Plan](../evidence/TIME1-03.json) · [Design](../design/shared.md#advance-or-delay) · [Reproduce](../../spec/testing/dates.md#advance-or-delay-a-selection)

macOS 27.0.1 arm64, Swift 6.4.4, Xcode 27.3 and the [pinned service](../README.md#pinned-inputs). Tested staged trees on disposable profiles.

| Directory | Git tree |
| --- | --- |
| Sources | `b9012adc24f0e2e9a886992d7c0d29dde16c4d5e` |
| Tests | `3a9614a832b6bf7c44e131832070a0dd30ab6d8a` |
| scripts | `f3dc39a5081e12e957fc9bf74c2cb72512c4a6dc` |

## Checks

- [Shared tests](../../../Tests/TaskovskySyncTests/BatchPriorityTests.swift) verified the dated subset, units, invalid amounts, single-endpoint and interval shifts, New York clock changes, refusal of a reversed interval and stale Undo without partial changes.
- A separate local check against the built sync module dated A-note and A-root on February 28, 2028 in the populated fixture. Only the Date route was eligible. Delay moved both rows to February 29. Undo restored all 41 payloads byte for byte.
- [Hosted Mac run](../../../Tests/TaskovskyMacTests/BatchShiftTests.swift) clicked the dedicated button, pressed End to reach Custom, checked the amount, Tab and reverse Tab, pressed Escape and reopened with Space. Clicked Advance or Delay in Due Date, applied with Return and used the model’s Undo. Verified both originals, including the exact snooze. Reapplied, tried an obsolete notice and checked expiry after eight seconds.
- The mixed preview counted three dated items among four. Apply refused an interval past 9999, kept the editor open and left every item intact. Advance retained local times in New York and London and kept the undated row. Offline relaunch, lost reply, identical replay and fresh download preserved all eight records. A separate reader checked nine revisions and every final field, including the original Markdown. The reader rejected replay on an untouched fixture and the initial check on the edited fixture.
- Reviewed hosted list views across 1440, 1024, 581 and 400 pt, the day and shift panels, shared zone, Undo and Russian dark overflow. The custom popover diagnostic had a transparent background. Only its input and traversal were checked. No visual score. The synthetic comparator detected a 180-pixel change in 6,000 and passed the RGB boundary.
- The full Mac run passed 1,421 XCTest cases, including the individual zone, shift, duration and restart test, plus 49 Swift Testing cases. The single skipped authenticated proxy test passed separately with one replay. All 46 external readbacks passed. Packaged the Mac app and verified its deep signature in strict mode.
- The pinned archive passed six contract and 34 service tests. The Mac and iOS codec harnesses passed with 30 codec and 74 semantic cases.
- Built the iPhone app and both simulator test bundles. On iPhone 17 with iOS 27, 315 sync tests including live replay, 211 contracts and seven targeted navigation tests passed. Shared trees were `332cd3dd6d879a6605f4f8bdc9bd09efcbe40a26` for sources and `5b90642ea80e47edf8858e3d3f3064df4b9d086e` for sync tests.

## Findings

- Russian count and Cancel clipped at 400 pt. The compact controls now wrap. Verified both labels and the five commands. Shift-Tab initially missed Amount. Verified explicit forward and reverse focus with the hosted editor.
- Native app discovery timed out after reconnecting. No TickTick edits. Retry both routes in the signed app and recheck equivalent controls in a [private reference session](../ticktick-qa.md#connected-reference-session) when the driver lists apps. No matched pairs, Windows interoperability run or gate credit.
