# Mapping TaskovskyNet actions to Mac controls

[Design index](README.md) · [TickTick QA](../ticktick-qa.md) · [Escalation](../ticktick-qa.md#resolve-an-unavailable-state)

## Decide which states to compare

Start with the workflow ID. Trace the entry point, handler and resulting command in the pinned Windows client and Core. Check the server validator, capability and persistence rules where applicable. Record the expected effect, rejected inputs, permission checks and local or synced ownership. A case name, string, asset or unreachable control alone cannot establish a feature.

| TaskovskyNet evidence | What TickTick shows | Mac decision |
| --- | --- | --- |
| Implemented | A comparable workflow | Match its layout, controls, feedback, focus, gestures and timing. Verify the effect against TaskovskyNet. |
| Implemented | A supported control with a crown or other Premium cue | Keep the control and action. Omit the cue, its space, tooltip and accessibility announcement. Use TaskovskyNet permissions for enabled state. |
| Implemented | Paywall, inaccessible state or uncertain equivalent | Keep the full action. Adapt the presentation using observed TickTick controls. Mark the unobservable state blocked with its retry condition. |
| Implemented | Demonstrably unique TaskovskyNet function or macOS-owned panel | Document the evidence, approve native criteria before testing, run twice and keep the surrounding comparable content direct. |
| Absent | Any feature, free or paid | Leave it out, including its menu entry, setting, data type and navigation route. |
| Unconfirmed | Any | Trace the missing TaskovskyNet path before adding functionality. Record the exact prerequisite and retry condition. |

Apply the [direct, native or blocked criteria](../verification.md#five-gates-per-mac-workflow) before measurement. Check the following cases.

- **Profile and avatar** · Show the TaskovskyNet identity without a Premium crown, badge, empty badge slot or subscription announcement. Keep the profile menu accessible.
- **Commands** · If TickTick marks a supported menu command as paid, find it by pointer and keyboard in Taskovsky, invoke it without an upgrade step and verify its TaskovskyNet result. Check for stray tooltips, upsells, paid locks and extra focus stops.
- **Access denied** · Repeat with a role that lacks permission where applicable. Preserve TaskovskyNet’s denial and confirm no write occurred.

Use synthetic records in the authorized TickTick account and separate disposable accounts for TaskovskyNet. Do not purchase, unlock or simulate entitlements. If a required state cannot be reached in its declared mode, mark the comparison blocked and continue its implementation and independent tests. Keep incidental Premium differences visible in original frames and report them separately. Never mask a paid cue, edit the reference or drop a difficult state to raise a score.

If a gesture in TickTick would produce a different write, preserve TaskovskyNet’s command, validation and result. Record how the Mac control makes that result clear. Keep defects separate from intended behavior. For example, map the visible Timeline tray controls and their drag feedback. Verify task ID, project, date and the absence of a write on cancellation using [LINE1-01](../groups/LINE1.md#line1-01) and its TaskovskyNet handlers.
