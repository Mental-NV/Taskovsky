# Build and test

[Apple behavior](README.md) · [Test recipes](testing/README.md) · [Cross-client checks](testing/integration.md)

## Reference checks for Mac changes

Use the [connected procedure](../parity/ticktick-qa.md#connected-reference-session) and [privacy rules](../parity/ticktick-qa.md#private-local-reference-images) for TickTick. Run the [pilot](../parity/ticktick-qa.md#comparison-pilot) before broad comparison. Use [verification](../parity/verification.md) for gates, counting and release. The workspace commands below apply only to Taskovsky.

Run `python3 -B -m unittest discover -s scripts/tests -p 'test_ticktick_host.py'` to test the inventory rules with synthetic inputs. Those tests do not start TickTick or verify the active network policy.

## Mac

For capture tooling, also run `swift test --disable-sandbox --package-path Tools/TaskovskyVisualQA` and follow the [Visual QA checks](../../Tools/TaskovskyVisualQA/README.md#install-and-check-access). The helper is a separate Mac package. Keep its permission and local evidence outside the product.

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

For account mode follow [fixture setup and cleanup](testing/fixtures.md) and the applicable [test recipe](testing/README.md).

## iPhone

Open the [Xcode project](../../TaskovskyMobile.xcodeproj), choose the `TaskovskyMobile` scheme and an installed iPhone simulator. Use Product → Test to run the scheme’s tests. For manual Debug checks, pass `--qa-session` followed by a fresh UUID from `uuidgen`. Reuse that UUID to check relaunch with the same [test data](../../Tests/Fixtures/Mobile/README.md).

The hosted MobileContracts bundle resolves Domain and Workspace through TaskovskyMobile. Keep the app dependency and test host settings. Linking the same products in the bundle can load duplicate workspace classes. [MobileHostTests](../../Tests/MobileContracts/RichEditorNativeInputTests.swift) checks for one implementation of the workspace repository. MobileNavigation runs in its own process and keeps its package links.

To compile the app and test bundles on an Apple silicon Mac without running them, use a fresh output directory.

```sh
./scripts/build-ios-simulator-ci.sh "$(mktemp -d)"
```

<a id="ci-002"></a>

## Continuous integration

The [workflow](../../.github/workflows/macos-ci.yml) runs offline parity, host-inventory and comparator tests with synthetic inputs, including a deliberately shifted AppKit control. It tests and packages the Mac app and compiles the iPhone simulator targets. It does not run iPhone tests or exercise the UI. Pull requests and pushes to `main` that only touch `docs/` or the root README skip automatic runs. A skipped workflow supplies no test result.
