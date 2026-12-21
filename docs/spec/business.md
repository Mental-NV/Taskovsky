# Tasks and Calendar

## Mac personal lists and Inbox

[AccountClient](../../Sources/TaskovskySync/AccountClient.swift) keys a profile by server origin and account ID. The server assigns the Inbox ID. The [personal store](../../Sources/TaskovskySync/PersonalSync.swift) commits an Inbox task and its queued write together. After a restart the same frozen write can be retried. Signing out removes the active selection and local credential while retaining that account’s cached records and queue. Opening a different account does not expose those records. Account setup does not import local files. On a changed server generation or a rejected write the store moves the original intended image, frozen request if present and available receipt evidence into [parked drafts](../../Sources/TaskovskySync/ParkedDraft.swift) for that profile. These records are excluded from automatic replay.

[Inbox priority](../../Sources/TaskovskySync/CaptureDraft.swift) comes from an accepted choice or the saved default. High, Medium, Low and None write 5, 3, 1 and 0. Choosing None overrides the default for this task alone. An accepted priority is removed from the stored title along with one following space. Typing or pasting the same words without accepting them keeps them literal. Replacing the token or breaking its whitespace boundary drops the choice. A title containing only the accepted priority cannot be saved.

[Task defaults](../../Sources/TaskovskySync/CaptureDefaults.swift) at v3 combine the capture settings and default priority. Saving compares both original preferences and checks the chosen personal list and tags before writing either change locally. A stale form must reopen. The menu bar draft starts in the saved list. The Inbox field and ⌘N use their current list. Clearing a date skips the default schedule and reminder for that item. Deselecting an inherited tag also affects that item alone.

Default days use today, tomorrow, two days or seven days from the local day of submission. With no default day a duration other than whole days implies today. Duration accepts 1 through 525600 minutes. Reset returns the destination to Inbox, turns off duration, clears the date, priority, tags and all-day reminder, selects the scheduled time for timed reminders and returns new tasks to the top. It keeps the overdue order and recognition setting. Insertion order and the date mode setting depend on the server’s capabilities.

[Inbox dates](../../Sources/TaskovskySync/CaptureMoment.swift) resolve against the device’s civil day when the suggestions appear. An accepted date and a priority can coexist. Each new choice replaces the earlier token of its own kind. Undo restores the literal text and keeps the selected day while the draft is nonblank. Clearing the picker removes an accepted date and leaves any restored literal text alone. The next task inherits its configured date again. Free-form date recognition is unavailable in this field.

With no default duration, a chosen date saves an all-day start and no due date. Whole-day durations include the last day. Other durations use the next local hour and an elapsed duration, except at 23 on a different day when the chosen day keeps hour 23. The account’s corresponding reminder offset applies. All-day reminder offsets account for local clock changes between midnight and the chosen wall time.

[Inbox references](../../Sources/TaskovskySync/CaptureReference.swift) use personal list and tag IDs. A list choice replaces an earlier one. Tags accumulate without duplicates, including live defaults. The selected list must still be active and explicit tags must exist at save time. A note-only list clears priority and due. Creating a tag commits it independently of the task. Canceling the title leaves that tag in place. Copy link uses the account origin. Pasting a matching v3 task address into the title resolves its label from the cached task or a supplied caption without contacting the destination.

[Connection settings](../../Sources/TaskovskySync/ConnectionSettings.swift) apply to one server origin in this installation. A new origin starts without a proxy. An existing profile without a mode starts with system settings. HTTP on loopback ignores system proxies and accepts only a local manual proxy. The Mac stores manual fields in Keychain, including inactive fields when switching modes. Signing out leaves that connection available for the next login at the same origin. A failed manual connection does not fall back to direct access.

