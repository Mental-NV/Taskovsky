# Execution roadmap

[Plan](README.md) · [Mac tracker](tracker.md) · [Qualification](verification.md) · [iPhone](iphone.md)

**Target executor** · GPT-6.3 Astra (Extra High). Use bounded changes and durable checkpoints. Keep the Windows phase numbering and priority labels. A phase owns feature completion, while technical prerequisites may land earlier. Never count a dependency twice.

## Phase 0 · Establish a working vertical slice

1. Verify both Git revisions and active branches. Run the [Apple baseline checks](../spec/ci-cd.md). Prepare an isolated PostgreSQL-backed TaskovskyNet instance, a Windows reference build from the pin and a synthetic account. Save stable fixture IDs, locale and clock. Start [EXIT-01 and EXIT-02](groups/EXIT.md). A missing Windows desktop blocks visual proof only.
2. Start with the [existing Swift codec vectors](verification.md#commands-for-implementation-changes). Add the shared package target, wire fixtures, versioned codecs and profile database. Test opaque IDs, numeric strings, optional members, full replacement and unknown-field pause. Make every known payload decodable before connecting a production-shaped account.
3. Implement origin and account entry, safe token rotation, session ownership, explicit upgrade, snapshot staging, incremental pull and outbox replay. Use GUIDE1-03 and SET3 paths for the minimum entry controls. Sign in from an empty Mac profile, see the true Inbox and open a Windows task.
4. Connect the smallest useful end-to-end action. Create in Mac Inbox offline, restart, drop the first successful response, recover, read in Windows, edit there and pull back. Validate the second Mac profile, switch-user isolation, a stale base and a changed generation. Rebuild iPhone against the new API. Hold broad UI rollout until this slice is repeatable.
5. Implement remaining shared readers and command codecs, file staging, capability lookup, membership-aware projections, activity and calendar clock adapters as consumers need them. Seed tests before exposing a write. No fallback from account mode to a mock store.

## Delivery order

| Phase | Ownership and workflow count | Implement in dependency order | Exit demonstration |
| --- | --- | --- | --- |
| 1 | Core tasks · 33 | NAV1 → ORG1 → CAP1 → TASK1 → TASK2 → FIND1 | Resize, capture, edit, nest, search, trash and restore the same data offline and on Windows. Bring forward minimal date, board, tag or sharing bindings needed for dependent cases. |
| 2 | Scheduling · 13 | TIME1 → REPEAT1 → CAL1 | One task across List and Calendar, DST, owned event, delivery, linked series, lost reply and exactly one advance. All 46 P0 workflows now have an owner and executable fixtures. |
| 3 | Planning · 40 | NAV2 → ORG2 → VIEW1 → BOARD1 → LINE1 → FIND2 → MATRIX1 → MATRIX2 → REPEAT2 → CAL2 | Exercise scoped sorting, section operations, group drops, rule edits, permissions and Calendar overlays on the same IDs. Revisit CAP1-06 and TASK2-04. |
| 4 | Detail and documents · 24 | NOTE1 → NOTE2 → TASK3 → TEMP1 → FILE1 → TASK4 | Round-trip raw Markdown, templates, batch operations, verified bytes, comments and move history. Test shared destinations after phase 7. |
| 5 | Daily tools · 22 | SET1 → HAB1 → HAB2 → COUNT1 → FOCUS1 | Reopen defaults, alarms, check-ins and running or paused timer. Correct the same records through Calendar. Recheck CAL2-01. |
| 6 | Desktop and reports · 27 | CAL3 → HAB3 → FOCUS2 → FOCUS3 → SUM1 → PRINT1 → DESK1 → WIDGET1 → SET2 | Multi-window changes update one record. Exercise all eight widgets, privacy, output, corrections, restarts and lock coverage. |
| 7 | First-party sharing · 6 | TEAM1 → TEAM2 | Promote with files and membership, replay, rotate a link, change roles and revoke. Rerun dependent search, filter, sorting, capture, template, activity, attachment, summary and assigned workflows. |
| 8 | Entry and maintenance · 8 | GUIDE1 → SET3 → OPS1 | Fresh install to v3, existing accounts, proxy reconnect, same-profile recovery, unsupported schema and no stale data or sessions. |
| 9 | Mac qualification | Reconcile all [173 rows](tracker.md) and [six shared checks](groups/EXIT.md) | Every applicable state passes Q, and cross-client, restore and native desktop evidence matches the current candidate. |
| 10 | iPhone compatibility | Finish I01–I12 in [the phone matrix](iphone.md) | Use unchanged navigation and existing feature surfaces against the same engine. Rerun affected Mac rows and shared release checks after any shared fix. |

**Cross-phase dependencies.** Some Windows rows span later features. An early implementation may earn B only when its entire behavior passes. Mark the precise missing case and dependency, then pick the next independent row. Keep visual acquisition close to the change. Do not postpone all comparisons to phase 9. If Mac work is externally blocked, proceed with available Mac tests and shared code first, then independent phone compatibility work.

## Autonomous goal

Run this prompt from the Taskovsky repository root.

```text
/goal Deliver Taskovsky for Mac against the pinned TaskovskyNet server and Windows client.
Read docs/README.md and the relevant business, UI and test guides in docs/spec/.
Read README.md, roadmap.md, tracker.md and verification.md under docs/parity/.
Use the group page for the next open workflow. Verify the reference revision.
Start at phase 0 unless the repository already contains evidence for that prerequisite.
Keep the Mac target first and the existing iPhone surfaces compatible with shared code.
Work from actual client paths and handlers. Make necessary Mac adaptations explicit.
Keep shared rules separate from platform UI. Preserve unsupported rich text and
unrelated fields. Use only synthetic profiles and disposable services for testing.
Implement a complete user action, its negative paths, persistence, tests and visual checks.
Keep Windows and the server unchanged. Report defects separately from intended behavior.
Do not claim an unrun check, transfer a Windows score, inflate masks or invent a feature.

Work directly on main. Check the working tree and remote head before each milestone.
Preserve unrelated work. Follow the verification and checkpoint steps in this roadmap.
Commit and push each verified milestone to main without a separate branch or pull request.
Use the configured Git identity and plain, task-focused commit messages without tool
attribution. Never force-push, overwrite someone else's work or deploy.

Continue across sessions from the last verified candidate. If blocked, document the exact
prerequisite and retry condition and continue the highest-priority independent work.
Finish when all 173 Mac workflows, all six shared checks and I01–I12 pass on the final
candidate. Report remaining failures and unproven behavior separately.
```

## Checkpoint and resume

1. **Choose a milestone.** Fetch `origin/main` and fast-forward local `main` when safe. Reconcile the tracker with the current code and reopen stale gates. Choose the earliest incomplete prerequisite or ready workflow by phase, priority and ID. Define the fixture, states, expected writes and checks before coding.
2. **Verify the change.** Follow the [test guide](../spec/ci-cd.md) and [acceptance checks](verification.md). For Mac code run `swift test --disable-sandbox` and `./scripts/build-app.sh`. For shared changes also build and test iPhone. Exercise changed UI with disposable data, including keyboard, resize, interruption, Cancel, Escape, reload, Undo, appearance and reduced motion where applicable. For documentation alone check paths, links, anchors, labels and the file list.
3. **Record the result.** Update the affected baseline only for behavior that now works. Keep plans and progress in the parity documents and raw evidence outside the baseline. Record the gate, evidence location and next action in the owning row or the phase 0 checkpoint. Leave unverified gates open. If a required check fails, fix and rerun it before publishing the affected change. If blocked, record the retry condition and continue independent work.
4. **Publish the verified milestone.** Review the diff, stage only the intended files and check the staged diff. If `origin/main` advanced, reconcile the changes and rerun affected checks before pushing. Push a normal fast-forward update to `main` and verify the remote contains the commit. Report the SHA, environment, builds, automated tests, native observations and skipped checks separately. A later tracker update may reference that verified SHA.

**Phase 0 checkpoint** · [Service fixture, personal replica and Mac Inbox](phase-0.md). The [recovery drill](phase-0.md#recovery-drill) retained a draft across a changed generation. The [draft inspector](phase-0.md#parked-drafts) exposes the saved fields. [Connection settings](phase-0.md#connection-settings) cover authenticated loopback replay and origin isolation. [Personal list navigation](phase-0.md#personal-list-navigation) restores selection, folds and scroll offset per profile. [Compact navigation](phase-0.md#compact-navigation-and-window-restore) exercises the 581 and 582 point boundary. [Offline edits](phase-0.md#successive-offline-edits) preserve submission order. [Title editing](phase-0.md#mac-title-editing) covers the detail fold in hosted views. [Calendar Week](phase-0.md#account-calendar-week) supplies a read-only personal destination. [The Command Menu](phase-0.md#account-command-menu-and-search) opens Calendar and supports a personal keyword search. [Account activation](phase-0.md#account-window-activation) covers the saved-profile rail, native minimize and restore handlers. [Account list creation](phase-0.md#account-list-creation) persists all eight supported type and view combinations. [iPhone sheet controls](phase-0.md#iphone-sheet-controls) revisit five failures on three simulator configurations. Repeat the full phone suite on the final candidate. Retry physical Dock and menu bar actions for [NAV1](groups/NAV1.md) and compare [list icon](phase-0.md#account-list-icons) results with Windows. [Folder creation](phase-0.md#account-folder-creation) saves independently of its list. [List and folder moves](phase-0.md#account-list-order) retain task memberships. [Removing a folder](phase-0.md#account-folder-removal) ungroups its lists offline. [List duplication](phase-0.md#account-list-copies) includes the three completion policies, repeats and direct files. [Pin, default and archive](phase-0.md#account-list-archive) cover personal lists. [List editing and deletion](phase-0.md#account-list-editing) recheck concurrent arrivals. [Inbox priority](phase-0.md#account-priority-capture) covers the first slash action. [Inbox dates](phase-0.md#account-date-capture) retain Tomorrow across title Undo. [Personal destinations and links](phase-0.md#account-capture-references) cover Inbox list and tag choices. [Mac capture windows](phase-0.md#account-capture-windows) keep list and global drafts separate. [Task defaults](phase-0.md#account-task-defaults) cover personal preferences and per-task overrides. [Board capture](phase-0.md#account-board-capture) follows the column header plus. [Detail text](phase-0.md#account-detail-text) covers combined title and description changes. [Completion and Undo](phase-0.md#account-task-completion) keep the selected text and recheck the record before reverting. [Task properties](phase-0.md#account-task-properties) preserve the stored percentage independently of the checklist. [Task moves](phase-0.md#account-task-moves) cover personal lists and sections. [Duplicate](phase-0.md#account-task-copies) copies a personal task, its active branch and direct files. [Closure choices](phase-0.md#account-closure-choices-and-completion-dates) include Won’t Do and date correction. [History](phase-0.md#account-task-history) groups Completed by local day and shows Abandoned when populated. [Trash](phase-0.md#account-task-trash) covers personal deletion, restore and purge. [Checklist entries](phase-0.md#account-checklist-entries) cover editing, checking and reordering. [Conversion](phase-0.md#account-checklist-conversion) covers description and checklist switching for personal tasks. [Branch drops](phase-0.md#account-checklist-branch-drops) move a personal branch onto an entry. [Entry dates](phase-0.md#account-checklist-dates) cover personal dates, times and foreground catch-up. [Relative creation](phase-0.md#relative-tasks-and-parent-navigation) covers personal siblings, children and parent navigation. [Branch placement](phase-0.md#personal-branch-drag) covers single personal branches and outdent. [Parent links](phase-0.md#personal-parent-links) cover a personal branch across lists and the five-level limit. [Sorted sections](phase-0.md#sorted-section-drops) cover title ordering, section folds and branch moves across headings. [Priority and date drops](phase-0.md#priority-and-date-drops) cover root changes in personal lists. [Full search filters](phase-0.md#full-search-filters) cover personal criteria, date ranges and selected titles. [Joined search](phase-0.md#joined-list-search) covers named assignees and membership loss. Return to [FIND1-03](groups/FIND1.md#find1-03) for writable shared commands with TEAM1 and TEAM2. [Task date editing](phase-0.md#personal-task-dates) covers the anchored picker, date changes and overnight ranges. [Schedule adjustments](phase-0.md#personal-schedule-adjustments) cover zone changes, shifts and custom durations. [Individual reminder edits](phase-0.md#personal-reminder-rules) cover custom offsets, snooze, skip and reset. Continue [TIME1-04](groups/TIME1.md#time1-04) with delivery, local receipts and stale alerts. Windows capture remains blocked. No workflow gate has passed.
