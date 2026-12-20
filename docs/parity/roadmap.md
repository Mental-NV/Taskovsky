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

```text
Deliver Taskovsky for Mac against the pinned TaskovskyNet server and Windows client.
Read AGENTS.md, docs/parity/README.md, roadmap.md, tracker.md and verification.md.
Use the group page for the next open workflow. Verify the pin before changing scope.
Start at phase 0 unless the repository already contains evidence for that prerequisite.
Keep the Mac target first and the existing iPhone surfaces compatible with shared code.
Work from actual client paths and handlers. Make necessary Mac adaptations explicit.
Implement a complete user action, its negative paths, persistence, tests and visual checks.
Keep Windows and the server unchanged. Use synthetic profiles and disposable services.
Do not claim an unrun check, transfer a Windows score, inflate masks or invent a feature.
Commit a bounded verified change and update the owning rows and current baseline.
Follow the repository branch and draft PR rules. Do not merge or deploy without authority.
Continue across sessions from the last verified candidate. If blocked, document the exact
prerequisite and retry condition and continue the highest-priority independent work.
Finish when all 173 Mac workflows, all six shared checks and I01–I12 pass on the final
candidate. Report remaining failures and unproven behavior separately.
```

## Checkpoint and resume

- Select the earliest incomplete prerequisite or a ready workflow by phase, priority and ID. Start a bounded branch from the intended base. Read the source paths and the pinned cases in its group. Agree on fixture, dimensions, states, interactions and expected writes before coding.
- Build the command and regression test first where practical. Run the native flow from its normal entry, then negative paths and relaunch. Recheck every affected consumer after shared work. A branch with a new screen but no durable behavior remains open.
- Update the row with the current gate, tested revision, compact result and evidence location or exact next action. For phase 0 record the tested slice and missing prerequisite below. Keep raw captures and logs outside baseline docs. Commit only the bounded changes. A documentation-only follow-up can reference the tested implementation SHA.
- Resume by reconciling the tracker with Git, checking that the evidence still matches the candidate, reopening stale gates and running the next pending check. On repeated failure, record the reproducible mismatch and change approach. Do not cycle on absent hardware or a missing fixture.
- Keep the baseline truthful as behavior lands. This plan records intended work. Acceptance, deployment, destructive operations on real data and changes to upstream scope are separate decisions.

**Phase 0 checkpoint** · Open. Begin with pinned baseline verification and the disposable server and client fixtures. No Apple runtime gates have been attempted under this plan.
