# Account records and projections

[Technical index](README.md) · [Plan](../README.md) · [Transport and queues](sync-protocol.md) · [Swift integration](architecture.md)

## Wire catalog

Resolve the fenced JSON in [api-v1.md](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/api-v1.md) and layer [workspace-contract.json](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/workspace-contract.json) and [windows-parity-contract.json](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/windows-parity-contract.json) in order. A later field overrides its earlier definition while retaining siblings. Keep separate encoders for each effective contract. Cross-field rules live in [Payloads.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs) and [Sync.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Sync.cs). Verify a complete example and a negative edge for each of these 19 personal kinds against the running service.

**Since** is the first schema with that kind. Columns describe the full v3 payload. Required nullable fields must appear. Optional fields can be conditionally required for existing data. Shared list snapshots, invitations, activity and file bytes have separate routes.

| Kind | Since | Required v3 fields | Optional v3 extensions |
| --- | ---: | --- | --- |
| `project` | 1 | name, isInbox, color, sortOrder, archived, groupId, listType, layout, emoji, showInSmartLists, pinned | — |
| `task` | 1 | projectId, title, content, priority, status, lifecycle, sortOrder, schedule, completedAt, checklist, reminders, columnId, parentId, cardOrder, siblingOrder, tagIds, itemType, pinned, progress | focusEstimate, checklistMode |
| `listGroup` | 2 | name, sortOrder | — |
| `column` | 2 | name, sortOrder, projectId | — |
| `tag` | 2 | name, sortOrder | parentTagId, color |
| `savedFilter` | 2 | name, sortOrder, match, conditions | editorMode |
| `viewSort` | 2 | view, targetId, orderBy, direction, groupBy, manualOrder | — |
| `preference` | 2 | key, value | — |
| `taskTemplate` | 2 | name, sortOrder, title, content, priority, checklist, schedule, reminders | details |
| `series` | 3 | projectId, template, originStart, mode, timeZone, span, frequency, interval, count, nextIndex, finished | linkedTaskId, pattern, excludedIndexes, anchorIndex, endBeforeIndex, cursorStart |
| `event` | 2 | title, sortOrder, schedule, reminders | details |
| `comment` | 2 | sortOrder, taskId, body, createdAt, editedAt | attachmentOnly |
| `attachment` | 3 | taskId, commentId, fileName, sha256, byteLength, previewSize, sortOrder | ownerKind |
| `matrixSettings` | 3 | showCompleted, quadrants | — |
| `habit` | 2 | name, sortOrder, goal, timeZone, weekdays | details |
| `checkIn` | 2 | habitId, date, value, goal | details |
| `countdown` | 2 | name, sortOrder, mode, target, timeZone | details |
| `timer` | 2 | name, sortOrder, mode, durationSeconds, taskId, phase, runId, startedAt, changedAt, elapsedSeconds | habitId, focusStage, abandoned, preset |
| `focusRecord` | 2 | title, taskId, origin, timerId, startedAt, endedAt, elapsedSeconds | habitId, focusType, note, linkedTimer |
## Swift representation

- Use case-sensitive ASCII entity IDs matching `[A-Za-z0-9_-]{1,128}`. Generate lowercase UUIDs for new ordinary records, reserve `occ_` for occurrence IDs and accept opaque inbound IDs. Use a typed key of profile, scope, kind and original ID. If a Swift view still requires UUID, persist a reversible one-to-one local mapping, including child IDs. Never round-trip using a newly generated UUID or a lowercased incoming key.
- Parse version, sequence, rank and other decimal-string fields as exact integers. Preserve canonical base-10 spelling without leading zeros or negative zero. Versions are positive, sequences nonnegative and order keys signed Int64. Compare numerically with ordinal ID ties. Count string constraints as Unicode scalars except where Core explicitly checks UTF-16 lengths. Validate original and re-encoded JSON with non-ASCII, combining marks and literal CRLF.
- Own a validated raw payload and a typed projection. Apply only edited fields to the latest valid base and write the complete payload. Keep absent, explicit null and false distinct. Preserve optional fields outside the active form. If a shape is unknown to the engine, stop apply and protect the last readable state. If a known value has no editor on one platform, display the supported subset without replacing hidden data.
- In v2 migration seed null group, parent and column, empty tags and card/sibling ranks from sortOrder. V3 seeds mixed Inbox, ordinary task lists, list layout, visible in smart lists, empty emoji, unpinned, task item type and zero progress. Rely on the post-upgrade snapshot, never synthesize replacement writes for those values.