[Mac capture windows](../../Sources/Taskovsky/AccountComposer.swift) keep separate in-memory drafts per signed-in session. New Task uses the selected active personal list. Calendar, search and Quick Add from the menu use the personal default destination. Opening New Task for a different list replaces the earlier list draft. Hiding a window keeps its text until Cancel, close, successful local save, leaving the account or quitting. Submitted tasks use the same local transaction and outbox as Inbox capture. Only an accepted local save clears the draft during submission.

[Personal lists](../../Sources/TaskovskySync/PersonalLists.swift) show open, active items including notes. The Inbox precedes pinned lists, loose lists, grouped lists and archives. A task whose parent is outside the visible set appears at the top level. Folding a branch changes only this Mac’s view. [Navigation](../../Sources/Taskovsky/AccountNavigation.swift) stores the personal list, task, neighbors, folds, first visible row and panel sizes under the profile. A changed server generation discards the saved view. If the selected task disappears, the Mac tries its next or previous neighbor and then the nearest surviving position. A removed list returns to Inbox.

[Personal boards](../../Sources/TaskovskySync/PersonalBoard.swift) use one column per saved section on active v3 boards. With no sections the board has one Unassigned column. Otherwise cards without a matching section display in the first column and keep their original section field. Open subtasks appear as individual cards. Column order uses the section rank and card order uses the card rank. Ties use the record ID.

Adding a card uses the selected section unless an accepted list token changes the destination. The Mac rechecks the list and section at save time. With placement support, the top or bottom preference applies to card order in the displayed column and sibling order among roots in the stored section. Active completed items still participate in ranking. Without placement support a column capture sets only the card rank at the top. If a rank reaches its limit, the Mac queues the necessary rank changes with the new task in one local transaction. It refuses to renumber linked series heads.

[New personal lists](../../Sources/TaskovskySync/PersonalListDraft.swift) require v3. A list can hold tasks, notes or both. Note lists allow List and Kanban. Other types also allow Timeline. The visible name combines the chosen icon and trimmed text. It cannot start with a plain or full-width number sign. Reserved punctuation is invalid in the text. An icon uses part of the 64 UTF-16 unit input allowance. Choosing one after typing preserves the existing text. With text, the service receives the icon and name separately. An icon alone becomes the name with an empty icon field. The same folder cannot contain a matching visible name including its icon. This comparison is case-sensitive and includes archived lists. Inbox is exempt. Creating a list queues a single project record with its folder ID, type, layout, color, Smart List choice and a new order before existing non-archived lists and folders. The Mac rechecks names and the folder against pending and confirmed records before writing.

[A new folder](../../Sources/TaskovskySync/PersonalFolderDraft.swift) requires nonblank text of up to 64 UTF-16 units. Its optional icon is outside this limit. The stored name is the icon followed by the entered text, with whitespace trimmed from the ends of the combined string. Names may repeat. The folder has its own ID and save operation. Cancelling the list leaves the saved folder intact. Saving the list references that folder by ID even when both were created offline.

[List and folder order](../../Sources/TaskovskySync/PersonalListMove.swift) is personal to the current account. A move from the folder menu changes membership while keeping the existing order value. Dropping on a folder puts the list after its peers. Dropping beside another list adopts its folder and inserts above or below that list. Pinned and unpinned lists have separate positions. Inbox and archived lists cannot be moved or used as targets. When adjacent order values leave no gap, the store renumbers that section. Moving a list keeps the list ID and every task relationship.

Removing a personal folder sends one delete. Its lists become ungrouped at their existing ranks. Tasks stay in their lists. Only the sort settings for that folder are retired. If more than 63 records would change alongside the folder, move some lists first. The Mac shows the expected result offline. After confirmation, any later edits to those lists use their own confirmed versions. A conflict can restore the folder and park dependent edits for inspection.

[Duplicating a personal list](../../Sources/TaskovskySync/PersonalListCopy.swift) inserts the copy beside the original. It keeps list settings and sections. Choose open items only, all active items with their existing status, or all active items with status reset. An open child of an omitted parent moves to its nearest copied ancestor. Reset clears checklist marks and resets progress on previously closed tasks. Open tasks keep their progress. Snoozes, Trash, comments and comment files stay behind. The copy has independent IDs for its tasks, sections, checklists, reminders, active repeats and direct files. The project view follows the copied task IDs.

