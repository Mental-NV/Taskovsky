# Milestone history

[Current checkpoint](../checkpoint.md) · [Review protocol](../evidence.md) · [Workflow register](../tracker.md)

Look up earlier observations here only when investigating a regression, a reported defect or the original evidence. Apply today's [reference rules](../README.md#pinned-inputs). Historical instructions, approvals and test results confer no credit on another candidate.

## Recent checkpoints

- [Advance or delay a selection](batch-shift.md) · TASK3-01 and TIME1-03.
- [Mixed dates](batch-dates.md), [range selection](batch-priority.md#range-selection) and [mixed priority](batch-priority.md) · TASK3-01.
- [iPhone drawer and editor transitions](phone-navigation.md) · I02 and I06.
- [Web links in descriptions](web-links.md) · NOTE2-08.
- [Quote, fenced code and horizontal line](blocks.md) · NOTE2-07.
- [iPhone duration popup placement](phone-duration.md) · I09.
- [Inline styles in task and note descriptions](inline-styles.md) · NOTE2-06.
- [Writing in immersive and separate views](writing-views.md) · NOTE2-05.
- [Spelling and emoji in descriptions](spelling.md) · NOTE2-04.
- [Task links in the writing editor](task-links.md) · NOTE2-03.
- [Lists in the writing editor](list-writing.md) · NOTE2-02.
- [Bold and slash headings](writing.md) · NOTE2-01.
- [Mixed list note filters](note-filter.md) · NOTE1-03.
- [Task and note conversion](conversion.md) · NOTE1-02.
- [Rejected picker diagnostics](opacity.md) · TIME1-01, EXIT-01 and EXIT-02.
- [English date cancellation repeat](inbox-repeat.md) · TIME1-01, EXIT-01 and EXIT-02.
- [Folded Inbox layout and keyboard checks](inbox-layout.md) · TIME1-01.
- [Note capture, direct and section moves](notes.md) · NOTE1-01.
- [Folded Inbox and date cancellation](date-pilot.md) · TIME1-01, EXIT-01 and EXIT-02.
- [Month overflow, keyboard return and archive replay](overflow.md) · CAL2-04.
- [Additional Calendar clocks, DST drag and replay](clocks.md) · CAL2-03.
- [Calendar display preferences and checklist targets](display.md) · CAL2-02.
- [Calendar Agenda layers and habit check-in replay](agenda.md) · CAL2-01.
- [Visual QA permission, window captures and dual-scale diagnostics](visual-qa.md) · unscored diagnostic.
- [Calendar countdowns](#calendar-countdowns) · Mac keyboard, restart and independent readback.
- [Original design sessions and cleanup](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/mac-design.md#L1-L200).
- [Earlier checkpoint list](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/roadmap.md#L5-L19) and [original workflow notes](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/tracker.md#L1-L453).
- [Retired SQLite investigation](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/ticktick-qa.md#L128-L136) · the live database stays untouched.

For new milestones link a short dated record by workflow and tested revision. Include the environment, scope, checks, failures, corrections, unproven paths and retry events. Keep raw logs and images in the appropriate private evidence store. Update the checkpoint separately.

## Archived journal

The table links to immutable ranges in the original journal at `d79437e108310c222dd7eb5b412d1956a7070b32`. Search by topic or by the workflow IDs from the former register. The final column gives the inclusive lines for offline reading from a full checkout. For example, to inspect the original countdown checks, run

```sh
git show d79437e108310c222dd7eb5b412d1956a7070b32:docs/parity/phase-0.md | sed -n '1981,2009p'
```

| Original entry | Workflow references | Lines |
| --- | --- | ---: |
| <a id="baseline-and-disposable-service"></a>[Baseline and disposable service](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L7-L19) | — | 7–19 |
| <a id="recreate-the-synthetic-account"></a>[Recreate the synthetic account](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L21-L32) | — | 21–32 |
| <a id="personal-replica"></a>[Personal replica](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L34-L52) | — | 34–52 |
| <a id="mac-account-entry-and-inbox"></a>[Mac account entry and Inbox](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L54-L60) | — | 54–60 |
| <a id="native-observations"></a>[Native observations](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L62-L71) | — | 62–71 |
| <a id="checks-and-next-steps"></a>[Checks and next steps](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L73-L79) | — | 73–79 |
| <a id="recovery-drill"></a>[Recovery drill](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L81-L92) | — | 81–92 |
| <a id="parked-drafts"></a>[Parked drafts](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L94-L104) | — | 94–104 |
| <a id="connection-settings"></a>[Connection settings](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L106-L118) | SET3-01, SET3-02 | 106–118 |
| <a id="personal-list-navigation"></a>[Personal list navigation](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L120-L132) | NAV1-01 | 120–132 |
| <a id="compact-navigation-and-window-restore"></a>[Compact navigation and window restore](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L134-L142) | NAV1-01, NAV1-04 | 134–142 |
| <a id="baseline-failures"></a>[Baseline failures](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L144-L154) | — | 144–154 |
| <a id="calendar-baseline-corrections"></a>[Calendar baseline corrections](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L156-L170) | — | 156–170 |
| <a id="successive-offline-edits"></a>[Successive offline edits](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L172-L182) | — | 172–182 |
| <a id="mac-title-editing"></a>[Mac title editing](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L184-L198) | NAV1-03 | 184–198 |
| <a id="arrange-child-and-large-text-checks"></a>[Arrange child and large text checks](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L200-L204) | — | 200–204 |
| <a id="account-calendar-week"></a>[Account Calendar Week](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L206-L218) | CAL1-01 | 206–218 |
| <a id="account-command-menu-and-search"></a>[Account Command Menu and Search](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L220-L232) | FIND1-01, FIND1-02, NAV1-02 | 220–232 |
| <a id="account-window-activation"></a>[Account window activation](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L234-L246) | FIND1-01, NAV1-02, NAV1-05 | 234–246 |
| <a id="account-list-creation"></a>[Account list creation](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L248-L262) | ORG1-01 | 248–262 |
| <a id="iphone-sheet-controls"></a>[iPhone sheet controls](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L264-L276) | — | 264–276 |
| <a id="account-list-icons"></a>[Account list icons](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L278-L292) | ORG1-02 | 278–292 |
| <a id="account-folder-creation"></a>[Account folder creation](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L294-L310) | ORG1-03 | 294–310 |
| <a id="account-list-order"></a>[Account list order](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L312-L324) | ORG1-04 | 312–324 |
| <a id="account-folder-removal"></a>[Account folder removal](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L326-L344) | ORG1-04 | 326–344 |
| <a id="account-list-copies"></a>[Account list copies](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L346-L366) | ORG1-05 | 346–366 |
| <a id="account-list-archive"></a>[Account list archive](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L368-L384) | ORG1-06 | 368–384 |
| <a id="search-suggestion-selection"></a>[Search suggestion selection](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L386-L392) | FIND1-02 | 386–392 |
| <a id="account-list-editing"></a>[Account list editing](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L394-L408) | ORG1-06 | 394–408 |
| <a id="account-priority-capture"></a>[Account priority capture](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L410-L422) | CAP1-01 | 410–422 |
| <a id="account-date-capture"></a>[Account date capture](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L424-L436) | CAP1-02 | 424–436 |
| <a id="full-iphone-rerun-on-4968b81"></a>[Full iPhone rerun on 4968b81](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L438-L440) | — | 438–440 |
| <a id="account-capture-references"></a>[Account capture references](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L442-L454) | CAP1-03 | 442–454 |
| <a id="account-capture-windows"></a>[Account capture windows](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L456-L470) | CAP1-04 | 456–470 |
| <a id="account-task-defaults"></a>[Account task defaults](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L472-L484) | CAP1-05, SET1-02 | 472–484 |
| <a id="account-board-capture"></a>[Account board capture](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L486-L502) | CAP1-06 | 486–502 |
| <a id="account-detail-text"></a>[Account detail text](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L504-L516) | TASK1-01 | 504–516 |
| <a id="account-task-completion"></a>[Account task completion](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L518-L528) | TASK1-01, TASK1-04 | 518–528 |
| <a id="account-task-properties"></a>[Account task properties](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L530-L542) | TASK1-02, TASK1-03 | 530–542 |
| <a id="account-task-moves"></a>[Account task moves](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L544-L558) | TASK1-03 | 544–558 |
| <a id="account-task-copies"></a>[Account task copies](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L560-L578) | TASK1-03 | 560–578 |
| <a id="account-closure-choices-and-completion-dates"></a>[Account closure choices and completion dates](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L580-L594) | TASK1-04 | 580–594 |
| <a id="account-task-history"></a>[Account task history](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L596-L606) | NAV2-01, TASK1-04 | 596–606 |
| <a id="account-task-trash"></a>[Account task Trash](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L608-L622) | NAV2-01, TASK1-04 | 608–622 |
| <a id="account-checklist-entries"></a>[Account checklist entries](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L624-L638) | TASK1-05 | 624–638 |
| <a id="account-checklist-conversion"></a>[Account checklist conversion](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L640-L656) | TASK1-06 | 640–656 |
| <a id="account-checklist-branch-drops"></a>[Account checklist branch drops](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L658-L674) | TASK1-07 | 658–674 |
| <a id="account-checklist-dates"></a>[Account checklist dates](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L676-L688) | TASK1-08 | 676–688 |
| <a id="iphone-feedback-and-marked-input-checks"></a>[iPhone feedback and marked input checks](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L690-L698) | — | 690–698 |
| <a id="relative-tasks-and-parent-navigation"></a>[Relative tasks and parent navigation](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L700-L718) | TASK2-01 | 700–718 |
| <a id="restored-row-focus"></a>[Restored row focus](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L720-L730) | NAV1-01 | 720–730 |
| <a id="personal-branch-drag"></a>[Personal branch drag](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L732-L750) | TASK2-02 | 732–750 |
| <a id="personal-parent-links"></a>[Personal parent links](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L752-L772) | TASK2-03 | 752–772 |
| <a id="sorted-section-drops"></a>[Sorted section drops](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L774-L788) | TASK2-04, VIEW1-01, VIEW1-03 | 774–788 |
| <a id="priority-and-date-drops"></a>[Priority and date drops](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L790-L804) | TASK2-04, VIEW1-03 | 790–804 |
| <a id="full-search-filters"></a>[Full search filters](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L806-L824) | FIND1-03, FIND1-04 | 806–824 |
| <a id="joined-list-search"></a>[Joined list search](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L826-L842) | FIND1-02, FIND1-03 | 826–842 |
| <a id="personal-task-dates"></a>[Personal task dates](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L844-L858) | TIME1-01, TIME1-02 | 844–858 |
| <a id="personal-schedule-adjustments"></a>[Personal schedule adjustments](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L860-L876) | TIME1-03 | 860–876 |
| <a id="personal-reminder-rules"></a>[Personal reminder rules](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L878-L892) | TIME1-04 | 878–892 |
| <a id="personal-task-alerts"></a>[Personal task alerts](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L894-L910) | TIME1-04 | 894–910 |
| <a id="zone-list-selection"></a>[Zone list selection](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L912-L918) | TIME1-03 | 912–918 |
| <a id="quick-add-series"></a>[Quick Add series](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L920-L938) | REPEAT1-01 | 920–938 |
| <a id="linked-task-series"></a>[Linked task series](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L940-L954) | REPEAT1-02 | 940–954 |
| <a id="future-dates-and-alarms"></a>[Future dates and alarms](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L956-L972) | REPEAT1-03 | 956–972 |
| <a id="calendar-timeline-navigation"></a>[Calendar timeline navigation](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L974-L984) | CAL1-01 | 974–984 |
| <a id="calendar-overviews"></a>[Calendar overviews](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L986-L998) | CAL1-02 | 986–998 |
| <a id="arrange-scheduling"></a>[Arrange scheduling](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1000-L1012) | CAL1-03 | 1000–1012 |
| <a id="task-moves-and-resizes"></a>[Task moves and resizes](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1014-L1026) | CAL1-04 | 1014–1026 |
| <a id="single-calendar-events"></a>[Single calendar events](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1028-L1040) | CAL1-05 | 1028–1040 |
| <a id="calendar-preferences"></a>[Calendar preferences](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1042-L1058) | CAL1-06 | 1042–1058 |
| <a id="calendar-sidebar"></a>[Calendar sidebar](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1060-L1070) | CAL1-06 | 1060–1070 |
| <a id="direct-range-times"></a>[Direct range times](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1072-L1084) | TIME1-02 | 1072–1084 |
| <a id="repeat-endings"></a>[Repeat endings](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1086-L1098) | REPEAT1-01 | 1086–1098 |
| <a id="dated-smart-lists"></a>[Dated smart lists](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1100-L1112) | NAV2-01 | 1100–1112 |
| <a id="smart-list-pins-and-order"></a>[Smart-list pins and order](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1114-L1126) | NAV2-02 | 1114–1126 |
| <a id="assigned-to-me"></a>[Assigned to Me](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1128-L1136) | NAV2-03 | 1128–1136 |
| <a id="inbox-replacement"></a>[Inbox replacement](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1138-L1148) | NAV2-04 | 1138–1148 |
| <a id="nested-personal-tags"></a>[Nested personal tags](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1150-L1164) | ORG2-01 | 1150–1164 |
| <a id="task-tag-pickers"></a>[Task tag pickers](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1166-L1180) | ORG2-02 | 1166–1180 |
| <a id="merge-personal-tags"></a>[Merge personal tags](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1182-L1196) | ORG2-03 | 1182–1196 |
| <a id="hosted-iphone-workspace-classes"></a>[Hosted iPhone workspace classes](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1198-L1204) | — | 1198–1204 |
| <a id="sidebar-tag-order-and-deletion"></a>[Sidebar tag order and deletion](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1206-L1218) | ORG2-04 | 1206–1218 |
| <a id="section-names-and-capture"></a>[Section names and capture](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1220-L1234) | VIEW1-01 | 1220–1234 |
| <a id="transfer-a-section-between-list-and-board"></a>[Transfer a section between List and Board](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1236-L1252) | BOARD1-03, VIEW1-02 | 1236–1252 |
| <a id="remove-a-section"></a>[Remove a section](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1254-L1260) | BOARD1-03, VIEW1-02 | 1254–1260 |
| <a id="restore-a-series-from-trash"></a>[Restore a series from Trash](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1262-L1276) | VIEW1-02 | 1262–1276 |
| <a id="scoped-list-order"></a>[Scoped list order](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1278-L1296) | VIEW1-03 | 1278–1296 |
| <a id="completed-pages"></a>[Completed pages](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1298-L1314) | VIEW1-04 | 1298–1314 |
| <a id="list-display"></a>[List display](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1316-L1332) | VIEW1-04 | 1316–1332 |
| <a id="inbox-layouts"></a>[Inbox layouts](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1334-L1352) | VIEW1-04 | 1334–1352 |
| <a id="board-card-positions"></a>[Board card positions](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1354-L1370) | BOARD1-01, BOARD1-02 | 1354–1370 |
| <a id="board-column-names"></a>[Board column names](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1372-L1386) | BOARD1-03 | 1372–1386 |
| <a id="board-display-options"></a>[Board display options](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1388-L1404) | BOARD1-04 | 1388–1404 |
| <a id="mac-and-service-pilot"></a>[Mac and service pilot](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1406-L1416) | — | 1406–1416 |
| <a id="ticktick-session-investigation"></a>[TickTick session investigation](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1418-L1429) | — | 1418–1429 |
| <a id="installed-ticktick-host-checks"></a>[Installed TickTick host checks](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1431-L1439) | — | 1431–1439 |
| <a id="connected-ticktick-pilot"></a>[Connected TickTick pilot](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1441-L1455) | TIME1-01 | 1441–1455 |
| <a id="capture-and-evidence-preflight"></a>[Capture and evidence preflight](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1457-L1467) | — | 1457–1467 |
| <a id="connected-inbox-readiness"></a>[Connected Inbox readiness](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1469-L1483) | TIME1-01 | 1469–1483 |
| <a id="timeline-tray-placement"></a>[Timeline tray placement](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1485-L1505) | LINE1-01 | 1485–1505 |
| <a id="timeline-navigation"></a>[Timeline navigation](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1507-L1525) | LINE1-02 | 1507–1525 |
| <a id="timeline-display"></a>[Timeline display](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1527-L1547) | LINE1-03 | 1527–1547 |
| <a id="timeline-section-actions"></a>[Timeline section actions](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1549-L1567) | LINE1-03 | 1549–1567 |
| <a id="connected-project-timeline"></a>[Connected project Timeline](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1569-L1573) | — | 1569–1573 |
| <a id="timeline-block-movement"></a>[Timeline block movement](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1575-L1591) | LINE1-04 | 1575–1591 |
| <a id="normal-saved-filters"></a>[Normal saved filters](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1593-L1613) | FIND2-01 | 1593–1613 |
| <a id="normal-filter-conditions"></a>[Normal filter conditions](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1615-L1641) | FIND2-02 | 1615–1641 |
| <a id="advanced-filter-cards"></a>[Advanced filter cards](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1643-L1669) | FIND2-03 | 1643–1669 |
| <a id="saved-filter-preview"></a>[Saved filter preview](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1671-L1689) | FIND2-04 | 1671–1689 |
| <a id="saved-filter-deletion"></a>[Saved filter deletion](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1691-L1707) | FIND2-05 | 1691–1707 |
| <a id="matrix-presets"></a>[Matrix presets](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1709-L1729) | MATRIX1-01 | 1709–1729 |
| <a id="matrix-upgrade"></a>[Matrix upgrade](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1731-L1751) | MATRIX1-01 | 1731–1751 |
| <a id="matrix-task-creation"></a>[Matrix task creation](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1753-L1775) | MATRIX1-02 | 1753–1775 |
| <a id="matrix-order"></a>[Matrix order](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1777-L1793) | MATRIX1-03 | 1777–1793 |
| <a id="matrix-editor"></a>[Matrix editor](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1795-L1811) | MATRIX2-01 | 1795–1811 |
| <a id="matrix-branch-transfer"></a>[Matrix branch transfer](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1813-L1829) | MATRIX2-02 | 1813–1829 |
| <a id="matrix-group-and-position"></a>[Matrix group and position](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1831-L1847) | MATRIX2-03 | 1831–1847 |
| <a id="matrix-mixed-selection"></a>[Matrix mixed selection](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1849-L1865) | MATRIX2-04 | 1849–1865 |
| <a id="workday-repeats-and-skip"></a>[Workday repeats and Skip](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1867-L1887) | REPEAT2-01 | 1867–1887 |
| <a id="calendar-patterns"></a>[Calendar patterns](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1889-L1907) | REPEAT2-01 | 1889–1907 |
| <a id="repeat-anchors"></a>[Repeat anchors](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1909-L1929) | REPEAT2-02 | 1909–1929 |
| <a id="task-occurrence-scope"></a>[Task occurrence scope](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1931-L1951) | REPEAT2-03 | 1931–1951 |
| <a id="owned-event-edits"></a>[Owned event edits](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1953-L1979) | REPEAT2-04 | 1953–1979 |
| <a id="calendar-countdowns"></a>[Calendar countdowns](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L1981-L2009) | CAL2-01 | 1981–2009 |
| <a id="historical-milestone-index"></a>[Historical milestone index](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L2011-L2096) | — | 2011–2096 |
| <a id="visual-qa-utility"></a>[Visual QA utility](https://github.com/Mental-NV/Taskovsky/blob/d79437e108310c222dd7eb5b412d1956a7070b32/docs/parity/phase-0.md#L2098-L2108) | — | 2098–2108 |