## Task, list and writing semantics

| Concern | Required behavior |
| --- | --- |
| Destination | Map local nil Inbox to the authenticated inboxId. Keep exactly one active server Inbox. V3 permits its color and supported layout changes. Other identity fields remain protected. Projects have task, note or mixed type. Archived sources allow eligible move-out and Trash, with capture into an active destination only. |
| Fields | Title 1–1,024 scalars including a character other than ASCII space, tab, CR or LF, content up to 32,768. Map none, low, medium and high to 0, 1, 3 and 5 explicitly. Swift display rank uses another ordering. Progress 0–100 is independent of completion. Project color is null or uppercase `#RRGGBB`. |
| Lifecycle | Create active/open. Completed requires a whole-second UTC completedAt. Open and abandoned require null. Trash is lifecycle, separate from status. Restore to an active destination. Purge only a trashed task or empty non-Inbox project. Apply the service’s side effects to comments, files, links and descendants. No local tombstone reuse. |
| Hierarchy | Keep parent and children in one project with a maximum of five levels. Reject cycles and illegal parents. Cross-list parent selection moves eligible branches. Flatten excess depth only after the explicit Windows confirmation. Keep pinned boundaries, section membership and sort, card and sibling ranks distinct. |
| Checklist | Up to 200 unique IDs with title, completed, sortOrder and optional schedule. Preserve order ties by ordinal ID. Empty checklist mode requires the optional true flag. A timed unchecked entry can have its own alarm. Never use paragraph checkmarks for progress. |
| Note conversion | Follow `TaskTemplates.SetItemType`. Remove checklistMode, zero priority and progress, reopen, clear completion, append ordered checklist titles to content with the Windows line separators and empty the array. Retain a start if present, remove due and invalid reminders. Converting back changes type without recreating lost steps. Keep ID and unrelated fields. |
| Markdown | Server content is a source string. Preserve line endings, links, embedded checks and literal punctuation. Windows uses `**` bold, `*` italic, `~` underline, `~~` strike, `::` highlight and backticks for code. Translate selection edits both ways. Guard unsupported spans and boundary edits. Test surrounding emoji, composed accents and undo by comparing the stored string. |
| Internal addresses | Match `Shell.TaskWindows.cs`. Format `<origin>/webapp/#p/<escaped-project>/tasks/<escaped-id>`, using `inbox` for Inbox. Resolve only in the current origin and authorized profile. Keep a moved task reachable by identity without trusting the old project component. |
| Organization | Two tag levels, no parent cycles. A parent’s view includes its children. Folder removal ungroups lists. Use scoped IDs for transfer, template expansion and duplication. Allocate new child, reminder, attachment and recurrence identities. Keep original records independent. |
| Search and filters | Search the same effective data as lists. Normal all with no conditions matches every eligible row. Preserve editorMode. Advanced supports AND, OR, NOT up to 32 nodes and six levels. Filter names with the editor contract use a 64-character case-sensitive uniqueness rule. Resolve removed references as unmatched. Apply rolling dates at civil-day boundaries. |
| Sorting | `viewSort` ID is lowercase SHA-256 of UTF-8 `view + "/" + (targetId or "")`. Manual ranks precede unranked entries. Null keys sort last. Ascending ordinal ID breaks ties. Reset to built-in order. Keep shared list and task keys intact. Recheck Assigned to Me membership and ownership on every refresh. |

## Special operations

All use the personal mutation envelope. Implement the exact command definitions and validators at the pin. A client predicts the visible effect locally but the confirmed images always come from the feed. The entity addressed by a command can differ from the records it produces.

