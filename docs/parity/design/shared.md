# Shared controls

[Design index](README.md) · [Reference sessions](../ticktick-qa.md) · [Measurement rules](../verification.md#measurement-rules)

## Shared controls

The [live trial](../history/README.md#connected-ticktick-pilot) used TickTick 8.2.20 (922) in English. The [prepared Inbox](../history/README.md#connected-inbox-readiness) showed that collapsing navigation hides the sidebar while the profile rail remains. Check newly expanded sections after relaunch. These observations supply no qualified frame measurements.

| Control and Mac owner | Observed in TickTick | Next check |
| --- | --- | --- |
| Navigation · [AccountSidebar](../../../Sources/Taskovsky/AccountListViews.swift) and [shell](../../../Sources/Taskovsky/AccountShell.swift) | A rail and a separate sidebar outline. Inbox has a count. Lists and tags expand. A crown appears by the profile. | Omit the crown and its focus target. Measure rail, outline spacing, section disclosure, separator drag limits and compact behavior under [NAV1](../groups/NAV1.md). |
| Task row · [AccountPanel](../../../Sources/Taskovsky/AccountPanel.swift) | Inbox has an Add task field and rows containing a button and title field. | Measure row height, title baseline, completion target, indentation, selection and keyboard navigation with synthetic rows. Verify task identity after reordering. |
| Detail header · [AccountPanel](../../../Sources/Taskovsky/AccountPanel.swift) | Selecting a task permits opening Due Date from detail. The same task remained selected after Escape. | Check anchor bounds, text truncation, compact overlay, focus return and the next Space or Tab. |
| Date popover · [AccountTaskDatePanel](../../../Sources/Taskovsky/AccountTaskDate.swift) | Date and Duration above four icon shortcuts, six calendar weeks, circular day selection, Time, Reminder, Repeat, then Clear and OK. | Measure placement, icon targets, selected day, footer spacing and dismissal. Check both display edges, year change, localized names and keyboard access. |
