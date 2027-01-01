# Verification and progress

[Tracker](tracker.md) · [Shared checks](groups/EXIT.md) · [iPhone](iphone.md) · [Desktop](desktop.md)

## Five gates per Mac workflow

Verify **all TaskovskyNet functionality**, including any action that TickTick restricts to a paid plan. Use the [installed TickTick UI](ticktick-qa.md) for appearance and interaction. Omit crowns, Premium badges, upsells, paywalls and their focus or accessibility targets. A missing TaskovskyNet action fails behavior. A visible TickTick-only feature never adds scope.

Before capture, freeze every required state, configuration and transition in the [workflow plan](evidence.md#plan-a-workflow). Generate the required matrix independently of the submitted results. Record observed patterns in [Mac design](mac-design.md). Assign one class per state using the [reference procedure](ticktick-qa.md#decide-which-states-to-compare). An inherited case key is a setup and can require several different states.

| Class | Evidence and effect |
| --- | --- |
| Direct | Both apps show the corresponding interaction. Score two independent pairs under the measurement rules below. Include intentional Premium omissions in the raw difference and explain them separately. |
| Native | Demonstrably specific to TaskovskyNet or owned by macOS. Before measurement obtain design review of the handler, reason, closest observed TickTick pattern and testable Mac criteria. Record who approved the classification. Review both runs against the criteria. Never assign a pixel score. |
| Blocked | Unavailable account, paywall, uncertain equivalence, unverified isolation for an explicitly offline state or unmatched clock, locale or bounds. Assign the [resolution](ticktick-qa.md#resolve-an-unavailable-state) to the workflow owner and record the obstacle, next observation and retry condition. Continue implementation and independent tests. No credit for that state. |

Only a demonstrated absence of an equivalent or OS ownership justifies native review. Keep comparable surrounding app content direct. Never reclassify a poor score, use a paywall as a reference, mask an omitted cue or infer absence from lack of access. If a required classification changes, retain the earlier result, document the new evidence and reopen affected gates before retesting.

| Gate | Minimum evidence |
| --- | --- |
| B | Complete normal and alternate routes, negative paths, validation, permissions, cancellation, focus return, recovery and persisted or transient outcomes against TaskovskyNet. Require reviewed implementation (`Code`) and interoperability (`Wire`) or documented local-only ownership. |
| F | After mapping every setup, record the first repeatable direct TickTick and candidate measurement at any score. Preserve actual counts. F may precede B. |
| V90 | F passes. Both runs of every predeclared representative direct state reach 90%. At least one representative is required. |
| V95 | B, F and V90 pass. No blocked states remain. Every required direct state and configuration reaches 95% in both runs. Interaction, geometry, font and timing checks pass. |
| Q | B passes. Complete the individual workflow, semantics, focus, permissions, data, recovery and output tests on the candidate. Every direct state and transition passes V95 and reaches 98% in both runs. Every native state passes both native reviews. No blocked or undeclared required state remains. |

**Mixed workflows** retain all five gates. Evaluate pixel thresholds only on direct states. **Entirely native workflows** require a reviewed inventory covering every setup, no blocked states and `na` together in F, V90 and V95. B and Q remain mandatory. A blocked workflow can earn B independently and may earn F and V90 where its direct evidence suffices. A workflow with no direct measurement and unresolved states cannot use `na`.

**Native checks** cover the actual Mac route, keyboard and pointer operation, accessibility role and name, focus order and return, localized text, resize, appearance, reduced motion, cancellation, errors and recovery. Verify persistence, permission denial, offline replay, native output and independent readback where applicable. Keep two independent captures and traces. State the reason for each inapplicable interaction in the report. A missing action, clipped control or wrong result fails regardless of visual score.

The [original thresholds](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/source-and-ux.md) apply to comparable app content. Strive for the same visible result. A high percentage never excuses a missing button, incorrect text, clipped target, wrong task or data loss. No grandfathered Windows printing exceptions. A blocked case stays open.

## Acquire comparable states

1. Trace feature scope and expected effects to the pinned TaskovskyNet handlers. Use synthetic Taskovsky and Windows profiles. Use [unique private records on the authorized current TickTick account](ticktick-qa.md#connected-reference-session). The [Windows fixture sources](https://github.com/Mental-NV/TaskovskyNet/tree/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/tests/windows/visual) and 835 case keys across 164 workflows describe setups. Map each to a Mac state. Verify [capture readiness](ticktick-qa.md#when-capture-can-start) per configuration and start with the [comparison pilot](ticktick-qa.md#comparison-pilot). Use normal TickTick sync for connected comparisons. Record the destination, markers, relaunch and cleanup. Require [network isolation](ticktick-qa.md#outbound-isolation) only for an explicitly offline reference state. Record native and blocked states separately.
2. On the disposable TaskovskyNet service create fixture A with Inbox, two colored lists, another empty, archived and hidden lists, folders, nested tags, same-title task and note, long Unicode Markdown, a folded five-level tree, checked and unchecked steps, two overlapping timed entries, inclusive all-day range, a due-only task, undated task, completed and abandoned tasks, one in Trash. For the service fixture freeze presentation to the week of 2026-03-02. In TickTick navigate to the same absolute dates. Mark relative-date comparisons blocked until both clients can show the same civil date and zone. Independently test New York DST gap and overlap. Never change authentication time to simulate a UI clock.
3. Extend A with generated and linked series, one skipped key, one split, recurring owned event and course, typed nested template, mixed board and Timeline, four quadrants, fractional habit, birthday, paused timer, history across midnight, comment and multi-chunk file. Fixture B uses a disposable owner, writer, commenter, reader and unjoined account. Use overlapping IDs between lists, pending invitations, membership removal and a link rotation. Independently reproduce comparable visible content in TickTick. Match synthetic labels, order, dates and selection by case key. Keep IDs, accounts and services separate.
4. Compare both Mac apps in English with the light appearance at normal 1440 × 900, compact 1024 × 768 and wide 1920 × 1080 content points. Check 1× and 2× backing and record actual content bounds in points and pixels. Include ru-RU for locale-sensitive cases. Preserve all group configurations, including compact and Windows 100% and 125% case keys. Record their source logical bounds and reproduce the corresponding Mac content sizes without simulating Windows scaling. Test both sides of observed TickTick breakpoints. Retain 400 × 400, 581/582, 945/946, 1140 × 780, wide 1920, sidebar limits, multiple monitors, 649/650 guide, 799/800 Timeline host and short localized dialogs as regression checks.
5. Declare each case’s route, inputs, fixture, required states, scale, clocks, focus and expected data change before capture. Include empty, populated, selected, hovered, disabled, error, loading and offline states where reachable. For drag, resize, scroll, focus and open or close capture start, midpoint, final and canceled result. For keyboard flows record every focused control. Check for a functional command without any Premium cue or upgrade step, including in keyboard and accessibility traversal.
6. Nine workflows require fresh setup records. They are FIND1-04, OPS1-01, TASK4-03, TEAM1-01, TEAM1-02, TEAM1-03, TEAM2-02, TEAM2-03 and WIDGET1-01. Record each TaskovskyNet route and result, then map the corresponding TickTick interaction for Mac. If unavailable record the exact missing input and retry condition. A missing comparison is never zero differences.

## Measurement rules

- For direct states capture TickTick twice from equivalent clean starting states. Repeat the candidate run independently. Save original images, content rectangle, layout tree, fonts, locale, focus, inputs and resulting record IDs. Compare both applications at matched logical bounds in sRGB. For different backing scales, rasterize both into the same declared logical grid with the same area-sampling method. Retain native captures and scale. Never stretch a different layout, shift controls to fit, crop away a mismatch or recolor a frame.
- Count a pixel as different when any RGB channel differs by more than 16. Similarity is `100 × (compared − different) / compared`. Exclude only predeclared changing pixels such as blinking caret or clock, or exact system-owned chrome regions with independent native validation. Record mask coordinates, area and reason before testing. Never mask Premium indicators, text blocks, scroll content, menus or custom controls. Keep the original frames and count any visible difference. Report the minimum case score truncated to two decimals. Preserve failures and actual counts. Repeated frames and averages cannot hide an outlier.
- Major edges, row baselines, icon bounds and caret positions must be within 2 logical units. Transition time tolerance is the larger of 50 ms or 15% of reference duration. Compare the actual text, accent, order, accessibility role and name, keyboard target, focus sequence, hit-test points and scroll with TickTick. Check enabled state and durable result against TaskovskyNet. Document any interaction differences required by its rules. For system-owned panels assert operation, output, cancel and focus, and compare the surrounding app content.
- Verify the view, selected identity, visible commands, accessibility, focus, hit targets, interaction, font and data effects for each pair. Record actual control edges in points and transition durations. A wrong screen or a shifted control can exceed 98% similarity. Require every named check and the geometry and timing limits for V95 and Q. The [comparator](../../scripts/compare-parity.swift) recomputes counts from both original PNGs. The denominator is the grid area less the union of predeclared permitted masks.
- Save evidence outside the baseline. A minimal evidence record contains ID and case, TaskovskyNet and candidate commits, [TickTick build and session record](ticktick-qa.md#capture-and-report), omitted cues, adaptations, fixture, configuration, ordered inputs, expected and observed outcome, image pair and repeat, geometry and semantic checks, mask definition, differing and compared pixel counts, duration, data readback and tests. Store the reviewed bundle and [its digest](evidence.md). Record tests and native observations separately. If the report disappears or the UI changes, reopen affected gates until reproduced.

## Wire and reliability suite

Use synthetic profiles with the pinned Windows client and a disposable TaskovskyNet deployment. Keep TickTick isolated from this suite. For each durable family do Windows create → Mac read and edit → Windows pull → fresh profile, then reverse authorship. Include iPhone where existing UI can write. Compare canonical required fields and presence of optional fields, identities, versions, relation graph, order, task and occurrence counts, tombstones, file bytes and visibility. Local-only changes must stay local. Test both successful and rejected permission paths.

| Injection | Required proof |
| --- | --- |
| 201+ images, 100 mutations, large conflict page and a group crossing the page boundary | Stage invisibly, use whole groups, drain by the delivered cursor. Repeat a page, expire a token and inject malformed, missing, reordered and unknown fields. No partial install or cursor motion on failure. |
| Terminate before local commit, after freeze, after remote commit, during apply and with accepted receipt ahead of feed | No torn UI, duplicate effects or silent drops. Confirm unchanged replay bytes, one natural completion and exactly one successor. |
| Two devices edit one base, dependency fails, archived parent or stale section stamp | No implicit overwrite. Preserve drafts, dependent text and unrelated successful edits. No invented merge. |
| Expired credential, ambiguous refresh, 429, offline, canceled request, deleted account, same email recreated | One rotation, bounded retry, no old reads in a new session, no unauthorized cache removal. Check origin changes and delayed responses. |
| v1 → v2 → v3, reserved ID, upgrade on another device, database restore | Back up, drain, rebootstrap, preserve drafts, halt unknown writes. Exercise the restore and new write described in EXIT-06. |
| Check-in, countdown, timer, event, series and attachments | Verify identity across zones, clock changes and correction, inactive suppression, digest, zero bytes, wrong-owner denial, interruption, deletion and quota. |
| Promotion with stale personal cursor, shared request replay and membership downgrade | No duplicate list. Correct partial invitations. Invalidate personal cursor, cache, notifications, widgets, search, summary and open file access as appropriate. |

Run a separate performance fixture of 10,000 tasks and 100 lists. Follow the pinned `docs/conformance.md` pilot setup for concurrent and long-offline clients. Record environment and 100 post-warmup samples. Target p95 visible local edit ≤150 ms, 100-mutation request ≤1 s and first snapshot page ≤2 s on the reference 4-vCPU, 8 GiB server configuration. Report network and local latency separately. Verify eventual convergence, responsive scrolling and no main-thread transfer stalls.

## Commands for implementation changes

Use [Apple verification](../spec/ci-cd.md) and a fresh test user and directory. From the Apple repository root run the following for shared changes. The compile-only script requires Apple silicon. Set `SIMULATOR_UDID` to an installed disposable simulator.

```sh
swift test --disable-sandbox
./scripts/build-app.sh
./scripts/build-ios-simulator-ci.sh "$(mktemp -d)"
xcodebuild test -project TaskovskyMobile.xcodeproj -scheme TaskovskyMobile \
  -destination "platform=iOS Simulator,id=${SIMULATOR_UDID}" \
  -derivedDataPath "$(mktemp -d)"
```

TaskovskyNet already includes [a Swift wire codec](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/tests/platform/apple/Sources/TaskovskyCodec/Codec.swift), [vector generation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/tests/platform/vectors.mjs) and [an Apple test workflow](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/.github/workflows/apple-codecs.yml). Use these for initial scalar, schedule, numeric and v1 shape checks. Run the same vectors against the app’s new codec. Extend cases locally for v2, v3, optional fields, duplicate keys, scope and operation bodies. The reference package is a test harness, separate from the shipping client.

```sh
cd ~/Projects/TaskovskyNet
npm ci --prefix tests/contract --ignore-scripts
node tests/contract/extract.mjs
node tests/platform/vectors.mjs
IOS_SIMULATOR_ID="${SIMULATOR_UDID}" sh tests/platform/apple/test.sh artifacts/platform/codec-input.json
```

For integration use the pinned server’s `tests/contract/postgres.ps1` and `src/Server/tools/fixture.ps1` on a compatible disposable host. Build the .NET 10 server, migrate and serve the fixture. The following examples assume its isolated local instance is listening on port 55433. Run the suites serially with the matching fixture configuration and reset only disposable data. The default registration limit is five per IP in ten minutes. Let the limit expire between suites or set test-only `RateLimits__register`, `RateLimits__login` and `RateLimits__loginIp` for bulk fixtures. Test throttling separately under normal limits. Use a controlled HTTPS test origin for separate machines. The fake contract suite alone cannot establish server compatibility.

```sh
cd ~/Projects/TaskovskyNet/tests/contract
npm ci
npm test
export TASKOVSKY_TEST_ORIGIN=http://127.0.0.1:55433
node --test --test-concurrency=1 workspace.test.mjs windows-parity.test.mjs \
  recurring-series.test.mjs attachments.test.mjs personal-activity.test.mjs sharing.test.mjs
```

For a private archive on this Mac, [the readiness check](phase-0.md#connected-inbox-readiness) used the cached Homebrew PostgreSQL 18.7 distribution with its library and share paths resolved inside a temporary directory. Keep every database, socket and service secret disposable. Run locked restore and build from the archive’s `src/Server` directory. If migration reports success but `/health/ready` returns 503, check the embedded migration names and the disposable database’s migration history before seeding. Rebuild from the project directory and retry on a verified disposable service. Never use an unverified listener.

Run the new Swift client against that same deployment and compare its emitted fixtures with `client/Core.Tests`, server validators and the synthetic Windows profile. Exercise native input and output in addition to these commands. Documentation-only edits require link, scope and formatting validation, and confer no runtime checks.

## Count and resume

The register has 173 workflows with five possible gates each and six shared E checks. Applicable gates = 871 − three for each reviewed entirely native workflow. Report `na` separately. The Code and Wire columns are diagnostic. Neither adds a release point. Keep Mac Q out of 173, shared checks out of six and iPhone out of twelve, regardless of the number of direct comparisons. Never roll an incomplete run into a final result.

Run the [checker](../../scripts/check_parity.py) from the repository root with the pinned sibling checkout available. It verifies exact IDs, titles, case membership under each heading, prerequisites, [review records](evidence.md) and applicable totals. It reports expanded configurations separately from setups without any plan. Historical reviews with changed inputs are excluded from current totals. See [candidate history](evidence.md#count-and-release). Missing setups block visual credit. Independent review must still establish complete state coverage and truthful results. A green inventory check alone earns no release credit.

```sh
python3 -B scripts/check_parity.py
python3 -B -m unittest discover -s scripts/tests -p 'test_parity*.py'
```

For final sign-off run `python3 -B scripts/check_parity.py --release`. This requires a single tested commit and fails if any applicable gate, EXIT or phone check remains open. Supply `--net PATH` for a different pinned checkout and `--artifacts PATH` for the local copy of the evidence archive. Recheck changed inputs and reopen stale results before resuming from the [current checkpoint](roadmap.md#current-checkpoint).
