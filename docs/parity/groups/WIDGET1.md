# WIDGET1 · Windows widgets

P2 · Phase 6 · Fixture Desktop windows · [Tracker](../tracker.md#widget1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/WIDGET1.md)

Deliver all eight live desktop surfaces as profile-bound AppKit panels so edits, floating behavior and hover match the source. Store placement and settings locally. No iPhone widgets.

**Windows and Core** · [DesktopWidget.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Widgets/DesktopWidget.cs) · [WidgetSettings.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Widgets/WidgetSettings.cs) · [WidgetPane.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Widgets/WidgetPane.cs) · [WidgetEdgeDock.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Widgets/WidgetEdgeDock.cs) · [Shell.Widgets.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Widgets.cs)

**Apple starting points** · [App.swift](../../../Sources/Taskovsky/App.swift) · [WindowChrome.swift](../../../Sources/Taskovsky/WindowChrome.swift)

## Acceptance on Mac

Run these checks with the [desktop rules](../desktop.md) and [verification matrix](../verification.md). Case names identify Windows setup and states. Recapture the running TaskovskyNet client for comparison.

<a id="widget1-01"></a>

### WIDGET1-01 · Update task-list and Matrix widgets when a task changes

Open task-list and Matrix panels. Change title, priority, filter, sort, section and completion. Compare both panels to the workspace after offline replay.

**Capture needed.** Seed this state in TaskovskyNet and record the Windows route and outcome before measuring the Mac version.

<a id="widget1-02"></a>

### WIDGET1-02 · Show a check-in in the individual, list and week habit widgets

Open single habit, habit list and week panels. Change date and correct one measurement. All three and the main strip reflect the same history after retry.

Windows · `widget-habit-week-checked` · `widget-habit-week-checked-100`

<a id="widget1-03"></a>

### WIDGET1-03 · Open Calendar, single-countdown and countdown-list widgets

Use Calendar, one countdown and countdown list. Verify date and unit display, activate the intended detail by ID, close one panel and leave others intact.

Windows · `widget-individual-countdown` · `widget-individual-countdown-100`

<a id="widget1-04"></a>

### WIDGET1-04 · Restore widget placement, pinning and open/closed state

Move, resize, edge dock and pin, set opacity from 20 to 100 in steps of five and try lock and auto-hide. Test hover, keyboard, settings Cancel and restart. A clean profile has its own desktop.

Windows · `widget-habit-week-pinned-settings-100` · `widget-habit-week-pinned-settings`
