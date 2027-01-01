# Disposable Mac accounts

[Test recipes](README.md) · [Mac launch](../ci-cd.md#mac) · [Disposable service](integration.md#commands-for-implementation-changes)

Use only synthetic identities and a verified disposable service. Never reuse a production workspace. Run commands from the repository root.

## Prepare a fresh fixture

For the combined replica and Mac account suite, run [the seed script](../../../scripts/seed-parity-fixture.mjs) with a new private directory outside the checkout and `--duplicate` against the pinned disposable service on 127.0.0.1 port 55433. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to that directory. The script seeds independent synthetic accounts for copy replay, search, task dates, repeating tasks, ordinary Mac tests, board capture, checklist transfer, section moves and grouped drops.

Start each run with a fresh seed so the board rank changes cannot alter the list copy counts. Keep the credentials outside test reports.

For the combined suite, after the service is ready, run

```sh
qa=$(mktemp -d)
export TASKOVSKY_DISPOSABLE_FIXTURE="$qa/account"
node scripts/seed-parity-fixture.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE" --duplicate
```

For a single case, use the child name and seed option in its recipe. Keep the parent directory private. Use a fresh workspace path for each account.

## Launch and clean up

For Mac account tests, add `--account` to an isolated `--workspace` launch to start at account entry. The device ID, marker and profiles live alongside the named file in a separate directory with the suffix `.account`. A saved account resumes on the next isolated launch for that same path. Sign out to remove the session credential. If you saved a manual proxy, clear all five fields in HTTP proxy mode, select No proxy and save at that origin before removing the disposable directory.

## Rate limits and replay

The pinned server limits session refreshes to 30 per IP per minute. For a combined live run, allow a minute after earlier account tests, run the proxy test and wait about 30 seconds before starting the fresh combined suite. If HTTP 429 occurs, check the service log for rate limiting, allow the refresh window to reset and repeat on new data. The live Mac account tests can exhaust this window on their own. For a paced repeat keep the same fresh fixture for both commands, use complementary filters and compare the combined case names with the original run.

```sh
part='MacAccountTests.test(S|T|U|W)'
swift test --disable-sandbox --skip "$part" &&
    sleep 65 &&
    swift test --disable-sandbox --filter "$part"
```

Run [the proxy test](../../../scripts/test-parity-proxy.mjs) with `node scripts/test-parity-proxy.mjs` on macOS only against the disposable fixture on 127.0.0.1 port 55433. It reads the pinned fault proxy from the adjacent TaskovskyNet checkout, starts it on a free loopback port and runs the opt-in Swift test with temporary credentials.
