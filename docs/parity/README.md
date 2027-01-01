# Taskovsky for Mac and iPhone

**Mac target** · Implement every feature in pinned TaskovskyNet and preserve its behavior. Use locally installed TickTick for Mac as the UI and UX reference. Omit Premium indicators such as crowns, upgrade prompts and paywalls. Never gate a TaskovskyNet action by TickTick’s plan or add TickTick-only functionality. The iPhone keeps its existing screens and uses the shared account and data engine. The [Apple baseline](../README.md) describes the current apps.

Start with [the roadmap](roadmap.md) and [tracker](tracker.md). Select a workflow, trace its TaskovskyNet handlers, check [TickTick UI mapping and session scope](ticktick-qa.md) and run the [acceptance checks](verification.md).

| Decision | Specification |
| --- | --- |
| Where implementation starts and how to resume | [Roadmap and autonomous goal](roadmap.md) |
| Which behaviors to deliver | [44 groups, 173 workflows](tracker.md) and their individual group pages |
| How to prepare a safe Mac UI reference | [TickTick build, Premium exclusions, connected session and cleanup](ticktick-qa.md) |
| Which client code to reuse or replace | [Shared Swift architecture](architecture.md) |
| How to authenticate, replicate, transfer files and share | [Sync protocol](sync-protocol.md) |
| What a write may change | [Payloads, commands and projections](data.md) |
| What users see and how they interact | [Observed Mac controls](mac-design.md), [desktop layout and input](desktop.md) and [media and window inventory](resources.md) |
| Which iPhone surfaces to connect | [Existing-screen compatibility](iphone.md) |
| How to plan and audit a case | [Evidence and candidate checks](evidence.md) |
| What counts as complete | [Verification and counting](verification.md) and [six release checks](groups/EXIT.md) |

## Pinned inputs

| Input | Authority |
| --- | --- |
| [Mental-NV/TaskovskyNet at b4c6ce05](https://github.com/Mental-NV/TaskovskyNet/tree/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59) | Local `~/Projects/TaskovskyNet`, branch `master`. Server handlers, validators and migrations determine what the service accepts. Use `client/Core` and `client/Windows` for reachable commands, business rules, permissions, data effects, local choices and defaults. |
| [Installed TickTick for Mac](ticktick-qa.md#identify-the-installed-build) | Local `/Applications/TickTick.app`, observed 8.2.20 (922). Use the [authorized current account with sync allowed](ticktick-qa.md#connected-reference-session) and unique synthetic records. Observe hierarchy, layout, typography, control states, keyboard, focus, gestures, scrolling and transitions. |
| [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/taskovsky-specification.md) | Retain the original group IDs, workflow titles, priorities, fixture families, eight phases and five gates. Preserve six shared EXIT IDs separately. The Windows register records 173 behavior passes. Its screenshots, scores, blockers and exceptions relate to its own earlier comparison. |
| [Taskovsky at ffa49681](https://github.com/Mental-NV/Taskovsky/tree/ffa496810af6a3183722f2d9ffa5b1f6030ce905) | Apple starting point, Swift package, mobile project, tests and [documented limitations](../spec/ui-ux.md). Mac 14+ and iOS 17+. |
| [Case index](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/current.json) | 835 case entries across 164 workflows identify setups to reproduce. Nine workflows require fresh setups. A hash or an older source-form name cannot supply the visual reference. |

When inputs disagree, reproduce ambiguous behavior on the pinned Windows build with synthetic data. Use the client for feature outcomes. For a wire discrepancy follow the service and add a cross-client regression. Never make an unreachable upstream action a requirement. Record defects separately. A changed TaskovskyNet pin requires an inventory and affected-case diff before changing scope.

Follow the TickTick interaction for equivalent states, including empty and error states. Document any adaptation needed to preserve the command. If the counterpart is unavailable, implement the full TaskovskyNet feature using observed TickTick patterns and Mac conventions. Test it and record the comparison gap. Only demonstrated TaskovskyNet-specific states and OS-owned panels can use [approved native review](verification.md#five-gates-per-mac-workflow). Access problems stay blocked. Never add a TickTick-only feature or copy a paywall. A TickTick update requires rechecking affected visual evidence and leaves feature scope unchanged.

## Product boundary

- Match account, offline, restore and permission behavior on an unchanged TaskovskyNet deployment. New installations reach v3 through normal registration. Existing v1 and v2 profiles keep their explicit upgrade choices.
- Use the [Mac adaptations](desktop.md) where macOS owns the surface or a supported action has no visible equivalent. Retain inherited Windows labels only for tracing the register and implementation. Use Taskovsky branding and approved resources.
- Support existing first-party sharing, owned events and courses, local desktop tools, print and connection checks. Do not add external calendar providers, attendees, provider imports, mail capture, cloud AI, third-party account or payment flows, MFA, password recovery, theme creation, push sync, manual conflict resolution, an update distribution service or live cross-device timer control.
- Maintain the iPhone shell and editing flows. Account entry and recoverable sync status are the minimum new controls. Do not extend desktop modules to new mobile destinations.
- Existing local Apple files remain intact and separate. No implicit upload, account merge, conversion of personal data or new import wizard. The service remains the owner of account state.

**Reading order for a new session** · [Roadmap](roadmap.md) → [tracker](tracker.md) → selected group → [TickTick QA](ticktick-qa.md) → [Mac design](mac-design.md) → applicable protocol or UI chapter → [verification](verification.md). The baseline and the plan stay separate until each change is actually implemented.
