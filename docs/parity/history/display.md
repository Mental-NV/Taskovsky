# Calendar display options · 2027-01-01

[CAL2-02](../groups/CAL2.md#cal2-02) · [Test recipe](../../spec/testing/calendar.md#calendar-overlays) · [History](README.md)

## Candidate

Base `3d2d0cf`, [pinned TaskovskyNet](../README.md#pinned-inputs) unchanged. Git trees identify the inputs before the documentation update.

| Directory | Git tree |
| --- | --- |
| Sources | `ce6a05e9ba5f26b868e0bb7496012b89e7f95b4f` |
| Tests | `51b721720e13978f52d8c71bd812d137bccd61de` |
| scripts | `79141078bb4224f2d2580a482cd095f37bb2674a` |

macOS 27.0.1 arm64, Xcode 27.3, Swift 6.4.4, Node 26.14.0. The final Mac-only changes leave the iPhone and shared inputs identical to the iOS test copy.

## Verification

Seven focused tests passed. AppKit renders covered the three tabs at 344 × 392 pt in English light and Russian dark, Week, Month, Agenda, both Year styles, and the failed-write warning. The interrupted-write test kept the last saved choices across offline restart. The account outbox and original task, checklist, formatting and related records stayed intact. Compared the 106 countdown keys against the pinned catalog. Checked the 105 distinct system glyphs and the separate app icon key.

Before the final sidebar and warning corrections, the signed 400 pt window restored Week after a rebuild and again on the same build. Checked Modern, By priority and By tag, Standard year, seven icons, list restoration, keyboard navigation and zoom. Two identical checklist IDs opened their own parents, one undated. Escape returned to the originating step. Month overflow opened the intended countdown. A different profile started with default icons. On November 29, 2026 the same-ID task stayed when the countdown was hidden. Both signed sessions returned to Sign in. Independent reads confirmed unchanged cursors and all 19 and four records respectively.

On the final Mac build, signed in again with the Week account. Checked compact → zoomed → compact, the undated parent and step focus, both arrow directions, Tab to all three choice fields and reverse Tab to Appearance. Temporarily replaced only this disposable profile’s saved navigation file with an empty directory. Turning weekends on revealed the event and a warning in both the sheet and Calendar. Escape returned to Filters. Quit, reinstated the last saved file and reopened Week. Weekends were still off. Retried the change, verified the saved file and signed out. The service still returned all 19 original records and the same cursor.

The final full Mac run against a fresh `--duplicate` fixture passed 1,358 XCTest cases and 49 Swift Testing cases. The one opt-in proxy test skipped there passed separately. All 28 independent server checks passed. `scripts/build-app.sh` and deep strict signature verification passed. The independent proxy dropped a successful reply and verified exactly one replay on restart. The 30 Python checks and comparator self-test passed. On iPhone 17 with iOS 27.0, the compile-only build, 211 MobileContracts, five Calendar navigation cases and 278 sync tests including service checks passed. The broader navigation run was restarted on the updated shared source after the sidebar correction.

## Findings

- Forward Tab from Appearance reached Visibility in the initial build. Reused the Mac choice field, restricted the tab stop to the current tab and verified forward and reverse Tab, arrows and Escape in the signed app. The automated test exercises the real first responder.
- Review caught an incorrect lookup of generated series heads and mini-grid dots for checked steps. The tests cover virtual owners and a Tuesday containing only a checked step with Completed enabled. A failed local save previously had no warning on Calendar. Both Calendar and the sheet now show it.
- On the first broad run the Upcoming Tasks lost-reply test saw different request bodies and remaining pending work. It passed on a fresh fixture in isolation and on the clean full rerun. Cause unconfirmed. Retain the replay assertions and investigate if it recurs.

## Open verification

Full iPhone navigation remains in progress on a disposable simulator. No current release credit. All 48 [planned states](../evidence/CAL2-02.json) await the [Calendar reference review](../design/calendar.md#calendar-display-options) and matched capture prerequisites. The signed observations are synthetic Mac checks only. No paired score, motion timing, OS Reduce Motion check, visual approval of the glyph mapping or Windows round trip. See [checkpoint](../checkpoint.md) for retry conditions.
