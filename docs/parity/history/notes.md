# Note capture and movement

2027-01-01 · [NOTE1-01](../groups/NOTE1.md#note1-01) · [Plan](../evidence/NOTE1-01.json) · [Test recipe](../../spec/testing/lists.md#capture-and-move-a-note)

Based on `fc7b3a4adbdd807bcaaa12dbca10a53316511bc4` with the [TaskovskyNet pin](../README.md#pinned-inputs) unchanged. macOS 27.0.1 arm64, Xcode 27.3, Swift 6.4.4, .NET 10.0.404 and Node 26.14.0.

| Directory | Tested Git tree |
| --- | --- |
| Sources | `846fa6cbd630ea66eb34947e44f06fe88f3e4714` |
| Tests | `a51b4e85935e6c263b0e6cf13c1530d45dc1c031` |
| scripts | `24878e648409c01238bea271e3ad69c69b82838f` |

## Verification

- [AppKit regression](../../../Tests/TaskovskyMacTests/NoteListTests.swift) covered the list window, redirection, Cancel, blank title, slash menu, Escape, Tab and Return. An explicit High token yielded zero priority on the note. Checked paused title eligibility, same-list no-op, cancelled selection, wrong section, missing, archived and stale targets. Checked the note and Board after an offline restart, lost success, identical retry and clean download. [Independent reader](../../../scripts/check-parity-notes.mjs) verified four revisions and eleven complete images, including the protected Markdown, CRLF, combining character, link and reminder. Wrong expected stages failed.
- Private English renders at 400, 581 and 1140 pt included the Add note prompt, document glyph, mixed selection and reminder action. Russian dark Board at 581 and 1140 pt distinguished note cards from the task completion control. Disabled animations in the host do not establish system Reduce Motion behavior.
- Strict deep signature verification passed. In the signed English app, typed Dock bearings in Dock notebook. Slash offered Date, List and Tags. Escape retained the draft. Return saved one note. Escape dismissed Move to and returned focus. Reopened it and chose Harbor reference directly. Open list led to the mixed list. Selecting Radio checks exposed completion, checklist, High priority and 25% progress. Dock bearings showed Set Reminder. Switched to Board and reopened the note. Russian restart retained the selected card and layout. Verified Добавить заметку and Название заметки in the source list, then signed out. Confirmed the active marker was gone.
- Separate sessions checked each signed write and the final eleven images. Only creation, move with null column and Board layout advanced. The board grouped the unassigned card under its first column without persisting a section.

The fresh full run passed 1,368 XCTest cases, 49 Swift Testing cases and all 32 independent service checks. The one skipped proxy test passed separately with the opt-in proxy. The comparator self-test and 30 Python tests passed.

## Findings

- The old inline field used eligibility for the default task list, hiding capture in note lists. Explicit capture now checks the active list separately. The task default still excludes note lists.
- Russian sidebar list-type hints and the account menu retained English text. Full localization, paused UI, system motion, matched geometry and Windows execution remain unproven. [Reference observation](../design/shared.md#notes-in-a-personal-list) was limited to Inbox. The [plan](../evidence/NOTE1-01.json) has 28 blocked states, no scores and no native approval.
- No shared or phone code changed. On the [earlier shared build](clocks.md), a second iPhone 17 simulator on iOS 27 reproduced the drawer and duration misses. Today was visible but failed hit testing. Endpoint controls appeared above the display. The broad run also missed Work in the archive scenario and tagParent while choosing a parent tag. Check its final result separately.
