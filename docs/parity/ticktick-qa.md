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

The reference inspected on 2026-12-31 was `/Applications/TickTick.app`, bundle `com.TickTick.task.mac`, version **8.2.20**, build **922**, on macOS 27.0.1 arm64. Check the local installation and the isolated QA copy before each session. This command reads bundle metadata without starting TickTick.

```sh
info=/Applications/TickTick.app/Contents/Info.plist
for key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion; do
  /usr/bin/plutil -extract "$key" raw "$info"
done
```

Record the actual version and build with each case. On an update, record the changed build, reconcile the [checker pin](../../scripts/check_parity.py) and [guest check](../../scripts/check-ticktick-guest.zsh), recheck the state mapping and recapture affected states twice. Keep evidence from different builds separate. A missing installation or mismatched QA copy blocks the affected comparison until a matching build is available.

## Keep the reference offline

Use a **powered-off macOS VM snapshot** as the backup. Each QA session runs in a disposable clone. The host can stay online throughout. The [sync investigation](phase-0.md#ticktick-session-investigation) found a path that requests immediate sync when connectivity returns.

1. **Back up the clean environment.** Install the matching TickTick build and [guest check](../../scripts/check-ticktick-guest.zsh) in a dedicated guest. Use only a synthetic account with no personal calendars, sharing, cloud files or integrations. Finish any online sign-in before creating QA content. Quit TickTick, shut down the guest and preserve the entire clean baseline. Record its identifier and starting Inbox state. Never boot the baseline for a test.
2. **Isolate a fresh clone before boot.** Remove every virtual network adapter, including NAT, bridged and host-only devices. Disable host relays, shared storage, clipboard sharing, device passthrough and automatic restart. Record the host configuration. In the Apple Virtualization guest, run `/bin/zsh -f scripts/check-ticktick-guest.zsh` before opening TickTick. Save the result. It checks the guest model, interfaces, routes and build. Confirm the host settings and synthetic identity separately.
3. **Prepare the fixture offline.** Open TickTick, confirm the synthetic profile and check the starting state. Seed through the UI or the installed scripting suite. Check for a unique marker before adding, disable natural language parsing unless under test, then verify one result after quitting and reopening offline. Discard an ambiguous run. The [SQLite experiment](#storage-investigation-and-limits) is separate from reference seeding.
4. **Capture the interaction.** Follow the [pilot](#comparison-pilot) and [capture rules](#capture-and-report). Capture the guest window from the host. Retain synthetic evidence outside the clone. Do not enable sharing or reconnect to export files.
5. **Restore by discarding the clone.** Quit TickTick and shut down the guest while disconnected. Discard its writable disks, snapshots and saved memory. Confirm disposal and that the baseline is unchanged. For the repeat, start at step 2 and verify the previous marker is absent before seeding.
6. **Keep edited state offline permanently.** No connectivity change is needed on the host. If online maintenance or authentication is necessary, use a separate clean environment with no QA state. Create a new baseline after setup. Never reconnect or resume an edited clone online.

**Interrupted session.** If the app or host crashes, isolation becomes uncertain, online sign-in is required or cleanup fails, stop the run. Keep the clone offline, prevent automatic resume and complete disposal from the host. Record the interruption and any possible exposure. Retry from a verified clean baseline. A failed cleanup never authorizes restoring connectivity.

The installed `Contents/Resources/TickTick.sdef` declares `add task`, `search tasks`, `tasks in`, `projects` and `toggle task`. Use automation only inside the isolated guest. Never retry a toggle blindly because a second call can undo the first.

Keep the Taskovsky candidate, Windows test profile and disposable TaskovskyNet service outside the TickTick guest. Recreate equivalent visible content in each system using a fixture manifest. Match labels, order, dates, counts, selection and scroll by synthetic case key. Each system owns its IDs. Never share credentials, copy databases between apps or use Taskovsky’s `--workspace` flag to isolate TickTick.

## When capture can start

**Isolated TickTick visual comparison** can start for a configuration once steps 1–3 are verified, the fixture survives offline relaunch and Taskovsky shows the corresponding state. Match locale, appearance, content bounds, scale and any clock-dependent labels. Record both isolation checks and the fixture readback. A missing guest, failed check or unmatched fixture blocks that comparison. Continue independent Taskovsky work.

At readiness, update the affected [EXIT row](groups/EXIT.md) from blocked to open or in progress. Readiness earns no visual credit. Run the pilot twice from independent clones, record disposal for each and complete the remaining EXIT requirements before awarding a pass. Recheck isolation on every run.

## Comparison pilot

Complete this pilot before expanding to the full [configuration matrix](verification.md#acquire-comparable-states).

1. Follow the [offline procedure](#keep-the-reference-offline). For step 3 create the same two synthetic undated Inbox tasks in both apps, in the same order. Record their separate IDs. Verify [capture readiness](#when-capture-can-start) separately for English light at 1440 × 900 and Russian light at 1024 × 768 content points with matching backing scale.
2. Use a fresh profile or reset the synthetic selection for each run. Open the date picker on the first task, navigate to March 3, 2026 and cancel. Capture the initial, open and canceled states. Confirm the same focus target, no saved date, no new Taskovsky mutation and identical content after reopening offline. If the reference picker commits immediately, record that difference and use a verified cancellable interaction for the pilot.
3. Repeat independently in a fresh clone. Record actual dates, locale, time zone, bounds, scale and focus. Use absolute dates first. If relative labels or Today cannot align, block the affected state until both clocks display the same civil date. Keep authentication time unchanged.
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
| Safety | Synthetic profile, baseline and clone IDs, host and guest checks, fixture marker before and after offline relaunch, disposal confirmation, interruptions and clean restart check |
| Interaction | Fixture mapping, input sequence, focus and accessibility trace, capture configuration, paired images and repeat, measurements and masks |
| Result | Visual and interaction findings, independent TaskovskyNet readback, test results, defects, open checks and retry conditions |

Record outcomes under the [gate rules](verification.md#five-gates-per-mac-workflow) with [per-state evidence](evidence.md). An unavailable direct comparison remains blocked. An approved native review carries no pixel score. Report unmeasured states separately from measured failures. Never add Premium UI to increase similarity.

## Storage investigation and limits

The installed app used `~/Library/Group Containers/75TY9UT8AY.com.TickTick.task.mac/OSXCoreDataObjC.storedata`. A user-authorized read-only base-file check after quitting verified the SQLite signature and 62 tables, including `ZTTTASK`, `ZTTPROJECT` and `ZTTTASKUPDATESTATUS`. The WAL and SHM remained present. The check excluded the WAL and queried no task rows. A separate store generated from the bundled Core Data model had 59 tables. A synthetic edit survived reopening that store without invoking TickTick’s update logic.

**Why a database restore is insufficient.** [SQLite can retain committed transactions in the WAL](https://sqlite.org/wal.html#the_wal_file). [Apple advises against direct SQL changes to Core Data stores](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/CoreData/PersistentStoreFeatures.html). Even an intact SQLite backup cannot establish that all pending work in TickTick and its extensions has been cleared. The [restricted helper test](phase-0.md#ticktick-session-investigation) exercised a generated store only.

Limit direct SQLite experiments to generated scratch files. Never use them to seed an interactive session or suppress sync. Leave the host profile, database, WAL, SHM, sync flags and credentials untouched. A personal profile backup and restore, a main-process firewall rule or an empty update table cannot qualify a comparison.

**Unverified alternative.** A host-only backup, edit, restore and reconnect cycle would need independent proof of outbound isolation for every writer, a consistent backup of all persistent and pending state, and recovery that stays offline across crashes and restarts. Restoring a matching database checksum alone leaves those questions open. Keep using disposable clones for UI comparisons.
