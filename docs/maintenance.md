# Maintaining the guides

[Source map](README.md) · [Session procedure](parity/goal.md) · [Current checkpoint](parity/checkpoint.md)

## Where changes belong

| Content | Owner |
| --- | --- |
| Behavior working in the app | [Feature chapter](spec/README.md) with separate data rules and controls |
| Reusable fixture and test steps | [Testing guide](spec/testing/README.md) |
| Scope, pin and delivery order | [Parity index](parity/README.md) and [roadmap](parity/roadmap.md) |
| Reachable command, expected result and Apple owner | Matching [group and workflow](parity/tracker.md) |
| Observed TickTick UI and intentional adaptations | [Design chapter](parity/design/README.md) |
| Current blockers, retry events and next actions | Replace the [checkpoint](parity/checkpoint.md) |
| Status, reviewed results and frozen plans | [Register](parity/tracker.md) and [evidence protocol](parity/evidence.md) |
| Earlier runs, superseded decisions and corrections | [History index](parity/history/README.md), with raw evidence stored privately |

Use one home for each requirement. Link to it from related workflows. Prefer one feature family per chapter and about 2,000 words or fewer. Keep structured registers and technical contracts together where splitting would obscure dependencies. Update the relevant index and group links when adding a chapter. Never require a full journal read to resume.

Keep stable paths and anchors referenced by reviewed plans. Preserve the group heading, setup keys, register title and column contracts enforced by the [checker](../scripts/check_parity.py). Store a plan under its workflow ID and review changes before capture. Never change a plan to fit a result.

## Validate before publishing

From the repository root with the pinned sibling TaskovskyNet checkout, run

```sh
python3 -B docs/check.py
git diff --check
git diff --cached --check
```

The first command checks local Markdown links, anchors and reachability from the project README. It checks TaskovskyNet source paths and line ranges against the pinned checkout, then runs the parity inventory and evidence audit. It does not fetch external pages. Review the file list, workflow labels, changed links, pin and archive references. Compare audit totals to the pre-edit run for a structural change. Documentation changes confer no runtime or release credit. Follow the [publishing procedure](parity/goal.md#record-and-publish).
