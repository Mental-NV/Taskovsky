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

**Reference observation · 2027-01-01** · [LINE1-01](groups/LINE1.md#line1-01), both `timeline-scheduled-from-arrange` setups. The Mac workflow implementer checked TickTick 8.2.20 (922) in English. Inbox was empty after relaunch. The List menu exposed navigation destinations and File offered Add Task, Search and Sync. Neither established a Timeline tray. Inbox controls did not establish the private project's view choices. Appearance, content bounds, scale, gestures and equivalent tray states remain unverified. Next inspect the view chooser in an isolated private project with a confirmed recoverable cleanup path. Keep the [plan](evidence/LINE1-01.json) blocked until the equivalent is observed or a design review resolves it.

**Mac implementation** · [Hosted checks](phase-0.md#timeline-tray-placement) used English light at 800 × 480 and Russian dark at 799 × 480 content points, 2×. A click still opens detail. Drag the same button five points to start an in-window gesture. Keep the task off the pasteboard. Focus the source for Escape. The disclosure group, 160 pt pinned lane, 204 pt side tray, bottom tray below 800 pt and date highlight are provisional Mac choices based on the Windows regression cases. No subscription cues or paid checks. These checks carry no reference score.

## Timeline navigation

**Reference status · 2027-01-01** · [LINE1-02](groups/LINE1.md#line1-02), both `timeline-day-month-boundary` setups. The Mac workflow implementer found no verified date ruler, scale control or date picker in the [checked TickTick 8.2.20 (922) entry points](#timeline-tray). A task’s due-date popover does not establish project navigation. Check the private view chooser, click and hover targets and focus in a recoverable fixture. Keep [these states](evidence/LINE1-02.json) blocked.

**Mac adaptation** · [Native observations](phase-0.md#timeline-navigation) cover English light and compact Russian dark, 2×. Use the same AppKit popup control as account Calendar choices, a graphical date picker anchored to the range, accessible chevrons and Today. Put the range and Display below the scale controls when width is limited. Show the month at the anchor and on day one when weekday labels are hidden. Keep the full day cell as the date help target. The partial week and month headings occupy separate baselines when close together. Confirm actual tooltip placement in the packaged app.

## Timeline display

**Reference status · 2027-01-01** · [LINE1-03](groups/LINE1.md#line1-03), both `timeline-display-settings` configurations. The [connected Inbox observation](#timeline-tray) does not establish a matching project view, group menu, checklist or color choice. Keep the [plan](evidence/LINE1-03.json) blocked. Check the private project chooser and keyboard entry points on TickTick 8.2.20 (922) after establishing recoverable cleanup. No Premium cues, price-based feature omissions or native exception.

**Mac adaptation** · The [window check](phase-0.md#timeline-display) uses an AppKit group selector next to Display. At 400 points in Russian it wraps with the range. A sheet keeps keyboard focus in Display and starts on color. Escape keeps changes and restores the Display button for Space. Keep 160 pt labels pinned during horizontal scroll. Place the week numbers under the date axis. At Months scale allow a second line when the page starts a day before the next week. Empty section headings remain visible. Group headings reject placement. Labels and bars select the same task for checklist dates. Check these choices against the actual reference before scoring.
