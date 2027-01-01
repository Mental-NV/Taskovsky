# Mac UI and UX reference sessions

[Scope and pins](README.md#pinned-inputs) · [Measurement rules](verification.md#measurement-rules) · [Shared checks](groups/EXIT.md) · [Tracker](tracker.md)

Implement **every feature in pinned TaskovskyNet** with its actual rules, defaults and outcomes. Use **locally installed TickTick for Mac** for visual design and interaction. Omit visual references to paid access, including crowns, Premium badges, upgrade prompts, subscription banners and paywalls. TickTick’s pricing never determines availability in Taskovsky. Taskovsky never connects to TickTick, imports its data or depends on its installation.

## Decide which states to compare

Start with the workflow ID. Trace the entry point, handler and resulting command in the pinned Windows client and Core. Check the server validator, capability and persistence rules where applicable. Record the expected effect, rejected inputs, permission checks and local or synced ownership. A case name, string, asset or unreachable control alone cannot establish a feature.

| TaskovskyNet evidence | What TickTick shows | Mac decision |
| --- | --- | --- |
| Implemented | A comparable workflow | Match its layout, controls, feedback, focus, gestures and timing. Verify the effect against TaskovskyNet. |
| Implemented | A supported control with a crown or other Premium cue | Keep the control and action. Omit the cue, its space, tooltip and accessibility announcement. Use TaskovskyNet permissions for enabled state. |
| Implemented | Paywall, inaccessible state or uncertain equivalent | Keep the full action. Adapt the presentation using observed TickTick controls. Mark the unobservable state blocked with its retry condition. |
| Implemented | Demonstrably unique TaskovskyNet function or macOS-owned panel | Document the evidence, approve native criteria before testing, run twice and keep the surrounding comparable content direct. |
| Absent | Any feature, free or paid | Leave it out, including its menu entry, setting, data type and navigation route. |
| Unconfirmed | Any | Trace the missing TaskovskyNet path before adding functionality. Record the exact prerequisite and retry condition. |

Apply the [direct, native or blocked criteria](verification.md#five-gates-per-mac-workflow) before measurement. Check the following cases.

- **Profile and avatar** · Show the TaskovskyNet identity without a Premium crown, badge, empty badge slot or subscription announcement. Keep the profile menu accessible.
- **Commands** · If TickTick marks a supported menu command as paid, find it by pointer and keyboard in Taskovsky, invoke it without an upgrade step and verify its TaskovskyNet result. Check for stray tooltips, upsells, paid locks and extra focus stops.
- **Access denied** · Repeat with a role that lacks permission where applicable. Preserve TaskovskyNet’s denial and confirm no write occurred.

Use synthetic records in the authorized TickTick account and separate disposable accounts for TaskovskyNet. Do not purchase, unlock or simulate entitlements. If a required state cannot be reached in its declared mode, mark the comparison blocked and continue its implementation and independent tests. Keep incidental Premium differences visible in original frames and report them separately. Never mask a paid cue, edit the reference or drop a difficult state to raise a score.

If a gesture in TickTick would produce a different write, preserve TaskovskyNet’s command, validation and result. Record how the Mac control makes that result clear. Keep defects separate from intended behavior. For example, map the visible Timeline tray controls and their drag feedback. Verify task ID, project, date and the absence of a write on cancellation using [LINE1-01](groups/LINE1.md#line1-01) and its TaskovskyNet handlers.

## Resolve an unavailable state

The workflow owner records the handler, last observation, exact obstacle, next observation and retry event in the [plan](evidence.md). Distinguish an untried route, an access restriction and a verified absence. Check reachable menus, keyboard routes and alternate entry points on the pinned build. Preserve the action and document the best observed [Mac pattern](mac-design.md) while the comparison is open.

- If normal authorized access reveals an equivalent, review the new direct plan and capture twice. For a paid cue on an available control, retain the command and omit every subscription reference. Preserve the raw pixel difference.
- If the function is demonstrably unique to TaskovskyNet or the OS owns the surface, the designated Mac design reviewer must approve written criteria and identify themselves before measurement. Preserve dated evidence of the decision and review comparable surroundings directly.
- If access remains impossible, flag the release dependency in the checkpoint for the project owner. Only an explicit recorded change to the reference or evidence policy can change the requirement. Keep the state blocked, V95 and Q open and EXIT-03 incomplete until resolved. Never purchase access, bypass an entitlement, mask differences or infer a native exception.

## Identify the installed build

The reference inspected on 2026-12-31 was `/Applications/TickTick.app`, bundle `com.TickTick.task.mac`, version **8.2.20**, build **922**, on macOS 27.0.1 arm64. Check the local installation before each session. This command reads bundle metadata without starting TickTick.

```sh
info=/Applications/TickTick.app/Contents/Info.plist
for key in CFBundleIdentifier CFBundleShortVersionString CFBundleVersion; do
  /usr/bin/plutil -extract "$key" raw "$info"
done
```

Record the actual version and build with each case. On an update, record the changed build, reconcile the [checker pin](../../scripts/check_parity.py) and [host inventory](../../scripts/check_ticktick_host.py), recheck the state mapping and recapture affected states twice. Keep evidence from different builds separate. A missing installation or mismatched build blocks the affected comparison until a matching build is available.

## Connected reference session

**Use the current signed-in TickTick account on this Mac for ordinary UI and UX checks.** The owner has authorized QA changes and normal remote sync on this account. Test data may appear on other devices and in Trash. Isolate the test by the records it owns. No separate login, network block or database restoration is needed for this route. The [live trial](phase-0.md#connected-ticktick-pilot) verified access and cleanup.

1. **Identify the session.** Check the [build](#identify-the-installed-build) and run `/usr/bin/python3 -B scripts/check_ticktick_host.py --connected`. Confirm the intended account and private destination in the app. Record the initial view, relevant counts and whether TickTick was running. The inventory is read-only. It cannot establish account identity, connectivity or remote delivery.
2. **Define the scope.** Assign a unique run marker and case key. Record the expected changes, exact synthetic titles and starting state. Check for collisions in the destination, including completed items. Prefer a private QA list when the workflow permits. Use Inbox for Inbox cases. Avoid shared lists, invitations, integrated calendars and changes to unrelated records. Never copy personal data to Taskovsky or the test server.
3. **Seed and verify.** Use TickTick’s UI or its supported scripting interface. Verify the destination, one result per marker, order, selection and dates before exercising the action. Read back before retrying an ambiguous add or toggle. If an item cannot be identified uniquely, stop that action. Never assume the newest row belongs to the session.
4. **Observe.** Exercise the actual controls and [capture the declared states](#capture-and-report). Verify the result after navigating away or relaunching when required. Keep normal sync enabled. Local persistence after relaunch establishes no independent proof of delivery to the remote server. Use TaskovskyNet alone for feature behavior and wire checks.
5. **Clean up.** Recheck the marker, destination and selected detail immediately before each cleanup action. Move only session-created items to recoverable Trash. Restore any temporary UI settings and the initial view. Verify the original rows, absence of active markers and recoverability of removed items. Leave Trash intact. If the app was closed initially, quit it. Record any residue, ambiguous writes or cleanup failures.
6. **Repeat from a clean fixture.** Reconcile interrupted sessions by marker before continuing. Use fresh records for independent runs. Keep visible titles identical across the two apps for a given run. Never reconnect a previously modified offline database to run this procedure.

The installed `Contents/Resources/TickTick.sdef` declares `add task`, `search tasks`, `tasks in`, `projects` and `toggle task`. Disable natural language parsing in scripted fixtures unless under test. Use the UI for cleanup. Do not edit the SQLite store or sync flags.

Recreate the visible content separately in Taskovsky using a synthetic account on a disposable TaskovskyNet service. Match labels, order, dates, counts, selection and scroll by case key. Each system owns its IDs. Never share credentials, transfer databases or use Taskovsky’s `--workspace` flag to isolate TickTick.

## Keep the reference offline

This alternative applies **only to a case that explicitly requires network isolation**. It is unverified on this Mac. Do not disconnect the current account for ordinary comparisons. When an offline case cannot be prepared, block only that state and continue connected checks.

### Host inventory

For a disconnected experiment, use a separate disposable standard Mac login and synthetic TickTick profile. Record the primary login’s UID with `id -u` before switching. Run the [inventory](../../scripts/check_ticktick_host.py) in the test login with `--primary-uid "$PRIMARY_UID"` instead of `--connected`. This mode refuses the primary login, elevated execution and non-console sessions. The two modes are mutually exclusive. Both check signed components and report routes. Neither configures the firewall or certifies isolation.

### Outbound isolation

Before offline seeding, verify a persistent outbound block covering the app, extensions, independently started helpers and delegated services, or verify complete physical disconnection. Check IPv4, IPv6, tunnels, relays and automatic reconnection. Use controlled endpoints with no account data and repeat after relaunch. A route count, the [incoming Mac firewall](https://support.apple.com/en-gb/guide/mac-help/-mh11783/mac) or one restricted process alone cannot verify this. See the [host controls](phase-0.md#installed-ticktick-host-checks).

Keep experimental data offline through interruptions and disposal. Stop all writers, discard only authorized disposable state and verify no pending transfers before restoring connectivity. Leave an uncertain offline profile disconnected. These restrictions concern offline experiments. They do not apply to the authorized connected session.

## When capture can start

Use the [standalone Visual QA utility](../../Tools/TaskovskyVisualQA/README.md) for lossless PNGs. Check the installed helper’s own permission with `scripts/visual-qa.sh status`. A terminal preflight and a synthetic self-test cannot establish access to TickTick. Confirm the whole state including menus and child panels. A missing panel or mismatched frame blocks that pair. Keep the installed build fixed through the run.

**Isolated TickTick visual comparison is unblocked for connected QA using uniquely identified test records.** Confirm the installed build, authorized account, private destination and fixture readback for each run. A direct measurement additionally needs the corresponding Taskovsky state at matching locale, appearance, content bounds, scale and clock-dependent labels. Record both clients’ identities separately. If the app exposes no stable ID, use a unique session marker for observation and record the missing ID. Never invent one.

A live observation can guide implementation. It earns no pixel score. For qualification, preserve complete comparable frames free of unrelated account data. Apply only the [local avatar exception](#private-local-reference-images). For any other private content, recreate a clean view or leave the measurement open. Do not crop, blur or mask unrelated content to claim a pass. Record [EXIT progress](groups/EXIT.md) separately for each configuration.

### Private local reference images

The account owner allows the small profile avatar to remain visible in private local QA images only. This exception applies to the existing rail avatar in intact frames. Keep those originals and any copies in an owner-only directory on this Mac, outside Git, cloud sync, CI artifacts and shared reports. Use a local evidence store with directory mode `0700` and files `0600`. Share only non-identifying measurements, digests and findings. Never copy the avatar into Taskovsky, change the profile for QA, crop the frame or mask the avatar or crown. No other personal content is authorized in saved images.

The [prepared Inbox](phase-0.md#connected-inbox-readiness) supports a clean private fixture. Verify it anew after launch, sync, Settings and language changes. TickTick can expand Tags and Calendar Subscription again. Collapse unrelated Lists, Tags and Calendar Subscription where the declared state permits. Verify the actual window, including the detail pane, sidebar and overlays. Check counts, selection and scroll separately in both clients. A clean Inbox does not establish matching smart-list counts. Leave comparisons open when unrelated details remain or the configuration differs. Preserve incoming user records and existing test projects. The one-time preparation did not authorize routine deletion of unrelated items.

## Comparison pilot

Use the [date-picker plan](evidence/TIME1-01.json) and [current readiness check](phase-0.md#connected-inbox-readiness). Before creating any records, verify that a full Inbox window can show the fixture without unrelated titles, sidebar data or account identifiers. If necessary collapse unrelated sections in both apps and check the entire frame again. Restore the original layout. Do not remove or move existing items to prepare a capture. A private project can demonstrate the picker independently. It cannot qualify this Inbox route.

Complete this pilot before expanding to the full [configuration matrix](verification.md#acquire-comparable-states).

1. Follow the [connected procedure](#connected-reference-session). Create the same two synthetic undated Inbox tasks in both apps, in the same order. Record the available IDs and unique marker mapping. Verify [capture readiness](#when-capture-can-start) separately for English light at 1440 × 900 and Russian light at 1024 × 768 content points with matching backing scale.
2. Use a fresh profile or reset the synthetic selection for each run. Open the date picker on the first task, navigate to March 3, 2026 and cancel. Capture the initial, open and canceled states. Record the reported focus target and exercise the next Space or Tab in each app. Verify keyboard return to the Taskovsky date anchor, no saved date, no new Taskovsky mutation and identical content after reopening. If the reference reports only a window, keep its exact focus unproven until the next key identifies it. Use the [focus decision](mac-design.md#date-cancellation) for any confirmed difference. Check Taskovsky’s offline persistence separately. If the reference picker commits immediately, record that difference and use a verified cancellable interaction for the pilot.
3. Repeat independently with fresh test records after verified cleanup. Record actual dates, locale, time zone, bounds, scale and focus. Use absolute dates first. If relative labels or Today cannot align, block the affected state until both clocks display the same civil date. Keep authentication time unchanged.
4. Run the [pixel comparator](../../scripts/compare-parity.swift) self-test. Compare each real pair separately. For a negative control, shift an actual control in a disposable test view and verify the geometry check detects it. A synthetic self-test alone cannot qualify a session. Attach the pilot evidence to [EXIT-01 and EXIT-02](groups/EXIT.md), then finish their remaining configurations.

```sh
swift scripts/compare-parity.swift --self-test
swift scripts/compare-parity.swift "$REFERENCE_PNG" "$CANDIDATE_PNG"
```

The two-file comparator takes two opaque PNGs at identical pixel bounds and converts them to sRGB. Use matching logical bounds and backing scale, with no masks. It emits raw counts for one run. Keep the originals. For any other approved comparison method follow the [measurement rules](verification.md#measurement-rules) and report its configuration. The [review audit](evidence.md#record-a-reviewed-result) replays retained frames in batch mode. Counters cannot establish that the same screen, action, semantic roles or geometry matched.

## Capture and report

Declare the route, initial and expected states, locale, clock, zone, appearance, client size in points, backing scale, keyboard focus, inputs and any permitted masks before capture. Record the actual TickTick and Taskovsky content bounds, frame pairs, semantics, timing and native exceptions under the [verification matrix](verification.md#acquire-comparable-states). Repeat both runs from equivalent starting states. Keep originals and evidence outside the baseline.

Record one entry per state with these fields.

| Evidence | Required information |
| --- | --- |
| Identity | Workflow and original case key, candidate SHA, TaskovskyNet SHA, TickTick bundle version and build, macOS version |
| Scope | Handler and expected effect, observed TickTick controls, omitted Premium cues, excluded or blocked states with reasons, Mac adaptations |
| Safety | Session mode, build inventory, synthetic markers, destination, initial and final state, relaunch and cleanup checks, residue and interruptions. For an offline case also record effective isolation and disposal. |
| Interaction | Fixture mapping, input sequence, focus and accessibility trace, capture configuration, paired images and repeat, measurements and masks |
| Result | Visual and interaction findings, independent TaskovskyNet readback, test results, defects, open checks and retry conditions |

Record outcomes under the [gate rules](verification.md#five-gates-per-mac-workflow) with [per-state evidence](evidence.md). An unavailable direct comparison remains blocked. An approved native review carries no pixel score. Report unmeasured states separately from measured failures. Never add Premium UI to increase similarity.

## Storage investigation and limits

The installed app used `~/Library/Group Containers/75TY9UT8AY.com.TickTick.task.mac/OSXCoreDataObjC.storedata`. A user-authorized read-only base-file check after quitting verified the SQLite signature and 62 tables, including `ZTTTASK`, `ZTTPROJECT` and `ZTTTASKUPDATESTATUS`. The WAL and SHM remained present. The check excluded the WAL and queried no task rows. A separate store generated from the bundled Core Data model had 59 tables. A synthetic edit survived reopening that store without invoking TickTick’s update logic.

**Why a database restore is insufficient.** [SQLite can retain committed transactions in the WAL](https://sqlite.org/wal.html#the_wal_file). [Apple advises against direct SQL changes to Core Data stores](https://developer.apple.com/library/archive/documentation/Cocoa/Conceptual/CoreData/PersistentStoreFeatures.html). Even an intact SQLite backup cannot establish that all pending work in TickTick and its extensions has been cleared. The [restricted helper test](phase-0.md#ticktick-session-investigation) exercised a generated store only.

Limit direct SQLite experiments to generated scratch files. Never use them to seed an interactive session or suppress sync. Keep the database, WAL, SHM, sync flags and credentials untouched. A personal profile backup and restore, a main-process firewall rule or an empty update table cannot establish network isolation.

The [host experiment](phase-0.md#installed-ticktick-host-checks) restored an entire synthetic database directory while a separate test process retained a prior value. Do not rely on a SQLite backup, checksum or reimport as a cleanup procedure.
