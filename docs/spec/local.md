# Local workspaces

[Apple behavior](README.md) · [Mac accounts](accounts.md) · [iPhone](iphone.md)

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

See the [local recurrence engine](../ticktick-spec/scheduling.md) for custom patterns.

- A task can be undated, all-day or timed. For a [duration](../../Sources/TaskovskyDomain/ScheduleDraft.swift), the end is the due date. Removing the duration keeps that date. All-day ranges include the first and last day.
- [Repeat rules](../../Sources/TaskovskyDomain/CustomRecurrence.swift) can use the due date, completion date or specific dates. A series can run indefinitely or stop by date or count. For monthly and yearly rules with weekend adjustments, the nominal date preserves the original cadence.
- [Reminders](../../Sources/TaskovskyDomain/TaskScheduleEdit.swift) can follow defaults or use explicit times. A timed duration can also have an end reminder. The app stores reminder dates and has [planning logic](../../Sources/TaskovskyDomain/LocalReminderPlan.swift). The local document and iPhone planners remain separate from Mac account delivery.

## Calendar

[Calendar](../../Sources/TaskovskyDomain/TaskCalendarProjection.swift) reads the same records as Tasks. It filters by source and tags, can include checklist steps and completed items, and calculates repeat previews without creating records. A preview based on completion assumes completion at the scheduled time.

Arrange places existing tasks on the schedule. [Scheduling operations](../../Sources/TaskovskyDomain/CalendarScheduling.swift) move, resize or remove dates. Eligible repeating tasks support series changes or a change to the current occurrence. Restoring reverses an occurrence override. Skipping advances to the next valid occurrence. Calendar Undo checks that the affected schedule still matches the saved change.

## Mac local workspace

- [Tasks](../../Sources/Taskovsky/App.swift) combines sidebar navigation, a list, board or timeline, and task detail. The detail pane can move into a drawer or open in its own window. [Quick Entry](../../Sources/Taskovsky/QuickEntry.swift) captures tasks and notes. When URL parsing is enabled, a URL used as a title can trigger a [web request](../../Sources/TaskovskyCore/URLTitle.swift) to fetch the page title.
- [Task detail](../../Sources/Taskovsky/TaskDetail.swift) edits the title, description, checklist, linked children and metadata. The [rich editor](../../Sources/Taskovsky/RichBodyEditor.swift) supports inline and paragraph formatting. The [schedule editor](../../Sources/Taskovsky/ScheduleEditor.swift) stages changes. Canceling a nested custom repeat leaves the outer choice intact.
- [Search](../../Sources/Taskovsky/SearchView.swift) offers quick results, recent queries and full search with filters. [Summary](../../Sources/Taskovsky/SummaryView.swift) supports report presets, editing and saving a note.
- [Calendar](../../Sources/Taskovsky/TaskCalendarWorkspace.swift) opens on its own or beside Tasks. Arrange supports placing existing tasks. Calendar cards can be moved or resized where the schedule permits it.

### Known Mac limitations

- A failed save in Calendar’s existing-task editor can dismiss the draft without applying the change or providing Undo. New Calendar task creation has a separate failure path that retains the draft.
- In a compact window, Escape has sometimes left Add List open while the name field had focus. Use Cancel to dismiss the form.
