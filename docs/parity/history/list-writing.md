# Lists in the writing editor

2027-01-01 · [NOTE2-02](../groups/NOTE2.md#note2-02) · [Fixture](../../spec/testing/lists.md#lists-in-the-writing-area) · [Plan](../evidence/NOTE2-02.json)

macOS 27.0.1 arm64, Swift 6.4.4, Xcode 27.3, Node 26.14.0 and .NET 10.0.404. The [pin](../README.md#pinned-inputs) and the [date pilot](visual-qa.md#date-pilot-scope) stayed unchanged.

| Directory | Tested Git tree |
| --- | --- |
| Sources | `13e2cbd6f26e16e7e7d91e8ab118a9d00e036edb` |
| Tests before the [phone input changes](conversion.md#iphone-reruns) | `a9f82c3f1e1f56e8d569279d990fb9bcd9b92f55` |
| scripts | `506fa4b291de9a90642115f3605cfaa0a4346cc1` |
| Sources/TaskovskySync | `20255e5a16e601d26608cb5edfe0ef8fcc44e02d` |

## Checks

- [Reference observation](../design/writing.md#lists-and-checkboxes) on TickTick 8.2.20 (922). Applied the three controls, checked both lines, verified recoverable removal and restored Inbox and sidebar expansion after relaunch. No matched measurements.
- [Source tests](../../../Tests/TaskovskySyncTests/MarkdownListTests.swift) and [Mac regression](../../../Tests/TaskovskyMacTests/AccountListWritingTests.swift) covered mixed prefixes, UTF-16 coordinates, line endings, invalid offsets, protected attachments, paste flavors, pointer hit testing, stale controls, cancellation, selection and indentation Undo. Checked two mixed checkbox values in Survey and two checked values in Salinity log. Offline restart, lost receipt and identical retry, fresh download. [Independent readback](../../../scripts/check-parity-notes.mjs) confirmed one content revision and five complete records.
- Verified the deep signature and exercised the packaged editor on a new synthetic profile. Survey cancellation kept the original mixed state. Verified Observations, then pasted matching plain text in Salinity log. Undo, Redo, ⇧⌘7, ⇧⌘8, Format → Check Item. Both controls exposed the correct labels and states at offsets 0 and 15. Clicking Gauge and typing ⇧⌥⌘D at the end checked the two lines independently. Tab moved the controls to 4 and 23. Undo moved them back without unchecking them. Escape closed Format. Relaunch preserved selection and both checks. Independent reads before relaunch and after sign-out confirmed all ten revisions and five records. Sample bottles retained 40% progress and its own checklist.
- Inspected six private AppKit frames in English light and Russian dark at 1140, 581 and 400 pt. Checked initial mixed, first toggle, indentation, pending changes, compact labels, strikeout and the five commands. Full Mac run passed 1,386 XCTest and 49 Swift Testing cases. The opt-in proxy check passed separately. All 37 independent readers passed.
- Simulator test bundles compiled. iOS 27 passed 293 sync tests with the live fixture and no skips. The pinned Apple codec harness passed on Mac and the simulator.
- Pinned archive generated 30 codec and 74 semantic cases. Six contracts and 34 service cases passed. Thirty script tests and the comparator self-test passed.

The simulator build also included the separate capture test timing trial (Tests tree `8c7c6c1702d27b3f896ce85a3e3892d095b8f90e`).

## Findings

- Early Escape could clear a pending change without redrawing the old text if both events preceded the next render. Reset the editor and its Undo stack immediately. Native Undo combined two test commands in one event. The test now sends separate events as in the signed run.
- The first signed build failed plain Paste and did not expose the embedded switches to accessibility. A probe in that profile confirmed exactly two Survey revisions from a toggle and Undo. Implemented the system paste action and exposed visible controls on the scroll view. Verified the exact sequence on a new profile. Check spoken output and the formatting icon's selected trait with VoiceOver.
- The native switch uses the system accent while the reference used gray. Compare color and line spacing in complete matched frames. Windows interoperability, system Reduce Motion and release gates remain open.
