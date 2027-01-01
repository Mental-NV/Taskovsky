# Execution roadmap

[Plan](README.md) · [Mac tracker](tracker.md) · [Qualification](verification.md) · [iPhone](iphone.md)

## Current checkpoint

**Latest Mac change** · [b8c5382](https://github.com/Mental-NV/Taskovsky/commit/b8c5382d3eb1eeb099f1b9580dce03d4f619671d) is the verified [Calendar countdowns](phase-0.md#calendar-countdowns) checkpoint for [CAL2-01](groups/CAL2.md#cal2-01). The signed build, keyboard and restart checks cover the countdown action. The Agenda layers and Windows round trip remain open. The [two setups](evidence/CAL2-01.json) have no scored pair or release credit.

**Previous focused checks** · [d632808 owned event edits](phase-0.md#owned-event-edits), [dd32eb3 task occurrence scope](phase-0.md#task-occurrence-scope), [0d1e418 repeat anchors](phase-0.md#repeat-anchors), [b13f602 calendar patterns](phase-0.md#calendar-patterns), [889a056 workdays and Skip](phase-0.md#workday-repeats-and-skip), [a93d11c mixed Matrix selection](phase-0.md#matrix-mixed-selection), [ca8130a quadrant positions](phase-0.md#matrix-group-and-position), [bb8ddd7 branch transfer](phase-0.md#matrix-branch-transfer), [c35ae47 quadrant editor](phase-0.md#matrix-editor), [2dda4a9 quadrant order](phase-0.md#matrix-order), [75028ca quadrant creation and completion](phase-0.md#matrix-task-creation), [d79ecf2 older Matrix accounts](phase-0.md#matrix-upgrade), [b25a62a v3 Matrix presets](phase-0.md#matrix-presets), [6e2c4e9 filter deletion](phase-0.md#saved-filter-deletion), [4f24dfd Preview](phase-0.md#saved-filter-preview), [e087800 Advanced filters](phase-0.md#advanced-filter-cards), [f179947 Normal conditions](phase-0.md#normal-filter-conditions), [badf42c Normal creation](phase-0.md#normal-saved-filters), [4ae048f scheduled moves and resizing](phase-0.md#timeline-block-movement), [29445ca section actions](phase-0.md#timeline-section-actions), [32a4dee display settings](phase-0.md#timeline-display), [32d3073 navigation](phase-0.md#timeline-navigation) and [1674e5a tray placement](phase-0.md#timeline-tray-placement) with TaskovskyNet `b4c6ce05`. The [date pilot](phase-0.md#connected-ticktick-pilot) and [Inbox readiness](phase-0.md#connected-inbox-readiness) record earlier reference observations. Historical tests add no current credit.

**Next verification** · [TIME1-01](groups/TIME1.md#time1-01) for [EXIT-01 and EXIT-02](groups/EXIT.md). Connected access works. The [Visual QA utility](phase-0.md#visual-qa-utility) passed synthetic 2× PNG checks. Matched capture needs Screen Recording permission for the installed helper. Retry with `scripts/visual-qa.sh status` and an actual window pair. Use the [setup instructions](../../Tools/TaskovskyVisualQA/README.md#install-and-check-access). Recheck empty Inbox and expanded sidebar sections, content bounds, clock, locale, counts and scale. Review and freeze the plan before scoring. Repeat English 1440 × 900 and Russian 1024 × 768 twice with fresh records, keyboard return and the shifted-control test.

**Next independent implementation** · Resume the Agenda portion of [CAL2-01](groups/CAL2.md#cal2-01) from the [checkpoint](phase-0.md#calendar-countdowns). Open today’s reminder, yesterday’s check-in and one focus record by ID. Verify independent visibility, calendar date and detail on restart. Revisit the phase 5 editors and CAL2-02 display tabs. Project owner review remains open for [Calendar overlays](mac-design.md#calendar-overlays), [owned events](mac-design.md#owned-calendar-event-scope), [occurrence scope](mac-design.md#task-occurrence-scope), [repeat controls](mac-design.md#task-repeat-anchors), [Matrix controls](mac-design.md#matrix-mixed-selection) and [filter controls](mac-design.md#saved-filter-deletion). Retry under the [escalation procedure](ticktick-qa.md#resolve-an-unavailable-state) with comparable private data and interactive access.

| Phase 0 prerequisite | Current evidence and retry condition |
| --- | --- |
| Mac and service | [Calendar countdowns](phase-0.md#calendar-countdowns) passed signed keyboard, restart and unchanged account checks. [Owned event edits](phase-0.md#owned-event-edits) passed the signed app check, same-build restart, offline reopen, lost-reply replay and fresh service readback. Investigate the separate [cross-build startup stall](phase-0.md#matrix-task-creation) with a consistent signing identity. Repeat on the release candidate. |
| Windows | Blocked pending the [Windows x64 host and toolchain](phase-0.md#baseline-and-disposable-service). Run the unchanged pinned executable against the disposable service, verify both authorship directions and record [EXIT-05](groups/EXIT.md#exit-05--verify-compatibility-and-replay-for-changed-durable-families). A separate HTTP or Swift reader supplies partial service evidence only. |
| Isolated TickTick visual comparison | **Unblocked for connected QA.** [Live English trial](phase-0.md#connected-ticktick-pilot) used the installed account with normal sync and isolated test records. [EXIT-01 and EXIT-02](groups/EXIT.md) still need matched frames, repeats and control checks under the [pilot](ticktick-qa.md#comparison-pilot). Network isolation is relevant only to explicit offline cases. |

## Phase 0 · Establish a working vertical slice

1. Verify the Apple and TaskovskyNet Git revisions and active branches. Record the [installed TickTick build](ticktick-qa.md#identify-the-installed-build), map UI states and identify Premium cues to omit. Run the [Apple baseline checks](../spec/ci-cd.md). Prepare an isolated PostgreSQL-backed TaskovskyNet service and a pinned Windows client for feature and cross-client checks. Use the [authorized connected session](ticktick-qa.md#connected-reference-session) for [EXIT-01 and EXIT-02](groups/EXIT.md). Use equivalent synthetic fixtures, locales and clocks. A missing Windows host blocks Windows execution and round trips. Track any missing reference state separately.
2. Start with the [existing Swift codec vectors](verification.md#commands-for-implementation-changes). Verify the existing shared package, wire fixtures, versioned codecs and profile database. Test opaque IDs, numeric strings, optional members, full replacement and unknown-field pause. Make every known payload decodable before connecting a production-shaped account.
3. Check origin and account entry, safe token rotation, session ownership, explicit upgrade, snapshot staging, incremental pull and outbox replay. Use GUIDE1-03 and SET3 paths for the minimum entry controls. Sign in from an empty Mac profile, see the true Inbox and open a Windows task.
4. Connect the smallest useful end-to-end action. Create in Mac Inbox offline, restart, drop the first successful response, recover, read in Windows, edit there and pull back. Validate the second Mac profile, switch-user isolation, a stale base and a changed generation. Rebuild iPhone against the new API. Keep the Windows prerequisite open until both directions are repeatable.
5. Implement remaining shared readers and command codecs, file staging, capability lookup, membership-aware projections, activity and calendar clock adapters as consumers need them. Seed tests before exposing a write. No fallback from account mode to a mock store.

While a prerequisite is blocked, continue independent account actions, shared rules, service tests and candidate-only native checks. Record the blocked portion separately. Do not expand paired visual qualification until the pilot is repeatable or close a dependent gate using a substitute client. A verified implementation milestone can land with documented external checks pending. Never publish a change with a failing required local check.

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
/goal Deliver Taskovsky for Mac. Keep the existing iPhone surfaces compatible.

Read docs/README.md and the relevant business, UI and test guides in docs/spec/.
Under docs/parity/ read README.md, roadmap.md, tracker.md, verification.md,
ticktick-qa.md, mac-design.md, evidence.md, the selected group and applicable technical chapters.

Before each milestone check the working tree and remote main. Verify the
TaskovskyNet pin in the parity README. Resume from the last verified checkpoint.
Recheck the three phase 0 prerequisites and the current checkpoint. Choose the
earliest ready action in roadmap dependency order.
For blocked work record the exact prerequisite and retry condition, then continue
independent work. At each checkpoint name the next verification task and
next independent Mac implementation separately. Try the earliest ready
verification first. Track connected TickTick access, matched capture readiness
and Windows interoperability independently. Historical runs earn no current credit.

Implement every TaskovskyNet action from the actual Windows and Core handlers
and server rules. Trace the active Mac account route. Preserve validation,
permissions, persistence, replay, unsupported rich text and unrelated fields.
Keep shared rules separate from platform UI. Keep Windows and the server unchanged.

Use installed TickTick for Mac for UI and UX. Omit crowns, Premium badges, paywalls
and upgrade prompts. Keep every TaskovskyNet feature regardless of TickTick pricing.
Exclude TickTick-only features. Link each handler and expected effect to its
active Mac route or documented local owner. Record observed controls and Mac
adaptations in the design guide. Preserve TaskovskyNet effects when gestures
differ. Escalate persistently inaccessible states under the QA procedure.

Use synthetic Taskovsky and Windows profiles and disposable TaskovskyNet services.
For TickTick UI QA, use the authorized current Mac account with normal sync.
Use unique private QA records. Verify targets before edits, remove only those
records to recoverable Trash, check cleanup and restore the prior view. Recheck
Inbox and expanded sidebar sections after relaunch. Only the small rail avatar
may remain in private local QA images. Keep images out of Git and shared reports.
Keep all other unrelated data out of evidence. Leave SQLite untouched. Reserve offline
checks for cases that require disconnection. Report observations and scores separately.

Declare workflow ID, case, fixture, expected effects and visual states before coding.
Classify each state as direct, approved native or blocked. Missing access alone
cannot justify a native exception. Deliver a complete action with negative paths,
cancellation, persistence, tests and visual checks. Follow the roadmap verification
and checkpoint steps. Record evidence against the tested candidate. Separate
implementation progress, defects, measured failures and unproven checks.
Freeze the reviewed configuration plan independently of results before capture.
Check the actual screen, action, focus, geometry and data effects alongside each
pair. Keep milestone history and count only qualifying final-candidate evidence.
Never waive a gate, transfer a score or inflate a mask.

Work directly on main. Preserve unrelated work. Recheck remote main before publishing.
Commit and push each verified milestone with the configured identity and plain
task-focused messages without tool attribution. Never create a separate branch or pull
request, force-push, overwrite others’ work or deploy.

Continue across sessions until all 173 Mac workflows, six shared checks and I01–I12
pass on the final candidate. Run python3 -B scripts/check_parity.py --release
for sign-off. Report remaining failures and unproven behavior separately.
```

## Checkpoint and resume

1. **Choose a milestone.** Fetch `origin/main` and fast-forward local `main` when safe. Check the current checkpoint and run `python3 -B scripts/check_parity.py`. Reconcile the tracker with the current code and reopen stale gates. Choose the earliest incomplete prerequisite or ready workflow by phase, priority and ID. Trace the TaskovskyNet action. Declare TickTick states, omitted Premium cues, the fixture mapping, expected writes and checks before coding.
2. **Verify the change.** Follow the [test guide](../spec/ci-cd.md) and [acceptance checks](verification.md). For Mac code run `swift test --disable-sandbox` and `./scripts/build-app.sh`. For shared changes also build and test iPhone. Exercise changed UI with disposable data, including keyboard, resize, interruption, Cancel, Escape, reload, Undo, appearance and reduced motion where applicable. For visual checks use the [connected reference procedure](ticktick-qa.md#connected-reference-session) and [measurement rules](verification.md#measurement-rules). For documentation alone check paths, links, anchors, labels and the file list.
3. **Record the result.** Update the affected baseline only for behavior that now works. Keep plans and progress in the parity documents and raw evidence outside the baseline. Update the owning [tracker row](tracker.md) and [review record](evidence.md). Refresh the short checkpoint above with the tested revision, remaining implementation, blockers, retry events, next verification and next independent implementation. Append detailed history to [the evidence log](phase-0.md). Leave unverified gates open. If a required check fails, fix and rerun it before publishing the affected change. If blocked, record the retry condition and continue independent work.
4. **Publish the verified milestone.** Review the diff, stage only the intended files and check the staged diff. If `origin/main` advanced, reconcile the changes and rerun affected checks before pushing. Push a normal fast-forward update to `main` and verify the remote contains the commit. Report the SHA, environment, builds, automated tests, native observations and skipped checks separately. A later tracker update may reference that verified SHA.
