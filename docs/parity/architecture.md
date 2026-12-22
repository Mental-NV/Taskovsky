# Shared Swift architecture

[Plan](README.md) · [Protocol](sync-protocol.md) · [Domain mapping](data.md) · [iPhone](iphone.md)

## Starting point and design choices

The Apple targets currently read and write JSON. A file revision protects an edit to one local workspace. It cannot acknowledge a server write or identify the owning account. Implement the following boundaries once for both clients. Names of new types are suggestions.

| Existing code | Keep | Required change for signed-in profiles |
| --- | --- | --- |
| [Package.swift](../../Package.swift) and [mobile project](../../TaskovskyMobile.xcodeproj/project.pbxproj) | Native SwiftUI with AppKit or UIKit and current deployment floors | Add a Swift package library `TaskovskySync` used by Core and the iPhone target, with its own cross-platform tests. Build both after changes to shared public APIs. |
| [Domain](../../Sources/TaskovskyDomain/Models.swift) | Pure selectors, formatting, validation and civil date helpers where equivalent | Replace UUID assumptions at the account boundary, separate task and occurrence identities, model tagged schedules, missing fields, string ranks, per-entity versions and list scope. No UI or networking dependencies. |
| [Workspace](../../Sources/TaskovskyWorkspace/WorkspaceFileRepository.swift) | Existing local mode, draft and recovery behavior, read-only guards | Introduce a common read snapshot, command and observation interface. Keep JSON and its patch writers exclusively behind the legacy adapter. The account adapter reads the projection and commits via the shared replica. |
| [Mac store](../../Sources/TaskovskyCore/TaskStore.swift) | Main-actor view state, selection, window routing, menus and AppKit bridges | Stop property observers, starter data, save-on-close and migration paths from writing a second account copy. Route all mutations including Undo through the command interface. |
| [Phone model](../../Sources/TaskovskyMobile/PhoneWorkspaceModel.swift) | Existing sheets, explicit saves, field and capture recovery, localized errors | Replace direct repository calls with the same interface, segment drafts by profile and revision, and subscribe only while this session is active. |
| [Clipboard](../../Sources/TaskovskyClipboard) and [rich text](../../Sources/TaskovskyDomain/RichText.swift) | Platform paste and range conversion | Retain raw Markdown and edit spans on account records. Never serialize Apple formatting objects to the service. |
| [Mac delivery](../../Sources/TaskovskyCore/MacReminderCoordinator.swift) and [phone planning](../../Sources/TaskovskyWorkspace/PhoneReminderCoordinator.swift) | Local planners, [personal alert receipts](../../Sources/TaskovskySync/PersonalTaskAlert.swift) and [Mac account delivery](../../Sources/Taskovsky/AccountTaskAlarms.swift) | Verify system delivery on a disposable signed installation. Extend eligibility to recurring and other owners in their groups. Preserve existing phone reminder editing without adding mobile delivery screens or claiming a delivery integration. |

**Implementation choice.** Use an actor per open profile with a serialized SQLite writer, immutable read snapshots and platform-specific adapters for credentials, notifications, network, clock, display and local files. Make sync depend on shared models and workspace interfaces. Keep Domain independent, and keep AppKit out of the iOS link graph. Avoid circular package dependencies.

## Persistent boundary

An installation keeps a stable random device UUID per canonical server origin. A profile is keyed by origin and server account UUID. Store under each app’s Application Support container in `Profiles/<SHA256 of UTF-8 origin>/<accountId>/`. Check stored origin, account, device and local schema on every open. Never key by email. Use device-only Keychain entries for the refresh credential and proxy secret, memory for bearer access, and a local active marker written after successful bootstrap. Keep UI preferences and searches isolated too.

