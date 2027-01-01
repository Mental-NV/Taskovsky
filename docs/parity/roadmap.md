# Execution roadmap

[Checkpoint](checkpoint.md) · [Autonomous goal](goal.md) · [Tracker](tracker.md) · [Qualification](verification.md) · [iPhone](iphone.md)

## Phase 0 · Establish a working vertical slice

1. Verify the Apple and TaskovskyNet Git revisions and active branches. Record the [installed TickTick build](ticktick-qa.md#identify-the-installed-build), map UI states and identify Premium cues to omit. Run the [Apple baseline checks](../spec/ci-cd.md). Prepare an isolated PostgreSQL-backed TaskovskyNet service and a pinned Windows client for feature and cross-client checks. Use the [authorized connected session](ticktick-qa.md#connected-reference-session) for [EXIT-01 and EXIT-02](groups/EXIT.md). Use equivalent synthetic fixtures, locales and clocks. A missing Windows host blocks Windows execution and round trips. Track any missing reference state separately.
2. Start with the [existing Swift codec vectors](../spec/testing/integration.md#commands-for-implementation-changes). Verify the existing shared package, wire fixtures, versioned codecs and profile database. Test opaque IDs, numeric strings, optional members, full replacement and unknown-field pause. Make every known payload decodable before connecting a production-shaped account.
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
