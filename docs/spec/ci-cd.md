# Build and test

## Mac

From the repository root, run

```sh
swift test --disable-sandbox
./scripts/build-app.sh
```

For interactive checks, use a disposable workspace. The [fixture script](../../scripts/seed-qa-fixture.py) replaces the QA workspace and settings. Launch a separate instance so a running app cannot absorb the launch request.

```sh
python3 scripts/seed-qa-fixture.py
open -n build/Taskovsky.app --args --workspace /tmp/TaskovskyQA/workspace.json
```

[`--workspace`](../../Sources/TaskovskyCore/IsolatedLaunch.swift) redirects data files. [Recent search terms](../../Sources/Taskovsky/SearchView.swift) still use standard preferences. Use synthetic data and avoid clearing personal search history.

## iPhone

Open the [Xcode project](../../TaskovskyMobile.xcodeproj), choose the `TaskovskyMobile` scheme and an installed iPhone simulator. Use Product → Test to run the scheme’s tests. For manual Debug checks, pass `--qa-session` followed by a fresh UUID from `uuidgen`. Reuse that UUID to check relaunch with the same [test data](../../Tests/Fixtures/Mobile/README.md).

To compile the app and test bundles on an Apple silicon Mac without running them, use a fresh output directory.

```sh
./scripts/build-ios-simulator-ci.sh "$(mktemp -d)"
```

<a id="ci-002"></a>

## Continuous integration

The [workflow](../../.github/workflows/macos-ci.yml) tests and packages the Mac app and compiles the iPhone simulator targets. It does not run iPhone tests or exercise the UI. Pull requests and pushes to `main` that only touch `docs/`, the root README or AGENTS file skip automatic runs. A skipped workflow supplies no test result.