| Record | Required identity and contents |
| --- | --- |
| Profile | Origin, account, device, inboxId, contract version, local migration version, generation, applied sequence and matching opaque cursor, capabilities and pause reason. |
| Confirmed and projection | Scope, kind, opaque ID, exact payload or tombstone, version. Index owner, parent, list, column, status and dates. Apply pending overlays in ordinal order for reads. Projections must be rebuildable. |
| Outbox and dependencies | UUID, ordinal, scope, observed base or predecessor, generation, operation, desired after-image, dependency IDs, immutable frozen message, receipt sequence and version. Preserve command payload separately from its predicted effect. |
| Staging | Stage identity, header, expected page token, rows unique by kind and ID. Never read through this table from a view. |
| Drafts | Profile, scoped record, field or capture ID, original base, edit ranges, raw intended value, missing dependencies, original request and reason. Separate autosaved editor drafts from parked conflicts. |
| Shared lists | Membership, role, invitation state, overview, per-list objects, capabilities, assignment, unread and queued request UUID, bytes and outcome. A matching personal task ID never aliases this namespace. |
| Activity and files | Personal activity page position distinct from sync cursor, pending markers, parent scope, digest, immutable bytes, staged or ready state and failure detail. Verify content before materializing a file. |
| Local only | Window, device display and shortcuts, search terms, focus/caret, delivery receipts, per-device notifications and privacy. Do not share cache paths, credentials or geometry. |

Enable foreign keys on each connection, WAL and FULL synchronous writes on the outbox database, bounded busy time and transactional migrations. Back up the closed consistent database using the SQLite backup API before upgrade. On failure retain the original and drafts. A newer store is read-only. Never fall back to starting an empty writable profile after a decode or migration error.

[Personal series](../../Sources/TaskovskySync/PersonalTaskRepeat.swift) derive the current generated task from the series image for planning. Keep physical records separate so opening a list cannot create a task. Profile format 9 keeps the completion request in the outbox and parked drafts. Its predicted series and completed history row share a transaction and a single mutation ID. A later completion waits for the previous receipt and feed.

For an existing task, `startTaskRepeat` targets the task and predicts the linked series. Keep the start request and its series identifier in the same format 9 command field. A completion targets the series and depends on that prediction until acknowledged. Require the physical task to match the schedule and template before offering completion. Advance its schedule in place, keeping its identity. Only nonfinal dates of linked series produce a separate history task.

[AccountTimeline](../../Sources/TaskovskySync/AccountCalendar.swift) calculates the date range and page step. [AccountMonthRow](../../Sources/TaskovskySync/AccountMonthRow.swift) assigns spans, calculates overflow and orders the dated entries for Agenda. Year and the grids reuse the same scheduled records and optional projections. The Mac stores the selected mode, day count and week count with the profile navigation file. Calendar detail has a transient selection separate from the task list. Resolve the key against the current visible range before opening. Reuse the personal detail editor, validation, draft and outbox for saves.

[AccountArrange](../../Sources/TaskovskySync/AccountArrange.swift) builds the unscheduled groups and records the source image, session and generation at drag start. [AccountArrangePointer](../../Sources/Taskovsky/AccountArrangePointer.swift) confines hit testing to the account calendar and clips targets to the viewport. The Mac rechecks membership on release. Persist the placement with the personal date command and clear it with the same removal command as the editor. Save only tray choices in profile navigation.

[AccountWallTime](../../Sources/TaskovskySync/AccountWallTime.swift) parses seconds since civil midnight without consulting the device time zone. The Mac [clock field](../../Sources/Taskovsky/AccountTimePanel.swift) stages text separately. Valid input modifies a copy of the selected date draft and returns focus to the invoking control. The date panel owns the save.

[AccountCalendarLists and AccountMiniCalendar](../../Sources/TaskovskySync/AccountMiniCalendar.swift) supply the list states and occupied dates. The mini grid uses a six-week account page with courses excluded. Each profile saves excluded project IDs and calendar pane visibility locally alongside the selected date. Month browsing stays in the view. List and calendar panes share the requested width and retain independent visibility settings.

The account marker remembers the server’s support for `weekStartAllDays` and `alternateCalendar` for offline use. The client checks capabilities again before changing each preference. Local navigation owns the optional week-number flag. [Calendar tables](../../scripts/generate-calendar-tables.py) use labels and encoded years from the pinned Git object and year boundaries from .NET 10. Only the Gregorian day crosses the schedule boundary.

[PersonalCalendarEvent](../../Sources/TaskovskySync/PersonalCalendarEvent.swift) owns the event ID, base image and session. A single event reuses the date and reminder draft with its own owner key. [The replica](../../Sources/TaskovskySync/PersonalSync.swift) rejects a changed base before enqueueing an event put. Receipt identities include the entity kind so a task and event with matching wire IDs and rules have separate alerts. The [Mac sheet](../../Sources/Taskovsky/AccountEventEditor.swift) holds wall components in a UTC AppKit field. Conversion to the saved time zone happens in shared code.

