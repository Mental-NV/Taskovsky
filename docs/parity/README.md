# Taskovsky for Mac and iPhone

**Implementation target** · Mac reproduces the implemented behavior and appearance of the TaskovskyNet Windows client against its existing server. iPhone uses the same account and data engine within its current screens. This is a change specification. The [current Apple baseline](../README.md) describes the separate local workspaces and the first Mac account actions.

Start with [the execution sequence](roadmap.md) and [live tracker](tracker.md). Select one workflow ID, follow its group link for the actual Windows and Swift files, then run the [acceptance checks](verification.md). Existing Apple code is a starting point. No runtime results are claimed here.

| Decision | Specification |
| --- | --- |
| Where implementation starts and how to resume | [Roadmap and autonomous goal](roadmap.md) |
| Which behaviors to deliver | [44 groups, 173 workflows](tracker.md) and their individual group pages |
| Which client code to reuse or replace | [Shared Swift architecture](architecture.md) |
| How to authenticate, replicate, transfer files and share | [Sync protocol](sync-protocol.md) |
| What a write may change | [Payloads, commands and projections](data.md) |
| What users see and how they interact | [Desktop layout and input](desktop.md) and [media and window inventory](resources.md) |
| Which iPhone surfaces to connect | [Existing-screen compatibility](iphone.md) |
| What counts as complete | [Verification and counting](verification.md) and [six release checks](groups/EXIT.md) |

## Pinned inputs

| Input | Authority |
| --- | --- |
| [Mental-NV/TaskovskyNet at b4c6ce05](https://github.com/Mental-NV/TaskovskyNet/tree/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59) | Local `~/Projects/TaskovskyNet`, branch `master`. Server handlers, validators and migrations determine what the service accepts. Use `client/Core` and `client/Windows` for the effective client, default light appearance, interactions, local choices and defaults. |
| [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/taskovsky-specification.md) | Retain the original group IDs, workflow titles, priorities, fixture families, eight phases and five gates. Preserve six shared EXIT IDs separately. The Windows register records 173 behavior passes. Its screenshots, scores, blockers and exceptions relate to its own earlier comparison. |
| [Taskovsky at ffa49681](https://github.com/Mental-NV/Taskovsky/tree/ffa496810af6a3183722f2d9ffa5b1f6030ce905) | Apple starting point, Swift package, mobile project, tests and [documented limitations](../spec/ui-ux.md). Mac 14+ and iOS 17+. |
| [Case index](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/current.json) | 835 case entries across 164 workflows identify setups to reproduce. Nine workflows require fresh setups. A hash or an older source-form name cannot supply the visual reference. |

When inputs disagree, reproduce the running TaskovskyNet build from the pin with synthetic data. For a wire discrepancy follow the service and add a cross-client regression. For a visual discrepancy follow that Windows build, including supported empty and failure states. Record an actual product defect separately. Never make an unreachable upstream action a requirement. A changed pin requires an inventory and affected-case diff before changing scope.

## Product boundary

- Match account, offline, restore and permission behavior on an unchanged TaskovskyNet deployment. New installations reach v3 through normal registration. Existing v1 and v2 profiles keep their explicit upgrade choices.
- Use the Mac adaptations listed in [desktop](desktop.md) where macOS owns presentation or input. Otherwise match order, density, typography, control states, target geometry, interaction and effects. Preserve source labels such as “Windows widgets” in the register only.
- Support existing first-party sharing, owned events and courses, local desktop tools, print and connection checks. Do not add external calendar providers, attendees, provider imports, mail capture, cloud AI, third-party account or payment flows, MFA, password recovery, theme creation, push sync, manual conflict resolution, an update distribution service or live cross-device timer control.
- Maintain the iPhone shell and editing flows. Account entry and recoverable sync status are the minimum new controls. Do not extend desktop modules to new mobile destinations.
- Existing local Apple files remain intact and separate. No implicit upload, account merge, conversion of personal data or new import wizard. The service remains the owner of account state.

**Reading order for a new session** · [Roadmap](roadmap.md) → [tracker](tracker.md) → selected group → applicable protocol or UI chapter → [verification](verification.md). The baseline and the plan stay separate until each change is actually implemented.
