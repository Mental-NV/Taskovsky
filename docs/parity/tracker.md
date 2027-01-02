# Mac parity tracker

[Plan](README.md) · [Roadmap](roadmap.md) · [Gate definitions](verification.md) · [Shared checks](groups/EXIT.md) · [iPhone checks](iphone.md)

[Current checkpoint](checkpoint.md) · [History by workflow](history/README.md) · [Evidence records](evidence.md)

Read the relevant group below. The register preserves the pinned order, priorities, titles and cases for 44 groups and 173 workflows. The 835 Windows case entries specify setups only.

**Reading a row** · Code tracks implementation. B tracks the complete user action and its negative paths. Wire records interoperability separately. F, V90 and V95 cover direct visual pairs. Q requires complete behavior, every applicable direct comparison and every approved native check. Code and Wire describe progress and add no points to the five gates. A partial implementation can have external checks pending.

Use `·` for open, `~` for partial, `!` for a blocked check, `f` for a measured failure and `x` for reviewed success. Use `na` only for reviewed local-only Wire or all three pixel gates of a fully native workflow. Give the exact blocker and retry event for `!`, the observed discrepancy for `f` and a next action for partial work. Keep the [common environment blockers](checkpoint.md) separate from per-action defects. Rows show the latest review at its tested SHA. Read the [audit totals](verification.md#count-and-resume) for the current candidate. Older reviews remain in history without current credit.

| Priority | Phase | Feature and acceptance tests | Workflows | Windows cases | Status rows |
| --- | --- | --- | ---: | ---: | --- |
| P0 | 1 | [CAP1 · Quick Add](groups/CAP1.md) | 6 | 165 | [Checks](#cap1) |
| P0 | 1 | [FIND1 · Search](groups/FIND1.md) | 4 | 19 | [Checks](#find1) |
| P0 | 1 | [NAV1 · Shell and navigation](groups/NAV1.md) | 5 | 73 | [Checks](#nav1) |
| P0 | 1 | [ORG1 · Lists and folders](groups/ORG1.md) | 6 | 44 | [Checks](#org1) |
| P0 | 1 | [TASK1 · Task and checklist](groups/TASK1.md) | 8 | 44 | [Checks](#task1) |
| P0 | 1 | [TASK2 · Parents and subtasks](groups/TASK2.md) | 4 | 22 | [Checks](#task2) |
| P0 | 2 | [CAL1 · Calendar navigation and scheduling](groups/CAL1.md) | 6 | 15 | [Checks](#cal1) |
| P0 | 2 | [REPEAT1 · Recurring tasks](groups/REPEAT1.md) | 3 | 6 | [Checks](#repeat1) |
| P0 | 2 | [TIME1 · Date/time and reminders](groups/TIME1.md) | 4 | 10 | [Checks](#time1) |
| P1 | 3 | [BOARD1 · Kanban](groups/BOARD1.md) | 4 | 12 | [Checks](#board1) |
| P1 | 3 | [CAL2 · Calendar display and detail](groups/CAL2.md) | 4 | 9 | [Checks](#cal2) |
| P1 | 3 | [FIND2 · Saved filters](groups/FIND2.md) | 5 | 26 | [Checks](#find2) |
| P1 | 3 | [LINE1 · Project Timeline](groups/LINE1.md) | 4 | 9 | [Checks](#line1) |
| P1 | 3 | [MATRIX1 · Eisenhower Matrix](groups/MATRIX1.md) | 3 | 12 | [Checks](#matrix1) |
| P1 | 3 | [MATRIX2 · Matrix customization and drag](groups/MATRIX2.md) | 4 | 10 | [Checks](#matrix2) |
| P1 | 3 | [NAV2 · Smart lists](groups/NAV2.md) | 4 | 9 | [Checks](#nav2) |
| P1 | 3 | [ORG2 · Tags](groups/ORG2.md) | 4 | 7 | [Checks](#org2) |
| P1 | 3 | [REPEAT2 · Full repeat editor](groups/REPEAT2.md) | 4 | 10 | [Checks](#repeat2) |
| P1 | 3 | [VIEW1 · List layout](groups/VIEW1.md) | 4 | 17 | [Checks](#view1) |
| P1 | 4 | [FILE1 · Task attachments](groups/FILE1.md) | 3 | 12 | [Checks](#file1) |
| P1 | 4 | [NOTE1 · Notes and list types](groups/NOTE1.md) | 3 | 8 | [Checks](#note1) |
| P1 | 4 | [NOTE2 · Writing and links](groups/NOTE2.md) | 8 | 23 | [Checks](#note2) |
| P1 | 4 | [TASK3 · Multi-select](groups/TASK3.md) | 4 | 10 | [Checks](#task3) |
| P1 | 4 | [TASK4 · Comments and activity](groups/TASK4.md) | 3 | 4 | [Checks](#task4) |
| P1 | 4 | [TEMP1 · Templates](groups/TEMP1.md) | 3 | 6 | [Checks](#temp1) |
| P1 | 5 | [COUNT1 · Countdowns](groups/COUNT1.md) | 6 | 35 | [Checks](#count1) |
| P1 | 5 | [FOCUS1 · Timer and breaks](groups/FOCUS1.md) | 3 | 6 | [Checks](#focus1) |
| P1 | 5 | [HAB1 · Habit definition](groups/HAB1.md) | 4 | 10 | [Checks](#hab1) |
| P1 | 5 | [HAB2 · Check-ins and review](groups/HAB2.md) | 3 | 12 | [Checks](#hab2) |
| P1 | 5 | [SET1 · Defaults and shortcuts](groups/SET1.md) | 6 | 28 | [Checks](#set1) |
| P2 | 6 | [CAL3 · Course detail](groups/CAL3.md) | 2 | 11 | [Checks](#cal3) |
| P2 | 6 | [DESK1 · Desktop tools](groups/DESK1.md) | 3 | 14 | [Checks](#desk1) |
| P2 | 6 | [FOCUS2 · History and statistics](groups/FOCUS2.md) | 3 | 15 | [Checks](#focus2) |
| P2 | 6 | [FOCUS3 · Desktop focus modes](groups/FOCUS3.md) | 3 | 12 | [Checks](#focus3) |
| P2 | 6 | [HAB3 · Habit management and export](groups/HAB3.md) | 4 | 20 | [Checks](#hab3) |
| P2 | 6 | [PRINT1 · Printing](groups/PRINT1.md) | 3 | 36 | [Checks](#print1) |
| P2 | 6 | [SET2 · Notifications and privacy](groups/SET2.md) | 2 | 6 | [Checks](#set2) |
| P2 | 6 | [SUM1 · Work summary](groups/SUM1.md) | 3 | 15 | [Checks](#sum1) |
| P2 | 6 | [WIDGET1 · Windows widgets](groups/WIDGET1.md) | 4 | 6 | [Checks](#widget1) |
| P2 | 7 | [TEAM1 · First-party list sharing](groups/TEAM1.md) | 3 | 0 | [Checks](#team1) |
| P2 | 7 | [TEAM2 · Team work](groups/TEAM2.md) | 3 | 2 | [Checks](#team2) |
| P3 | 8 | [GUIDE1 · First run and help](groups/GUIDE1.md) | 3 | 14 | [Checks](#guide1) |
| P3 | 8 | [OPS1 · Windows maintenance surfaces](groups/OPS1.md) | 3 | 6 | [Checks](#ops1) |
| P3 | 8 | [SET3 · Connection settings](groups/SET3.md) | 2 | 5 | [Checks](#set3) |

## CAP1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [CAP1-01](groups/CAP1.md#cap1-01) Accept, undo and cancel inline slash and priority tokens | ~ | ~ | · | · | · | · | · | Check remaining TaskovskyNet commands and compare both languages with TickTick. |
| [CAP1-02](groups/CAP1.md#cap1-02) Resolve Tomorrow from the inline date suggestions | ~ | ~ | · | · | · | · | · | Compare picker, undo and removal with TickTick. Check replay with Windows. |
| [CAP1-03](groups/CAP1.md#cap1-03) Accept list and tag suggestions and paste a task link | ~ | ~ | · | · | · | · | · | Compare both languages, shared cases and clipboard paths. |
| [CAP1-04](groups/CAP1.md#cap1-04) Keep separate list and global capture drafts | ~ | ~ | · | · | · | · | · | Compare the running tray, global shortcut and both window types. |
| [CAP1-05](groups/CAP1.md#cap1-05) Apply capture defaults or override them from the toolbar | ~ | ~ | · | · | · | · | · | Compare both languages, the complete date picker and remaining toolbar routes. |
| [CAP1-06](groups/CAP1.md#cap1-06) Capture in a board column and retain the insertion point | ~ | ~ | · | · | · | · | · | Verify insertion rank and keyboard return in each column. |

## FIND1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [FIND1-01](groups/FIND1.md#find1-01) Open Search and reach full results from the no-match state | ~ | ~ | · | · | · | · | · | Check all sources and compare results UI with TickTick. |
| [FIND1-02](groups/FIND1.md#find1-02) Open a result or its owning list from grouped suggestions | ~ | ~ | · | · | · | · | · | Test shared list actions, remaining groups and live input. |
| [FIND1-03](groups/FIND1.md#find1-03) Narrow full results using facets and retain the selected task | ~ | ~ | · | · | · | · | · | Test writable commands and compare filters with TickTick. |
| [FIND1-04](groups/FIND1.md#find1-04) Search by time span and revisit search history | ~ | ~ | · | · | · | · | · | Trace the Windows route and map the TickTick UI. |

## NAV1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [NAV1-01](groups/NAV1.md#nav1-01) Reopen the selected list, task and folded branch | ~ | ~ | · | · | · | · | · | Verify all 17 reference cases. |
| [NAV1-02](groups/NAV1.md#nav1-02) Open the Command Menu and navigate to Calendar by keyboard | ~ | ~ | · | · | · | · | · | Map the registered cases to TickTick, including compact widths and Russian. |
| [NAV1-03](groups/NAV1.md#nav1-03) Keep task selection when the detail pane folds | ~ | ~ | · | · | · | · | · | Repeat with live input and capture the TickTick pair. |
| [NAV1-04](groups/NAV1.md#nav1-04) Open and dismiss the compact sidebar | ~ | ~ | · | · | · | · | · | Map four cases to TickTick and verify reduced motion. |
| [NAV1-05](groups/NAV1.md#nav1-05) Restore the shell from launch, loading and tray entry | ~ | ~ | · | · | · | · | · | Check live Dock and menu bar input with Settings open and map eight registered states to TickTick. |

## ORG1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [ORG1-01](groups/ORG1.md#org1-01) Create a list in a folder with its chosen type and layout | ~ | ~ | · | · | · | · | · | Check native layout destinations, alternate locale and 20 registered states against TickTick. |
| [ORG1-02](groups/ORG1.md#org1-02) Choose and retain a list icon | ~ | ~ | · | · | · | · | · | Compare picker search, tone variants and focus with TickTick. |
| [ORG1-03](groups/ORG1.md#org1-03) Create a folder from the list editor | ~ | ~ | · | · | · | · | · | Map 12 registered cases to TickTick in both locales. |
| [ORG1-04](groups/ORG1.md#org1-04) Reorder, regroup and remove folders without losing tasks | ~ | ~ | · | · | · | · | · | Check remaining sidebar routes and Windows round trip. |
| [ORG1-05](groups/ORG1.md#org1-05) Duplicate a list with each completion policy | ~ | ~ | · | · | · | · | · | Check all three copy policies and independent files in Windows. |
| [ORG1-06](groups/ORG1.md#org1-06) Manage archived, pinned and default lists from the sidebar | ~ | ~ | · | · | · | · | · | Verify Windows readback. |

## TASK1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [TASK1-01](groups/TASK1.md#task1-01) Edit a selected task and preserve its detail after completion and Undo | ~ | ~ | · | · | · | · | · | Verify focus through completion, Undo and a stale edit. |
| [TASK1-02](groups/TASK1.md#task1-02) Set priority and reject invalid progress | ~ | ~ | · | · | · | · | · | Check manual and derived progress with Windows readback. |
| [TASK1-03](groups/TASK1.md#task1-03) Move, copy and pin a task from its action menus | ~ | ~ | · | · | · | · | · | Verify all action menus and the resulting IDs across clients. |
| [TASK1-04](groups/TASK1.md#task1-04) Complete, abandon, restore and purge a task | ~ | ~ | · | · | · | · | · | Verify completed, abandoned and trashed records on a fresh client. |
| [TASK1-05](groups/TASK1.md#task1-05) Edit, check and reorder checklist entries | ~ | ~ | · | · | · | · | · | Check reorder cancellation and Windows readback of step order. |
| [TASK1-06](groups/TASK1.md#task1-06) Switch between description and checklist in detail | ~ | ~ | · | · | · | · | · | Check multiline conversion and empty checklist mode on Windows. |
| [TASK1-07](groups/TASK1.md#task1-07) Drop a task onto a checklist row | ~ | ~ | · | · | · | · | · | Verify branch membership after a rejected and accepted drop. |
| [TASK1-08](groups/TASK1.md#task1-08) Set and clear the date of a checklist entry | ~ | ~ | · | · | · | · | · | Repeat delivery with system notifications and verify date clearing. |

## TASK2

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [TASK2-01](groups/TASK2.md#task2-01) Create siblings and children and follow the parent breadcrumb | ~ | ~ | · | · | · | · | · | Check keyboard insertion and parent navigation after reopen. |
| [TASK2-02](groups/TASK2.md#task2-02) Drag to reparent, outdent or cancel a branch | ~ | ~ | · | · | · | · | · | Check drag feedback, Escape and cross-client order. |
| [TASK2-03](groups/TASK2.md#task2-03) Link a parent across lists and handle the fifth-level limit | ~ | ~ | · | · | · | · | · | Verify cross-list movement and fifth-level denial with Windows. |
| [TASK2-04](groups/TASK2.md#task2-04) Drop a branch into a sorted group or across a section boundary | ~ | ~ | · | · | · | · | · | Compare sorted drop results and replay across section boundaries. |

## CAL1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [CAL1-01](groups/CAL1.md#cal1-01) Navigate Day, Week and MultiDay at the selected date | ~ | ~ | · | · | · | · | · | Compare input, geometry and scroll with TickTick. |
| [CAL1-02](groups/CAL1.md#cal1-02) Navigate Month, MultiWeek, Year and Agenda | ~ | ~ | · | · | · | · | · | Compare live input and scroll with TickTick at both backing scales. |
| [CAL1-03](groups/CAL1.md#cal1-03) Schedule an unscheduled task from the arrange tray | ~ | ~ | · | · | · | · | · | Compare scrolling and drag frames with TickTick at both backing scales. |
| [CAL1-04](groups/CAL1.md#cal1-04) Move and resize timed and all-day entries | ~ | ~ | · | · | · | · | · | Compare live drag frames, edge timing and non-task paths. |
| [CAL1-05](groups/CAL1.md#cal1-05) Create or reschedule an owned Calendar event | ~ | ~ | · | · | · | · | · | Compare dialog placement and keyboard return with TickTick. Verify reminders against TaskovskyNet. |
| [CAL1-06](groups/CAL1.md#cal1-06) Respect the first weekday, week numbers and alternate calendar | ~ | ~ | · | · | · | · | · | Compare compact filters and focus with TickTick at both scales. |

## REPEAT1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [REPEAT1-01](groups/REPEAT1.md#repeat1-01) Create a daily or weekly series in Quick Add and advance it once | ~ | ~ | · | · | · | · | · | Compare localized input with TickTick at both scales. Check weekly patterns on Windows. |
| [REPEAT1-02](groups/REPEAT1.md#repeat1-02) Attach a repeat rule to an existing task | ~ | ~ | · | · | · | · | · | Verify original identity through completion and terminal replay. |
| [REPEAT1-03](groups/REPEAT1.md#repeat1-03) Preview future occurrences while only the current alarm fires | ~ | ~ | · | · | · | · | · | Check preview visibility and one current alarm on a signed install. |

## TIME1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [TIME1-01](groups/TIME1.md#time1-01) Stage, clear or cancel a task date from its anchored popup | ~ | ~ | · | · | · | · | · | [English repeat](history/inbox-repeat.md) above 98% before and after Escape. Row and detail geometry failed. [Picker diagnostics](history/opacity.md) await access. |
| [TIME1-02](groups/TIME1.md#time1-02) Save a time and duration across a civil-day boundary | ~ | ~ | · | · | · | · | · | Test all picker routes and compare with TickTick. |
| [TIME1-03](groups/TIME1.md#time1-03) Advance or delay a task and change its time zone | ~ | ~ | · | · | · | · | · | [Batch shift and Undo](history/batch-shift.md). Verify both routes and cross-midnight zone changes in the signed app. |
| [TIME1-04](groups/TIME1.md#time1-04) Set, snooze or skip an individual reminder | ~ | ~ | · | · | · | · | · | Verify live system delivery, snooze and skip on a disposable signed installation. |

## BOARD1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [BOARD1-01](groups/BOARD1.md#board1-01) Insert a card between two ranks in a column | ~ | ~ | · | · | · | · | · | Verify neighbors and card ID after Windows pull. |
| [BOARD1-02](groups/BOARD1.md#board1-02) Move a card between columns | ~ | ~ | · | · | · | · | · | Check edge timing, cancel and manual rank after reload. |
| [BOARD1-03](groups/BOARD1.md#board1-03) Rename, delete or transfer a populated column | ~ | ~ | · | · | · | · | · | Verify full destination search and removal policies on Windows. |
| [BOARD1-04](groups/BOARD1.md#board1-04) Persist board display options | ~ | ~ | · | · | · | · | · | Check menu focus and compact display against TickTick. |

## CAL2

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [CAL2-01](groups/CAL2.md#cal2-01) Show or hide a countdown and open its detail from Calendar | ~ | ~ | · | · | · | · | · | Month and Agenda layers, dated detail and day replay. Recheck full activity owners and matched pairs. [Plan](evidence/CAL2-01.json) |
| [CAL2-02](groups/CAL2.md#cal2-02) Apply Calendar visibility and item-display choices | ~ | ~ | · | · | · | · | · | [Week and Month](evidence/CAL2-02.json) with saved display choices and step routing. Recheck motion, reference controls and matched pairs. |
| [CAL2-03](groups/CAL2.md#cal2-03) Display a second local time zone | ~ | ~ | · | · | · | · | · | [Ordered rulers](history/clocks.md), DST drag and offline replay. Recheck clock equivalence, motion, Windows offsets and matched pairs. |
| [CAL2-04](groups/CAL2.md#cal2-04) Open event details, overflow and archive from Calendar | ~ | ~ | · | · | · | · | · | [Month overflow](history/overflow.md), focus return, archive and restore. Recheck detail placement, motion and matched pairs. |

## FIND2

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [FIND2-01](groups/FIND2.md#find2-01) Save a named Normal filter with no conditions | ~ | ~ | · | · | · | · | · | Verify revoked membership during editing, legacy fallback, Windows and [reference editor](evidence/FIND2-01.json). |
| [FIND2-02](groups/FIND2.md#find2-02) Save a Normal filter scoped by folder, tag presence and rolling date | ~ | ~ | · | · | · | · | · | Verify Preview, seeded edits, live team changes, Windows and [picker visuals](evidence/FIND2-02.json). |
| [FIND2-03](groups/FIND2.md#find2-03) Save a nested Advanced rule including negation | ~ | ~ | · | · | · | · | · | Verify open-picker refresh, Windows readback and [reference cards](evidence/FIND2-03.json). |
| [FIND2-04](groups/FIND2.md#find2-04) Preview results by list and return to the unsaved draft | ~ | ~ | · | · | · | · | · | Verify matched [preview states](evidence/FIND2-04.json), focus timings and Windows readback. |
| [FIND2-05](groups/FIND2.md#find2-05) Delete a saved filter and preserve it on Escape | ~ | ~ | · | · | · | · | · | Verify [reference controls](evidence/FIND2-05.json), assistive focus and Windows round trips. |

## LINE1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [LINE1-01](groups/LINE1.md#line1-01) Schedule a Timeline task from the arrange tray | ~ | ~ | · | · | · | · | · | Check packaged focus, Windows round trips and [TickTick filter and drag](evidence/LINE1-01.json). |
| [LINE1-02](groups/LINE1.md#line1-02) Navigate and change Timeline scales | ~ | ~ | · | · | · | · | · | Verify packaged hover, [Years and date focus](evidence/LINE1-02.json) and local ownership review. |
| [LINE1-03](groups/LINE1.md#line1-03) Group and color Timeline task blocks | ~ | ~ | · | · | · | · | · | Verify Windows readback, [reference states](evidence/LINE1-03.json) and an external layout change during rename. |
| [LINE1-04](groups/LINE1.md#line1-04) Move and resize a block at the viewport edge | ~ | ~ | · | · | · | · | · | Check instance scope, accessibility focus, Windows and [reference bars](evidence/LINE1-04.json). |

## MATRIX1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [MATRIX1-01](groups/MATRIX1.md#matrix1-01) Open the four quadrants and classify scheduled and unscheduled tasks | ~ | ~ | · | · | · | · | · | Verify [reference controls](design/matrix.md#matrix-presets), both Windows directions and matched pairs. |
| [MATRIX1-02](groups/MATRIX1.md#matrix1-02) Create and complete a task inside a quadrant | ~ | ~ | · | · | · | · | · | Finish options and editor setups, verify [reference states](design/matrix.md#matrix-task-creation), Windows round trips and matched pairs. |
| [MATRIX1-03](groups/MATRIX1.md#matrix1-03) Keep separate sort and drag order for each grouping | ~ | ~ | · | · | · | · | · | Verify [menu and drag states](design/matrix.md#matrix-order), Windows interoperability and matched pairs. |

## MATRIX2

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [MATRIX2-01](groups/MATRIX2.md#matrix2-01) Save a quadrant name and emoji and preserve them on Cancel | ~ | ~ | · | · | · | · | · | Verify [editor and popup states](design/matrix.md#matrix-editor), Windows interoperability and matched pairs. |
| [MATRIX2-02](groups/MATRIX2.md#matrix2-02) Move a folded branch into a custom quadrant | ~ | ~ | · | · | · | · | · | Verify [drag and fold states](design/matrix.md#matrix-branch-transfer), Windows interoperability and matched pairs. |
| [MATRIX2-03](groups/MATRIX2.md#matrix2-03) Collapse a group and swap two quadrant headers | ~ | ~ | · | · | · | · | · | Verify [header gestures](design/matrix.md#matrix-group-and-position), Windows interoperability and matched pairs. |
| [MATRIX2-04](groups/MATRIX2.md#matrix2-04) Reject an unsatisfiable or cancelled multi-task drop | ~ | ~ | · | · | · | · | · | Verify [drag feedback](design/matrix.md#matrix-mixed-selection), Windows interoperability and matched pairs. |

## NAV2

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [NAV2-01](groups/NAV2.md#nav2-01) Distinguish dated, completed and abandoned smart-list results | ~ | ~ | · | · | · | · | · | Recheck local-day boundaries and Windows history readback. |
| [NAV2-02](groups/NAV2.md#nav2-02) Pin and hide a smart list and restore its scoped sort | ~ | ~ | · | · | · | · | · | Verify saved scope order and visibility on relaunch. |
| [NAV2-03](groups/NAV2.md#nav2-03) Show only authorized tasks in Assigned to Me | ~ | ~ | · | · | · | · | · | Test assigned results after role changes with TEAM2. |
| [NAV2-04](groups/NAV2.md#nav2-04) Replace the default capture list when hiding Inbox | ~ | ~ | · | · | · | · | · | Check replacement choice, cancellation and default capture after restart. |

## ORG2

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [ORG2-01](groups/ORG2.md#org2-01) Create and edit a nested colored tag | ~ | ~ | · | · | · | · | · | Verify nested colors and parent changes on Windows. |
| [ORG2-02](groups/ORG2.md#org2-02) Assign and create tags through pickers and batch selection | ~ | ~ | · | · | · | · | · | Check batch picker behavior with TASK3. |
| [ORG2-03](groups/ORG2.md#org2-03) Merge two tags without stale references | ~ | ~ | · | · | · | · | · | Check saved filter and template references after merge. |
| [ORG2-04](groups/ORG2.md#org2-04) Delete or reorder a tag in the sidebar | ~ | ~ | · | · | · | · | · | Verify remaining tag order and cancellation after restart. |

## REPEAT2

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [REPEAT2-01](groups/REPEAT2.md#repeat2-01) Save a last-workday pattern and skip one occurrence | ~ | ~ | · | · | · | · | · | Check Windows and [reference states](evidence/REPEAT2-01.json). |
| [REPEAT2-02](groups/REPEAT2.md#repeat2-02) Change the repeat anchor and ending | ~ | ~ | · | · | · | · | · | Check Windows, [nested controls](design/scheduling.md#task-repeat-anchors) and [both setups](evidence/REPEAT2-02.json). |
| [REPEAT2-03](groups/REPEAT2.md#repeat2-03) Skip, detach or split a task occurrence | ~ | ~ | · | · | · | · | · | Verify scope, Windows replay and [picker states](evidence/REPEAT2-03.json). |
| [REPEAT2-04](groups/REPEAT2.md#repeat2-04) Edit the scope of an owned recurring Calendar event | ~ | ~ | · | · | · | · | · | Verify indexed edits in Windows and [event states](evidence/REPEAT2-04.json). |

## VIEW1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [VIEW1-01](groups/VIEW1.md#view1-01) Create, fold and rename a section in List view | ~ | ~ | · | · | · | · | · | Check fold retention, duplicate names and keyboard focus. |
| [VIEW1-02](groups/VIEW1.md#view1-02) Transfer or remove a section with contained tasks | ~ | ~ | · | · | · | · | · | Verify list and board membership after a Windows pull. |
| [VIEW1-03](groups/VIEW1.md#view1-03) Retain scoped sort and task order after reopening | ~ | ~ | · | · | · | · | · | Check manual ties and direction in each scope on Windows. |
| [VIEW1-04](groups/VIEW1.md#view1-04) Restore list presentation and switch Inbox layouts | ~ | ~ | · | · | · | · | · | Verify each Inbox layout and independent display settings on Windows. |

## FILE1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [FILE1-01](groups/FILE1.md#file1-01) Select files from task detail, Quick Add and a comment | · | · | · | · | · | · | · | — |
| [FILE1-02](groups/FILE1.md#file1-02) Preview, copy, save and remove an attachment | · | · | · | · | · | · | · | — |
| [FILE1-03](groups/FILE1.md#file1-03) Paste or drop an image into a task or comment | · | · | · | · | · | · | · | — |

## NOTE1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [NOTE1-01](groups/NOTE1.md#note1-01) Capture a note in a note list and move it to a mixed list | ~ | ~ | · | · | · | · | · | [Capture and move](history/notes.md), List and Board, restart and replay. Private reference lists pending. |
| [NOTE1-02](groups/NOTE1.md#note1-02) Convert a task to a note and back with the same identity | ~ | ~ | · | · | · | · | · | [Conversion and Undo](history/conversion.md), batch validation, restart and replay. Reference outcomes pending. |
| [NOTE1-03](groups/NOTE1.md#note1-03) Filter a mixed collection by item type | ~ | ~ | · | · | · | · | · | [Filtering](history/note-filter.md) by type with identical names. Reference comparison pending. |

## NOTE2

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [NOTE2-01](groups/NOTE2.md#note2-01) Apply bold to selected text and insert a slash-command heading | ~ | ~ | · | · | · | · | · | [Writing](history/writing.md) with exact selection and Undo. Compare focus and menu geometry. |
| [NOTE2-02](groups/NOTE2.md#note2-02) Edit lists, checkboxes and pasted text in the writing area | ~ | ~ | · | · | · | · | · | [Lists and inline checkboxes](history/list-writing.md), paste and replay. Compare controls and spoken status. |
| [NOTE2-03](groups/NOTE2.md#note2-03) Insert and follow a task link | ~ | ~ | · | · | · | · | · | [Task links](history/task-links.md), search, Undo, scoped navigation and replay. Recheck suggestion accessibility and focus. |
| [NOTE2-04](groups/NOTE2.md#note2-04) Use emoji and spelling actions from the editor | ~ | ~ | · | · | · | · | · | [Spelling and emoji](history/spelling.md), profile settings and Undo. Check dictionary and palette access. |
| [NOTE2-05](groups/NOTE2.md#note2-05) Edit in immersive and separate detail views | ~ | ~ | · | · | · | · | · | [Writing views](history/writing-views.md), selection, close validation, stale draft and replay. Recheck the detached reference. |
| [NOTE2-06](groups/NOTE2.md#note2-06) Toggle inline styles on a selected range | ~ | ~ | · | · | · | · | · | [Inline styles](history/inline-styles.md), selection replay, stacked delimiters and source protection. Recheck alternate controls. |
| [NOTE2-07](groups/NOTE2.md#note2-07) Insert a quote, code block and horizontal line | ~ | ~ | · | · | · | · | · | [Block editing](history/blocks.md), separators, selection, Undo and replay. Recheck alternate entry and compact reference. |
| [NOTE2-08](groups/NOTE2.md#note2-08) Insert and edit a URL with display text | ~ | ~ | · | · | · | · | · | [Link form](history/web-links.md), slash, Cancel, Undo and replay. Review differing validation and edit focus. |

## TASK3

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [TASK3-01](groups/TASK3.md#task3-01) Apply a batch action only to eligible selected rows | ~ | ~ | · | · | · | · | · | [Mixed dates](history/batch-dates.md), [priority](history/batch-priority.md) and [range selection](history/batch-priority.md#range-selection). [Shift and Undo](history/batch-shift.md). Check Merge and remaining eligibility. |
| [TASK3-02](groups/TASK3.md#task3-02) Duplicate, merge and undo batch completion or deletion | · | · | · | · | · | · | · | — |
| [TASK3-03](groups/TASK3.md#task3-03) Move a selected pair while preserving its children | · | · | · | · | · | · | · | — |
| [TASK3-04](groups/TASK3.md#task3-04) Expose the correct batch commands on Board and Matrix | · | · | · | · | · | · | · | — |

## TASK4

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [TASK4-01](groups/TASK4.md#task4-01) Post a comment and recover it with its task | · | · | · | · | · | · | · | — |
| [TASK4-02](groups/TASK4.md#task4-02) Display and remove a comment attachment | · | · | · | · | · | · | · | — |
| [TASK4-03](groups/TASK4.md#task4-03) Follow task and list activity after an offline move | · | · | · | · | · | · | · | — |

## TEMP1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [TEMP1-01](groups/TEMP1.md#temp1-01) Save a task or note as a named template | · | · | · | · | · | · | · | — |
| [TEMP1-02](groups/TEMP1.md#temp1-02) Browse, preview and edit the template library | · | · | · | · | · | · | · | — |
| [TEMP1-03](groups/TEMP1.md#temp1-03) Apply independent copies of a nested template | · | · | · | · | · | · | · | — |

## COUNT1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [COUNT1-01](groups/COUNT1.md#count1-01) Switch between active and archived countdowns and choose a type | · | · | · | · | · | · | · | — |
| [COUNT1-02](groups/COUNT1.md#count1-02) Create a birthday and show the age on its default card | · | · | · | · | · | · | · | — |
| [COUNT1-03](groups/COUNT1.md#count1-03) Configure anniversary, holiday and countdown dates | · | · | · | · | · | · | · | — |
| [COUNT1-04](groups/COUNT1.md#count1-04) Pin, group, archive and restore a populated card | · | · | · | · | · | · | · | — |
| [COUNT1-05](groups/COUNT1.md#count1-05) Save a dated remark in countdown detail | · | · | · | · | · | · | · | — |
| [COUNT1-06](groups/COUNT1.md#count1-06) Show the countdown in smart lists and deliver one reminder | · | · | · | · | · | · | · | — |

## FOCUS1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [FOCUS1-01](groups/FOCUS1.md#focus1-01) Run, pause, resume and finish a Pomodoro on one PC | · | · | · | · | · | · | · | — |
| [FOCUS1-02](groups/FOCUS1.md#focus1-02) Take or abandon a break and select the end sound | · | · | · | · | · | · | · | — |
| [FOCUS1-03](groups/FOCUS1.md#focus1-03) Retain a named timer and its linked history after replay | · | · | · | · | · | · | · | — |

## HAB1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [HAB1-01](groups/HAB1.md#hab1-01) Create an interval habit in a new section | · | · | · | · | · | · | · | — |
| [HAB1-02](groups/HAB1.md#hab1-02) Set weekday, weekly quota or interval frequency | · | · | · | · | · | · | · | — |
| [HAB1-03](groups/HAB1.md#hab1-03) Define a measured or yes/no habit with an icon | · | · | · | · | · | · | · | — |
| [HAB1-04](groups/HAB1.md#hab1-04) Schedule habit reminders and suppress closed days | · | · | · | · | · | · | · | — |

## HAB2

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [HAB2-01](groups/HAB2.md#hab2-01) Select and clear a day on the seven-day strip | · | · | · | · | · | · | · | — |
| [HAB2-02](groups/HAB2.md#hab2-02) Record, backdate and correct a measured check-in | · | · | · | · | · | · | · | — |
| [HAB2-03](groups/HAB2.md#hab2-03) Read month progress, streaks and completed cycles | · | · | · | · | · | · | · | — |

## SET1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [SET1-01](groups/SET1.md#set1-01) Open Settings from the keyboard and change application language | · | · | · | · | · | · | · | — |
| [SET1-02](groups/SET1.md#set1-02) Apply and reset new-task defaults | ~ | ~ | · | · | · | · | · | Check overdue Today ordering, Settings subpages and Windows readback. |
| [SET1-03](groups/SET1.md#set1-03) Restore functional display choices on the default theme | · | · | · | · | · | · | · | — |
| [SET1-04](groups/SET1.md#set1-04) Change feature rail order and smart-list visibility | · | · | · | · | · | · | · | — |
| [SET1-05](groups/SET1.md#set1-05) Set a global shortcut and reject a duplicate assignment | · | · | · | · | · | · | · | — |
| [SET1-06](groups/SET1.md#set1-06) Change smart recognition for new captures | · | · | · | · | · | · | · | — |

## CAL3

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [CAL3-01](groups/CAL3.md#cal3-01) Open course detail and move between lessons | · | · | · | · | · | · | · | — |
| [CAL3-02](groups/CAL3.md#cal3-02) Archive a class or a course and suppress its alarm | · | · | · | · | · | · | · | — |

## DESK1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [DESK1-01](groups/DESK1.md#desk1-01) Reopen a pinned sticky note with its saved text and bounds | · | · | · | · | · | · | · | — |
| [DESK1-02](groups/DESK1.md#desk1-02) Retain an independent task list and Calendar across restart | · | · | · | · | · | · | · | — |
| [DESK1-03](groups/DESK1.md#desk1-03) Open Matrix, Habits and a named countdown independently | · | · | · | · | · | · | · | — |

## FOCUS2

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [FOCUS2-01](groups/FOCUS2.md#focus2-01) Correct, filter and batch-edit Focus history | · | · | · | · | · | · | · | — |
| [FOCUS2-02](groups/FOCUS2.md#focus2-02) Read Focus daily timeline and statistics across midnight | · | · | · | · | · | · | · | — |
| [FOCUS2-03](groups/FOCUS2.md#focus2-03) Reconcile a task’s Focus detail and list summary | · | · | · | · | · | · | · | — |

## FOCUS3

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [FOCUS3-01](groups/FOCUS3.md#focus3-01) Move a timer between main and mini views | · | · | · | · | · | · | · | — |
| [FOCUS3-02](groups/FOCUS3.md#focus3-02) Resume in full-screen or beside-task mode | · | · | · | · | · | · | · | — |
| [FOCUS3-03](groups/FOCUS3.md#focus3-03) Control a timer from the independent Focus window | · | · | · | · | · | · | · | — |

## HAB3

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [HAB3-01](groups/HAB3.md#hab3-01) Switch between habit list and card layouts | · | · | · | · | · | · | · | — |
| [HAB3-02](groups/HAB3.md#hab3-02) Move a habit between sections and restore it after archiving | · | · | · | · | · | · | · | — |
| [HAB3-03](groups/HAB3.md#hab3-03) Export corrected habit history to a workbook | · | · | · | · | · | · | · | — |
| [HAB3-04](groups/HAB3.md#hab3-04) Delete a habit that has linked Focus history | · | · | · | · | · | · | · | — |

## PRINT1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [PRINT1-01](groups/PRINT1.md#print1-01) Print a selected task page to the local PDF queue | · | · | · | · | · | · | · | — |
| [PRINT1-02](groups/PRINT1.md#print1-02) Preview list and summary pagination | · | · | · | · | · | · | · | — |
| [PRINT1-03](groups/PRINT1.md#print1-03) Preview Day, Week and Month Calendar printouts | · | · | · | · | · | · | · | — |

## SET2

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [SET2-01](groups/SET2.md#set2-01) Lock and unlock the workspace without exposing the current draft | · | · | · | · | · | · | · | — |
| [SET2-02](groups/SET2.md#set2-02) Hide the content of a reminder while locked | · | · | · | · | · | · | · | — |

## SUM1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [SUM1-01](groups/SUM1.md#sum1-01) Filter and group a work summary with nested tasks | · | · | · | · | · | · | · | — |
| [SUM1-02](groups/SUM1.md#sum1-02) Save report options as a named template | · | · | · | · | · | · | · | — |
| [SUM1-03](groups/SUM1.md#sum1-03) Copy, export and insert the same report in a note | · | · | · | · | · | · | · | — |

## WIDGET1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [WIDGET1-01](groups/WIDGET1.md#widget1-01) Update task-list and Matrix widgets when a task changes | · | · | · | · | · | · | · | — |
| [WIDGET1-02](groups/WIDGET1.md#widget1-02) Show a check-in in the individual, list and week habit widgets | · | · | · | · | · | · | · | — |
| [WIDGET1-03](groups/WIDGET1.md#widget1-03) Open Calendar, single-countdown and countdown-list widgets | · | · | · | · | · | · | · | — |
| [WIDGET1-04](groups/WIDGET1.md#widget1-04) Restore widget placement, pinning and open/closed state | · | · | · | · | · | · | · | — |

## TEAM1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [TEAM1-01](groups/TEAM1.md#team1-01) Promote an existing list and invite named recipients | · | · | · | · | · | · | · | — |
| [TEAM1-02](groups/TEAM1.md#team1-02) Request access by link and grant comment permission on approval | · | · | · | · | · | · | · | — |
| [TEAM1-03](groups/TEAM1.md#team1-03) Change role, transfer ownership and remove access | · | · | · | · | · | · | · | — |

## TEAM2

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [TEAM2-01](groups/TEAM2.md#team2-01) Assign a member from a shared task or Quick Add | · | · | · | · | · | · | · | — |
| [TEAM2-02](groups/TEAM2.md#team2-02) Open a shared task from a notification and enforce revoked access | · | · | · | · | · | · | · | — |
| [TEAM2-03](groups/TEAM2.md#team2-03) Select invitees in the native team dialog | · | · | · | · | · | · | · | — |

## GUIDE1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [GUIDE1-01](groups/GUIDE1.md#guide1-01) Select or skip first-run features and starter lists | · | · | · | · | · | · | · | — |
| [GUIDE1-02](groups/GUIDE1.md#guide1-02) Open contextual help, coaches and workspace tips | · | · | · | · | · | · | · | — |
| [GUIDE1-03](groups/GUIDE1.md#guide1-03) Manage the local account session from sign-in and account settings | · | · | · | · | · | · | · | — |

## OPS1

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [OPS1-01](groups/OPS1.md#ops1-01) Read the installed version’s release notes and retain dismissal | · | · | · | · | · | · | · | — |
| [OPS1-02](groups/OPS1.md#ops1-02) Cancel a readiness check and distinguish maintenance from offline | · | · | · | · | · | · | · | — |
| [OPS1-03](groups/OPS1.md#ops1-03) Recover the same profile after an unexpected application error | · | · | · | · | · | · | · | — |

## SET3

| Workflow | Code | B | Wire | F | V90 | V95 | Q | Evidence or next action |
| --- | :-: | :-: | :-: | :-: | :-: | :-: | :-: | --- |
| [SET3-01](groups/SET3.md#set3-01) Cancel or apply the selected proxy mode | ~ | ~ | · | · | · | · | · | Check HTTPS system mode and focus return on Mac. Map the matching TickTick controls. |
| [SET3-02](groups/SET3.md#set3-02) Reconnect through an authenticated proxy without losing a queued task | ~ | ~ | · | · | · | · | · | Exercise authenticated CONNECT. Compare the compact sheet with TickTick or document the adaptation. |
