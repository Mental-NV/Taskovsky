# Timeline

[Design index](README.md) · [Reference sessions](../ticktick-qa.md) · [Measurement rules](../verification.md#measurement-rules)

## Timeline tray

**Reference observation · 2027-01-01** · [LINE1-01](../groups/LINE1.md#line1-01), both setups. The Mac workflow implementer opened an existing synthetic QA project in English light on TickTick 8.2.20 (922). More shows a row of three layout icons. The third opened Timeline. More → Arrange tasks opened a white tray on the right below the ruler, with a bold heading, funnel, close button and two compact bordered rows. Close dismissed the tray. The [updated plan](../evidence/LINE1-01.json) includes this direct state. Verify filter behavior, drag feedback, Escape and the last item on new session-owned records. See the [session and cleanup](../history/README.md#connected-project-timeline).

**Mac implementation** · [Hosted checks](../history/README.md#timeline-tray-placement) used English light at 800 × 480 and Russian dark at 799 × 480 content points, 2×. A click still opens detail. Drag the same button five points to start an in-window gesture. Keep the task off the pasteboard. Focus the source for Escape. The disclosure group, 160 pt pinned lane, 204 pt side tray, bottom tray below 800 pt and date highlight are provisional Mac choices based on the Windows regression cases. No subscription cues or paid checks. These checks carry no reference score.

## Timeline navigation

**Reference observation · 2027-01-01** · [LINE1-02](../groups/LINE1.md#line1-02), both setups. On the [same build](#timeline-tray) a muted month and year led the row, with outlined Today and Day controls at the right. Previous and next chevrons flanked the numbered day ruler. Day opened a checked menu with Day, Week and Month. Use this [direct state](../evidence/LINE1-02.json). Keep Years as required by TaskovskyNet. Check alternate zoom routes and obtain design review before treating Years as unique. Verify the date picker, paging, focus and hover on a matched viewport.

**Mac adaptation** · [Native observations](../history/README.md#timeline-navigation) cover English light and compact Russian dark, 2×. Use the same AppKit popup control as account Calendar choices, a graphical date picker anchored to the range, accessible chevrons and Today. Put the range and Display below the scale controls when width is limited. Show the month at the anchor and on day one when weekday labels are hidden. Keep the full day cell as the date help target. The partial week and month headings occupy separate baselines when close together. Confirm actual tooltip placement in the packaged app.

## Timeline display

**Reference observation · 2027-01-01** · [LINE1-03](../groups/LINE1.md#line1-03), both setups. In the [same session](#timeline-tray) the project header had sort and More buttons. More showed Hide Completed and View Options. The latter opened a separate dialog with a task block color selector and Show Day of the Week checkbox. None was selected. List and Tag were visible in the menu and the explanatory text also named priorities. Escape dismissed the color menu. The dialog remained after the next Escape and closed via its red close button. Keep the TaskovskyNet Escape behavior. The [plan](../evidence/LINE1-03.json) separates this direct dialog from unverified combined display states.

**Mac adaptation** · The [window check](../history/README.md#timeline-display) uses an AppKit group selector next to Display. At 400 points in Russian it wraps with the range. A sheet keeps keyboard focus in Display and starts on color. Escape keeps changes and restores the Display button for Space. Keep 160 pt labels pinned during horizontal scroll. Place the week numbers under the date axis. At Months scale allow a second line when the page starts a day before the next week. Empty section headings remain visible. Group headings reject placement. Labels and bars select the same task for checklist dates. Check these choices against the actual reference before scoring.

## Timeline section actions

**Reference status · 2027-01-01** · [LINE1-03](../groups/LINE1.md#line1-03). The [project menu](#timeline-tray) showed Add Section in List. The Timeline menu instead exposed Arrange tasks. Verify the grouping menu and a section heading before comparing rename, insert or removal. These [states](../evidence/LINE1-03.json) remain blocked. No subscription cues or native exception.

**Mac adaptation** · Use a pinned heading and an ellipsis menu in the label lane. Double-click uses the same AppKit caption input as Board. The native button accepts Space and Return and regains focus after Escape from the name field. The name field sits above the grid so a 160 pt lane never clips the validation message or changes the drag targets. Keep the ruler and section names in separate accessibility containers. The [hosted checks](../history/README.md#timeline-section-actions) cover English light at 1024 × 768 and a compact Russian dark result at 400 × 520. The deletion sheet uses the same choices as the Windows column dialog.

## Timeline blocks

**Reference status · 2027-01-01** · [LINE1-04](../groups/LINE1.md#line1-04). TickTick 8.2.20 (922) reached the [project Timeline](../history/README.md#connected-project-timeline) through More and the third layout. The visible dates had no matching scheduled bars. For the [blocked states](../evidence/LINE1-04.json) use new marked private tasks within the visible dates. Inspect the grab area, clipped dates, hover, edge scroll, release and Escape. No Premium indicators or native exception.

**Mac adaptation** · Keep a second clickable title pinned in the 160 pt label lane. Use one gesture on the colored task bar. The last 8 pt of its actual end resize it. Dragging elsewhere preserves the day under the pointer even when the start is clipped. Dim the source and show the proposed span under the synchronized ruler. A heading or pinned lane clears the preview. A drag suppresses the click through release, including after Escape. Return and Space on the focused bar open detail. The [native checks](../history/README.md#timeline-block-movement) cover both sides of the tray breakpoint. Check keyboard return again after accessibility activation.
