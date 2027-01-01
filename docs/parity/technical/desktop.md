# Desktop layout, input and behavior

[Technical index](README.md) · [Plan](../README.md) · [Windows sizing and media](resources.md) · [Workflow tests](../tracker.md) · [Comparison method](../verification.md)

Implement the full TaskovskyNet command set. Use [locally installed TickTick](../ticktick-qa.md) for Mac layout and input, including hierarchy, typography, spacing, hit targets, selection, focus, gestures and feedback. Omit all indications of paid access. If TickTick shows a crown by a command, keep the command whenever TaskovskyNet implements it. If only an upgrade prompt is visible, apply equivalent TickTick control patterns and document the Mac adaptation.

Record and reuse build-specific [Mac design observations](../design/README.md). Trace each control to its signed-in owner before applying a measurement.

**How to read the measurements.** Windows dimensions, colors, breakpoints, placements and gesture timings below are regression inputs from the pinned client. For the Mac design, measure the actual TickTick state and record any necessary platform differences. Never infer a TickTick measurement from WPF. Keep TaskovskyNet validation, local preferences, command effects and persisted values independent of presentation.

Start in [ResponsiveLayout.swift](../../../Sources/TaskovskyCore/ResponsiveLayout.swift), [App.swift](../../../Sources/Taskovsky/App.swift), [PanelDivider.swift](../../../Sources/Taskovsky/PanelDivider.swift) and [WindowFloor.swift](../../../Sources/Taskovsky/WindowFloor.swift). Retain native editing and event bridges. Check the existing 62 pt rail, 215 pt default sidebar, 300 pt drawer, 382 × 580 floor and docking rules against measured Mac states.

## Window and split geometry

Compare TickTick and Taskovsky at equal content bounds in Mac points after accounting for system chrome. Record backing scale separately. Keep native traffic lights clear of the avatar, title and drag regions. Restore a visible frame on the current display. Keep the previous normal frame through maximize, full screen and monitor changes.

**Windows sizing sources** · [Shell.Frame.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Frame.cs) · [Shell.Tasks.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Tasks.cs) · [Shell.Settings.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Settings.cs)

In the Windows task list model, let W be workspace width and R = W − 50. Default shell 1140 × 780, minimum 400 × 400. Keep 50 for the rail. Clamp the remembered sidebar to 100–305, default 242 on v3. Its transparent splitter occupies 3. When visible at R ≥ 896, use min(saved, max(100, R − 635)). Never persist a temporary squeeze as the preferred width.

| Windows width W in DIPs | Navigation | List and detail |
| --- | --- | --- |
| 400–581 | Sidebar hidden. Header opens a 244-wide popover, height capped at 660 and visible work area. Offset 14 right and 60 down from the task area origin, then clamp. | List takes the remainder. Selected detail overlays from the right at min(310, task area width). |
| 582–945 | Dock the saved sidebar unless manually folded or in full search. | Continue the overlay policy. Manual folding releases list width without changing the 946 threshold. When shrinking across the threshold save a valid editor, fold it and retain its selection. Reopen from the row. |
| 946 and wider | Dock at the clamped width unless manually folded or searching. | Reserve detail even in its empty state. Minimum list 320 and detail 312. Split remaining space by detail-to-list ratio 0.8 initially. A 5-wide splitter overlays the detail edge. |

**Windows geometry checks** with default sidebar, normal list and no OS insets. At 581 the task area is 531. At 582 it is 287, so compact detail fills it. At 945 it is 650 with a 310 overlay. At 946 it is 651 and docked detail must clamp to 312, leaving 339. At 1140 it is 845, giving approximately 469 and 376. At 946 with a requested 305 sidebar the sidebar shrinks to 261 and returns to 305 when room permits.