| Operation | Kind and payload | Observable contract |
| --- | --- | --- |
| `startTaskRepeat` | task · seriesId, series | Link to an existing open task under its original ID. One active rule per physical task. |
| `completeOccurrence` | series · occurrenceKey, completedAt | Resolve once, record history and advance. For a linked final date close the original. |
| `skipOccurrence` | series · occurrenceKey, skippedAt | No completion. Advance current or exclude a future key. A final linked skip abandons the task. |
| `editOccurrence` | series · occurrenceKey, changedAt, scope, replacement, optional rule and successorId | `this` detaches, `future` truncates and splits under a supplied new ID, `all` revises unfinished occurrences. Omit rule to retain, send null to stop. |
| `copySeries` | series · sourceId, series | Independent copy with valid current cursor, split bounds and exclusions. |
| `restoreRepeatingTask` and `purgeTrashedSeries` | series · projectId for restore or empty object for purge | Restore the same head and index or remove the trashed rule and linked task with dependent cleanup. Preserve completed history. |
| `mergeTag` | tag · targetId | Retire the source and its view, rewrite memberships, nested filters and recurring templates, preserve target ordering and apply Windows child-tag rules. |
| `removeSection` | column · action, targetId, memberStamp | `move` to a section or Unassigned. `trashOpen` spares pinned and closed. `trashAll` spares pinned. `trashBoard` includes pinned and closed. Detach retained children from removed parents. |
| `moveSection` | column · projectId, view, memberStamp | Append same column ID in the destination. List leaves pinned and closed under Unassigned. Board moves active cards including pinned and completed. Detach cross-boundary parents. |
| `moveTaskBranchToChecklist` | destination task · roots, anchor, above, seed, sourceStamp | Same active project, at most 63 source members. Reject overlaps, cycles, repeating conflicts and overflow. Insert before or after the anchor, merge root tags and trash originals in one group. |

**Interoperability traps.** Match `client/Core/ListSections.cs` for stamps. Hash compact UTF-8 arrays sorted by ordinal kind and ID. Each entry carries kind, ID, itemType, status, lifecycle, pinned and parentId. Transfer includes columnId and linkedTaskId and covers affected descendants. Use series template fields. Preserve adjacent linked pairs when receiving large multi-group changes.

Port `client/Core/TaskChecklistTransfer.cs` with fixture vectors. Traverse roots in request order, children by numeric sibling order then ID. Hash the ordered pairs of ID and recursively ordinal-key-sorted full payload using the same JSON escaping as Core. New checklist IDs use the first 16 SHA-256 bytes of UTF-8 `seed/index` interpreted with .NET Guid byte order. Test Cyrillic, emoji, quotes and slashes. Recompute eligibility at drop. Never substitute Swift’s default dictionary order, escaping or UUID byte order.

## Civil time, series and alarms

