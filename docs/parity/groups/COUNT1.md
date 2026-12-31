# COUNT1 · Countdowns

P1 · Phase 5 · Fixture Habits and countdowns · [Tracker](../tracker.md#count1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/COUNT1.md)

Add the distinct countdown collection. Existing task due labels alone cannot represent it. Compute each card, smart-list appearance, calendar occurrence and reminder from the same countdown details.

**Windows and Core** · [CountdownPane.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Countdown/CountdownPane.xaml) · [CountdownEditor.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Countdown/CountdownEditor.xaml.cs) · [CountdownEditor.Holidays.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Countdown/CountdownEditor.Holidays.cs) · [CountdownCardFace.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Countdown/CountdownCardFace.cs) · [CountdownDetail.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Countdown/CountdownDetail.xaml.cs) · [CountdownDates.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/CountdownDates.cs) · [CountdownHoliday.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/CountdownHoliday.cs)

**Account integration points** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountCalendarOverview.swift](../../../Sources/Taskovsky/AccountCalendarOverview.swift) · [AccountRecords.swift](../../../Sources/TaskovskySync/AccountRecords.swift) · [AccountWallTime.swift](../../../Sources/TaskovskySync/AccountWallTime.swift)

Validate the countdown and calendar projections on the same IDs.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [CalendarPanels.swift](../../../Sources/Taskovsky/CalendarPanels.swift) · [TaskDueCountdown.swift](../../../Sources/TaskovskyDomain/TaskDueCountdown.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="count1-01"></a>

### COUNT1-01 · Switch between active and archived countdowns and choose a type

Switch active to archived and back, open the type chooser and cancel. Compare empty state, selection, choices and focus on a populated collection.

<details><summary>16 Windows case keys</summary>

`planning-countdown` · `ru-planning-countdown` · `planning-countdown-archived` · `ru-planning-countdown-archived` · `planning-countdown-collection-popup` · `ru-planning-countdown-collection-popup` · `planning-countdown-types-popup` · `ru-planning-countdown-types-popup` · `planning-countdown-100` · `planning-countdown-archived-100` · `planning-countdown-collection-popup-100` · `planning-countdown-types-popup-100` · `ru-planning-countdown-100` · `ru-planning-countdown-archived-100` · `ru-planning-countdown-collection-popup-100` · `ru-planning-countdown-types-popup-100`

</details>

<a id="count1-02"></a>

### COUNT1-02 · Create a birthday and show the age on its default card

Create a leap-day birthday with age enabled. Check icon, card text and next birthday before and after the anniversary. Reopen offline in a non-leap year.

<details><summary>6 Windows case keys</summary>

`planning-birthday-editor` · `ru-planning-birthday-editor` · `countdown-leap-card-100` · `planning-birthday-editor-100` · `ru-planning-birthday-editor-100` · `countdown-leap-card-125`

</details>

<a id="count1-03"></a>

### COUNT1-03 · Configure anniversary, holiday and countdown dates

Configure anniversary, holiday and ordinary countdown. Inspect day one, direction, recurrence, built-in moving holiday and preview for past, today, next year and zoned instant.

<details><summary>4 Windows case keys</summary>

`holiday-draft-date-100` · `holiday-draft-date-compact-100` · `holiday-draft-date-125` · `holiday-draft-date-compact-125`

</details>

<a id="count1-04"></a>

### COUNT1-04 · Pin, group, archive and restore a populated card

Pin and group two cards. Archive then restore one. Cancel deletion, confirm on the other and verify order and absence on a fresh profile.

Windows · `countdown-populated-grouping` · `countdown-populated-grouping-100`

<a id="count1-05"></a>

### COUNT1-05 · Save a dated remark in countdown detail

Enter a dated remark, cancel an edit and reopen the same card. Compare date, text, selected card and return to the collection.

<details><summary>4 Windows case keys</summary>

`countdown-dated-remark` · `countdown-dated-remark-wide-96` · `countdown-dated-remark-compact-96` · `countdown-dated-remark-compact-120`

</details>

<a id="count1-06"></a>

### COUNT1-06 · Show the countdown in smart lists and deliver one reminder

Seed a date four days ahead. Switch reminder lead from one to seven days, compare Today, Tomorrow and Calendar. Verify a single eligible alarm and no archived alarm after restart.

Windows · `birthday-lead-reminder` · `birthday-lead-reminder-100` · `birthday-seven-day-editor-100`
