# Taskovsky source map

[Business rules](spec/business.md) cover what happens to the data. [Platform behavior](spec/ui-ux.md) covers the controls and their limitations. [Testing](spec/ci-cd.md) explains how to use disposable data.

## Modules

The [Swift package](../Package.swift) builds the Mac app and shared libraries. The [iPhone project](../TaskovskyMobile.xcodeproj/project.pbxproj) links the shared libraries directly.

| Module | Responsibility |
| --- | --- |
| [TaskovskyDomain](../Sources/TaskovskyDomain) | Records, capture, task hierarchy, lifecycle, filters, rich text, recurrence and Calendar calculations. |
| [TaskovskyWorkspace](../Sources/TaskovskyWorkspace) | File snapshots, revision checks, focused changes to JSON, drafts and recovery. |
| [TaskovskySync](../Sources/TaskovskySync) | Personal account sessions, versioned wire records, SQLite staging, queued Inbox writes and read-only search in joined lists. The iPhone links this library and still uses its local workspace. |
| [TaskovskyClipboard](../Sources/TaskovskyClipboard) | Translates formatted clipboard content into the shared rich text model. |
| [TaskovskyCore](../Sources/TaskovskyCore) | Mac store, migration, layout, rendering and system services. Depends on Domain, Workspace and Sync. |
| [Taskovsky](../Sources/Taskovsky) | Mac SwiftUI and AppKit views, windows, commands and editors. |
| [TaskovskyMobile](../Sources/TaskovskyMobile) | iPhone SwiftUI and UIKit views, navigation, editors and workspace state. |

## Where data lives

**Mac accounts.** [MacAccount](../Sources/Taskovsky/MacAccount.swift) opens a saved account or offers sign-in on first launch. The [account client](../Sources/TaskovskySync/AccountClient.swift) stores a device ID per server, a refresh token in Keychain, and each account’s records and queued edits under its own Application Support profile. The account view supports Inbox capture with [date, priority, list and tag suggestions](../Sources/Taskovsky/AccountCaptureField.swift), [personal list navigation](../Sources/Taskovsky/AccountListViews.swift), [nested personal tags](../Sources/TaskovskySync/PersonalTag.swift), [tag merge and deletion](../Sources/TaskovskySync/PersonalTagMerge.swift), [task and batch tag selection](../Sources/TaskovskySync/PersonalTaskTags.swift), [dated smart lists and Assigned to Me](../Sources/TaskovskySync/PersonalSmartLists.swift) with [local pins, Inbox replacement and visibility](../Sources/Taskovsky/AccountSmartPreferences.swift) and [separate saved orders for personal lists and smart views](../Sources/TaskovskySync/PersonalViewOrderDraft.swift) and personal task edits including [dates, times and durations](../Sources/Taskovsky/AccountTaskDate.swift) with [separate start and end times](../Sources/Taskovsky/AccountTimePanel.swift), [time zone changes](../Sources/Taskovsky/AccountTaskZone.swift) and [individual reminder rules](../Sources/Taskovsky/AccountTaskReminder.swift). [Personal task alerts](../Sources/Taskovsky/AccountTaskAlarms.swift) run while the app is open. [Quick Add](../Sources/Taskovsky/AccountRepeat.swift) can start daily and weekly personal series. The [date sheet](../Sources/Taskovsky/AccountCaptureDate.swift) previews subsequent days and offers count and date endings. The date picker can also start a series on an existing open personal task. Completing the current date advances the series offline. Calendar offers seven views. In v3 accounts, Arrange schedules an unscheduled task or clears its date. Drag an editable task to move or resize it in Calendar. Create a single event with Command-N in Calendar, set a reminder and drag the event to reschedule it. Account Settings offers the first weekday, week numbers and a second calendar. Browse months or hide personal lists from the Calendar sidebar. Select an existing task in a timeline, Month, Multi-week or Agenda to open its detail. The Calendar filter can show future dates without creating tasks. Protected Markdown stays read-only. Joined list results open in read-only search detail.

**Mac local workspace.** [TaskStore](../Sources/TaskovskyCore/TaskStore.swift) normally keeps `workspace.json` and `settings.json` in `~/Library/Application Support/Taskovsky/`. A new standard workspace includes starter data. If the workspace cannot be decoded, the store blocks writes to protect the original file.

**iPhone.** [PhoneWorkspaceModel](../Sources/TaskovskyMobile/PhoneWorkspaceModel.swift) opens `Application Support/TaskovskyMobile/Local/` inside the app container. A new normal workspace starts empty. [WorkspaceFileRepository](../Sources/TaskovskyWorkspace/WorkspaceFileRepository.swift) checks the workspace and settings revision before committing edits. Incompatible data can block writes. Recoverable field edits and captures live separately from committed records.

**Descriptions.** The plain body carries the text. [RichBody](../Sources/TaskovskyDomain/RichText.swift) pairs matching text with formatting ranges. [Edits](../Sources/TaskovskyDomain/RichBodyEdit.swift) use UTF-16 offsets in the result of the preceding operation. Preserve both representations together. An editor that cannot represent the saved content must leave it intact.

## Change specifications

[Mac and iPhone parity](parity/README.md) takes its full feature set and behavior from pinned TaskovskyNet. Use [locally installed TickTick](parity/ticktick-qa.md) for Mac UI and UX. Omit Premium cues and TickTick-only features. The [`/goal` prompt and milestone checks](parity/roadmap.md#autonomous-goal) guide implementation. The baseline above describes the current apps.
