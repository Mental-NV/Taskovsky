# Mac design reference

[Source hierarchy](README.md#pinned-inputs) · [Desktop rules](desktop.md) · [Reference sessions](ticktick-qa.md) · [Measurements](verification.md#measurement-rules)

Use this page to share observations of installed TickTick controls across workflows. Keep presentation in the Mac target. TaskovskyNet determines commands, defaults, permissions, enabled states and writes. Remove paid indicators, their allocated space and accessibility stops. Omit controls for unsupported functionality. Keep Taskovsky branding and use [approved resources](resources.md).

## How to record a control

Use one entry per control and variant. Record the TickTick build, workflow and case, locale, appearance, content size, scale, owner and dated evidence. Record sizes and edges in content points, text style and baseline, icon bounds, insets, gaps, corner radius, colors in sRGB, hover, selection, disabled and error states. Include focus order, accessible names and roles, hit targets, gestures, transitions and reduced motion. Measure both sides of a breakpoint. Recheck on a reference update.

Label live observations, measured values and intentional Mac differences separately. Leave unknowns open. The [Windows sizing tables](desktop.md#window-and-split-geometry) provide regression inputs. Never fill a missing TickTick value from those tables or from existing Swift constants. Link to a private, verified evidence bundle for measured values. Reuse an observed pattern only where it applies. Each workflow still needs its own route, result and checks.

## Shared controls

The [live trial](phase-0.md#connected-ticktick-pilot) used TickTick 8.2.20 (922) in English. The [prepared Inbox](phase-0.md#connected-inbox-readiness) showed that collapsing navigation hides the sidebar while the profile rail remains. Check newly expanded sections after relaunch. These observations supply no qualified frame measurements.

| Control and Mac owner | Observed in TickTick | Next check |
| --- | --- | --- |
| Navigation · [AccountSidebar](../../Sources/Taskovsky/AccountListViews.swift) and [shell](../../Sources/Taskovsky/AccountShell.swift) | A rail and a separate sidebar outline. Inbox has a count. Lists and tags expand. A crown appears by the profile. | Omit the crown and its focus target. Measure rail, outline spacing, section disclosure, separator drag limits and compact behavior under [NAV1](groups/NAV1.md). |
| Task row · [AccountPanel](../../Sources/Taskovsky/AccountPanel.swift) | Inbox has an Add task field and rows containing a button and title field. | Measure row height, title baseline, completion target, indentation, selection and keyboard navigation with synthetic rows. Verify task identity after reordering. |
| Detail header · [AccountPanel](../../Sources/Taskovsky/AccountPanel.swift) | Selecting a task permits opening Due Date from detail. The same task remained selected after Escape. | Check anchor bounds, text truncation, compact overlay, focus return and the next Space or Tab. |
| Date popover · [AccountTaskDatePanel](../../Sources/Taskovsky/AccountTaskDate.swift) | Date and Duration above four icon shortcuts, six calendar weeks, circular day selection, Time, Reminder, Repeat, then Clear and OK. | Measure placement, icon targets, selected day, footer spacing and dismissal. Check both display edges, year change, localized names and keyboard access. |

## Date cancellation

For [TIME1-01](groups/TIME1.md#time1-01), the hosted Mac panel had labeled shortcuts, wider day selection and an additional Cancel button. These are differences to review. Preserve accessible shortcut names if labels become icons. Decide the visible Cancel affordance separately from the ability to cancel. Check the [capture editor](../../Sources/Taskovsky/AccountCaptureDate.swift) separately because its draft owner and save path differ.

The [pinned Windows handler](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDatePicker.xaml.cs#L376-L383) closes the popup and restores anchor focus. The TickTick trial reported only the window as focused. Test Space or Tab after Escape in both apps before drawing a conclusion. Verify [MacAccount.cancelTaskDate](../../Sources/Taskovsky/MacAccount.swift), the original payload, empty mutation delta and anchor activation in the [hosted tests](../../Tests/TaskovskyMacTests/MacAccountTests.swift) and packaged app. Record confirmed differences with the handler, observed behavior, Mac decision and regression test.

## Timeline tray

**Reference observation · 2027-01-01** · [LINE1-01](groups/LINE1.md#line1-01), both setups. The Mac workflow implementer opened an existing synthetic QA project in English light on TickTick 8.2.20 (922). More shows a row of three layout icons. The third opened Timeline. More → Arrange tasks opened a white tray on the right below the ruler, with a bold heading, funnel, close button and two compact bordered rows. Close dismissed the tray. The [updated plan](evidence/LINE1-01.json) includes this direct state. Verify filter behavior, drag feedback, Escape and the last item on new session-owned records. See the [session and cleanup](phase-0.md#connected-project-timeline).

**Mac implementation** · [Hosted checks](phase-0.md#timeline-tray-placement) used English light at 800 × 480 and Russian dark at 799 × 480 content points, 2×. A click still opens detail. Drag the same button five points to start an in-window gesture. Keep the task off the pasteboard. Focus the source for Escape. The disclosure group, 160 pt pinned lane, 204 pt side tray, bottom tray below 800 pt and date highlight are provisional Mac choices based on the Windows regression cases. No subscription cues or paid checks. These checks carry no reference score.

## Timeline navigation

**Reference observation · 2027-01-01** · [LINE1-02](groups/LINE1.md#line1-02), both setups. On the [same build](#timeline-tray) a muted month and year led the row, with outlined Today and Day controls at the right. Previous and next chevrons flanked the numbered day ruler. Day opened a checked menu with Day, Week and Month. Use this [direct state](evidence/LINE1-02.json). Keep Years as required by TaskovskyNet. Check alternate zoom routes and obtain design review before treating Years as unique. Verify the date picker, paging, focus and hover on a matched viewport.

**Mac adaptation** · [Native observations](phase-0.md#timeline-navigation) cover English light and compact Russian dark, 2×. Use the same AppKit popup control as account Calendar choices, a graphical date picker anchored to the range, accessible chevrons and Today. Put the range and Display below the scale controls when width is limited. Show the month at the anchor and on day one when weekday labels are hidden. Keep the full day cell as the date help target. The partial week and month headings occupy separate baselines when close together. Confirm actual tooltip placement in the packaged app.

## Timeline display

**Reference observation · 2027-01-01** · [LINE1-03](groups/LINE1.md#line1-03), both setups. In the [same session](#timeline-tray) the project header had sort and More buttons. More showed Hide Completed and View Options. The latter opened a separate dialog with a task block color selector and Show Day of the Week checkbox. None was selected. List and Tag were visible in the menu and the explanatory text also named priorities. Escape dismissed the color menu. The dialog remained after the next Escape and closed via its red close button. Keep the TaskovskyNet Escape behavior. The [plan](evidence/LINE1-03.json) separates this direct dialog from unverified combined display states.

**Mac adaptation** · The [window check](phase-0.md#timeline-display) uses an AppKit group selector next to Display. At 400 points in Russian it wraps with the range. A sheet keeps keyboard focus in Display and starts on color. Escape keeps changes and restores the Display button for Space. Keep 160 pt labels pinned during horizontal scroll. Place the week numbers under the date axis. At Months scale allow a second line when the page starts a day before the next week. Empty section headings remain visible. Group headings reject placement. Labels and bars select the same task for checklist dates. Check these choices against the actual reference before scoring.

## Timeline section actions

**Reference status · 2027-01-01** · [LINE1-03](groups/LINE1.md#line1-03). The [project menu](#timeline-tray) showed Add Section in List. The Timeline menu instead exposed Arrange tasks. Verify the grouping menu and a section heading before comparing rename, insert or removal. These [states](evidence/LINE1-03.json) remain blocked. No subscription cues or native exception.

**Mac adaptation** · Use a pinned heading and an ellipsis menu in the label lane. Double-click uses the same AppKit caption input as Board. The native button accepts Space and Return and regains focus after Escape from the name field. The name field sits above the grid so a 160 pt lane never clips the validation message or changes the drag targets. Keep the ruler and section names in separate accessibility containers. The [hosted checks](phase-0.md#timeline-section-actions) cover English light at 1024 × 768 and a compact Russian dark result at 400 × 520. The deletion sheet uses the same choices as the Windows column dialog.

## Timeline blocks

**Reference status · 2027-01-01** · [LINE1-04](groups/LINE1.md#line1-04). TickTick 8.2.20 (922) reached the [project Timeline](phase-0.md#connected-project-timeline) through More and the third layout. The visible dates had no matching scheduled bars. For the [blocked states](evidence/LINE1-04.json) use new marked private tasks within the visible dates. Inspect the grab area, clipped dates, hover, edge scroll, release and Escape. No Premium indicators or native exception.

**Mac adaptation** · Keep a second clickable title pinned in the 160 pt label lane. Use one gesture on the colored task bar. The last 8 pt of its actual end resize it. Dragging elsewhere preserves the day under the pointer even when the start is clipped. Dim the source and show the proposed span under the synchronized ruler. A heading or pinned lane clears the preview. A drag suppresses the click through release, including after Escape. Return and Space on the focused bar open detail. The [native checks](phase-0.md#timeline-block-movement) cover both sides of the tray breakpoint. Check keyboard return again after accessibility activation.

## Saved filter editor

**Reference status · 2027-01-01** · [FIND2-01](groups/FIND2.md#find2-01), English light, TickTick 8.2.20 (922). Verified the empty Inbox after launch, collapsed Tags and Calendar Subscription and kept Lists collapsed. Filters appears between Lists and Tags. A muted heading collapses to hide a two-line hint. The hint has a rounded hover background. Activation, double-click, a contextual click and the right side of the heading did not expose a verifiable editor. File and List menus had no creation command. Search opened a separate focused global search field. Escape returned to Inbox. Restored all initial disclosure states and quit. No draft entered, records changed or reference images retained.

**Mac adaptation** · Show a keyboard-accessible plus beside Filters and an actionable empty hint. Attach a sheet with a leading icon, name, Normal conditions and trailing Cancel and Save. Use the list icon popover and the [Normal condition controls](#normal-filter-conditions). Select the seeded name for replacement in the Mac text field. Windows puts its caret at the end. Retain the name when clearing the keyword. After a pointer click from Inbox, Escape restores Inbox focus. Tab to New filter and press Space for keyboard entry. Preserve the full Search criterion requirement and completed visibility in saved results. Show no paid cues. Keep unsupported rules unavailable until their predicates are implemented.

**Retry** · [Comparison states](evidence/FIND2-01.json) are blocked. Check the trailing control with interactive hover on this build. Confirm equivalent fixture counts, focused editor, recoverable cleanup and bounds before paired capture. Escalate a persistently inaccessible editor to the project owner. No native exception.

## Normal filter conditions

**Reference status · 2027-01-01** · [FIND2-02](groups/FIND2.md#find2-02), all four inherited setups. The [connected observation](#saved-filter-editor) on TickTick 8.2.20 (922) establishes the Filters heading and hint only. The native host cannot hover the trailing action independently. The editor and its multi-selection states remain [blocked](evidence/FIND2-02.json). Project owner review is required if interactive inspection still cannot reach the editor. No entitlement conclusion, subscription cues, inferred reference dimensions or scoring exception.

**Mac adaptation** · Keep the compact Add Filter sheet. Show the field label above its selection and expose the full value to accessibility. Use a popover with All, staged checkmarks, inset child lists, a mixed folder mark, Cancel and OK. Stage priority and type in the same pattern as the other choices. Include a seeded status until cleared. A duration uses two offsets relative to today. A fixed range has text and calendar entry. Highlight selected values in the sheet. The [candidate checks](phase-0.md#normal-filter-conditions) use a 300 pt list popup, a 368 pt sheet and a 1024 × 768 results view.

## Advanced filter cards

**Reference status · 2027-01-01** · [FIND2-03](groups/FIND2.md#find2-03) uses the [observed Filters section](#saved-filter-editor) on TickTick 8.2.20 (922). The editor, operator picker and nested groups remain unobserved. The [state inventory](evidence/FIND2-03.json) stays blocked. Project owner review is needed under [unavailable states](ticktick-qa.md#resolve-an-unavailable-state). Retry interactive hover on the Filters heading and verify the actual trigger, grouping, focus and Escape before reviewing a paired plan.

**Mac adaptation** · Keep the name and icon above the mode switch. Stack condition buttons with logic menus between them. Use a popover for Examples and a keyboard-accessible picker anchored to each card. Show nested children by their current descriptions. Keep the full expression in a help label at narrow widths. An incomplete expression shows a prompt and disables Save. Put Edit filter on the sidebar menu and a pencil next to the results heading. These are provisional Mac choices for pinned effects.

## Saved filter preview

**Reference status · 2027-01-01** · [FIND2-04](groups/FIND2.md#find2-04) covers all eight inherited setups. The [Filters section](#saved-filter-editor) is the last verified TickTick 8.2.20 (922) observation on this route. The [editor and preview states](evidence/FIND2-04.json) remain blocked. Retry with interactive hover and verify the entry point, keyboard return, list and branch collapse, and empty state. Escalate to the project owner under [unavailable states](ticktick-qa.md#resolve-an-unavailable-state). No paid cues or native exception.

**Mac adaptation** · Replace the editor content inside the same attached sheet. The footer keeps Cancel and Save. Render list counts and disclosure controls above indented, read-only rows. Use the note icon for notes and a filled checkmark for completed tasks. A centred empty message replaces the list when no matches remain. Cancel returns to the draft with name focus and resets folds for the next preview. These are provisional controls for TaskovskyNet effects.

## Saved filter deletion

**Reference status · 2027-01-01** · [FIND2-05](groups/FIND2.md#find2-05) inherits two setups. The [installed Filters section](#saved-filter-editor) showed the hint in TickTick 8.2.20 (922). No verified, recoverable private filter was available to open its menu or warning. [Both comparisons](evidence/FIND2-05.json) remain blocked pending interactive hover, a reversible private fixture and observation of the trigger, warning, cancellation and focus return. Project owner review remains open. No native exception or paid cues.

**Mac adaptation** · Secondary-click a filter and choose Delete, or use Delete on its focused row. Name the rule in an attached sheet, explain that tasks remain and use the explicit Delete label for the Windows OK action. Return confirms. Cancel or Escape restores the row without changing the filter. A stale definition disables confirmation until the user checks the new definition.

## Matrix presets

TickTick 8.2.20 (922), English, connected on 2027-01-01. After relaunch, Inbox was empty and the sidebar sections were expanded again. The four-part rail icon after Calendar opened **Eisenhower Matrix**. The accessibility tree exposed a heading, an unlabeled toolbar control and four independent scroll areas with outlines. The quadrant headings read Urgent & Important, Not Urgent & Important, Urgent & Unimportant and Not Urgent & Unimportant. Empty quadrants showed **No tasks**. One quadrant contained unrelated rows. No Matrix frame was saved, no record changed and no unrelated content entered evidence. Restored Inbox and the prior sidebar state before quitting.

The Mac view uses a grid symbol, four independently scrolling panels, a focus ring and a trailing task inspector. The section text, counts, colors and keyboard treatment are provisional. [Pinned behavior](groups/MATRIX1.md#matrix1-01) supplies the rail context menu for presets and the heading menu for completed visibility. No subscription cues. The toolbar, rail context menu and File and Window menus yielded no verified equivalent for the preset commands. Escape returned without a change.

**Owner review needed** · All [fifteen states](evidence/MATRIX1-01.json) remain blocked. Retry when all four quadrants can show only private fixture records. Check the toolbar, rail menu, pointer and keyboard paths with each locale, size and contrast setting. Record the controls and review the configuration plan before collecting lossless full-window pairs. Escalate unresolved equivalents under [the unavailable state procedure](ticktick-qa.md#resolve-an-unavailable-state).

## Matrix upgrade

MATRIX1-01 · planning-matrix. The [connected observation](#matrix-presets) is the only visible grid reference here. The installed Mac app did not establish equivalent states for TaskovskyNet schema versions, rejected upgrades or device-local migration. The [five additional declarations](evidence/MATRIX1-01.json) remain blocked pending project owner review. Retry after obtaining a clean Matrix and checking equivalent controls, disabled states, warning, focus and return. Verify each classification independently before capture.

Use the same Matrix rail and headings on old profiles. Disable rule changes on v1 because the pinned client refuses the save. On v2 include Simple and Complex in the heading menu as well as the rail presets. The Mac account menu owns the version-specific confirmation. Escape must preserve the current schema and rules. Preserve the existing Mac upgrade route and offer no purchase or payment prompt. A successful account upgrade can change the generation and return to Inbox. Reopen Matrix on that account to verify the migrated result.

## Matrix task creation

MATRIX1-02 · TickTick 8.2.20 (922), connected in English on 2027-01-01. Reopened an empty Inbox and rechecked the expanded Tags and Calendar Subscription sections. After temporarily collapsing them, opened **Eisenhower Matrix** from the rail. Three quadrants were empty. Unrelated rows in the fourth prevented a private comparison. Clicking the empty third outline, secondary-clicking and checking the heading and Tab route did not expose inline creation. Pointer hover remains untested. **File → Add Task** focused a global Inbox field. Escape dismissed it without a write. The Task menu listed Complete Task. No unique private target was selected, so that command was left untouched. Returned to the empty Inbox with the original sections expanded and quit. No reference image or account write.

[Mac adaptation](groups/MATRIX1.md#matrix1-02) · Each heading has an Add button. Return and Space activate the focused button. The title field sits above the rows, retains failed input and gives focus back on Escape or successful submission. Each task has a priority-colored completion button separate from the selection target. Notes use an icon. Dates use a short local caption. The existing trailing inspector owns edits. These interaction details follow the pinned actions and remain provisional. No paid cues.

**Project owner review** · All [thirteen states](evidence/MATRIX1-02.json) remain blocked. Retry when every visible quadrant contains only the matched private fixture and the header controls can be reached. Check hover and keyboard paths, menu placement, focus, completion and return from detail. The global Inbox field does not establish quadrant behavior. Keep [EXIT-03](groups/EXIT.md) open under the [unavailable-state procedure](ticktick-qa.md#resolve-an-unavailable-state).

## Matrix order

MATRIX1-03 · TickTick 8.2.20 (922), English, connected on 2027-01-01. Reopened the empty Inbox with Tags and Calendar Subscription expanded. Collapsed them temporarily. The rail after Calendar opened **Eisenhower Matrix** with four groups. Three showed **No tasks**. The fourth contained unrelated records. Secondary-click on an empty heading, the toolbar, Tab, Shift-F10 and the Inbox List menu did not establish a quadrant arrangement command. Tab stayed in the table. Hover remains unverified. Returned to the empty Inbox with both sections expanded and quit. No changes to records or saved reference images.

[Mac adaptation](groups/MATRIX1.md#matrix1-03) · Put an ellipsis beside Add. Below 560 points, move both controls below the heading to keep all four default names legible. Show the active choice beside each submenu and use a checkmark for its item. Use Command and Shift selection on titles. Keep the completion and disclosure buttons separate. Indicate valid insertion with a line, a card outline and a short status in the top bar. Escape cancels while held. These details remain provisional. No subscription cues.

**Project owner review** · Keep [all eighteen states](evidence/MATRIX1-03.json) blocked under the [unavailable-state procedure](ticktick-qa.md#resolve-an-unavailable-state). Retry with an entirely private matching grid and controls accessible on hover or by keyboard. Inspect both submenus, cursor feedback, invalid targets, reset, dismissal and focus at both widths. Existing heading observations cannot establish these interactions. No native exception.

## Matrix editor

MATRIX2-01 · TickTick 8.2.20 (922), connected English session on 2027-01-01. Relaunched to empty Inbox, checked expanded Tags and Calendar Subscription, collapsed both temporarily and opened **Eisenhower Matrix** after Calendar. Three groups showed **No tasks**. Unrelated entries in the fourth ruled out a comparison frame. Double-click and secondary click on the first empty heading, the icon, the toolbar button and the List menu’s Matrix route did not reveal an identifiable quadrant editor. Checked Escape and table focus. Hover remains unverified. Restored empty Inbox and both expanded sections, then quit. No records edited or reference frames kept.

[Mac adaptation](groups/MATRIX2.md#matrix2-01) · Put Edit in the quadrant ellipsis menu. Use a sheet with a name field, an icon popover, five condition rows when tags are available, and bottom actions for Restore, Cancel and Save. Shorten control spacing below 448 points. Use separate confirmation inside list, tag and date popovers. Keep full summaries accessible when they truncate. Use relative day pickers and the existing recent icon behavior. No Premium decoration.

**Project owner review** · Keep [all 24 states](evidence/MATRIX2-01.json) blocked under the [escalation procedure](ticktick-qa.md#resolve-an-unavailable-state). Retry with equivalent private content and accessible heading controls. Inspect the entry action, field focus, invalid input, picker dismissal, inclusion hints, confirmation, Restore, cancellation and reopening. The current sheet and control positions are provisional. No native exception.

## Matrix branch transfer

MATRIX2-02 · Connected TickTick 8.2.20 (922), English, 2027-01-01. On relaunch verified Inbox was empty and Tags and Calendar Subscription were expanded. Temporarily collapsed those two sections. The Matrix rail entry and **List → Open "Matrix"** both showed four quadrants with three **No tasks** states. The Task menu offered priority commands. Neither menu exposed a verifiable custom quadrant or folded branch command. Unrelated records remained on the grid. Restored empty Inbox, expanded both sections and quit. No record writes or saved reference frames.

[Mac adaptation](groups/MATRIX2.md#matrix2-02) · Fold with the disclosure or Left. Drag a title. Below 560 points put the date under the title and omit the project subtitle. Keep the source selection visible but suppress its card focus ring while dragging. Outline the valid target, show availability and add a line only for ranked insertion. An incompatible target shows a localized reason without moving the grid. Releasing outside or pressing Escape clears the proposal. Recheck a changed day, time zone, fold state, live selection, scope and implied effects before saving. No subscription cues.

**Project owner review** · Keep [all twenty states](evidence/MATRIX2-02.json) blocked under the [unavailable-state procedure](ticktick-qa.md#resolve-an-unavailable-state). Retry on an entirely private matching grid with reachable rule controls. Inspect list inclusion, fold, selection, valid and rejected drag feedback, Escape, release, reopening and tag replacement. No native exception.

## Matrix group and position

MATRIX2-03 · TickTick 8.2.20 (922), connected English session on 2027-01-01. Reopened to an empty Inbox with Tags and Calendar Subscription expanded. Temporarily collapsed those two sections. Opened **Eisenhower Matrix** from the rail and from **List → Open "Matrix"**. The four headings appeared as text. Three cards showed **No tasks**. The fourth outline exposed an expanded **No Date** row. Collapse hid the rows and exposed Expand. Expand returned the rows and the original two expanded groups. Tab kept focus in the rail table. Restored empty Inbox and the two sidebar sections, then quit. No record edits or saved reference frames.

[Mac adaptation](groups/MATRIX2.md#matrix2-03) · Use a chevron, a wrapping label and a separate count for each group. Keep keyboard focus on the disclosure for Space. Drag a quadrant name or its count. Leave Add and More outside the drag area. Highlight only the destination and expose the other quadrants as named accessibility actions. Omit subscription cues.

[Owner review](ticktick-qa.md#resolve-an-unavailable-state) · Unrelated rows prevent recording this grid. Neither the heading accessibility actions nor the List menu identified a matching swap. Retry the header drag, keyboard return and disclosure geometry with a private comparable grid, interactive access and lossless capture. No native exception or score.

## Matrix mixed selection

MATRIX2-04 · TickTick 8.2.20 (922), connected English session on 2027-01-01. Reopened with empty Inbox and expanded Tags and Calendar Subscription. Collapsed them temporarily. Checked Completed and Inbox for collisions. Created two private marked Inbox tasks with the Windows example titles and a unique suffix. Both appeared in the fourth Matrix quadrant. A click selected one. With the window reporting focus, Shift–Down left one selected. Shift-click selected both. Escape while idle left both selected. Command-click removed the second selection. Neither the Task menu nor the tried context routes established Note conversion. Verified each title and selected detail back in Inbox, moved only those two tasks to recoverable Trash and verified both titles there. Returned to the empty Inbox, checked both sidebar sections expanded and quit. No saved reference frames. Remote delivery unverified.

[Mac adaptation](groups/MATRIX2.md#matrix2-04) · Use Shift-click and Command-click as observed. Preserve TaskovskyNet’s Shift–Down, Shift–Up and idle Escape commands. Show a count at the top. Outline a valid target. Keep the availability or rejection message in an overlay so the grid stays still. After an invalid release retain the reason until the next interaction. Escape while held keeps the selection. With a separate Escape, clear the idle batch. No paid cues.

[Owner review](ticktick-qa.md#resolve-an-unavailable-state) · Existing unrelated Matrix rows preclude a full comparison image. Retry with a private matching task and note, equivalent rules and a lossless capture route. Inspect keyboard focus and both feedback states. No native exception or score.

## Task series and Skip

**2027-01-01 · [REPEAT2-01](groups/REPEAT2.md#repeat2-01)** · TickTick 8.2.20 (922), English. The Mac workflow implementer verified the empty Inbox, expanded Tags and Calendar Subscription and empty Completed on launch. A single marked private Inbox task exposed Due Date between the completion control and priority flag. The dialog had Date and Duration tabs, four shortcuts, a month grid, Time, Reminder and Repeat with a disclosure arrow, then Clear and OK. The Task menu included Set Date. In the detail date table, Down traversed the rows to Repeat. Return dismissed the date panel. Activating the Repeat text and pressing Escape left the date dialog open. The next Escape returned to the selected task. The pointer probe assigned February 1 to the marked row. Verified that row and detail before moving it to Trash. Verified recoverability, empty Inbox and both restored sections before quitting. No SQLite access or connectivity changes.

**Mac adaptation** · Keep the date editor’s Repeat row. Use a compact sheet for monthly workday, interval and ending controls. The current series date opens a Mac menu with Skip. Put the future action beside the ordinal in the Calendar popover. The current and future actions call the same series command. Keep the title and body read-only on the preview. Observe both dismissal paths independently. Omit all subscription cues.

**Project owner review open** · Nested monthly choices and an equivalent Skip control were not exposed through accessibility. Recheck the interactive picker, the row menu and keyboard with equivalent private series on this build. Verify locale, content geometry, text wrapping, focus return, both appearances and reduced motion. The window adapter supplied JPEG. The private dialog view included the surrounding window, so do not assume a dialog-only frame. No reference frames retained, no measurements or native exceptions. Revisit the [blocked configurations](evidence/REPEAT2-01.json) under the [escalation procedure](ticktick-qa.md#resolve-an-unavailable-state).

## Task repeat dates and positions

**2027-01-01 · [REPEAT2-01](groups/REPEAT2.md#repeat2-01)** · TickTick 8.2.20 (922), English, connected. Initially closed. Verified Inbox and Completed empty and Tags and Calendar Subscription expanded after relaunch. Collapsed both temporarily. Checked one unique private Inbox row and selected detail. The due-date table exposed Time, Reminder and Repeat. Down reached the Repeat row. Its image, Right, Space and a row click did not expose identifiable month choices in the accessibility tree. Escape returned to the same marked task. Checked the row context menu separately. Verified the marker, Inbox and selected detail before moving the task to recoverable Trash. Confirmed the Trash row, original empty Inbox and both expanded sections, then quit. The capture path still returned JPEG. No retained images or database access.

**Provisional Mac controls** · [AccountPatternPicker](../../Sources/Taskovsky/AccountPatternPicker.swift) stays in the repeat sheet with the ending below the choices. Reuse the start day, account weekday order and independent month navigation for additional dates. Use the existing date grid’s arrow and page keys with Space to toggle. Keep the start distinct from additional occurrences. Empty choices display an inline error. Use explicit Last and signed weekday positions. Changing to Yearly switches an unavailable workday choice to By date. Keep the monthly workday action and all available variants free of Premium cues.

**Project owner review open** · Compare the actual nested picker in both languages, selected and disabled dates, repeated controls, keyboard, scrolling, reduced motion and focus return on equivalent private series when interactive access permits. The [plan](evidence/REPEAT2-01.json) remains blocked pending that review and lossless capture. Follow [unavailable-state escalation](ticktick-qa.md#resolve-an-unavailable-state).

## Task repeat anchors

**2027-01-01 · [REPEAT2-02](groups/REPEAT2.md#repeat2-02)** · TickTick 8.2.20 (922), English, connected, initially closed. Checked Inbox and Completed empty, Tags and Calendar Subscription expanded. Temporarily collapsed both. Verified a single private marker row and matching detail. Task → Set Date did not expose a separate dialog in this attempt. The task detail header did. In Duration, the Start and End times were one hour apart. All Day preceded On time and Repeat. Down reached the Repeat row. Clicking Repeat and using Space and Right yielded no identifiable nested anchor choices. Escape returned to the selected task. Verified the marker, Inbox and matching detail before moving only that task to recoverable Trash. Sidebar navigation initially stayed on Inbox. Restored the two sections and relaunched. Verified empty Inbox, both expanded sections and the marker in Trash. Returned to empty Inbox and restored both sections before quitting. No SQLite access or saved images.

**Provisional controls** · Keep Repeat below the reminder row. Use a compact picker for the scheduled or completion date, account-ordered weekday buttons and a separate ending action below Repeat. Show “after completion” in the date row and keep the summary’s occurrence number. The two fixed weekday sets use a disabled scheduled anchor. Hide inapplicable choices. No subscription cues.

**Project owner review open** · Check anchor labels, nested ending calendar, keyboard return, disabled states, spacing, focus and motion in both languages on comparable records. The reference adapter returned JPEG. The [plan](evidence/REPEAT2-02.json) stays blocked under the [unavailable-state procedure](ticktick-qa.md#resolve-an-unavailable-state) until the controls can be inspected and lossless matched capture works.

## Task occurrence scope

**2027-01-01 · [REPEAT2-03](groups/REPEAT2.md#repeat2-03)** · TickTick 8.2.20 (922), English, normal sync, initially closed. Confirmed empty Inbox and Completed and checked Tags and Calendar Subscription expanded. Collapsed both for the trial. A private Inbox task retained the daily expression in its title. The Task menu exposed Set Date, Clear Date and shortcuts including Set Tomorrow. Set Tomorrow produced a date beside the task. This did not establish that a rule had been created. The date label opened a dialog with Time, Reminder and Repeat in order. Pointer, Space and Right did not expose nested choices. Down selected the Repeat row and Return closed the dialog with the task title focused and the date unchanged. No verified scope prompt.

**Provisional Mac adaptation** · Use the visible date and the Calendar preview to reach occurrence edits. Keep scope choices together, describe a changed start with the old and new local dates and return focus to the invoking action on Cancel. Use only choices available under the TaskovskyNet rule. Omit subscription cues.

**Cleanup and owner review** · Rechecked the single marker, Inbox, selection and matching detail. Moved only that item to recoverable Trash. Initial sidebar navigation stayed on Inbox. After relaunch verified empty Inbox and both expanded sections, located the exact marker in Trash, restored Inbox and quit. No retained reference images or database access. The adapter still returned JPEG. [Both setups](evidence/REPEAT2-03.json) need a confirmed private repeating fixture, interactive scope choices, focus and geometry checks, and lossless matched capture. Revisit with the project owner under the [unavailable-state procedure](ticktick-qa.md#resolve-an-unavailable-state).

## Owned Calendar event scope

**2027-01-01 · [REPEAT2-04](groups/REPEAT2.md#repeat2-04)** · Inspected the connected English TickTick 8.2.20 (922) on this Mac. Initially closed. Verified Inbox empty, Tags and Calendar Subscription expanded on relaunch. List → Open Calendar showed the January 2027 heading. The adjacent toolbar buttons had no accessible event labels. File still offered Add Task, Search and Sync. The Window and Task menus exposed no owned event scope command. Checked keyboard and menu navigation. Restored the empty Inbox through List, checked both expanded sections and quit. No creation, integrated calendar access, record edits or retained frames. The window adapter still returned JPEG.

**Provisional controls** · Keep Calendar in the rail and the active month above the rows. Show one event row per occurrence, with its own keyboard target. Open the existing event sheet from the row. Reuse the date editor’s Repeat pattern, a scope sheet with a staged return to Save, row actions and Calendar filters for archive and recovery. No subscription UI.

**Project owner review open** · Check the actual Agenda selector, private event creation, Repeat, scope choices, archive and recovery with comparable private dates. The accessibility surface did not identify a safe private event destination. An external calendar is outside this test. Retry with the owner when the private route and its controls are observable. Check keyboard return and motion in both languages. Keep [all four setups](evidence/REPEAT2-04.json) blocked until reviewed and captured under the pilot.

## Calendar overlays

**2027-01-01 · [CAL2-01](groups/CAL2.md#cal2-01)** · Connected English TickTick 8.2.20 (922), initially closed. On relaunch the Inbox was empty with Tags and Calendar Subscription expanded. The List menu offered Calendar, Habit and Pomodoro. Opening Calendar displayed January 2027 with adjacent toolbar buttons lacking accessible labels. Tab left focus on the table. Window, Task and File offered no identifiable Calendar overlay switches. Opened Habit and Pomodoro from List. The latter showed its heading. Neither route exposed an identified Calendar layer or a private countdown destination. Restored Inbox through List, verified the empty state and both expanded sections, then quit. No edits, timers, check-ins, account changes or saved frames. The window adapter still returned JPEG.

**Provisional controls** · Use the Calendar rail selection, month heading and toolbar. Put Show countdowns in Calendar filters and the same switch in Calendar display options under Visibility. Use a native checkbox and Escape to close. Focus the first available control until the remaining display tabs are present. Give each visible occurrence its own keyboard target. Show a dismissible detail with title, remaining time, target in the owner’s zone and scrollable remark. Keep Close visible. Leave paid cues out of the interface.

**Project owner review open** · Recheck the interactive toolbar, private countdown, dated habit, focus record, layer switches, keyboard return, geometry and motion with the owner when these controls and comparable private data can be identified. Recheck both languages. Keep [both setups](evidence/CAL2-01.json) blocked pending that access and the lossless pilot.
