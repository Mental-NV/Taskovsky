# Mac and iPhone interactions

Both apps have separate local workspaces for [tasks and schedules](business.md). Mac also has an account Inbox.

## Mac account

In account mode the [main window](../../Sources/Taskovsky/AccountShell.swift) stays separate from Settings. Opening a saved profile shows a disabled rail until the local workspace is ready. The account menu identifies the user and server. The sync control reports its state. Close leaves Taskovsky running. Use the Dock or Open Taskovsky in the menu bar to bring back the workspace. Closing the sign-in form clears the password. A failed title save reopens the editor with the draft. Quit ends the app after the title saves.

[Sign in](../../Sources/Taskovsky/AccountPanel.swift) with a server origin, email and password. Register creates an account and requests workspace upgrades through v3. Existing accounts can upgrade from the account menu. On a Mac with an existing local file, use Sign in from Settings or the File menu. Open Local Workspace returns to that file from the signed-out form.

At v3, use the plus beside Lists, File → New List or ⇧⌘L to open [Add List](../../Sources/Taskovsky/AccountListSheet.swift). Add List from a folder’s context menu selects that folder. The button before Name opens [List icon](../../Sources/Taskovsky/AccountListIconPicker.swift). Browse categories or type a keyword or emoji. Return picks the first match. Hover or right-click a supported icon for tone choices. Shift-F10 opens the choices for the first search result when available. Choose with Left, Right and Return. Escape backs out one layer at a time. Random previews a choice with the picker still open. Reset clears it. Recent choices belong to this Mac profile and survive cancelling the list. Choose a color, view, existing folder or None, type and Smart List visibility. Changing Timeline to a Note List selects List. Fix a duplicate name in place. Tab and Shift-Tab move between groups. The arrow keys change the focused choice. Return adds the list. Escape or Cancel closes the sheet without creating it. The current list stays open until you select the new one. The sidebar tooltip reports the saved type and view.

In Add List choose Folder → New Folder. Type a name and optionally choose a folder icon. Return saves the folder and selects it in Add List. An empty name keeps the dialog open with the error beside the field. Escape returns to the previous folder choice and keeps the list draft. The sidebar also shows empty folders.

Drag a list onto a folder or to the upper or lower half of a list. A highlighted folder receives the list. A horizontal line shows the insertion point. Drag folders above or below one another. With a list or folder focused, use ⌥⌘↑ or ⌥⌘↓ to move one position within its section. To change only the folder, use the list’s Move to folder menu and choose a folder or Ungrouped.

Choose Delete folder from a folder’s context menu. Cancel or Escape keeps the folder and all its lists. Confirming moves the lists to Ungrouped. An open list remains selected with its tasks.

Choose Duplicate… from an active personal list’s context menu. Inbox and archived lists have no duplicate action. The [Duplicate List sheet](../../Sources/Taskovsky/AccountCopySheet.swift) starts on Only incomplete tasks. Use the arrow keys to cycle through the three choices. Escape or Cancel leaves the list alone. Copy list opens the newly saved copy immediately, including while offline. The account browser shows open items, so a copy preserving completed status can have fewer visible rows than a reset copy.

Use Pin or Unpin in the list’s context menu. Set as default list is available on eligible alternatives, including Inbox. Choose Archive… to open the [archive sheet](../../Sources/Taskovsky/AccountArchiveSheet.swift). For the current default, select a different task list and press OK. Open Archive… again to continue. The confirmation starts on Cancel. Shift-Tab moves to Archive and Return activates the focused button. Choose Unarchive from the archived list’s menu to restore it.

Choose Edit List… from a personal list’s context menu. Tab through the controls in the [list editor](../../Sources/Taskovsky/AccountListSheet.swift). On a small window the middle of the form scrolls while the name and actions stay visible. A first change to Note List explains what happens to existing tasks. Save commits the changes locally. Escape dismisses the active sheet. Edit Inbox… opens only the color palette.

Delete list uses the saved name, including when a different name is pending in the form. If the list is the current default, choose another default, then request deletion again. In the confirmation, Return initially cancels and returns to the editor. Shift-Tab selects Delete. Return then rechecks the list and deletes it if it is still empty. Deleting the selected list returns to Inbox.

Select a personal list to browse its tasks and notes. In a list, use the disclosure arrow to fold a branch. With a row focused, Left folds or selects its parent and Right expands or selects the first child. Up and Down move through visible rows. The sidebar button opens a panel under 582 points. Tab and Shift-Tab cycle through its lists. Escape or a click outside closes it. At larger widths the button folds the docked sidebar. The account saves the normal window frame and remembers the fold through compact mode. Detail docks from 946 points. Timeline and archived lists still use list rows.

