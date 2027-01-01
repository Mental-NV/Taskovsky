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
