# WIDGET1 · Windows widgets

P2 · Phase 6 · Fixture Desktop windows · [Tracker](../tracker.md#widget1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/WIDGET1.md)

Deliver all eight TaskovskyNet desktop surfaces as profile-bound AppKit panels. Compare floating behavior and hover with the corresponding TickTick controls where available. Store placement and settings locally. No iPhone widgets.

**Windows and Core** · [DesktopWidget.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Widgets/DesktopWidget.cs) · [WidgetSettings.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Widgets/WidgetSettings.cs) · [WidgetPane.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Widgets/WidgetPane.cs) · [WidgetEdgeDock.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Widgets/WidgetEdgeDock.cs) · [Shell.Widgets.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Widgets.cs)

**Account integration points** · [AccountWindow.swift](../../../Sources/Taskovsky/AccountWindow.swift) · [AccountShell.swift](../../../Sources/Taskovsky/AccountShell.swift) · [AccountClient.swift](../../../Sources/TaskovskySync/AccountClient.swift) · [ProfileReplica.swift](../../../Sources/TaskovskySync/ProfileReplica.swift)

Check panel lifetime and profile isolation before presenting any cached data.

**Other Apple references** · [App.swift](../../../Sources/Taskovsky/App.swift) · [WindowChrome.swift](../../../Sources/Taskovsky/WindowChrome.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="widget1-01"></a>

### WIDGET1-01 · Update task-list and Matrix widgets when a task changes

Open task-list and Matrix panels. Change title, priority, filter, sort, section and completion. Compare both panels to the workspace after offline replay.

**Capture needed.** Record the synthetic TaskovskyNet route and outcome. Capture the matching TickTick and Mac states or document the missing comparison and retry condition.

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