On an active v3 [personal Kanban board](../../Sources/Taskovsky/AccountBoard.swift), scroll horizontally between columns and vertically through cards. Select a card for detail. Use the plus in a column header to open a title field just below it. A different column’s plus switches fields and keeps unfinished text on the open board. Use the calendar to select a day. Return accepts a suggestion or, with the suggestions closed, adds one card and leaves the field ready for the next. Escape dismisses suggestions first, then discards the visible draft and returns to its plus.

Use the [circle](../../Sources/Taskovsky/AccountCompletion.swift) beside a v3 task or in its detail header to complete or reopen it. The selected task stays visible when completed items are shown. Undo appears for eight seconds above the list name in detail. Use the list menu to hide or show completed items. The Completed heading folds the group. The first page includes the five newest completions. Load more completed adds up to 50 at a time. Boards show closed cards in their columns.

Edit the title in detail for a personal item in an active list without a linked series. This includes closed items at v3. At v3 the [description](../../Sources/Taskovsky/AccountDescriptionField.swift) accepts plain source text. Return starts a new line. Undo and Redo apply to the focused editor. Inline Markdown markers stay visible. A lock marks protected source such as links, embedded checkboxes, code and block quotes. These descriptions remain selectable.

Title and description save together after 800 ms of inactivity. If typing introduces protected Markdown, a warning appears and automatic saving pauses until Save or navigation. This lets you finish the source before it becomes read-only. Save or ⌘Return commits the draft immediately. Cancel or Escape discards an unsaved change. Narrowing the window below 946 points saves the draft and hides detail while keeping the row selected. Reopen the row to see the saved title. If validation fails, the editor stays open with the draft and an error.

In the [account Inbox field](../../Sources/Taskovsky/AccountCaptureField.swift), type a title and a space followed by `/Pri` at v3. Click Priority or press Return, then choose High. A direct `!` also opens the priorities. Use Up and Down to wrap, Tab or Return to accept, or Space for a single exact match. ⌘Z and ⇧⌘Z undo and redo the choice. Escape closes suggestions without changing the text. A second Escape clears the draft. The slash menu offers Date, Priority, List and Tags. Priority is omitted for notes.

Type a space and `*` after the title, or choose Date from the slash menu. Click Tomorrow or press Down and Return. The date appears beside the title. At v3, open the calendar with the date button or ⌘D in the field. Use the arrow keys to navigate, Space to select a day and Return to apply. Escape cancels the picker. Apply sets the day, and Clear or ⇧⌘D removes it. Undoing a suggested date restores the typed marker while the calendar keeps its selected day. To see the date beside a saved task, choose More → Show Details in the list header. Calendar shows the scheduled task too. The picker edits a day only.

In Quick Add, type a space followed by `^` or `~` for personal lists and `#` for tags. Continue through spaces in a list name. Choose the existing tag or an explicit Create tag action. Escape closes suggestions, then Return saves unresolved text literally. Right-click a live task row and choose Copy link. Paste the address into Quick Add with ⌘V. It becomes a Markdown link. A URL from another server stays literal.

Open [Task defaults](../../Sources/Taskovsky/AccountDefaultsSheet.swift) in account Settings or the Inbox field’s Quick Add options menu. Use Tab and ⇧Tab between controls, Up and Down to change selections and Space to open the tag menu. A duration outside the allowed range returns focus to minutes. Reset defaults changes the form until Save. Cancel and Escape leave the saved preferences and any Inbox draft in place. The same options menu can change one task’s list, date, priority, reminder or tags.

In an active personal list, press ⌘N for New Task. Use File → Quick Add or choose Quick Add in ⌘K for a separate draft. Press Tab or ⇧Return to add a plain-text description. ⇧Tab returns to the title. Return in the collapsed title adds a task. Once expanded, Return from the title takes you to the description. Press ⌘Return to add from either field or ⇧⌘Return to add and start another. Escape dismisses suggestions first, then hides the window. Open the same command to resume. Cancel and the red close button discard that draft.

More → Show Details also shows the first body line or checklist titles and the current tag names. Hide Details restores the title-only view. This display choice is local to the account profile.

