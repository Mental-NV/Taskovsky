# Verification and progress

[Tracker](tracker.md) · [Shared checks](groups/EXIT.md) · [iPhone](iphone.md) · [Desktop](desktop.md)

## Five gates per Mac workflow

Verify **all TaskovskyNet functionality**, including any action that TickTick restricts to a paid plan. Use the [installed TickTick UI](ticktick-qa.md) for appearance and interaction. Omit crowns, Premium badges, upsells, paywalls and their focus or accessibility targets. A missing TaskovskyNet action fails behavior. A visible TickTick-only feature never adds scope.

| Gate | Minimum evidence |
| --- | --- |
| B | Normal entry and alternate applicable routes work. Verify pointer, keyboard, Cancel, Escape, errors and return focus on Mac. Check validation, authorization and persisted or transient results against TaskovskyNet. Durable operations pass the offline and server checks below. |
| F | A repeatable first paired visual measurement exists at any score, using the installed TickTick build and Mac candidate. Keep the actual numerator and denominator. |
| V90 | F passes. Every predeclared representative case reaches 90%. A missing measurement cannot pass. |
| V95 | B, F and V90 pass. Every required state at the declared configurations reaches 95%. Interaction trace, geometry, font and timing checks pass. |
| Q | All earlier gates pass. Every required state, transition phase and configuration reaches 98%. Semantic tree, focus, persistence, permissions, output and the individual workflow acceptance steps pass on the candidate. |

The [original thresholds](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/source-and-ux.md) apply to comparable app content. Strive for the same visible result. A high percentage never excuses a missing button, incorrect text, clipped target, wrong task or data loss. No grandfathered Windows printing exceptions. A blocked case stays open.

If a required state is inaccessible or has no counterpart, implement it using observed TickTick patterns and document the Mac adaptation. Test its full behavior and native UI. Keep missing comparisons open with a reason and retry condition. Never substitute a paywall, Windows frame, mockup, two candidate frames or an inherited score. Record intentionally omitted Premium visuals separately from defects. They confer no mask allowance or automatic pass.

## Acquire comparable states

