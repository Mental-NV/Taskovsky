# List display and sections

[Apple behavior](README.md) · [Tests](testing/README.md) · [VIEW1](../parity/groups/VIEW1.md) · [TASK2](../parity/groups/TASK2.md)

## Account rules

[List display preferences](../../Sources/Taskovsky/AccountListDisplay.swift) stay in the Mac profile. The sidebar counts open tasks and notes in personal lists and dated views. In Tasks Only mode, exclude notes from project and smart shortcut counts, including Trash. This also affects whether automatic shortcuts appear. Hiding counts leaves automatic visibility based on tasks and notes. Neither choice filters the displayed items. By default, show a personal list’s color beside its rows outside that list and dim closed titles. Strikethrough adds a line through the closed title alone.

In a [personal List](../../Sources/TaskovskySync/PersonalLists.swift), the five newest completions form the first page. Order membership by completion time, newest first, then ID. Keep an older selected task and any parents needed for the hierarchy. Load 50 more at a time, preserving the current task order. Count only included completed rows in the Completed heading. A different list or a new window starts at five unless the restored selection needs more. Paging changes no task records.

[Project presentation](../../Sources/TaskovskySync/PersonalListOrder.swift) at v3 stores grouping, sort and direction under the scoped project view ID. Title order compares UTF-16 values. Equal titles keep ascending signed sibling rank and then ID in both directions. [Manual positions](../../Sources/TaskovskySync/PersonalViewOrderDraft.swift) apply to the current view alone. Unranked items follow ranked items. Reset clears the positions and saves default order, ascending, with no grouping. A list without saved settings initially uses sections when supported. Changing the presentation leaves the tasks and their sibling ranks intact. A title-sorted branch drop can change the parent or section. It preserves manual ranks, updates the section of active descendants and keeps their parent links. A drop that would only reorder a sorted list is unavailable. The replica rechecks the order, sections and affected tree when saving.

[Priority and date groups](../../Sources/TaskovskySync/PersonalTaskGroup.swift) display a branch under the root heading. A drop into another group changes the root alone. The task keeps its column, sibling rank and parent links. Dates use the due endpoint when available and otherwise the start. Shift both endpoints by the same number of civil days in the schedule’s zone. A missing hour moves forward by the gap and a repeated hour resolves to its earlier instant. Clamp an end that would precede the shifted start. Keep reminder rules, removing snoozes for the old occurrence. An undated task gains an all-day start. Clearing the date removes the schedule and reminders.

A [list section](../../Sources/TaskovskySync/PersonalListSection.swift) has the same ID as its Board column. Renaming a section keeps its order and contents. Compare trimmed names within a list by exact spelling and case. A name can use up to 64 UTF-16 code units and cannot include `#`, a slash, backslash, colon, double quote, asterisk, question mark, angle brackets or a vertical bar. Adding or moving a section reserves a rank between neighbors and respaces only the columns in that list when needed. A task added through the section heading takes its column unless Quick Add explicitly targets another list.

A [section transfer](../../Sources/TaskovskySync/PersonalSectionTransfer.swift) moves a column and follows its tasks’ descendants, including children stored outside the column. List moves active, open, unpinned items. Board moves every active item. Other members stay in the source without a section. Preserve the parent link only when both sides move together or both stay. A notes-only destination accepts only unparented notes. The destination keeps existing column ranks unless the highest rank has reached the signed limit.

[Removing a section](../../Sources/TaskovskySync/PersonalSectionRemoval.swift) affects tasks and series templates stored directly in that column. Move assigns active members to another section of the same list or leaves them unassigned. List deletion preserves pinned items. Where open tasks or notes and closed tasks coexist, the first choice keeps closed tasks too. Board deletion includes pinned and closed items. A retained task loses a parent outside the retained set when trashing members. Tasks sent to Trash lose snoozes. Preserve note text, reminder rules and other fields.

## Mac controls

In an account with v3 lists, open **Settings → Display** to show or hide list colors, count tasks and notes, count tasks only or hide sidebar counts. Choose **Strikethrough** for closed titles. Each change applies immediately. Open All to see a colored stripe beside items from a colored list. The stripe is absent inside the list itself.

More → Show Details also shows the first body line or checklist titles and the current tag names. Hide Details restores the title-only view. This display choice is local to the account profile.

In a personal list in List view or a supported smart list, use **Sort and group** beside More to change the order or grouping immediately. All, Today, Tomorrow and Next 7 Days can show collapsible date or priority headings. A folded group stays folded on this Mac when you reopen that view.

Open **More → View Options** to choose the sort, direction and available grouping together. Select a row and use Move up or Move down to set manual order. Reset stages the default order with no grouping or manual positions. Direction is disabled for default order. Save or Return applies the changes to this view. Cancel or Escape discards them.

In an account list open **Sort and group** to [group by section, date or priority, or remove grouping](../../Sources/Taskovsky/AccountTaskSections.swift) and sort by title or return to custom order. Section headings show counts and retain their folds on this Mac. Drag a task grip across sections to a row or heading. The blue line marks the destination. A title-sorted list places the moved branch in alphabetical order. Dropping on a folded section opens it to show the moved task.

In a priority or date group, drag a top-level task over a different heading or one of its rows. The blue line marks the target group. The task keeps its section and moves with its children. To use the keyboard, focus the grip, press Return, use the arrows and press Return again. Escape cancels. Dropping on **No due date** clears both endpoints and all task reminders.

With a personal list grouped by section, choose Add Section in More or use a section’s menu to rename, insert above or below or move it. Return checks the name. Escape cancels. Moving focus away saves a valid name and dismisses a blank draft. The heading shows its visible task count and folds independently of its name. Click + to focus Quick Add for that section. Cancelling Quick Add with Escape clears the destination even when the title field is empty.

Choose Move to in a section or Board column menu. Type to filter active lists. The current list appears above the results in List and as a checked row in Board until you type. Down enters the results, Up returns to search from the first row and Escape cancels. Return in search moves only when one destination matches.

Choose Delete in a section or Board column menu. Where there are eligible items, Delete Column offers the applicable deletion choices and a move option. Only Move shows the destination control. Escape cancels. An empty section or a List section containing only pinned items needs no choice. Removing that heading leaves its tasks unassigned.
