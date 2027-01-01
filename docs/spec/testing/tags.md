# Test cases · Tags and smart lists

[Fixture setup](fixtures.md) · [Recipes](README.md) · [ORG2](../../parity/groups/ORG2.md) · [NAV2](../../parity/groups/NAV2.md)

## Pick tags

The tag picker fixture uses the tag-picker directory created by `--duplicate` or `--tag-picker`. Verify that only the red card keeps DeckLights after restart, the other tag records remain and both cards retain their original Markdown and checklist.

## Reorder and remove tags

With `--tag-removal` or `--duplicate`, move Mechanical above Electrical, cancel a drag, drop it back and move it up again. Download the order into a fresh installation. Cancel deletion of Electrical, then confirm and lose one reply. Verify the replay, two task updates, retained parent and filter, and a second clean download.

## Merge tags

The tag-merge fixture comes from `--duplicate` or `--tag-merge`. Cancel once, merge Harbor into Navigation offline, reopen, lose the accepted reply, then compare the retry, a clean sign-in and the server snapshot. Verify the destination’s title order and the child, filter, series, defaults, summary and matrix references.

## Edit tags

The tag editor test registers a disposable account, creates a parent and two children offline, cancels and saves edits, captures a task in both levels, drops a successful reply and reopens. Check one task in the parent and compare the tag and task payloads through another session.

## Assigned to Me

The Assigned to Me test creates a separate owner and viewer. Use the same task ID in two joined lists and the personal Inbox. Confirm reassignment, membership loss with the order sheet open, and offline readback without a write to either joined list.

## Replace Inbox

The `inbox` subdirectory or `--inbox` starts with Inbox and Dispatch desk only. Cancel the staged and immediate replacement, confirm Dispatch desk, restore offline and capture Record parcel manifest there. Replay a lost receipt. Verify both original projects, one task and the exact captureDefaults payload through an independent read.

## Pins

The `pins` subdirectory or `--pins` starts with Completed empty. Pin it, sort by title, lose the accepted reply, unpin and pin again offline, move Trash before it, hide and restore Completed, then reopen. Check both pins, the saved sort, two completed IDs in manual order after moving a task, and the original project order.

## Dated views

The `smart` subdirectory or `--smart` alone adds a default list, bottom overdue placement, hidden and archived examples, and tasks around midnight on November 29–30, 2026. Compare the eight views on each side, undo completion, capture on Tomorrow and drop the first accepted reply. Check that the restored default-list task has the November 30 date and the buoy description and other fields are unchanged.
