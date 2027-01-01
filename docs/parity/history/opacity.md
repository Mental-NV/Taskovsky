# Rejected picker diagnostics

2027-01-01 · [TIME1-01](../groups/TIME1.md#time1-01) · [EXIT-01 and EXIT-02](../groups/EXIT.md) · [Unchanged comparison plan](visual-qa.md#date-pilot-scope)

Based on `fd4517673c35dad854af30e940d483c1c14a58e0` with [utility tree](../../../Tools/TaskovskyVisualQA) `f3fd711a110ce56591c9ac98332be962872f7d49`. Unchanged [TaskovskyNet pin](../README.md#pinned-inputs). macOS 27.0.1 arm64, Xcode 27.3 and Swift 6.4.4.

## Verification

The [frame check](../../../Tools/TaskovskyVisualQA/Sources/TaskovskyVisualQA/Evidence.swift) rejects nonopaque input before encoding. It still compares every decoded sRGB byte. A refusal now identifies acquisition or PNG decode, nonopaque count, alpha range and inclusive top-left pixel bounds. It exposes no colors, text or rejected image.

- Eight [utility tests](../../../Tools/TaskovskyVisualQA/Tests/TaskovskyVisualQATests) passed. A lone alpha 254 pixel at (6, 1) failed. Adding two defects gave exactly three pixels, alpha 0–254, x 2–6 and y 1–3. A translucent 40 × 25 image failed on all 1,000 pixels.
- The separate release build passed strict signature checks. Two synthetic runs per scale produced the expected sizes, matching SHA256 metadata and owner-only files. Moving a real button by 12 pt changed 1,251 of 63,360 pixels at 1× and 4,491 of 253,440 at 2× on both runs. No masks.
- An earlier [three-window simulation](inbox-layout.md#capture-investigation) with the titled parent at 80% opacity still captured opaque frames at 1× with and without a popover material. The constrained 2× title bar case did not meet 1440 × 900 bounds.

## Retry

Launch Services reported Screen Recording enabled on the installed helper and disabled on the separate diagnostic build under `build/visual-qa`. The installed copy was left intact. No permission changes or TickTick actions. Recheck access for the exact diagnostic binary after macOS approval. Use [connected QA](../ticktick-qa.md#connected-reference-session) and inspect the [failing complete picker](inbox-repeat.md) under the original plan. No new paired measurements or gate credit.