[Pinning a list](../../Sources/TaskovskySync/PersonalListChange.swift) leaves its folder and rank intact. Unpinning returns it to that position. The personal capture default can be Inbox or an active list that permits tasks. Changing it preserves the other capture preferences. An unavailable personal destination falls back to Inbox. A shared default requires membership verification. The existing inline Inbox field still adds to Inbox.

Archiving the current default requires choosing a replacement first. Choosing a replacement only updates the default. Archiving keeps every task in its list and clears snoozes from reminders on those tasks. More than 63 affected tasks prevents the change. Search and Week exclude archived lists. Opening the archived list still shows its open rows. Unarchiving makes eligible tasks editable again and leaves cleared snoozes off.

**Editing and deleting personal lists.** Editing requires the original list to match the latest local image. Inbox permits color changes only in the Mac editor. The other personal lists support the creation fields, a signed whole number for list order, pinning and archiving. Changing type leaves existing tasks and notes intact. An unchanged name keeps its original Unicode spelling and icon placement.

The [deletion check](../../Sources/TaskovskySync/PersonalListChange.swift) includes all tasks, even in History or Trash, as well as series and sections. The current default requires a separate replacement action. The Mac repeats the checks at confirmation and inside the local transaction. Deleting an empty list queues one deletion and locally hides its saved sort settings. The server removes those settings as part of the same change.

A personal title must contain a non-whitespace character and fit within 1,024 Unicode scalars. At v3 a [personal text edit](../../Sources/TaskovskySync/PersonalTaskText.swift) can also replace the description. Both controls share an original image. Saving writes the changed text together and preserves other fields. A description may contain up to 32,768 Unicode scalars and the entire encoded task must fit in 65,536 bytes. Exceeding either limit prevents both changes. Source comparisons distinguish precomposed characters from decomposed text. Titles can still be changed when the description is protected. Consecutive offline edits stay in order until the server acknowledges each preceding change and the local feed catches up. If a different payload supersedes the open task, the store can park the proposed edit with both images for inspection. Tasks linked to a series require a separate scope decision and cannot use this editor.

[Personal task completion](../../Sources/TaskovskySync/PersonalTaskCompletion.swift) at v3 saves the selected text first. An invalid edit blocks the status change. Completing an active task sets its UTC completion time and removes snoozes from its reminders. Reopening clears the timestamp. Undo restores the image immediately before the status change, including the saved text and any previous snoozes. A changed image or a new account generation prevents Undo. The command excludes notes, archived lists and linked series.

[Account Week](../../Sources/TaskovskySync/AccountCalendar.swift) reads open personal tasks from active lists, including subtasks and the current linked recurrence head, and individual non-repeating events. The account week start defaults to Sunday. An instant uses the device offset at that instant. Floating times retain their wall values and all-day dates remain civil dates. A due-only record uses its due value for placement. A timed range ending at a later midnight excludes that last day. An all-day range includes its end date.

[Personal keyword search](../../Sources/TaskovskySync/AccountSearch.swift) at v3 includes active tasks and notes in non-archived lists, including completed and abandoned items. It indexes titles, Markdown source, checklist titles, comment text and attachment names. A query can match a contiguous phrase or its space-separated terms in any order. Each term consumes a distinct occurrence. Open results come first. Within each status group, contiguous matches precede separate terms. The Mac stores the current query, selected result and up to eight recent quick searches with the local profile view.

## Local records and capture

A [workspace](../../Sources/TaskovskyDomain/Models.swift) contains tasks and notes, lists, folders, tags, saved filters, templates and records of changes to child tasks. Each task or note has a stable ID. An item without a list belongs to Inbox.