- Full search substitutes a back action for sidebar controls. Calendar uses its own sidebar state. Matrix, Countdown, Habits, Focus, Summary, dedicated Board and Timeline surfaces must follow their hosts. Never apply a three-column task calculation globally. Independent task area below 640 may replace its list with detail. Immersive writing owns its surface.
- During splitter drag track absolute window coordinates, clamp continuously and preserve the opposite minimum. Use the native resize cursor, keyboard-accessible adjustment, no duplicate divider spacing. Save final ratio and manual fold per profile. A resize cannot change the underlying command or lose an invalid draft.
- Handle activation, move to another display, display removal, minimum height, full-screen entry and exit, rapid live resize and restoring a previously wider frame. Preserve selected ID, caret and top visible item plus offset. Recompute anchored panels on resize. Collapse, dismiss or reposition without leaving an orphan.

## Component measurements

Use the following Windows component inventory to set up the cases. Measure actual Mac controls, wrapping and overflow in TickTick before choosing final sizes. Keep every TaskovskyNet command reachable at compact and normal widths.

| Region | Layout cases and required actions |
| --- | --- |
| Account and loading | Vertically scrollable centered 318-wide form, 28 pt semibold heading, 32-high server, email and password controls. Sign in is default. Keep Register, Cancel while busy and Connection settings visible. During startup disable the rail until the account projection is usable. |
| Rail | Profile slot 64 high followed by 48-high feature buttons. Order Tasks, Calendar, configured optional modules, then Search. Respect the local Calendar visibility switch. The account orders up to four distinct optional entries from Matrix, Focus, Habits and Countdown. Footer holds sync, notification count and Help. Preserve selected and inactive states. At minimum height provide scrolling for overflowing controls without hiding the active command. |
| Sidebar | White canvas. Preserve source smart order, disclosure, folder indentation, count placement, archived and pinned treatment, filter and tag sections and row context actions. Use 30-high section headers, 14 pt list labels, 18–20 glyphs, 16 emoji. Show full clipped names via tooltip. |
| List head | Main margin left 16, top 32, right 21, bottom 19. Use the 20 pt heading followed by source sort and More controls. Detached header uses 20, 6, 21, 19. Remove only the area consumed by native window controls. |
| Capture | Minimum title row 39, text 14, plus glyph 16 in 22 slot, trailing menu 24. Description area grows from 56 to 180 then scrolls. Keep token highlight and suggestions aligned with the insertion point. A suggestion consumes Return before task submission. |
| Task rows | 18 left and 8 right content insets, 8 disclosure, 32 check lane, minimum main row 40, expanded preview minimum 60 where enabled. Leading color rule 3. Keep title flexible, metadata trailing, priority outline and grip visible on hover. Reuse rows by scoped ID. |
| Detail | Keep top date, status and parent controls, scrolling title, body, children, checklist, files and comments, and 44-high action footer. Adapt reading, editing, writing, detached and empty states. Never overlay action buttons onto the final editor line. |
| Popups and dialogs | Use the [window inventory](resources.md) for coverage. Anchor to the owning control, check direction in TickTick, flip and clamp to screen and owner. Scroll long text and options before moving footer actions. Default to Cancel for irreversible removal. Home, End and Page keys scroll long warnings without moving the selected action. |
| Guide and settings | Hide onboarding media under 650 width and on starter list selection. Otherwise split preview and choices and fit without clipping. Choices clamp 140–210. Account settings enter compact arrangement below 708 wide or 560 high. Keep the category list separate from the scrolling panel. |
| Secondary surfaces | Start a sticky at 254 × 228 with minimum 230 × 28 including folded state. Task More opens [detached detail](../groups/NOTE2.md#note2-05) at 406 × 320, minimum 404 × 300. Board detail starts at 450 × 368, minimum 320 × 280. Widget settings target 460 × 490, minimum 330 × 330 capped by work area. Restore per-profile pin, opacity, placement and open state. |

## Scroll ownership and gestures

Use horizontal and vertical wheel deltas, trackpad momentum and keyboard paging. Preserve native scroll direction. Check which headers and actions stay fixed as TickTick scrolls. Reach first and last row using keyboard and pointer with both overlay and always-visible scrollbars. Nested text views consume motion while scrollable. Pass unconsumed movement to the parent without double scroll. Clicking a scrollbar does not commit, select or drag the row beneath it.

- Keep sidebar, results, body editor, picker and detail offsets independent. When content above the viewport updates, preserve top visible ID and pixel offset. If removed, choose the next surviving neighbor. Reveal newly focused controls minimally. Do not reset scroll on sync, hover or progress updates. Restore per-window state locally.
- Keep Board on one horizontally and vertically scrolling canvas. Preserve column widths and input placement instead of fitting every lane. Timeline locks the 160 label region horizontally and moves labels vertically with bars. Anchor date and scale under the viewport when scrolling. Each Matrix quadrant owns its visible list, 38-high rows, 28 leading lane and 16 marker. Keep drag destinations aligned after a header swap.
- Calendar Day, MultiDay and Week share a synchronized date header, all-day band, time gutter and clipped hourly body. Default hour 44. Zoned Week uses 48 at the Windows 100% configuration. Extra zone columns are 56. Honor the plain Week early-hours fold through 07:00 into 32 where eligible. Show early entries and allow expansion. Use Agenda’s 740 or 1000 wide cutover depending on navigation. Honor date navigation on the wheel in views that implement it, suppress during a drag and avoid multiple steps from momentum.
- Month and MultiWeek allocate spans and overflow by cell capacity. Re-open overflow using the selected date and ID. Year drills into the selected date. Agenda retains chronological groups. Use the same projected occurrences in all views. Keep the task preview at most 404 wide with 24 total horizontal clearance. Anchor below or above the card according to space and fall back to the source constrained presentation when there is insufficient room.
- Test 0, 1 and thousands of seeded rows, collapsed and expanded groups, multiline Unicode and Russian, an oversized attachment, long work summary and dense events. Virtualize large lists and visible date spans. Never require scrolling the whole main window to reach a pane’s controls.

## Drag and drop contract

Trace allowed targets and command effects in `Shell.HierarchyDrag.cs`, `Shell.Board.cs`, `Shell.Timeline.cs`, `Matrix/MatrixActions.cs` and `Calendar/CalendarGestures.cs`. Check handle placement, hit regions, feedback and edge scrolling against TickTick. Use an AppKit dragging session or equivalent continuous SwiftUI bridge. Payloads identify origin session, revision, source view, ordered scoped IDs, drag mode and grip offset. Keep full task data out of public pasteboard formats.

1. A press selects or edits until the Mac movement threshold is crossed. Start only on eligible handles or regions. Exclude editor text, popups, check controls and locked state. Snapshot normalized root IDs and original selection. Render a drag image, count for multi-selection and a single live destination cue.
2. Hit test in current viewport coordinates, reevaluate on scroll, resize and sync. Show before or after line, permitted nesting, slot highlight, resized outline or prohibited cursor. A preview may update temporary layout only. Reject another origin, profile, stale version, illegal target, revoked scope or invalid combination.
3. On mouse-up validate again, ask for scope or destructive confirmation where required and commit the resulting command group once. Escape, invalid drop, drag exit, lost capture, window close, permission loss or canceled confirmation removes timers, highlights and placeholders. Preserve original data and the editable draft. Register Undo where the source offers it.

| Surface | Windows hit-test cases and TaskovskyNet effects |
| --- | --- |
| Hierarchy and checklist | Upper or lower row half selects insertion. Left of 20 requests root. Normal horizontal step is 40, reduced to 20 on leftward drag from the near-indent grip. Clamp to surrounding legal depth including branch height. Respect pinned boundaries and sorted groups. Scroll in the outer 16 every 160 ms. Checklist uses a 4-high insertion cue and its own conversion command. |
| Sidebar, sections and Board | Respect active parent, allowed list type and ownership. Preserve section rules. Board scrolls one line near a 24-point edge. Use half column width for column reorder and half card height for insertion. Preserve unrelated card order. |
| Timeline | Drag body to move, end grip to resize, keep grabbed day offset. Every 80 ms scroll proportionally in the outer 28 horizontally after labels and 20 vertically, up to max(4, day width / 6) and 12 respectively. Recalculate preview against current offsets. Keep feedback onscreen. |
| Matrix | Distinguish header swap from item reassignment. Evaluate all selected roots and folded descendants against destination rules. Reject an impossible whole proposal with no partial field writes. Persist grouping-specific order. |
| Calendar and Arrange | Retain grab offset and overlap lane. Round to the nearest quarter-hour with a forward tie. Timed end resize minimum 15 minutes. A zero-span all-day range with both endpoints moves to a 30-minute timed span. Keep due-only shape. Distinguish changing lanes from preserving time on a date grid. Clear invalid reminder anchors. Confirm recurrence scope before committing. |
| Calendar edge | In a timed viewport use a 24-point vertical band, 250 ms dwell, then 14 points every 100 ms. At the left after the gutter or right before scrollbar use 10 points and over 750 ms dwell to navigate. Reset on direction change. Show the snapped time and preview bounds continuously. |
| External files | Keep TaskovskyNet task and comment drops distinct. Measure their Mac targets where visible. Validate bytes, limits, ownership and image decoding before commit. Highlight only the intended parent. Native file URLs or bitmap data never decode as an internal drag. |

## Native adaptations and keyboard

The following mappings are starting points. Check the corresponding TickTick interaction, respect reserved Mac shortcuts and document deviations. Keep TaskovskyNet command availability and context, including shortcuts for actions with no visible counterpart.

| Windows convention | Mac implementation decision |
| --- | --- |
| Window controls, tray and taskbar | Native traffic lights, resizable NSWindow, Dock activation and menu bar item with the equivalent restore and capture actions. Close and Quit are distinct. Keep floating interactive widgets as panels. |
| Ctrl shortcuts | Use Command for New, Search, Command Menu, Sync, Print, date, Undo and Redo. Map Ctrl+1…9 to ⌘1…9 where applicable. Use ⌘, for Settings and retain G then S outside editors. Use Option for Alt where safe. Reserve ⌘M for Minimize and use ⇧⌘Return for Complete in the task context. Keep settings, menus and tooltips consistent. |
| Selection and menus | Command-click toggles, Shift-click ranges and Control-click or secondary click opens context menus. Preserve the anchor. Arrow keys, Home, End, Page keys, Tab, Shift-Tab, Space and Return follow focused controls. Do not intercept text, marked IME composition or a selector popup with global task commands. |
| Modal ownership | Use attached sheets for owner-bound confirmations and anchored popovers for pickers. Escape dismisses only the innermost transient, then restores focus. Cancel must not clear a staged outer date or submit an autosaved draft. |
| OS services | Keychain, system notifications, native open/save, pasteboard, spelling, emoji input and final print panel. Preserve Taskovsky’s own picker, preview, labels, command set and output where present. Translate platform names in visible copy. |

**Shortcut assignments.** Inventory the commands in [WorkspaceShortcuts.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/WorkspaceShortcuts.cs) and [GlobalShortcuts.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/GlobalShortcuts.cs) in separate tables in Settings. Initial Mac mappings use ⌘N, ⌘F, ⌘K, ⌘S and ⌘P for new task, search, command menu, sync and print. Use ⌘D and ⇧⌘D to set and clear a task date, and ⌥Delete to trash outside text fields. Use ⌥⇧T, ⌥⇧N and ⌥⇧I for Today, Next 7 Days and Inbox. Bind global Add, Show or Hide, Lock and Focus to ⌥⇧A, ⇧⌘E, ⌃⇧L and ⌥⌘P when available. Keep pin, new sticky and show or hide stickies assignable. Check for collisions with the existing Mac New List command and all system-reserved shortcuts. Show unsuccessful registrations as unavailable and keep the previous working mapping on failed reassignment.

Use visible keyboard focus, accessible names, logical traversal, readout of state and target-specific labels for icon-only actions. Respect reduced motion by using the same final state without animation. Measure opening, live resizing, hover, menus, disabled and failure states as well as settled frames. The comparison target is the default light appearance. Do not introduce an alternate appearance selector.
