# Taskovsky Visual QA

This Mac-only utility supports the [TIME1-01 pilot](../../docs/parity/ticktick-qa.md#comparison-pilot) for EXIT-01 and EXIT-02. It ships separately from Taskovsky. It has no account, sync, network or database functions.

## Scope before the pilot

Use the [date pilot plan](../../docs/parity/evidence/TIME1-01.json) for the two private Inbox records. The `task-date` states before, staged and cancelled are direct. The year-end case stays blocked. Verify the [reviewed digest](../../docs/parity/history/visual-qa.md#date-pilot-scope) against the tested commit before comparison. A diagnostic capture has no gate value.

For this tooling checkpoint exercise the permission status and refusal paths first. Use the utility's own synthetic two-color window with a real button, a second independent run and an intentionally displaced button. Require native scale, opaque PNGs, exact dimensions and a detectable layout change. Check the permission window, keyboard controls, invalid arguments, storage isolation and the signed installation. No app permission, TickTick record, date change or measured cross-app result is expected at this checkpoint.

## Diagnose a rejected picker frame

For [TIME1-01 staged](../../docs/parity/evidence/TIME1-01.json), keep the entire three-window scene and the existing zero-mask plan. Test with synthetic opaque, translucent, fully clear and isolated partially transparent pixels. Verify the count, pixel bounds and alpha range independently. Reject every nonopaque frame before saving. Report the acquisition or PNG stage and geometry only. Never composite, trim or fill the image. Recheck the opaque round trip, storage permissions and a shifted control at 1× and 2×. Leave the installed build in place during diagnostics.

## Install and check access

From the repository root, run these on macOS 14.4 or later with Xcode installed.

```sh
swift test --disable-sandbox --package-path Tools/TaskovskyVisualQA
scripts/build-visual-qa.sh --install
open "$HOME/Applications/Taskovsky Visual QA.app"
```

The [builder](../../scripts/build-visual-qa.sh) installs a separate app with identifier `local.taskovsky.visualqa`. Omit `--install` for a test build under `build/visual-qa`. The installed app is never replaced automatically. Use `VISUAL_QA_SIGN_IDENTITY` for a local signing certificate when available. Otherwise the signature is ad hoc. Keep the tested binary in place. Replacing it may require granting permission again.

Open **Taskovsky Visual QA** and choose **Request Access**. In Apple menu → System Settings → Privacy & Security → Screen & System Audio Recording, enable this app. If necessary, add the installed app using the plus button. Follow any macOS instruction to quit and reopen. Use **Check Again** (⌘R). The app never requests access on launch. **Run Test** (⌘T) uses its own window only. Granting Screen Recording to the production app is unnecessary.

```sh
scripts/visual-qa.sh status
scripts/visual-qa.sh self-test 2
scripts/visual-qa.sh self-test 1
```

Use the [launcher](../../scripts/visual-qa.sh) for automation. It starts the exact installed bundle through Launch Services without focusing its setup window. A direct invocation of a binary in a terminal can report a different permission. Require `screenRecording` true for external windows. Each scale test requires a connected display at that scale. The synthetic result is a PNG pipeline check only.

## Capture one declared state

Before each run, apply [connected QA](../../docs/parity/ticktick-qa.md#connected-reference-session) and [the capture readiness checks](../../docs/parity/ticktick-qa.md#when-capture-can-start). Keep only the intended windows visible for that app. Verify the actual content and each menu or popover. Do not capture a user's ordinary Taskovsky workspace. Use the disposable workspace. The only allowed personal content in a private TickTick image is the small rail avatar.

```sh
scripts/visual-qa.sh windows ticktick
scripts/visual-qa.sh windows taskovsky
```

Inventory returns window IDs, process IDs, layers, full frames and displays without titles. Keep the target app active. A driver can run the next command in the background. Set the variables to the measured PID, comma-separated window IDs with main first, the reviewed plan digest and the tested 40-character candidate revision. Replace the example size, state, locale and run number with that configuration. The final flag confirms the window is safe to save.

```sh
scripts/visual-qa.sh capture ticktick "$PID" "$WINDOWS" 1440x900@1 TIME1-01/staged en-US 1 "$PLAN_SHA256" "$CANDIDATE" --private-qa
```

Repeat with `taskovsky` and its own IDs. Exactly the listed windows of a single process must be present. Only pinned TickTick and the Mac Taskovsky bundle are supported. The helper checks the complete main frame at the requested point size and backing scale before and after capture. It rejects off-screen or overlapping-display windows, missing and unexpected panels, and companions extending beyond the main frame. Use a window position that fits. If a required popup cannot fit intact or the window frame does not match the declared content area, keep the state blocked. Never crop to make it fit.

ScreenCaptureKit captures the selected windows at native resolution with shadows, cursor and audio off, opaque backing and sRGB output. Each successful command creates a unique owner-only directory in `~/Library/Application Support/Taskovsky Visual QA` with PNGs and `capture.json`. Keep all frames and metadata private. Check the saved result before accepting a pair. The helper checks the input format but cannot certify that the reported revision is running or that the plan has been reviewed.

No Accessibility permission is requested. Where available the helper records the focused role and bounds. Otherwise collect the keyboard trace in the UI session. Position windows in that session. Independently verify content geometry, actual language and appearance, focus, fonts, hit tests, transitions and data outcomes. Capture start and end times measure the screenshot operation only. Score valid pairs with the [existing comparator](../../scripts/compare-parity.swift) under the [measurement rules](../../docs/parity/verification.md#measurement-rules).