- Undated means null schedule. Otherwise use `{mode,start,due,timeZone}` with one or both endpoints, due at or after start. `instant` is UTC with uppercase T and Z, whole seconds and IANA zone. `floating` is local date and time with seconds, no offset, null zone. `allDay` is an inclusive Gregorian date range with optional zone. Never persist an invented start or an exclusive display end.
- Preserve instants on display-zone changes. Resolve wall times in gaps by advancing by the gap and overlaps to the earlier instant. A New York gap at 2026-03-08 02:30 resolves to 07:30Z. Apply signed reminder offsets as elapsed minutes after resolution. Test leap days, local midnight, a 23-hour day and 25-hour day.
- Keep at most 16 reminders per task. Each has an ID, present start or due anchor and offsetMinutes from −525600 to 525600. The optional snooze carries occurrence and fireAt. Null fireAt skips that occurrence. Fingerprint with lowercase SHA-256 of mode, timeZone, start, due, anchor and decimal offset joined with LF, null as empty string. Prune obsolete snoozes in the parent edit.
- Plan against the effective profile after sync, edit, time or zone change and wake. Deduplicate by profile, scope, owner, reminder and resolved fire instant using stable OS identifiers. Persist local dismissal and fired receipts. Within 24 hours reconcile every missed eligible checklist entry and the latest ordinary alarm per task. Mark older ones handled. See [ReminderSchedule.cs, lines 166–169](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/ReminderSchedule.cs#L166-L169). Drop completed, trashed, archived, revoked and stale occurrences. Verify denied permission, locked content, offline reopen and duplicate callback handling.
- Port `RecurringSeries*.cs` and `CalendarRecurrence.cs`. Keep originStart, cursorStart, anchorIndex, nextIndex, endBeforeIndex, count, nominal wall span, rule and exclusions. Current generated head is a projection. History ID is `occ_` plus lowercase SHA-256 of the compact JSON array of account UUID, series ID and decimal occurrence key as strings. Verify byte-for-byte against Core. Competing completion and skip cannot both win. A linked head retains task identity, children, files and comments through intermediate advances.
- Scheduled and completion anchors, workdays, weekday ordinals, month ends, explicit dates, weekend adjustment and inclusive end all follow the pinned evaluator. Preserve unfinished-series boundaries. A completed preview is never submitted by a background render.
- Owned events store recurrence, segments, exceptions, archived indexes and optional course under details. Write the complete event by version. A null override removes only that occurrence. Preserve the event ID and index through moves. Keep course timetable, teaching weeks, instructor and room when editing a supported subset.

## Other projections

**Habits.** Use the lower hex SHA-256 of UTF-8 `habitId/YYYY-MM-DD` for a check-in. Preserve its first goal and unit. Integers use JSON numbers, fractions canonical decimal strings up to six places. Correct by replacement, clear to zero, keep skipped distinct. An interval 1–30 advances from start or most recent completed civil day. Partial or skipped entries keep the anchor. Archive suppresses edits and alarms. Delete tombstones check-ins and clears surviving Focus links.

**Focus.** Persist ready, running, paused and finished states with runId, start, change time and elapsed seconds. Only one active session across named presets and default. Finish a work run exactly once under its run ID. Breaks and abandonment do not create work history. On wake use the expired deadline, excluding pause time. Corrections keep mode and origin. Preserve linked history when deleting a preset. A task estimate of zero clears in its chosen unit.

**Countdowns.** Interpret date or instant in the stored zone. Preserve details including civil recurrence, ignoreYear, age, direction, day convention, type, icon, reminders, remarks, pin and archive. Use the same next occurrence for cards, smart lists, alarms and Calendar. Recompute moving holidays with the offline rules in `CountdownHoliday.cs`.

## Settings and capabilities

Use preference entity ID equal to key. Account keys at v3 are `theme`, `defaultPriority`, `weekStart`, `alternateCalendar`, `focusMinutes`, `captureDefaults`, `habitSections`, `timetableDisplay`, `summaryTemplates`, `focusOptions`, `desktopFeatures` and `templateDefaults`. Preserve the theme value without adding a theme editor. Keep layout per project and sort per view. Keep window geometry, navigation folds, local language and font, smart navigation visibility, board display size, timeline options, time display, local alarm state, proxy and shortcuts profile-local. Follow the actual write path for each remaining setting.

Read the following 21 capability strings from the v3 sharing overview. Never infer them from schema number alone. Cache for offline use. On older servers retain existing values and disable only unsupported commands. Keep already-saved optional details in later replacements.

| Flags | Guarded behavior |
| --- | --- |
| `capture`, `shareProject`, `multiInvite`, `joinLinks` | Shared capture, promotion, bulk invitations and links |
| `teamFilters`, `smartListRanks`, `filterEditor` | Team clauses, scoped ranks, Normal and Advanced editor shapes |
| `listPresentation`, `sectionActions`, `moveSections`, `checklistBranchMoves` | Inbox layout, section removal, section transfer and conversion |
| `typedTemplates`, `sharedTemplates` | Type, nested children, tag names and shared application |
| `weekStartAllDays`, `alternateCalendar` | Full weekday set and secondary date captions |
| `matrixFilters`, `matrixPresentation` | Custom quadrant scope and per-combination sorting |
| `habitIntervals`, `countdownHolidays` | Interval anchor and holiday rule |
| `capturePlacement`, `captureDateMode` | Default insertion and overdue ordering, initial date or duration tab |
