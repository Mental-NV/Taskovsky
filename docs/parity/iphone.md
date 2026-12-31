# iPhone compatibility boundary

The [TickTick comparison](ticktick-qa.md) applies to Mac only. I01–I12 retain the existing iPhone UI and TaskovskyNet feature contract. Keep TickTick outside all shared service and cross-client tests.

[Plan](README.md) · [Shared architecture](architecture.md) · [Wire protocol](sync-protocol.md) · [Data rules](data.md)

Mac is the first delivery target. Compile iPhone throughout shared changes, then complete account integration and existing-screen qualification. The mobile reference is the current [TaskovskyMobile target](../../Sources/TaskovskyMobile). Preserve its Tasks, Calendar and Search navigation, drawer, phone-sized sheets, swipe actions, field editor and recovery prompts. No new feature tabs or desktop layout port.

## Allowed changes

- Add the minimum server, register, sign-in, session and sign-out controls needed to join the same account. Use the existing settings and loading/error surfaces for sync state, retry, reauthentication and update-required. Use the same negotiation rules, including confirmation before upgrading an existing account. Keep offline local files separate.
- Bind every existing write path to the shared command interface. Read all 19 personal kinds and shared details. Present authorized tasks in existing compatible projections only. Do not expose a desktop tool simply because its data is present.
- Show existing editable fields when the adapter can round-trip the full result. For example, editing a title must retain Markdown, focus estimate, dates, checks, tags, attachment ownership and linked series. If a specific change would erase unsupported data or requires an unavailable scope decision, keep that action read-only and explain the constraint in the existing error surface. A missing desktop editor cannot disable otherwise safe phone edits.
- No new Focus, Habit, Countdown collection, course editor, team management, Matrix, print, widget, sticky, activity, attachment browser or new notification UI. Keep current task due-countdown display and reminder editing. Keep other settings, permissions, view state and notification receipts device-local where required.

## Existing route acceptance

These are compatibility checks, separate from the 173 desktop workflows. Mark `x` only after the real iPhone target and a second client agree on the outcome. Link the [candidate record](evidence.md) and test evidence in the last column. Use `·`, `~`, `f` and `!` as in the [Mac tracker](tracker.md).

| Check | Existing surface and source | Required result | State | Evidence or next action |
| --- | --- | --- | :-: | --- |
| I01 | [App entry](../../Sources/TaskovskyMobile/TaskovskyMobileApp.swift) and [model](../../Sources/TaskovskyMobile/PhoneWorkspaceModel.swift) | First install, cancel, register, sign in to an existing v3 account, boot offline, resume, switch origin, switch user, reauthenticate and sign out. No sample records or draft leakage. | · | — |
| I02 | [Drawer settings](../../Sources/TaskovskyMobile/PhoneSmartListSettings.swift) and [preferences](../../Sources/TaskovskyMobile/PhoneLocalSettings.swift) | Reconcile actual Inbox, smart-list IDs and counts. Change account default priority and supported capture preferences. Preserve Mac-only choices and phone-specific ordering. | · | — |
| I03 | [Capture](../../Sources/TaskovskyMobile/PhoneCaptureSheet.swift) and [templates](../../Sources/TaskovskyMobile/PhoneTemplates.swift) | Capture task and note, apply template, interrupt and resume without submission. Save once offline. On Mac and Windows inspect destination, nested IDs, dates, tags, description and single replay. | · | — |
| I04 | [Task sheet](../../Sources/TaskovskyMobile/PhoneTaskSheet.swift), [metadata](../../Sources/TaskovskyMobile/PhoneTaskMetadataSheet.swift) and [hierarchy](../../Sources/TaskovskyMobile/PhoneTaskHierarchy.swift) | Exercise existing swipe, action menu, lifecycle, copy, move, priority, progress, linked child, checklist, batch and Undo routes. Reopen on desktop with correct identifiers, parent, order and eligibility. | · | — |
| I05 | [Field editor](../../Sources/TaskovskyMobile/PhoneFieldEditor.swift) and [rich editor](../../Sources/TaskovskyMobile/PhoneRichFieldEditor.swift) | Edit a visible span inside a Windows note with Unicode and unsupported formatting. Verify unchanged source outside that range, explicit save, cancel, stale edit protection and bounded draft recovery. | · | — |
| I06 | [Lists](../../Sources/TaskovskyMobile/PhoneListOrganization.swift), [tags](../../Sources/TaskovskyMobile/PhoneTagManagement.swift) and [management](../../Sources/TaskovskyMobile/PhoneUnifiedManagement.swift) | Rename, reorder and organize through existing controls. Check parent, color, list type, layout, archive and preserved unseen fields. Never remap an ID from its display name. | · | — |
| I07 | [Board and sections](../../Sources/TaskovskyMobile/PhoneTaskBoard.swift) and existing Timeline route | Reuse existing list modes, sort, section and drag controls. A Mac column and rank must survive a phone title edit. A phone move updates the correct column or group without converting status lanes into project columns. | · | — |
| I08 | [Search](../../Sources/TaskovskyMobile/PhoneSearchView.swift), [filters](../../Sources/TaskovskyMobile/PhoneSavedFilters.swift) and [summary](../../Sources/TaskovskyMobile/PhoneSummaryView.swift) | Match authorized results, nested filters, order and report-to-note output. Preserve unsupported clauses and named scopes. Revoke membership and recheck results, counts and links. | · | — |
| I09 | [Schedule sheet](../../Sources/TaskovskyMobile/PhoneScheduleSheet.swift) | Change supported start, due, duration, recurrence and reminders. Test gap, overlap, floating and all-day dates. Existing occurrence actions use the same server commands and preserve desktop history. | · | — |
| I10 | [Calendar](../../Sources/TaskovskyMobile/MobileCalendarPreview.swift), [Arrange](../../Sources/TaskovskyMobile/PhoneCalendarArrange.swift) and [preferences](../../Sources/TaskovskyMobile/PhoneCalendarPreferences.swift) | Traverse current modes, sources, colors and zones. Place, move, clear and undo on existing routes. Preserve unseen event, course and overlay payloads. A canceled gesture queues nothing. | · | — |
| I11 | Lifecycle, navigation and recovery | Background during capture, editor save, upload and receipt apply. Terminate and relaunch offline, restore unsent work and reconnect. Verify other-account isolation, conflict drafts and no double apply. | · | — |
| I12 | Three-client round trip | Windows seeds every kind and a shared list. Phone edits a supported task offline. Mac sees it and changes schedule. Windows confirms. Compare unaffected payloads and bytes, then test same-base collision, revocation and fresh-profile recovery. | · | — |

## Session and lifecycle

Keep the last confirmed profile and outbox readable offline after successful bootstrap. On background flush existing drafts and complete or roll back the active SQLite transaction. Never rely on indefinite background execution. Resume the serialized worker on foreground with an identity check. A draft is unsent until the existing Save action. Reopening a draft never creates a second task.

Use existing QA isolation and a fresh UUID per scenario. Run [MobileContracts](../../Tests/MobileContracts) and [MobileNavigation](../../Tests/MobileNavigation) plus shared engine tests. Verify one compact and one large iPhone simulator in portrait, keyboard up and down, rotation where supported, sheet dismissal, swipe versus scroll, focused fields, long localized names and background termination. Assert the inventory of primary tabs has not changed. Simulator compilation alone earns no mobile checks.
