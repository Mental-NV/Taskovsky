# Mac UI and UX reference sessions

[Scope and pins](README.md#pinned-inputs) · [Measurement rules](verification.md#measurement-rules) · [Shared checks](groups/EXIT.md) · [Tracker](tracker.md)

Implement **every feature in pinned TaskovskyNet** with its actual rules, defaults and outcomes. Use **locally installed TickTick for Mac** for visual design and interaction. Omit visual references to paid access, including crowns, Premium badges, upgrade prompts, subscription banners and paywalls. TickTick’s pricing never determines availability in Taskovsky. Taskovsky never connects to TickTick, imports its data or depends on its installation.

## Decide which states to compare

Start with the workflow ID. Trace the entry point, handler and resulting command in the pinned Windows client and Core. Check the server validator, capability and persistence rules where applicable. Record the expected effect, rejected inputs, permission checks and local or synced ownership. A case name, string, asset or unreachable control alone cannot establish a feature.

| TaskovskyNet evidence | What TickTick shows | Mac decision |
| --- | --- | --- |
| Implemented | A comparable workflow | Match its layout, controls, feedback, focus, gestures and timing. Verify the effect against TaskovskyNet. |
| Implemented | A supported control with a crown or other Premium cue | Keep the control and action. Omit the cue, its space, tooltip and accessibility announcement. Use TaskovskyNet permissions for enabled state. |
| Implemented | Paywall, offline obstacle or uncertain equivalent | Keep the full action. Adapt the presentation using observed TickTick controls. Mark the unobservable state blocked with its retry condition. |
| Implemented | Demonstrably unique TaskovskyNet function or macOS-owned panel | Document the evidence, approve native criteria before testing, run twice and keep the surrounding comparable content direct. |
| Absent | Any feature, free or paid | Leave it out, including its menu entry, setting, data type and navigation route. |
| Unconfirmed | Any | Trace the missing TaskovskyNet path before adding functionality. Record the exact prerequisite and retry condition. |

Apply the [direct, native or blocked criteria](verification.md#five-gates-per-mac-workflow) before measurement. Check the following cases.

- **Profile and avatar** · Show the TaskovskyNet identity without a Premium crown, badge, empty badge slot or subscription announcement. Keep the profile menu accessible.
- **Commands** · If TickTick marks a supported menu command as paid, find it by pointer and keyboard in Taskovsky, invoke it without an upgrade step and verify its TaskovskyNet result. Check for stray tooltips, upsells, paid locks and extra focus stops.
- **Access denied** · Repeat with a role that lacks permission where applicable. Preserve TaskovskyNet’s denial and confirm no write occurred.

Use a synthetic test account. Do not purchase, unlock or simulate entitlements. If a state cannot be reached offline, mark the comparison blocked and continue its implementation and independent tests. Keep incidental Premium differences visible in original frames and report them separately. Never mask a paid cue, edit the reference or drop a difficult state to raise a score.

If a gesture in TickTick would produce a different write, preserve TaskovskyNet’s command, validation and result. Record how the Mac control makes that result clear. Keep defects separate from intended behavior. For example, map the visible Timeline tray controls and their drag feedback. Verify task ID, project, date and the absence of a write on cancellation using [LINE1-01](groups/LINE1.md#line1-01) and its TaskovskyNet handlers.

## Identify the installed build

The reference inspected on 2026-12-31 was `/Applications/TickTick.app`, bundle `com.TickTick.task.mac`, version **8.2.20**, build **922**, on macOS 27.0.1 arm64. Check the local installation before each session. This command reads bundle metadata without starting TickTick.

```sh
info=/Applications/TickTick.app/Contents/Info.plist
for key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion; do
  /usr/bin/plutil -extract "$key" raw "$info"
done
```

Record the actual version and build with each case. On an update, record the changed build, reconcile the [checker pin](../../scripts/check_parity.py) and [host inventory](../../scripts/check_ticktick_host.py), recheck the state mapping and recapture affected states twice. Keep evidence from different builds separate. A missing installation or mismatched build blocks the affected comparison until a matching build is available.

## Keep the reference offline

Use the **installed app on this Mac**. Isolate its data with a [separate standard macOS login](https://support.apple.com/en-gb/guide/mac-help/mchl3e281fc9/27/mac/27) and a disposable TickTick account. The [shared app group](https://developer.apple.com/documentation/Security/accessing-files-from-the-macos-app-sandbox) is a reason to separate logins. Switching TickTick accounts inside the personal login does not establish separation. Outbound isolation is a separate check.

1. **Record the clean starting state.** Record the primary login’s numeric UID with `id -u`. Switch to a fresh disposable Mac login at the console and run the [host inventory](#host-inventory) before setup. Keep the personal login, keychain, group container and backups untouched. If sign-in needs connectivity, finish it on the clean profile before creating QA data. Do not connect personal calendars, cloud files, extensions or shared projects. Record the synthetic identity, initial Inbox state and original network policy. Quit TickTick.
2. **Block outbound traffic before editing.** Repeat the inventory under the block and verify [network isolation](#outbound-isolation) before opening the app for QA. Confirm the synthetic identity and starting state offline. Stop if sign-in is required again.
3. **Prepare the fixture.** Use the UI or the installed scripting suite in the QA login. Check for a unique marker before adding, disable natural language parsing unless under test, then check for exactly one match after quitting and reopening offline. Discard an ambiguous run. Keep raw [SQLite experiments](#storage-investigation-and-limits) separate.
4. **Capture the interaction.** Follow the [pilot](#comparison-pilot) and [capture rules](#capture-and-report). Capture only the synthetic window. Preserve the original frames and isolation evidence outside the disposable profile. Keep the block in place.
5. **Restore a clean state.** Quit TickTick and log out of the test login completely. User switching leaves the old session running. Verify all of its writers and helpers have stopped. Under the block, retire the disposable profile and its home, shared app group, saved state and pending transfers. Keep any edited copy permanently offline. Use only authorized test accounts and their approved cleanup procedure. Never delete or restore the primary login. Recreate the clean setup for a repeat and verify the previous marker is absent.
6. **Restore connectivity.** Only after verified disposal and no outstanding QA transfers, restore the original network policy and record the result. Never reconnect an edited profile to test whether it uploads. If disposal or isolation is uncertain, leave the QA state isolated, report the risk and keep the comparison blocked.

**Interruption.** Treat crashes, logout, sleep, restart, filter failure and interrupted cleanup as possible exposure. Stop capture. Preserve isolation across recovery, verify the original block before any relaunch, discard the affected run and start clean. Do not automatically lift a block on timeout or process exit.

### Host inventory

Run the [read-only check](../../scripts/check_ticktick_host.py) from a QA-accessible copy of the script. Supply the UID previously recorded in the primary login. Do not compute it again in the QA login.

```sh
/usr/bin/python3 -B scripts/check_ticktick_host.py --primary-uid "$PRIMARY_UID"
```

The script checks the installed signature, component IDs, builds, group access and outbound entitlements. It reports the IPv4 and IPv6 default route counts and refuses the primary login, elevated execution and non-console sessions. A successful inventory still requires independent verification of the account, network policy and cleanup. It never opens TickTick, reads a profile or changes the firewall.

### Outbound isolation

Use one of the following methods with evidence for each run.

- **Mac stays online.** Use an approved outbound policy covering the QA login, app, extensions, independently launched helpers and delegated network services. Include IPv4, IPv6, TCP, UDP, DNS, proxies, VPNs and local relays. Demonstrate that it persists through relaunch and blocks traffic during restart or filter failure. Record the active policy, coverage and denied attempts. If a delegated service cannot be covered, this method is unavailable.
- **Whole Mac offline.** During an authorized offline session, remove external paths including Wi-Fi, wired networking, tethering, tunnels and relays. Prevent automatic reconnection through cleanup and restart. Verify devices and routes independently. Keep the TaskovskyNet service or any other required online work separate.

Before adding content, verify the selected method with controlled test endpoints and no task data or credentials. Establish reachability in a clean control, then verify denials from the protected scope and an independently started process. Check actual app and extension coverage using policy records or the physical disconnection. Recheck after relaunch. Do not send test changes to a vendor service. A route count, a quiet packet trace, the [incoming Mac firewall](https://support.apple.com/en-gb/guide/mac-help/-mh11783/mac), an offline indicator or a single restricted process alone cannot establish isolation. See the [host test results](phase-0.md#installed-ticktick-host-checks).

The installed `Contents/Resources/TickTick.sdef` declares `add task`, `search tasks`, `tasks in`, `projects` and `toggle task`. Never retry a toggle blindly because a second call can undo the first.

Keep the Taskovsky candidate, Windows profile and disposable TaskovskyNet service separate from the TickTick test data. Recreate equivalent content using a fixture manifest. Match labels, order, dates, counts, selection and scroll by synthetic case key. Each system owns its IDs. Never share credentials, copy databases between apps or use Taskovsky’s `--workspace` flag to isolate TickTick.

## When capture can start

**Isolated TickTick visual comparison** can start for a configuration once the installed build and disposable login are verified, the outbound checks pass, the fixture survives offline relaunch and Taskovsky shows the corresponding state. Match locale, appearance, content bounds, scale and clock-dependent labels. Record the isolation checks and readback. A missing input blocks that comparison. Continue independent Taskovsky work.

At readiness, update the affected [EXIT row](groups/EXIT.md) from blocked to open or in progress. Readiness earns no visual credit. Run the pilot twice from independent clean profiles, record disposal for each and complete the remaining EXIT requirements before awarding a pass. Recheck isolation on every run.

## Comparison pilot

Complete this pilot before expanding to the full [configuration matrix](verification.md#acquire-comparable-states).

1. Follow the [offline procedure](#keep-the-reference-offline). For step 3 create the same two synthetic undated Inbox tasks in both apps, in the same order. Record their separate IDs. Verify [capture readiness](#when-capture-can-start) separately for English light at 1440 × 900 and Russian light at 1024 × 768 content points with matching backing scale.
2. Use a fresh profile or reset the synthetic selection for each run. Open the date picker on the first task, navigate to March 3, 2026 and cancel. Capture the initial, open and canceled states. Confirm the same focus target, no saved date, no new Taskovsky mutation and identical content after reopening offline. If the reference picker commits immediately, record that difference and use a verified cancellable interaction for the pilot.
3. Repeat independently in a fresh disposable login. Record actual dates, locale, time zone, bounds, scale and focus. Use absolute dates first. If relative labels or Today cannot align, block the affected state until both clocks display the same civil date. Keep authentication time unchanged.
4. Run the [pixel comparator](../../scripts/compare-parity.swift) self-test. Compare each real pair separately. For a negative control, shift an actual control in a disposable test view and verify the geometry check detects it. A synthetic self-test alone cannot qualify a session. Attach the pilot evidence to [EXIT-01 and EXIT-02](groups/EXIT.md), then finish their remaining configurations.

```sh
swift scripts/compare-parity.swift --self-test
swift scripts/compare-parity.swift "$REFERENCE_PNG" "$CANDIDATE_PNG"
```

The comparator takes two opaque PNGs at identical pixel bounds and converts them to sRGB. Use matching logical bounds and backing scale, with no masks. It emits raw counts for one run. Keep the originals. For any other approved comparison method follow the [measurement rules](verification.md#measurement-rules) and report its configuration. Counters cannot establish that the same screen, action, semantic roles or geometry matched.

## Capture and report

Declare the route, initial and expected states, locale, clock, zone, appearance, client size in points, backing scale, keyboard focus, inputs and any permitted masks before capture. Record the actual TickTick and Taskovsky content bounds, frame pairs, semantics, timing and native exceptions under the [verification matrix](verification.md#acquire-comparable-states). Repeat both runs from equivalent starting states. Keep originals and evidence outside the baseline.

Record one entry per state with these fields.

| Evidence | Required information |
| --- | --- |
| Identity | Workflow and original case key, candidate SHA, TaskovskyNet SHA, TickTick bundle version and build, macOS version |
| Scope | Handler and expected effect, observed TickTick controls, omitted Premium cues, excluded or blocked states with reasons, Mac adaptations |
| Safety | Synthetic profile, host inventory, effective block and control results, fixture marker before and after offline relaunch, disposal and restored policy, interruptions and clean restart check |
| Interaction | Fixture mapping, input sequence, focus and accessibility trace, capture configuration, paired images and repeat, measurements and masks |
| Result | Visual and interaction findings, independent TaskovskyNet readback, test results, defects, open checks and retry conditions |

Record outcomes under the [gate rules](verification.md#five-gates-per-mac-workflow) with [per-state evidence](evidence.md). An unavailable direct comparison remains blocked. An approved native review carries no pixel score. Report unmeasured states separately from measured failures. Never add Premium UI to increase similarity.

## Storage investigation and limits

The installed app used `~/Library/Group Containers/75TY9UT8AY.com.TickTick.task.mac/OSXCoreDataObjC.storedata`. A user-authorized read-only base-file check after quitting verified the SQLite signature and 62 tables, including `ZTTTASK`, `ZTTPROJECT` and `ZTTTASKUPDATESTATUS`. The WAL and SHM remained present. The check excluded the WAL and queried no task rows. A separate store generated from the bundled Core Data model had 59 tables. A synthetic edit survived reopening that store without invoking TickTick’s update logic.

**Why a database restore is insufficient.** [SQLite can retain committed transactions in the WAL](https://sqlite.org/wal.html#the_wal_file). [Apple advises against direct SQL changes to Core Data stores](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/CoreData/PersistentStoreFeatures.html). Even an intact SQLite backup cannot establish that all pending work in TickTick and its extensions has been cleared. The [restricted helper test](phase-0.md#ticktick-session-investigation) exercised a generated store only.

Limit direct SQLite experiments to generated scratch files. Never use them to seed an interactive session or suppress sync. Leave the personal profile, database, WAL, SHM, sync flags and credentials untouched. A personal profile backup and restore, a main-process firewall rule or an empty update table cannot qualify a comparison.

The [host experiment](phase-0.md#installed-ticktick-host-checks) restored an entire synthetic database directory while a separate test process retained a prior value. Do not rely on a SQLite backup, checksum or reimport as a cleanup procedure.
