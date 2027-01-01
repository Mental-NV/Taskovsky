# Month overflow and Calendar archive

2027-01-01 · [CAL2-04](../groups/CAL2.md#cal2-04) · [Plan](../evidence/CAL2-04.json) · [Test recipe](../../spec/testing/calendar.md#month-overflow)

Based on `f104fb5d6586b263340e189703fa77e6c441ce83` with the [TaskovskyNet pin](../README.md#pinned-inputs) unchanged. Tested on macOS 27.0.1 arm64, Xcode 27.3, Swift 6.4.4, .NET 10.0.404 and Node 26.14.0.

| Directory | Git tree |
| --- | --- |
| Sources | `eb676f773519d09212fba4bc7550988bedc6afad` |
| Tests | `e0dda8bbf844f34c3bcb26c7c63f8d120dc1f80c` |
| scripts | `0e4c56cf600a26a997d75a8e7c32a9aa5ac5bd17` |

## Verification

In November Month the AppKit tests used pointer and keyboard to check both same-title targets, dismissal without edits, icon visibility, an offscreen final item and focus return after archive. Checked 510 × 600 at the right edge and resized to the wider display in dark appearance. The paused and stale cases rejected edits. The archive survived offline restart and a lost success. A new client restored the second briefing with Return. Independent service readback checked both versions, all 14 records and the unmodified first briefing.

In the signed English app on January 1, opening the +11 control exposed twelve distinct accessibility IDs. Up from the first focused Harbor check 11. Return opened it. Escape restored focus to More. Return and Down selected the second briefing. Archiving from Event actions left the first visible, set the count to ten and returned focus to More. A new service session confirmed one revision.

After relaunch in Russian, Filters → Calendar archive showed the selected briefing and its date. Escape returned to Filters without writing. Reopening and pressing Return restored the event. The empty state disabled Restore. Escape returned to Filters with eleven hidden events. Independent readback confirmed both changes and all 14 final records.

The rebuilt package passed strict deep signature verification. On the corrected Russian build the hidden count changed from eleven to eight after zooming. The localized heading, focus ring and two briefing IDs were visible together. After returning to compact and restarting in English, Month reopened with eleven hidden entries. Signed out the disposable account and verified the marker was gone.

After correcting the mixed Month test, it passed in isolation and again in the fresh full run. All 1,366 enabled XCTest cases and 49 Swift Testing cases passed, followed by all 31 independent service checks. The skipped opt-in proxy case passed separately on the same app code before the test coordinate adjustment. It lost a successful reply and replayed once after restart. All 30 Python tests and the comparator self-test passed.

## Findings

- In the initial compact test, eleven Down presses still opened the first briefing. Moved focus into the popover and scrolled to the focused identity. The test reached Harbor check 11 and verified the editor ID. The editor and the day’s grid can contain the same ID. Keep the day as the return target.
- The first full run passed 1,365 XCTest cases but failed the mixed Month test. Reproduced in isolation. Its old fixed point hit the second item after adding the date heading. The image showed the 10:30 radio task on the third row, below the 10:00 pier task. Targeted the last row from the bottom and kept the exact radio ID assertion. All 31 independent service checks passed on that initial run.
- The signed run showed an awkward Russian preposition before the weekday. Adjusted the accessibility label. These first signed checks preceded that wording change.
- Reproduced the earlier [cross-build startup stall](README.md#matrix-task-creation) on the disposable profile. After replacing the ad hoc signed app, a one-second process sample showed all 178 samples of the restore job in `AccountClient.resume` → `DeviceKeychain.read` → `SecItemCopyMatching`, waiting on the security service. Quit the stalled app. Verified the private root, disposable origin, account and device. Removed only that generated session credential and verified its absence. The app requested sign-in again and recovered the same profile. Same-build restart succeeded. The cause of the Keychain wait remains unproven. Recheck with two builds using a consistent signing identity. Keep credentials out of logs.
- [Reference review](../design/calendar.md#month-overflow) remains open for all 62 planned states. No matched scores, motion qualification, reduced-motion system run or Windows executable evidence. No shared source or iPhone changes in this milestone.
