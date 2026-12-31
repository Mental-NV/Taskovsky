# Parity evidence

[Tracker](tracker.md) · [Gate rules](verification.md#five-gates-per-mac-workflow) · [Reference sessions](ticktick-qa.md) · [Checker](../../scripts/check_parity.py)

## Plan a workflow

Create `docs/parity/evidence/<ID>.json` for the workflow. Start with [the provisional Timeline plan](evidence/LINE1-01.json). Give the exact `id`, `taskovskyNet` commit, `ticktick` build and `states` array. For each configuration record the original `case`, UI `state` including transition phase, `locale`, logical `bounds` as width and height, backing `scale` and `class`. Use `fresh` as the case for a workflow with no inherited setup. Describe the actual new setup in the report. The same case name can belong to different workflow IDs.

List all required variants before capturing them. A partial plan is useful for resuming work. It cannot establish coverage. Store the fixture, prerequisites, expected writes, routes and planned configuration matrix with the plan or its linked report. Keep credentials, real profiles and raw artifacts out of Git.

| Class | Additional fields |
| --- | --- |
| `direct` | Declare `representative` as a boolean before capture. Record `runs` in order as two objects, each with integer `compared` and `different` pixel counts. Preserve both native image pairs in the bundle. Leave `runs` absent until measured. |
| `native` | Set `basis` to `TaskovskyNet` or `macOS`. Supply `reason`, the observed TickTick `pattern`, testable `criteria` and `approvedBy`. Keep the dated classification review. Record two outcomes in `runs` using `pass` or `fail`. At Q require `["pass", "pass"]` with independent proof. |
| `blocked` | Record `reason` and an observable `retry` condition. Supply no runs. An unavailable comparison stays blocked even when functional tests pass. |

The measurement key consists of the candidate SHA, workflow ID, case, state, locale, bounds, scale and run number. Use separate records inside the report for the two runs. A change of fixture or build requires a new review. Preserve earlier evidence in the archive.

## Record a reviewed result

Use the same naming convention for EXIT and iPhone rows. Link the record from the row. Include all of the following for any `x` or `na` mark.

- `candidate` is the full tested Taskovsky commit. `taskovskyNet` is the full reference commit. Record the actual `ticktick` version and build for visual work and EXIT-01 through EXIT-04. Record the OS, environment and reference builds in the bundle.
- `gates` is an object containing exactly the credited or inapplicable columns and their marks. Mac keys are `Code`, `B`, `Wire`, `F`, `V90`, `V95` and `Q`. Use `E` for a shared check and `I` for a phone check. `reviewer` identifies the reviewer of the results. Leave uncertain, failed or blocked cells out of the object and describe them in the tracker and report.
- `Code` requires a working complete action with its negative paths and tests. `Wire` requires the applicable cross-client checks in the [wire suite](verification.md#wire-and-reliability-suite). For a genuinely local or transient action use `Wire` = `na` with `localReason` tracing the storage boundary and proof of no unintended writes. A missing Windows host never justifies this designation.
- `artifactSHA256` is the lowercase hexadecimal digest of the immutable reviewed bundle. Include the [session evidence](ticktick-qa.md#capture-and-report), test logs, expected and observed effects, actual input traces, review outcome per cell, native exceptions and open failures as applicable. Reference an accessible durable archive in the tracker. Materialize the bundle locally under its digest as the entire filename in `build/parity/evidence/` or `TASKOVSKY_PARITY_ARTIFACTS`. Never publish secrets or raw service profiles.

Use a later metadata-only commit to link the tested SHA. The checker accepts a candidate that is an ancestor of HEAD with the same non-documentation files. It verifies report presence and digest and recalculates minimum scores. Reopen affected gates for changed requirements, group setups, reference builds or unavailable evidence. Recheck the actual build against [the pin](README.md#pinned-inputs) before accepting any capture. Reviewers must verify the bundle contents, permission semantics, complete coverage and approval history. A digest alone cannot establish those facts.

## Count and release

Run [the inventory and release checks](verification.md#count-and-resume). A failed case stays visible in the report, even after a successful retry. Record product defects separately from expected differences and checks still waiting on an environment.
