# Visual QA permission check

[History](README.md) · [Utility](../../../Tools/TaskovskyVisualQA/README.md) · [Matched pilot](../ticktick-qa.md#comparison-pilot)

On 2027-01-01 at [d79437e](https://github.com/Mental-NV/Taskovsky/commit/d79437e108310c222dd7eb5b412d1956a7070b32), the installed helper passed signature verification and reported Screen Recording enabled on macOS 27.0.1 arm64. Accessibility access was off. The built-in display reported 1512 × 982 at 2×.

The window inventory and foreground checks rejected a changed companion ID and an inactive target. After rechecking, the helper saved two owner-private, opaque sRGB PNGs of one empty Taskovsky sign-in window at 400 × 620 points. Both 800 × 1240 images matched their metadata digests. The comparator found 136 differing pixels in the blinking insertion point. No mask was used. The temporary session was closed.

This was a capture diagnostic. It did not exercise TickTick, a date popover, a 1× display or the paired pilot. It earns no workflow or shared-check credit.

## Two-display check

On 2027-01-01 at [fcbc46b](https://github.com/Mental-NV/Taskovsky/commit/fcbc46b8445172ccbe6c93b768823c8b97ffbdae), the installed utility reported Screen Recording access. Displays measured 1920 × 1080 at 1× and 1512 × 982 at 2×. Both synthetic self-tests passed. The 12 pt button shift changed 1,251 of 63,360 pixels at 1× and 4,491 of 253,440 at 2×. Permissions were 0700 on the private directories and 0600 on the files.

The connected TickTick 8.2.20 (922) Inbox was empty. Collapsing Tags and Calendar Subscription hid private labels. Unrelated counters remained with all sidebar groups collapsed. Smart Lists and Appearance did not expose a verified count-only switch. Rechecked Inbox after Settings, restored the initial expansion and quit. No records or settings changed. No reference frame was saved. Retry the [pilot](../ticktick-qa.md#comparison-pilot) when the clean labels and counts can be matched and the configuration plan has been reviewed and frozen.

## Folded Inbox

On 2027-01-01 the control immediately left of Inbox in TickTick 8.2.20 (922) hid the entire lists pane. The empty Inbox, Add task field, detail area and rail remained, with no unrelated counts or labels visible. The accessibility outline still exposed hidden rows. Inspect the actual window before saving any image. Use [Hide lists](../../../Sources/Taskovsky/AccountPanel.swift) on the Mac and check the rail separately. Keep the crown out of Taskovsky and leave the difference unmasked.

Restored the original sidebar and both expanded groups, verified the empty Inbox and quit. No records changed and no comparison frames were saved. A separate window trial confirmed a complete 1024 × 768 frame at 2× with the Inbox empty. The zoomed frames reached 1512 × 862 at 2× and 1920 × 1050 at 1×. The utility also listed a 66 × 20 window at the title bar while the controller was active. Identify it and verify the exact window set after the controller leaves. Do not discard companions, crop or substitute a zoomed frame. No picker or matched pair was captured.

After relaunch restored the Inbox, expanded sections, built-in display and original 1337 × 702 size. Window origin moved from (72, 101) to (61, 33). Quit with no data changes. Retry with a reviewed plan, safe control of frame position and size, matching locale and clock, both seeded records and the whole picker. Run native keyboard tests separately from desktop interaction.

On the next launch the smart-list order had changed. A drag in the upper lists area can reorder Inbox instead of moving the window. Restored the exact original order, including a hidden row temporarily displayed to do so. Reinstated its visibility setting. Confirmed the original order, expansion and empty Inbox on relaunch. Avoid dragging anywhere in the sidebar. Three consecutive inventories showed the same 66 × 20 companion over the traffic lights. Its bounds match the visible screen-control badge. Recheck its identity after input and account for it in both windows without exclusions.
