# Autonomous implementation

[Current checkpoint](checkpoint.md) · [Scope and pins](README.md) · [Delivery order](roadmap.md)

## Start a session

Run from the Taskovsky repository root.

```text
/goal Deliver Taskovsky for Mac. Keep existing iPhone surfaces compatible.
Read docs/README.md and docs/parity/README.md. Follow docs/parity/goal.md
and resume from docs/parity/checkpoint.md. Read the selected workflow
and related requirements, tests and evidence rules on demand.

Implement pinned TaskovskyNet behavior with installed TickTick for Mac
as the UI/UX reference. Omit Premium cues and TickTick-only features.
Keep Windows and the server unchanged. Follow the QA and publishing rules.
Preserve unrelated work. Commit and push each verified milestone on main.

Continue across sessions until all 173 Mac workflows, six shared checks
and I01–I12 pass on the final candidate. Run the release audit for sign-off.
```

## Before each milestone

1. Check the working tree and current branch. Fetch and compare `origin/main`. Work on `main` only. Fast-forward when safe. Preserve unrelated changes, including local drafts.
2. Verify the TaskovskyNet [pin](README.md#pinned-inputs), branch and tracked working tree. Run `python3 -B scripts/check_parity.py`. Reconcile the relevant [rows](tracker.md) with current code and reopen stale gates.
3. Check the [checkpoint](checkpoint.md) and recheck the three [phase 0 prerequisites](roadmap.md). Track connected access, matched captures and Windows interoperability separately. Try the earliest ready verification first. Then choose the earliest independent implementation by dependency, phase, priority and ID. Record the exact prerequisite and retry event for anything blocked and keep working on independent actions.
4. Read the selected group's acceptance cases, [current Apple behavior](../spec/README.md), [design notes](design/README.md), applicable [technical chapters](technical/README.md) and [test recipes](../spec/testing/README.md). Trace actual reachable Windows and Core handlers, service validators and active Mac account routes. Link each handler and expected effect to the Mac route or documented local owner.
5. Before coding, declare the workflow ID, case, fixture, expected writes or unchanged data, negative paths, checks and visual states in the [plan](evidence.md#plan-a-workflow). [Map the controls](design/mapping.md) and classify each state under the [gate rules](verification.md#five-gates-per-mac-workflow). Record observed controls, omitted paid cues and intentional Mac adaptations. Preserve TaskovskyNet effects when gestures differ.

## Implement and verify

- Deliver a complete action with validation, permissions, alternate routes, cancellation, persistence and replay. Preserve unsupported rich text and unrelated fields. Keep shared rules separate from platform UI. Record defects separately from intended behavior.
- Use only synthetic Taskovsky and Windows profiles and [disposable services](../spec/testing/integration.md). Follow the [test guide](../spec/ci-cd.md) and [acceptance checks](verification.md). Test and package Mac changes. For shared changes also build and run iPhone tests. Exercise changed UI with keyboard and pointer, resize, interruption, Cancel, Escape, reload, Undo, appearance and reduced motion where applicable.
- Before interacting with TickTick read the [session and privacy rules](ticktick-qa.md). Use the authorized current account with normal sync, unique private records, verified targets, recoverable cleanup and view restoration. Leave SQLite untouched. Keep images private and local. Recheck Inbox and expanded sections after relaunch. [Escalate persistent gaps](ticktick-qa.md#resolve-an-unavailable-state). Missing access cannot justify native approval.
- Freeze the independently reviewed [configuration plan](evidence.md) before measuring. Verify screen, action, focus, geometry and data effects alongside each pair. Keep observations separate from scores. Never waive gates, transfer scores or increase masks to pass.
- Run the [documentation checks](../maintenance.md) when changing the guides. Documentation-only changes require no app build. Fix failing required local checks and rerun before publishing. Keep any dependent gate open when external verification is unavailable.

## Record and publish

1. Update implemented behavior, the affected register rows and [evidence](evidence.md) against the tested revision. Replace the short checkpoint with current blockers, retry conditions, next verification and next independent Mac action. Preserve the [milestone history](history/README.md).
2. Review the diff and file list. Stage only intended files and check the staged diff. Fetch and compare remote main again. If it advanced, reconcile safely and rerun affected checks. Commit with the configured identity and a plain task-focused message without tool attribution. Push a normal fast-forward update to `main` and verify the remote contains the commit. Never create another branch or PR, force-push, overwrite others’ work or deploy.
3. Report SHA, environment, builds, automated tests, native observations, defects, measured failures and unproven or skipped checks separately. Only qualifying evidence on the final candidate counts. For [sign-off](verification.md#count-and-resume) run `python3 -B scripts/check_parity.py --release`.