1. Trace feature scope and expected effects to the pinned TaskovskyNet handlers. Use synthetic profiles. The [Windows fixture sources](https://github.com/Mental-NV/TaskovskyNet/tree/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/tests/windows/visual) and 835 case keys across 164 workflows describe setups. Map each to a Mac state. Capture the matching UI in [offline TickTick](ticktick-qa.md#keep-the-reference-offline) and the Taskovsky candidate. Record each unavailable state.
2. On the disposable TaskovskyNet service create fixture A with Inbox, two colored lists, another empty, archived and hidden lists, folders, nested tags, same-title task and note, long Unicode Markdown, a folded five-level tree, checked and unchecked steps, two overlapping timed entries, inclusive all-day range, a due-only task, undated task, completed and abandoned tasks, one in Trash. Freeze presentation to the week of 2026-03-02. Independently test New York DST gap and overlap. Never change authentication time to simulate a UI clock.
3. Extend A with generated and linked series, one skipped key, one split, recurring owned event and course, typed nested template, mixed board and Timeline, four quadrants, fractional habit, birthday, paused timer, history across midnight, comment and multi-chunk file. Fixture B uses a disposable owner, writer, commenter, reader and unjoined account. Use overlapping IDs between lists, pending invitations, membership removal and a link rotation. Independently reproduce comparable visible content in isolated TickTick. Match synthetic labels, order, dates and selection by case key. Keep IDs, accounts and services separate.
4. Compare both Mac apps in English with the light appearance at normal 1440 × 900, compact 1024 × 768 and wide 1920 × 1080 content points. Check 1× and 2× backing and record actual content bounds in points and pixels. Include ru-RU for locale-sensitive cases. Preserve all group configurations, including compact and Windows 100% and 125% case keys. Record their source logical bounds and reproduce the corresponding Mac content sizes without simulating Windows scaling. Test both sides of observed TickTick breakpoints. Retain 400 × 400, 581/582, 945/946, 1140 × 780, wide 1920, sidebar limits, multiple monitors, 649/650 guide, 799/800 Timeline host and short localized dialogs as regression checks.
5. Declare each case’s route, inputs, fixture, required states, scale, clocks, focus and expected data change before capture. Include empty, populated, selected, hovered, disabled, error, loading and offline states where reachable. For drag, resize, scroll, focus and open or close capture start, midpoint, final and canceled result. For keyboard flows record every focused control. Check for a functional command without any Premium cue or upgrade step, including in keyboard and accessibility traversal.
6. Nine workflows require fresh setup records. They are FIND1-04, OPS1-01, TASK4-03, TEAM1-01, TEAM1-02, TEAM1-03, TEAM2-02, TEAM2-03 and WIDGET1-01. Record each TaskovskyNet route and result, then map the corresponding TickTick interaction for Mac. If unavailable record the exact missing input and retry condition. A missing comparison is never zero differences.

## Measurement rules

- Capture TickTick twice from equivalent clean starting states. Repeat the candidate run independently. Save original images, content rectangle, layout tree, fonts, locale, focus, inputs and resulting record IDs. Compare both applications at matched logical bounds in sRGB. For different backing scales, rasterize both into the same declared logical grid with the same area-sampling method. Retain native captures and scale. Never stretch a different layout, shift controls to fit, crop away a mismatch or recolor a frame.
- Count a pixel as different when any RGB channel differs by more than 16. Similarity is `100 × (compared − different) / compared`. Exclude only predeclared changing pixels such as blinking caret or clock, or exact system-owned chrome regions with independent native validation. Record mask coordinates, area and reason before testing. Never mask Premium indicators, text blocks, scroll content, menus or custom controls. Keep the original frames and count any visible difference. Report the minimum case score truncated to two decimals. Preserve failures and actual counts. Repeated frames and averages cannot hide an outlier.
- Major edges, row baselines, icon bounds and caret positions must be within 2 logical units. Transition time tolerance is the larger of 50 ms or 15% of reference duration. Compare the actual text, accent, order, accessibility role and name, keyboard target, focus sequence, hit-test points and scroll with TickTick. Check enabled state and durable result against TaskovskyNet. Document any interaction differences required by its rules. For system-owned panels assert operation, output, cancel and focus, and compare the surrounding app content.
- Save evidence outside the baseline. A minimal evidence record contains ID and case, TaskovskyNet and candidate commits, [TickTick build and isolation record](ticktick-qa.md#capture-and-report), omitted cues, adaptations, fixture, configuration, ordered inputs, expected and observed outcome, image pair and repeat, geometry and semantic checks, mask definition, differing and compared pixel counts, duration, data readback and tests. Use an accessible CI artifact or immutable comparison report. Record tests and native observations separately. If the report disappears or the UI changes, reopen affected gates until reproduced.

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

Run the new Swift client against that same deployment and compare its emitted fixtures with `client/Core.Tests`, server validators and the synthetic Windows profile. Exercise native input and output in addition to these commands. Documentation-only edits require link, scope and formatting validation, and confer no runtime checks.

## Count and resume

The tracker contains 173 × 5 = 865 workflow checks. Six E checks bring the total to 871. Q progress is the count of verified Q rows out of 173. Report shared and mobile checks separately. A row may measure F before B. Never verify a later gate without its stated prerequisites. Invalidate dependent checks when shared UI, data or reference fixtures change.

Run from the Apple root. This read-only check also compares titles, group assignments and case keys with the pinned sibling reference checkout. The progress state is stored only in the Markdown tables.

```sh
python3 - <<'PY'
from pathlib import Path
from collections import Counter
import json, re, subprocess

d = Path('docs/parity')
n = Path.home() / 'Projects/TaskovskyNet'
assert subprocess.check_output(['git','-C',n,'rev-parse','HEAD'],text=True).strip() == 'b4c6ce0533d97a83ac60b3f542e4bbab5270cf59'
source = n / 'docs/parity'
idx = json.loads((source/'current.json').read_text())['workflows']
expected = {}
for src in (source/'groups').glob('*.md'):
    if src.stem == 'EXIT':
        continue
    actual = (d/'groups'/src.name).read_text()
    def rows(s):
        return re.findall(r'^### ([A-Z0-9]+-\d+) · (.+)$',s,re.M)
    assert rows(src.read_text()) == rows(actual), src
    for key, name in rows(actual):
        assert key not in expected and key.startswith(src.stem+'-')
        expected[key] = name
        for case in idx[key]['cases']:
            assert chr(96)+case['key']+chr(96) in actual, key
assert len(expected) == 173 and len(list((d/'groups').glob('*.md'))) == 45
done, seen = Counter(), set()
for line in (d/'tracker.md').read_text().splitlines():
    if not re.match(r'^\| \[[A-Z0-9]+-\d+\]',line):
        continue
    title,*states,note = [c.strip() for c in line.strip('|').split('|')]
    key = title.split(']')[0][1:]
    assert key not in seen and title.endswith(') '+expected[key]),key
    seen.add(key)
    assert len(states)==5 and set(states)<=set('·~!x'),key
    b,f,v,w,q = [s=='x' for s in states]
    assert (not v or f) and (not w or b and v) and (not q or w),key
    assert all(s=='·' for s in states) or note not in ('','—'),key
    done.update(g for g,s in zip(('B','F','V90','V95','Q'),states) if s=='x')
assert seen == set(expected)
def checks(path, prefix, count, column):
    rows = [line.split('|') for line in path.read_text().splitlines()
            if re.match(r'^\| '+prefix+r'\d+ \|',line)]
    assert len(rows)==count and len({r[1] for r in rows})==count
    values = [r[column].strip() for r in rows]
    assert set(values)<=set('·~!x')
    return values.count('x')
e = checks(d/'groups/EXIT.md','EXIT-',6,2)
i = checks(d/'iphone.md','I',12,-3)
print('Mac Q',done['Q'],'/173 | gates',sum(done.values())+e,'/871 | EXIT',e,'/6 | iPhone',i,'/12')
PY
```
