# Mac UI and UX reference sessions

[Scope and pins](README.md#pinned-inputs) · [Measurement rules](verification.md#measurement-rules) · [Shared checks](groups/EXIT.md) · [Tracker](tracker.md)

Implement **every feature in pinned TaskovskyNet** with its actual rules, defaults and outcomes. Use **locally installed TickTick for Mac** for visual design and interaction. Omit visual references to paid access, including crowns, Premium badges, upgrade prompts, subscription banners and paywalls. TickTick’s pricing never determines availability in Taskovsky. Taskovsky never connects to TickTick, imports its data or depends on its installation.

## Decide which states to compare

Start with the workflow ID. Trace the entry point, handler and resulting command in the pinned Windows client and Core. Check the server validator, capability and persistence rules where applicable. Record the expected effect, rejected inputs, permission checks and local or synced ownership. A case name, string, asset or unreachable control alone cannot establish a feature.

| TaskovskyNet evidence | What TickTick shows | Mac decision |
| --- | --- | --- |
| Implemented | A comparable workflow | Match its layout, controls, feedback, focus, gestures and timing. Verify the effect against TaskovskyNet. |
| Implemented | A supported control with a crown or other Premium cue | Keep the control and action. Omit the cue, its space, tooltip and accessibility announcement. Use TaskovskyNet permissions for enabled state. |
| Implemented | Only an upgrade screen, or no matching workflow | Implement the full action using comparable TickTick controls and Mac conventions. Document the adaptation and test it directly. Record the missing visual comparison. |
| Absent | Any feature, free or paid | Leave it out, including its menu entry, setting, data type and navigation route. |
| Unconfirmed | Any | Trace the missing TaskovskyNet path before adding functionality. Record the exact prerequisite and retry condition. |

Check each state before measurement.

- **Profile and avatar** · Show the TaskovskyNet identity without a Premium crown, badge, empty badge slot or subscription announcement. Keep the profile menu accessible.
- **Commands** · If TickTick marks a supported menu command as paid, find it by pointer and keyboard in Taskovsky, invoke it without an upgrade step and verify its TaskovskyNet result. Check for stray tooltips, upsells, paid locks and extra focus stops.
- **Access denied** · Repeat with a role that lacks permission where applicable. Preserve TaskovskyNet’s denial and confirm no write occurred.

Use a synthetic test account. Do not purchase, unlock or simulate entitlements. If a state cannot be reached offline, mark the comparison blocked and continue its implementation and independent tests. Keep incidental Premium differences visible in original frames and report them separately. Never mask a paid cue, edit the reference or drop a difficult state to raise a score.

If a gesture in TickTick would produce a different write, preserve TaskovskyNet’s command, validation and result. Record how the Mac control makes that result clear. Keep defects separate from intended behavior. For example, map the visible Timeline tray controls and their drag feedback. Verify task ID, project, date and the absence of a write on cancellation using [LINE1-01](groups/LINE1.md#line1-01) and its TaskovskyNet handlers.

## Identify the installed build

The reference inspected on 2026-12-31 was `/Applications/TickTick.app`, bundle `com.TickTick.task.mac`, version **8.2.20**, build **922**, on macOS 27.0.1 arm64. Check the local installation and the isolated QA copy before each session. This command reads bundle metadata without starting TickTick.

```sh
info=/Applications/TickTick.app/Contents/Info.plist
for key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion; do
  /usr/bin/plutil -extract "$key" raw "$info"
done
```

Record the actual version and build with each case. On an update, record the changed build, recheck the state mapping and recapture affected states twice. Keep evidence from different builds separate. A missing installation or mismatched QA copy blocks the affected comparison until a matching build is available.

## Keep the reference offline

1. Prepare a **disposable local macOS VM** with the same installed TickTick build. Use a clean guest and a synthetic account with no personal calendars, sharing, cloud files or integrations. If sign-in requires a connection, finish setup before creating QA content. Shut down and retain the clean baseline.
2. Clone the baseline. Before booting the test clone, remove all virtual network adapters, including NAT, bridged and host-only adapters. Disable host relays, shared storage, clipboard sharing and device passthrough. Verify the hypervisor configuration and check the guest for usable network interfaces and default routes. Record both checks. An app setting, offline label or main-process firewall rule cannot establish isolation for helpers and extensions.
3. Open TickTick in the disconnected clone only. Confirm the synthetic profile and network isolation. If either check fails, connectivity is uncertain or online reauthentication is required, stop the session and discard the clone. Do not reconnect it for troubleshooting.
4. Seed synthetic content through the UI. The installed `Contents/Resources/TickTick.sdef` also declares `add task`, `search tasks`, `tasks in`, `projects` and `toggle task`. Use automation only inside the isolated guest. Check for a unique marker before adding, disable natural language parsing unless under test, then verify one result and reopen offline. On an ambiguous result, restart from the clean baseline. A toggle can reverse its prior effect.
5. Exercise the real UI and capture the guest window from the host. Retain only synthetic evidence. Shut down and discard the edited clone, disks and saved memory **before any reconnection**. Assume changes could upload later. Start each independent run from the unchanged baseline.

Keep the Taskovsky candidate, Windows test profile and disposable TaskovskyNet service outside the TickTick guest. Recreate equivalent visible content in each system using a fixture manifest. Match labels, order, dates, counts, selection and scroll by synthetic case key. Each system owns its IDs. Never share credentials, copy databases between apps or use Taskovsky’s `--workspace` flag to isolate TickTick.

## Capture and report

Declare the route, initial and expected states, locale, clock, zone, appearance, client size in points, backing scale, keyboard focus, inputs and any permitted masks before capture. Record the actual TickTick and Taskovsky content bounds, frame pairs, semantics, timing and native exceptions under the [verification matrix](verification.md#acquire-comparable-states). Repeat both runs from equivalent starting states. Keep originals and evidence outside the baseline.

Record one entry per state with these fields.

| Evidence | Required information |
| --- | --- |
| Identity | Workflow and original case key, candidate SHA, TaskovskyNet SHA, TickTick bundle version and build, macOS version |
| Scope | Handler and expected effect, observed TickTick controls, omitted Premium cues, excluded or blocked states with reasons, Mac adaptations |
| Safety | Synthetic profile, clean baseline, host and guest isolation checks, disposal confirmation |
| Interaction | Fixture mapping, input sequence, focus and accessibility trace, capture configuration, paired images and repeat, measurements and masks |
| Result | Visual and interaction findings, independent TaskovskyNet readback, test results, defects, open checks and retry conditions |

A missing paired state cannot earn a visual pass. An intentional omission of Premium UI is a design decision, never a reason to add it for a higher score. Report an unmeasured state separately from a measured failure. Keep the registered workflows, shared checks and iPhone checks intact. The [gate rules](verification.md#five-gates-per-mac-workflow) govern credit.

## Storage investigation and limits

The installed app used `~/Library/Group Containers/75TY9UT8AY.com.TickTick.task.mac/OSXCoreDataObjC.storedata`. A user-authorized read-only base-file check after quitting verified the SQLite signature and 62 tables, including `ZTTTASK`, `ZTTPROJECT` and `ZTTTASKUPDATESTATUS`. The WAL and SHM remained present. The check excluded the WAL and queried no task rows. A separate store generated from the bundled Core Data model had 59 tables. A synthetic edit survived reopening that store without invoking TickTick’s update logic.

These observations establish storage structure only. Leave the personal profile, database, WAL, SHM, sync flags and credentials untouched. Never use direct SQLite edits to seed a session or suppress sync. During the investigation, the AppleScript handler compiled and the local preflight refused to run on the physical Mac. No guest isolation, end-to-end seeding, workflow mapping or paired visual result was verified by that investigation.
