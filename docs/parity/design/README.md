# Mac design reference

[Source hierarchy](../README.md#pinned-inputs) · [Desktop rules](../technical/desktop.md) · [Reference sessions](../ticktick-qa.md) · [Measurements](../verification.md#measurement-rules)

Use these chapters for observed TickTick controls and provisional decisions. Prior session cleanup and capture limitations are in [history](../history/README.md). Keep presentation in the Mac target. TaskovskyNet determines commands, defaults, permissions, enabled states and writes. Remove paid indicators, their allocated space and accessibility stops. Omit controls for unsupported functionality. Keep Taskovsky branding and use [approved resources](../technical/resources.md).

- [Map features, gestures and Premium exclusions](mapping.md)
- [Shared controls](shared.md)
- [Task and note writing](writing.md)
- [Date picker and task repeats](scheduling.md)
- [Timeline](timeline.md)
- [Saved filters](filters.md)
- [Eisenhower Matrix](matrix.md)
- [Calendar](calendar.md)

## How to record a control

Use the relevant feature chapter. Keep one entry per control and variant. Record the TickTick build, workflow and case, locale, appearance, content size, scale, owner and dated evidence. Record sizes and edges in content points, text style and baseline, icon bounds, insets, gaps, corner radius, colors in sRGB, hover, selection, disabled and error states. Include focus order, accessible names and roles, hit targets, gestures, transitions and reduced motion. Measure both sides of a breakpoint. Recheck on a reference update.

Label live observations, measured values and intentional Mac differences separately. Leave unknowns open. The [Windows sizing tables](../technical/desktop.md#window-and-split-geometry) provide regression inputs. Never fill a missing TickTick value from those tables or from existing Swift constants. Link to a private, verified evidence bundle for measured values. Reuse an observed pattern only where it applies. Each workflow still needs its own route, result and checks.
