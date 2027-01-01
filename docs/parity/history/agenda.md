# Calendar Agenda · 2027-01-01

[CAL2-01](../groups/CAL2.md#cal2-01) · [Test recipes](../../spec/testing/calendar.md) · [History](README.md)

## Candidate

Based on `d5201f9` with the [pinned TaskovskyNet](../README.md#pinned-inputs) checkout unchanged. The staged Git trees identify the exact build and test inputs independently of the documentation commit.

| Directory | Git tree |
| --- | --- |
| Sources | `d9656b88e77df19eba7e46de086bfc4b8a4496d3` |
| Tests | `1bc4da490d77643adf645e376d4c333d3f59975a` |
| scripts | `8414be44cec41814fe3bfc2cd937e29077b6b43d` |

macOS 27.0.1 arm64, Xcode 27.3, Swift 6.4.4, Node 26.14.0. Both planned cases use the same Agenda paths. The 60 [declared states](../evidence/CAL2-01.json) remain blocked for visual comparison.

## Verification

Built with `scripts/build-app.sh` and verified the deep strict signature. In the 400 pt signed app, A opened Agenda. Space, reverse Tab and Escape in Visibility revealed yesterday’s completed check-in and today’s focus interval without switching views. Verified both habit days, the UTC minute, log cancellation, focus return and a compact → zoomed → compact resize. Hiding habits removed both days independently. The first restart restored the account and all four rows. Inspected synthetic Agenda at 400 and 1440 pt, dark Russian detail and the light log editor.

The read-only profile retained its cursor and all five records. In a second profile the signed app started with default layers. Check in and Undo check-in changed only today’s key, from absent to 1 then 0. Both profiles signed out. The automated replay test also discarded an accepted reply and checked identical retry bytes and fresh readback.

On a fresh `--duplicate` fixture, `swift test --disable-sandbox` passed 1,352 XCTest cases and 49 Swift Testing cases. The one opt-in proxy skip passed separately after dropping a successful reply. All 27 independent service checks passed. The independent Calendar reader rejected both negative controls, a write on a read-only check and a missing replay on the write check. All 30 Python tests passed, including the plan and host suites. The synthetic comparator detected the shifted control. These checks give no visual score.

On iPhone 17, iOS 27.0, the compile-only build, 211 MobileContracts and five Calendar navigation tests passed. All 275 iOS sync tests passed after providing an independent disposable fixture to the four previously skipped service cases. The iOS 26.5 full scheme initially failed to install its runner. Restarting the disposable simulator and reusing the build from tree `8c7e5f2fc0730bf5f4d98a3446a7c23f4f60f923` started the navigation suite. Verified all 653 archived files. Only Mac app and Mac test files changed afterward. The iOS 26.5 retry finished with 211 contract and 282 navigation tests passing on that older build.

## Corrections and open evidence

- Record initially focused Cancel. Focus now moves when the editor appears. Tested typing and Escape in the signed app.
- Inserting yesterday before enabling Focus could leave today’s group stale. Keying the groups by civil day fixed it. The in-process hosting view exposed no accessibility children, so the regression test clicks the visible bar and asserts its exact destination. The signed app exposed all four accessibility targets.
- On first relaunch a new isolated workspace under `/private/tmp` asked for sign-in. Standardizing the existing parent before appending the profile keeps the Keychain namespace stable. Verified initial resume, separation and cleanup of the two obsolete synthetic credentials.

The previous two-switch height assertion failed. The five-switch Russian sheet measured 286 pt and the updated assertion checks 280–292 pt. The weekly-count test initially confused the account’s Sunday and Monday indices and included a future completion. Corrected the fixture and retained a separate future-row exclusion check.

Connected TickTick 8.2.20 (922) reopened to Inbox. Rechecked expanded sections. List → Calendar showed January 2027. Tab stayed on the table. The toolbar did not identify Agenda or the layer switches. Returned to Inbox and quit. No records changed and no reference images were retained. The Screen Recording check passed on the attached 2× display. The visible sidebar and window bounds did not match the TIME1-01 pilot. Retry with a clean private state, reviewed frozen plan, both scales and the [Calendar owner review](../design/calendar.md#calendar-overlays). Windows execution still requires the [desktop prerequisites](../checkpoint.md#phase-0-readiness).

The release audit exited 1 with Q 0/173, EXIT 0/6 and iPhone 0/12. No matched pair was measured. Full focus editing, habit statistics, reduced-motion review and native Windows round trips remain unproven.
