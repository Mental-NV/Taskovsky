# iPhone drawer and editor transitions

2027-01-02 · [I02 and I06](../iphone.md) · [Original failures](web-links.md#findings). Simulator navigation only. macOS 27.0.1 arm64, Xcode 27.3, iPhone 17 and fresh local QA sessions. Sources `9ab3f8ece5764f839bd137b995cb8f599cf50b08` unchanged. Tests `0b46b685067ceaf4e78fe49806ab3dcb90415e5a`.

- [Drawer](../../../Sources/TaskovskyMobile/TaskovskyMobileApp.swift#L318-L340) and [rows](../../../Sources/TaskovskyMobile/TaskovskyMobileApp.swift#L1200-L1232). iOS 27 reported Today at (20, 188), 311 × 44 pt, enabled with no usable XCTest activation point. Waiting five seconds, narrowing the backdrop or specifying the center in the app failed to change that result. Discarded both product experiments. The [test](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L152-L203) records a missing activation point and requires a visible, enabled row with sufficient bounds. Tap its actual center from another destination, require drawer dismissal and check the resulting title. Repeat both ways. Retain backdrop, Done, capture, large text and nested manager checks.
- [Archive](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L6567-L6602). The task title was present on both sides of navigation. Wait for drawer dismissal and the [detail controls](../../../Sources/TaskovskyMobile/PhoneTaskSheet.swift#L78-L88). Require Archived and disabled title editing, then unarchive, exclude from smart lists and verify editable direct access.
- [Parent tag](../../../Tests/MobileNavigation/ReadOnlyNavigationTests.swift#L8956-L8990). After [Discard Changes](../../../Sources/TaskovskyMobile/PhoneTagManagement.swift#L226-L233), the first attempted child tap had a computed point of (−1, −1). Wait for alert and editor dismissal. Require the child to be hittable and verify the saved parent remains selected on reopen.


## Checks

Ran the three drawer cases, archive and parent tag in MobileNavigation with parallel execution disabled. Five passed on iOS 27.0, including four actual destination changes. The same five passed on iOS 26.5 with the same build. No Mac product changes.

Inspected the synthetic screenshots on both runtimes. At accessibility text size the counts move below the titles and Done remains visible. The standard drawer shows the selected background, Archived Lists separates Work from Personal and the cycle-safe picker shows only the checked None for this fixture.

## Open checks

On iOS 27 all four destination changes logged a missing activation point before tapping. On 26.5 none did. The point taps verify the visible hit targets. Recheck default accessibility activation on a device and on the next runtime before closing the discrepancy. This run covered neither the full scheme nor shared-account edits and second-client checks. I02 and I06 remain open.