[Capture](../../Sources/TaskovskyDomain/TaskCreation.swift) combines the current destination with defaults for the list, date, tags and reminders. It can recognize dates and hashtags in the title. [Templates](../../Sources/TaskovskyDomain/TaskTemplateChange.swift) can supply formatted text, checklist steps, priority, tags, duration and repeat settings.

| Item | How it behaves |
| --- | --- |
| Linked subtask | A separate record with a parent ID, its own detail, status and schedule. The hierarchy rejects cycles. |
| Embedded checklist step | Belongs to the record. Checked steps determine progress as a whole percentage rounded down. |
| Checkbox in a description | Paragraph formatting. Checking it leaves task progress unchanged. |

An active task without checklist steps can have manual progress. Reaching 100% does not complete the task. Converting between task and note keeps the ID and clears Completed and Won’t Do. Duplicating creates new records.

## Lifecycle

[TaskLifecycle](../../Sources/TaskovskyDomain/TaskLifecycle.swift) handles status changes, moves, duplication and deletion.

- Completing a parent can complete open descendants. Reopening reverses only the child completions still attributable to that action. Previously completed children stay completed.
- Completing a repeating task can create the next occurrence as a new record. Undo removes a successor only if it still matches the creation snapshot. An edit or a reload can therefore leave the successor in place.
- Trash records which descendants moved with the parent. Restore respects later changes. Permanently deleting one trashed record detaches its surviving direct children.
- Archived lists restrict edits. Moving a record out to Inbox or an active list is allowed. Changing lists clears the previous section assignment.

## Organization and views

[Smart views](../../Sources/TaskovskyDomain/TaskDestination.swift) use the task’s time zone when available. Today includes overdue items. The seven-day view also includes overdue items. Both hide archived lists and lists excluded from smart views. [Exclusion alone](../../Sources/TaskovskyDomain/Organization.swift) keeps reminders eligible. Browsing a parent tag includes descendant tags.

[Search and filters](../../Sources/TaskovskyDomain/Settings.swift) match text in titles, descriptions and embedded checklist steps. Saved filters support simple criteria and nested AND, OR and NOT expressions. [Summary](../../Sources/TaskovskyDomain/SummaryReport.swift) generates editable report text that can be saved as an Inbox note.

The [status board](../../Sources/TaskovskyDomain/BoardProjection.swift) groups items into Open, Completed and Won’t Do. Notes stay in Open. Hiding completed rows in List view does not hide completed cards on this board. [Timeline](../../Sources/TaskovskyDomain/TaskTimeline.swift) shows schedules for active lists, folders and saved filters.

## Scheduling

- A task can be undated, all-day or timed. For a [duration](../../Sources/TaskovskyDomain/ScheduleDraft.swift), the end is the due date. Removing the duration keeps that date. All-day ranges include the first and last day.
- [Repeat rules](../../Sources/TaskovskyDomain/CustomRecurrence.swift) can use the due date, completion date or specific dates. A series can run indefinitely or stop by date or count. For monthly and yearly rules with weekend adjustments, the nominal date preserves the original cadence.
- [Reminders](../../Sources/TaskovskyDomain/TaskScheduleEdit.swift) can follow defaults or use explicit times. A timed duration can also have an end reminder. The app stores reminder dates and has [planning logic](../../Sources/TaskovskyDomain/LocalReminderPlan.swift). Neither app connects that logic to system notification delivery.

## Calendar

[Calendar](../../Sources/TaskovskyDomain/TaskCalendarProjection.swift) reads the same records as Tasks. It filters by source and tags, can include checklist steps and completed items, and calculates repeat previews without creating records. A preview based on completion assumes completion at the scheduled time.

Arrange places existing tasks on the schedule. [Scheduling operations](../../Sources/TaskovskyDomain/CalendarScheduling.swift) move, resize or remove dates. Eligible repeating tasks support series changes or a change to the current occurrence. Restoring reverses an occurrence override. Skipping advances to the next valid occurrence. Calendar Undo checks that the affected schedule still matches the saved change.
