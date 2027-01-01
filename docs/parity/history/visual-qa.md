# Visual QA permission check

[History](README.md) · [Utility](../../../Tools/TaskovskyVisualQA/README.md) · [Matched pilot](../ticktick-qa.md#comparison-pilot)

On 2027-01-01 at [d79437e](https://github.com/Mental-NV/Taskovsky/commit/d79437e108310c222dd7eb5b412d1956a7070b32), the installed helper passed signature verification and reported Screen Recording enabled on macOS 27.0.1 arm64. Accessibility access was off. The built-in display reported 1512 × 982 at 2×.

The window inventory and foreground checks rejected a changed companion ID and an inactive target. After rechecking, the helper saved two owner-private, opaque sRGB PNGs of one empty Taskovsky sign-in window at 400 × 620 points. Both 800 × 1240 images matched their metadata digests. The comparator found 136 differing pixels in the blinking insertion point. No mask was used. The temporary session was closed.

This was a capture diagnostic. It did not exercise TickTick, a date popover, a 1× display or the paired pilot. It earns no workflow or shared-check credit.
