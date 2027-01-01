# Parity evidence

[Tracker](tracker.md) · [Gate rules](verification.md#five-gates-per-mac-workflow) · [Reference sessions](ticktick-qa.md) · [Checker](../../scripts/check_parity.py) · [Visual checks](../../scripts/parity_visual.py)

## Plan a workflow

Keep the pre-capture plan in `docs/parity/evidence/<ID>.json`. Keep results separate. See the provisional [date pilot](evidence/TIME1-01.json) and [Timeline plan](evidence/LINE1-01.json). Both need further review. Partial plans help the next session and earn no credit.

1. Set `id`, `taskovskyNet`, `ticktick`, `owner`, `fixture`, `handler`, `macRoute`, `expected` and `locales`. Trace the reachable handler, permissions, storage owner, Mac route, expected write or no write, negative path and tests. Include observed controls, Premium omissions, intentional adaptations and open prerequisites. Link the relevant [design entry](mac-design.md). Use this as the incremental [EXIT-03](groups/EXIT.md) route inventory.
2. Enumerate required `states`. Give each a unique lowercase `key` using letters, numbers and hyphens, the exact setup `case` or `fresh`, a descriptive `state`, a `phase` of `static`, `start`, `midpoint`, `final` or `cancel` and a `class`. Cover every reachable interaction and transition under the [matrix](verification.md#acquire-comparable-states). Map each inherited case independently, including 100% and 125% setups.
3. The checker expands each state into light 1440 × 900, 1024 × 768 and 1920 × 1080 content points at 1× and 2× for every declared locale. Include en-US and ru-RU. Give a reviewed `localeReason` for omitting Russian only on language-independent work. Append per-state `extra` entries with `locale`, `appearance` (light or dark), `bounds` and `scale` for further sizes, appearances and breakpoints. Record any additional native conditions such as reduced motion as distinct named states.
4. Run `python3 -B scripts/check_parity.py --plan TIME1-01` with the intended ID. Review the generated IDs, group-specific additions and scope independently of measurements. Record `applicability` and `reviewedBy` for the reviewed scope. Include this plan in the tested commit before measuring. Preserve its printed `planSHA256` digest. Never edit a plan retroactively to match captured results. Reopen affected evidence and recapture after changes.

| Class | Required declaration |
| --- | --- |
| `direct` | Set `representative` true or false before measurement. Declare any permitted exclusions in the plan. |
| `native` | Supply `basis` of `TaskovskyNet` or `macOS`, `reason`, observed `pattern`, testable `criteria` and `approvedBy`. Keep dated prior design approval. |
| `blocked` | Supply `reason`, `nextObservation` and observable `retry`. The plan owner tracks [resolution](ticktick-qa.md#resolve-an-unavailable-state). No runs or automatic exemption. |

Configuration IDs combine the state key, phase, locale, appearance, content bounds and backing scale, for example `staged/final/en-US/light/1440x900@2`. The plan digest binds each key to the workflow, case and fixture. Under `masks`, map an exact ID to an array of objects with `kind` (caret, clock or system), `reason` and `rect` as integer left, top, width and height in comparison grid pixels. Default to no masks. Never mask paid cues, text or controls. Keep independent native proof for system chrome. The pilot is unmasked.

The standard pairs use native matching scales. For a separately required cross-scale comparison, declare the other backing scale as `referenceScale` in an extra configuration. The ID gains a `-ref1` or `-ref2` suffix. Retain the original images. The checker averages each 2 × 2 sRGB block at 2× into one logical pixel, preserving 1× pixels. The pilot requires matching scales.

## Record a reviewed result

Use protocol 2. For each row with `x` or `na`, link a tracked `docs/parity/reviews/<ID>.json` from the register. Keep raw evidence, credentials and profiles out of Git. Store immutable evidence files under their lowercase SHA-256 digest as the entire filename in `build/parity/evidence/` or `TASKOVSKY_PARITY_ARTIFACTS`. Maintain an accessible durable archive outside the checkout.

- The review contains `id`, `protocol` (integer 2), `candidate` (full tested commit), `taskovskyNet` (full pin), `reviewer`, `gates` and `artifactSHA256`. Supply `ticktick` for visual work and EXIT-01 through EXIT-04. Supply `planSHA256` for visual evidence, including the TIME1-01 plan for EXIT-01 and EXIT-02.
- `gates` contains exactly the credited or inapplicable tracker marks. Use Code, B, Wire, F, V90, V95 and Q on Mac, E for EXIT and I for iPhone. Code requires a working complete action with negative paths and tests. Wire requires [cross-client proof](verification.md#wire-and-reliability-suite). For local or transient ownership use Wire = `na` only with a `localReason` and proof of no unintended writes. An unavailable Windows host leaves applicable Wire open.
- `artifactSHA256` identifies a JSON manifest. Repeat the ID, protocol, candidate, pins, plan digest and gates exactly. Set `report` to the digest of the full review bundle containing [session evidence](ticktick-qa.md#capture-and-report), approvals, test logs, OS, builds, original input traces, geometry, timing, readback, cleanup, defects and open checks. Use `runs` to map configuration IDs to pairs of run objects. Omit unmeasured configurations. The checker joins results to the plan and rejects unknown IDs.
- Each pair needs two distinct `run` IDs and two distinct `reset` digests of the fixture reset traces. Independent runs may produce identical PNGs. Native runs supply `outcome` of pass or fail and no pixel evidence. Direct runs supply `reference` and `candidate` PNG digests plus `compared` and `different` integer counts. Here the candidate field identifies the image. The manifest-level candidate identifies the tested build.
- For V95 and Q, every direct run requires `checks` with true values for `view`, `identity`, `commands`, `semantics`, `focus`, `hitTargets`, `interaction`, `font` and `effects`. Supply `controls` for all relevant edges and baselines. Each entry has `name`, `reference` and `candidate` with absolute left, top, right and bottom in points. Use the enclosing text or control rectangle and retain detailed baseline traces. Give `timing` as reference and candidate milliseconds or `staticReason` for stills only. Midpoints require timing. Review underlying traces for every assertion.
- EXIT-01 and EXIT-02 require the before, staged and cancelled pilot pairs in English and compact Russian respectively, including both scales. EXIT-01 also requires `shift` with the control name, reference and candidate edges, frame digests `before` and `after`, pixel `width`, `height` and actual `different` count for a deliberate error beyond 2 pt. Retain all other [shared check](groups/EXIT.md) evidence in the report. A harness test alone cannot qualify a live pilot.

## Count and release

Run the [inventory and release checks](verification.md#count-and-resume). Each measured pair is replayed from the retained PNGs. The actual image size and pixel counts must match the declared grid and mask union. A reviewer still verifies that the state list, assertions, approvals and traces are complete and truthful.

Keep historical results with their original SHA, report digest and failures in Git history and the archive. Link a new review in a later metadata-only commit. A routine audit lists superseded candidates and excludes their credit, including `na`, from current totals. Preserve the old review when reopening a row. Use `git log -- docs/parity/reviews/<ID>.json` to recover prior revisions. A missing current artifact or invalid digest is an error.

Release requires all credited rows on one designated tested commit, unchanged non-documentation files, matching protocol, pins and frozen plans. A documentation-only review commit may follow it. Rerun affected checks as work changes and repeat the final suite on that candidate. Never move credit by substituting a newer SHA. Report defects, intended differences and missing evidence separately.