In the account Inbox, press Return to save a task once the suggestions are closed. A clock marks pending changes. Select an entry to read its text, including raw Markdown. Check connection tests readiness separately from Sync now. Account switching and sign-out require confirmation. When changes are parked, [Parked drafts](../../Sources/Taskovsky/ParkedDraftSheet.swift) shows the saved content and an expandable view of the stored fields. Select and copy text or close with Escape. Opening a draft does not submit it. Advanced capture and full planning views remain separate from the account Inbox.

Choose Calendar in the account rail for the read-only [Week view](../../Sources/Taskovsky/AccountWeekView.swift). Use the arrows for adjacent weeks, Today for the device date, or the month heading to choose a date. Narrow windows scroll sideways beneath the fixed time gutter. The account remembers the selected date when returning to Calendar and restores the route on relaunch. The Tasks rail button opens Inbox. Repeating events, future series occurrences and activity overlays are unavailable here.

At v3, ⌘K opens the [Command Menu](../../Sources/Taskovsky/AccountPickerView.swift). Type Calendar, press Down to select it and press Return. With text and no selection, Return opens full search results for that text. Escape closes the sheet. ⌘F or the Search rail button opens quick search. Select a task or note for its read-only detail, or click the list name for its owning list. Search all results opens the query even when nothing matched. Back returns to Inbox. Open quick search with an empty query to recall or clear recent searches.

Enter a server address and open [Connection settings](../../Sources/Taskovsky/ConnectionSheet.swift) before signing in, or use Account in Settings after signing in. Choose No proxy, HTTP proxy or Use system settings. The HTTP proxy needs an address and port. Test checks readiness with the entered settings without saving them. Save applies the selection even if you skipped Test. Escape cancels the check and discards unsaved changes.

## Mac local workspace

- [Tasks](../../Sources/Taskovsky/App.swift) combines sidebar navigation, a list, board or timeline, and task detail. The detail pane can move into a drawer or open in its own window. [Quick Entry](../../Sources/Taskovsky/QuickEntry.swift) captures tasks and notes. When URL parsing is enabled, a URL used as a title can trigger a [web request](../../Sources/TaskovskyCore/URLTitle.swift) to fetch the page title.
- [Task detail](../../Sources/Taskovsky/TaskDetail.swift) edits the title, description, checklist, linked children and metadata. The [rich editor](../../Sources/Taskovsky/RichBodyEditor.swift) supports inline and paragraph formatting. The [schedule editor](../../Sources/Taskovsky/ScheduleEditor.swift) stages changes. Canceling a nested custom repeat leaves the outer choice intact.
- [Search](../../Sources/Taskovsky/SearchView.swift) offers quick results, recent queries and full search with filters. [Summary](../../Sources/Taskovsky/SummaryView.swift) supports report presets, editing and saving a note.
- [Calendar](../../Sources/Taskovsky/TaskCalendarWorkspace.swift) opens on its own or beside Tasks. Arrange supports placing existing tasks. Calendar cards can be moved or resized where the schedule permits it.

### Known Mac limitations

- A failed save in Calendar’s existing-task editor can dismiss the draft without applying the change or providing Undo. New Calendar task creation has a separate failure path that retains the draft.
- In a compact window, Escape has sometimes left Add List open while the name field had focus. Use Cancel to dismiss the form.

## iPhone

- [Navigation](../../Sources/TaskovskyMobile/TaskovskyMobileApp.swift) switches between Tasks, Calendar and Search. The drawer provides list, tag and filter management, templates and settings. Tasks open in [detail](../../Sources/TaskovskyMobile/PhoneTaskSheet.swift).
- [Capture](../../Sources/TaskovskyMobile/PhoneCaptureSheet.swift) creates tasks and notes, including from templates. [Text edits](../../Sources/TaskovskyMobile/PhoneFieldEditor.swift) and [formatted descriptions](../../Sources/TaskovskyMobile/PhoneRichFieldEditor.swift) use explicit saves. Resuming a saved draft never submits it. Recovery can restore only the last saved draft.
- [Calendar](../../Sources/TaskovskyMobile/MobileCalendarPreview.swift) supports date navigation, scheduling from the focused day and [Arrange](../../Sources/TaskovskyMobile/PhoneCalendarArrange.swift). [View settings](../../Sources/TaskovskyMobile/PhoneCalendarPreferences.swift) include source filters, colors and time zones.

## Calendar display

[Calendar modes](../../Sources/TaskovskyDomain/TaskCalendar.swift) include Day, Multi-Day, Week, Month, Multi-Week, Year and Agenda. Day, Multi-Day and Week use hourly grids with an all-day area. Items can be colored by list, tag or priority. The iPhone color picker uses the shared list and tag palette.
