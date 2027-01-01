# Interoperability and reliability

[Mac and iPhone tests](../ci-cd.md) · [Fixtures](fixtures.md) · [Release checks](../../parity/groups/EXIT.md)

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

Use [Apple verification](../ci-cd.md) and a fresh test user and directory. From the Apple repository root run the following for shared changes. The compile-only script requires Apple silicon. Set `SIMULATOR_UDID` to an installed disposable simulator.

```sh
swift test --disable-sandbox
./scripts/build-app.sh
./scripts/build-ios-simulator-ci.sh "$(mktemp -d)"
xcodebuild test -project TaskovskyMobile.xcodeproj -scheme TaskovskyMobile \
  -destination "platform=iOS Simulator,id=${SIMULATOR_UDID}" \
  -derivedDataPath "$(mktemp -d)"
```

Use a clean disposable copy of the pinned TaskovskyNet revision. Set `NET_FIXTURE` to its absolute path. Keep all generated files outside the reference checkout.

TaskovskyNet already includes [a Swift wire codec](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/tests/platform/apple/Sources/TaskovskyCodec/Codec.swift), [vector generation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/tests/platform/vectors.mjs) and [an Apple test workflow](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/.github/workflows/apple-codecs.yml). Use these for initial scalar, schedule, numeric and v1 shape checks. Run the same vectors against the app’s new codec. Extend cases locally for v2, v3, optional fields, duplicate keys, scope and operation bodies. Use the reference package only as a test harness.

```sh
cd "$NET_FIXTURE"
npm ci --prefix tests/contract --ignore-scripts
node tests/contract/extract.mjs
node tests/platform/vectors.mjs
IOS_SIMULATOR_ID="${SIMULATOR_UDID}" sh tests/platform/apple/test.sh artifacts/platform/codec-input.json
```

For integration use the pinned server’s `tests/contract/postgres.ps1` and `src/Server/tools/fixture.ps1` on a compatible disposable host. Build the .NET 10 server, migrate and serve the fixture. The following examples assume its isolated local instance is listening on port 55433. Run the suites serially with the matching fixture configuration and reset only disposable data. The default registration limit is five per IP in ten minutes. Let the limit expire between suites or set test-only `RateLimits__register`, `RateLimits__login` and `RateLimits__loginIp` for bulk fixtures. Test throttling separately under normal limits. Use a controlled HTTPS test origin for separate machines. The fake contract suite alone cannot establish server compatibility.

```sh
cd "$NET_FIXTURE/tests/contract"
npm ci
npm test
export TASKOVSKY_TEST_ORIGIN=http://127.0.0.1:55433
node --test --test-concurrency=1 workspace.test.mjs windows-parity.test.mjs \
  recurring-series.test.mjs attachments.test.mjs personal-activity.test.mjs sharing.test.mjs
```

For a private archive on this Mac, [the readiness check](../../parity/history/README.md#connected-inbox-readiness) used the cached Homebrew PostgreSQL 18.7 distribution with its library and share paths resolved inside a temporary directory. Keep every database, socket and service secret disposable. Run locked restore and build from the archive’s `src/Server` directory. If migration reports success but `/health/ready` returns 503, check the embedded migration names and the disposable database’s migration history before seeding. Rebuild from the project directory and retry on a verified disposable service. Never use an unverified listener.

Run the new Swift client against that same deployment and compare its emitted fixtures with `client/Core.Tests`, server validators and the synthetic Windows profile. Exercise native input and output in addition to these commands. Documentation-only edits require link, scope and formatting validation, and confer no runtime checks.
