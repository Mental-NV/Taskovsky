# iPhone duration popup placement

2027-01-02 · [I09](../iphone.md) · [Schedule](../../spec/iphone.md) · [Original failures](inline-styles.md#iphone-checks)

macOS 27.0.1 arm64, Xcode 27.3, Swift 6.4.4. Local iPhone QA sessions only. No change to shared sync, Mac or the [TaskovskyNet pin](../README.md#pinned-inputs).

| Directory | Tested Git tree |
| --- | --- |
| Sources | `a1cbf559ac2224dba9de340f85890026726be662` |
| Tests | `4f5f34892e8472732df1fa4b1a681ea8ea0dd738` |

## Behavior

The [popover](../../../Sources/TaskovskyMobile/PhoneScheduleSheet.swift#L235-L240) was attached to the full navigation stack. On iOS 27, Cancel appeared 107 pt above the screen and End was unreachable. Anchor the popup at the top of the duration cards and keep the native presentation. [Start and End](../../../Sources/TaskovskyDomain/TaskScheduleEdit.swift#L142-L149) edit a copy. A reversed interval disables Done. The inner Done returns that copy to Schedule. Only [outer Done](../../../Sources/TaskovskyMobile/PhoneWorkspaceModel.swift#L1186-L1188) applies it with the original revision.

## Checks

- Before test changes, the three original endpoint edit, no-op precision and Date to Duration tab cases passed on iOS 27, iPhone 17. The edited card showed 13:15–14:30 and 1 hr, 15 min. The precision fixture retained seconds and Pacific/Kiritimati.
- All seven [navigation cases](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L2972-L3015) passed on iOS 27 with day-first dates and a 24-hour clock on iPhone 17, and with US English and a 12-hour clock on iPhone 17 Pro Max. Tested [both endpoints](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L9486-L9597), moving the entire range, Date and Duration tabs, outside dismissal, both levels of Cancel and Done, relaunch and four [reminder presets](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L9755-L9793). Civil dates and clock values use the original fixture with localized display. The same correction used hours 15 and 16 or 3 PM and 4 PM.
- In the iPhone 17 screenshot the disabled Done, Start and End, 15:00 wheel and two-line invalid range warning fit. The Pro Max screen showed both buttons, the start tab, the full November grid and selected day 9.
- The iPhone app and both test bundles passed a clean simulator build. On iPhone 16e with iOS 26.5 all 211 contracts passed. The simulator then failed to install MobileNavigation with IXErrorDomain, “Failed to locate promise.” An unchanged test-without-building retry installed the runner and passed all 211 contracts again. All seven navigation cases passed. The move-range instructions, buttons and November calendar fit in the compact portrait screenshot.

## Remaining checks

These runs cover portrait local editing. Check rotation, larger text, accessibility and the remaining [navigation failures](writing-views.md#iphone-diagnostics) separately. I09 remains open for shared-account round trips, recurrence, daylight saving changes and desktop history. No gate credit.