The calendar grid owns a move or resize through a page change. [AccountHoursViewport](../../Sources/Taskovsky/AccountHoursViewport.swift) addresses the vertical clip view within the horizontal scroller. The profile stores a bounded vertical offset. The date command takes device wall components for pointer edits, resolves them once and rehydrates the editor’s saved zone. The replica checks the expected image inside the transaction.

[Draft previews](../../Sources/Taskovsky/AccountCaptureDate.swift) use the selected civil date, interval and optional count or inclusive ending. The sheet owns the date and ending until Apply. The scheduled date pattern stores anchor zone and ISO week start. For daily and same-weekday intervals validate the full pattern and nominal cursor before projecting a head. Keep unsupported patterns intact. Update the cursor with the series and history in one transaction.

Project upcoming saved occurrences on [Calendar entries](../../Sources/TaskovskySync/AccountCalendar.swift) alone. Seek to the first overlapping end date, then stop after the last visible start date. A preview has no completion capability. The alert planner reads current planning records independently of Calendar visibility. Skip linked records whose physical schedule does not match the current series. The delivery remembers whether it came from a series to prevent a stale action after a link change.

[PersonalSmartLists](../../Sources/TaskovskySync/PersonalSmartLists.swift) projects the same personal planning records as the list hierarchy. Its flat rows share the tag and identity handling of personal history. The caller supplies the device clock and instant. [Mac navigation](../../Sources/Taskovsky/AccountNavigation.swift) keeps sidebar visibility and the selected route in the profile directory. Neither operation creates a viewSort. Day and zone changes rebuild the projection. A dirty editor stays on the current row until its text is saved or cancelled.

[PersonalSmartOrder](../../Sources/TaskovskySync/PersonalSmartOrder.swift) derives the viewSort key from the route and trailing slash with a null target. Recheck the version, original payload, generation and account before save. A manual move checks each source row, merges visible ranks into existing slots and leaves hidden IDs in place. [Sidebar preferences](../../Sources/Taskovsky/AccountSmartPreferences.swift) migrate the earlier per-profile visibility set and keep pins and shortcut order out of the outbox.

## One action, one local commit

1. Resolve the active profile, session counter, selected key and observed version. Validate role, capability, source revision, local state and dependencies. Recheck after any modal wait or actor suspension. Reject a stale drag or editor without dropping the draft.
2. Compute a complete change using the current effective record and field-level edit. Never reconstruct from only the visible controls. Persist effects, intents and any selected bytes in one transaction. A multi-record local action may require several server writes. Report per-item failure where no atomic server command exists.
3. Publish an immutable revision on the main actor **after commit**. Keep focus, scroll and caret by stable key. A disk failure rolls back both view and intent and keeps text recoverable. A canceled popup, preview, hover or drag has no durable domain effect.
4. Wake the worker. Never wait for HTTP to finish to accept an offline-capable action. Allow coalescing only for unfrozen edits that retain the original base and all dependencies. Undo before freeze may cancel a purely local chain. After freeze, enqueue a valid compensating change against its accepted version. Do not undo over someone else’s edit or resurrect a tombstone.
5. Rebuild affected search, counts, board, time projections, secondary windows and alarms from the same committed revision. Close editors for revoked scopes, withhold inaccessible content and quarantine unsendable local work under the original identity.
6. Invalidate the session counter before teardown. Cancel network tasks and delayed callbacks, drain a rotation that must reach Keychain, remove notifications, clear transient state, close windows and invalidate drag payloads. A late response, old URL title or widget click cannot cross profiles.

Audit **every** mutation path including new-item defaults, link recognition, staged rich text, keyboard and context commands, metadata, drag, batch, window close, reminder action and template expansion. Test with an injected write failure before commit, after commit before publish, after freeze before send and after the server commit before local apply.

## Local data protection

Open fresh signed-in profiles without seeding a local workspace. Preserve existing `workspace.json`, `settings.json`, unknown fields and recovery files byte-for-byte during account setup. Existing local work can still open under its own adapter. Failed sign-in, canceled setup, explicit sign-out or switching servers cannot select a different account’s last document. Keep isolated launch and QA fixtures on isolated paths. Test a nonempty legacy workspace, incompatible file, unsupported rich spans and interrupted upgrade alongside a new signed-in profile. Confirm no legacy row, date, draft or preference appeared in server requests.
