# Test cases · Lists, sections and Board

[Fixture setup](fixtures.md) · [Recipes](README.md) · [VIEW1](../../parity/groups/VIEW1.md) · [BOARD1](../../parity/groups/BOARD1.md) · [TASK2](../../parity/groups/TASK2.md) · [CAP1](../../parity/groups/CAP1.md)

## Capture and move a note

For [NOTE1-01](../../parity/groups/NOTE1.md#note1-01), use the `notes` child of `--duplicate` or seed it with `--notes`. Point `TASKOVSKY_DISPOSABLE_FIXTURE` at the parent and `TASKOVSKY_ACCOUNT_CAPTURES` at a private empty directory. Run `swift test --disable-sandbox --filter testNoteListCaptureMoveBoardAndReplay` once per seed. Check an inherited and redirected list, Escape, a blank title, rejected destinations and an offline restart. Move Dock bearings into Berth, move Depth log directly, switch to Board, lose a reply and replay. Run `node scripts/check-parity-notes.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/notes"`. Expect four revisions and eleven full records including the original Markdown bytes and reminder.

For a separate signed-app run, seed another directory with `--notes`. Use the same reader against it with `--initial` before editing, `--captured` after adding Dock bearings in Dock notebook, `--moved` after a direct move to Harbor reference and `--direct` after switching that list to Board. Verify three writes, a null column, the saved board after relaunch and the distinct controls of Dock bearings and Radio checks.

## Convert a task and undo

For [NOTE1-02](../../parity/groups/NOTE1.md#note1-02) seed the `note-conversion` child with `--note-conversion` or `--duplicate`. Set the two paths above and run `swift test --disable-sandbox --filter 'TaskConversionTests|testConvertTaskFromDetailBatchUndoAndReplay'`. Check detail validation, ordered steps, Markdown, reminders, invalid groups, stale and oversized writes, batch Cancel and Undo, restart and a lost response. Run `node scripts/check-parity-notes.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/note-conversion" --conversion-replay`. Expect nine revisions across three identities and fifteen complete records.

Use a fresh seed for the packaged app. Open Harbor reference and show completed tasks. Check zero writes with `--conversion-initial` after Escape and selection cancellation. Convert Water samples to a note. Expect one revision with `--converted` before and after restart. Convert back and use `--reversed` to check a type-only second revision. On a separate seed, using Undo immediately after the first conversion should pass `--undo` and restore the entire closed task.

## Change priority on a mixed selection

For [TASK3-01](../../parity/groups/TASK3.md#task3-01), seed the `batch-priority` child with `--batch-priority` or `--duplicate`. Set the two paths above. Run `swift test --disable-sandbox --filter 'BatchPriorityTests|testBatchPrioritySelectionCancelClosedRowsAndLostReceipt'`. Use `node scripts/check-parity-notes.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/batch-priority" --batch-replay` to check exactly the open and closed task edits, with every other field unchanged.

In a fresh signed session open Watch register. Select B and extend to C. Verify the count, priority controls and unavailable conversion. Check the same reader with `--batch-initial` after Escape, `--batch-medium` after choosing Medium, and `--batch-reset` after clearing priority. Confirm only B changed, Cancel clears both highlights and the saved value survives relaunch.

## Set and clear dates on a mixed selection

For [TASK3-01](../../parity/groups/TASK3.md#task3-01) use a fresh `--batch-date` or `--duplicate` fixture and the two paths above. Run `node scripts/check-parity-notes.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/batch-date" --batch-date-initial`. Require zero revisions and four complete records. Run `swift test --disable-sandbox --filter 'BatchPriorityTests|testBatchDate'`. Verify arrow navigation, Escape, Space to reopen, pointer selection, Return and shortcuts. Check stale and interrupted selection, due-only and overnight dates, clock changes and overflow.

Repeat the reader with `--batch-date-replay` after the offline relaunch, lost response and retry. Expect two all-day starts on 2026-03-09 (Buoy and Horn), then three clears including B-done and its reminder. Require exactly five revisions and all four final records, including the protected description. Use a separate seed to check Command-D, Shift-Command-D, both menus, resize, outside dismissal and restart on the packaged app.

## Bold and slash headings

For [NOTE2-01](../../parity/groups/NOTE2.md#note2-01), create a fresh `writing` child with `--writing` or `--duplicate`. Use the parent as `TASKOVSKY_DISPOSABLE_FIXTURE` and a separate empty private directory for `TASKOVSKY_ACCOUNT_CAPTURES`. Run `swift test --disable-sandbox --filter 'MarkdownFormatTests|testWritingBoldAndSlashHeading'`. Check selection, one Undo for slash replacement, invalid UTF-16 boundaries, dark compact layout, persistence, offline restart and lost reply. Run `node scripts/check-parity-notes.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/writing" --writing-replay` and require a single revision and both complete records.

Use a separate fresh account in the packaged app. Save Logbook. Select all, open Format and click Bold. Undo and Redo. Go to the end, press Return and type a slash. Escape keeps the slash. Delete and retype it, choose Heading 2 and type Readings. Pause to sync after each committed change. Reopen and check the literal content and both styles. Check Escape without editing, selection after a command, paste and keyboard shortcuts separately.

## Lists in the writing area

For [NOTE2-02](../../parity/groups/NOTE2.md#note2-02), seed a new `list-writing` directory with `--list-writing` or use the child of `--duplicate`. With the parent in `TASKOVSKY_DISPOSABLE_FIXTURE`, run `testWritingListSelectionPlainPasteChecksUndoAndReplay`. Read the child with `node scripts/check-parity-notes.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/list-writing" --list-replay`. Check one content revision and all five full records.

On another account verify `--list-initial`. Select both check states in Survey checklist. Toggle the first and press Escape before save. Copy both lines of Observations. Select Salinity signal in Salinity log. Paste, Undo and Redo. After each action wait for sync. Select both lines before each command. Number them, apply bullets, then use Check Item. Click the first checkbox. Go to the end and use Toggle Check. Select both, press Tab and Undo. Verify the two checked lines on relaunch. Check `--list-steps` for exactly ten revisions and unchanged Survey, Observations and Sample bottles. Inspect keyboard focus, dark compact layout and the localized strip. Keep paired reference results separate.

## Insert and follow task links

For [NOTE2-03](../../parity/groups/NOTE2.md#note2-03), seed a fresh `task-links` child with `--task-links` or use `--duplicate`. Verify `node scripts/check-parity-notes.mjs "$D/task-links" --links-initial`. With the parent as `TASKOVSKY_DISPOSABLE_FIXTURE`, run [testWritingTaskLinksCancelResolveAndReplay](../../../Tests/TaskovskyMacTests/AccountTaskLinkTests.swift). Verify `--links-replay` for one revision, two links, a literal suffix and all eleven records. Check revoked access, invalid selections and protected syntax in the [shared tests](../../../Tests/TaskovskySyncTests/MarkdownLinkTests.swift).

In a separate account, copy Mooring beta using More. Paste in Harbor link notes. Open the raw link. Select the URL, press ⌘K, reject an invalid URL and save a labeled link. Reopen, edit and cancel. Rename, follow and remove, keeping the name. Check the full search picker with Survey and Radio, then the typed picker with `See [[moor`. Exclude archived and trashed targets. Down and Return choose beta. Undo restores the query. Redo and choose completed by pointer. Escape on ` [[alpha` preserves the literal query. Reopen, follow and verify the stored source independently. Keep TickTick addresses out of these profiles.

## Insert emoji and correct spelling

Seed `--writing-actions` and run [the editor tests](../../../Tests/TaskovskyMacTests/AccountWritingActionTests.swift). Check ranges, exact composed sequences, capitalization, Ignore in two editors, a stale action, eight distinct suggestions, empty results and Undo. After offline save and a dropped reply, verify a fresh profile and run [the independent reader](../../../scripts/check-parity-notes.mjs) on the child folder with `--actions-replay`. Only the note should change.

On another profile use English input and open Inspect the tide chart. Check the selection before and after cancelling Insert Emoji. Search for 👩🏽‍🏫 and press Return. Wait for save. Put the caret in `incorect` and press Control-Return. Choose `incorrect`, wait for save and Undo. Keep the glyph. Repeat the correction with the pointer. Check the saved note and profile preferences after restart. Run the reader with `--actions-steps` to verify four revisions and all four records. Check narrow and dark layouts, the context menu shortcut, Random and Reset, text composition and accessibility separately.

## Restore a series

With `--section-restore` or `--duplicate`, delete Morning shift and restore Inspect the wharf before syncing. Reject a missing list and repeated submission. Lose a successful reply and verify the removal replays before the restore uses the new series version. Compare all original images.

## Remove a section

With `--section-removal` or `--duplicate`, cancel a List section deletion, keep closed tasks, trash a second section’s unpinned members, move Board items to another column and trash a pinned card. Verify replay and compare the linked task, series template, retained child and Markdown note after a fresh download.

## Transfer a section

With `--section-transfer` or `--duplicate`, verify both stale membership rejections and their exact replays before connecting. Move Soundings from List to Board and back. Retry a lost receipt. Compare column, child, parent, completed and pinned tasks on a clean download.

## Section names

With `--section-names` or `--duplicate`, cancel a List section name, reject empty, duplicate and reserved characters, create and move a section, rename another and add a task through a heading. Switch layouts, restore a folded group, replay a lost reply and compare all columns and untouched task fields.

## Inbox layouts

For Inbox layouts, seed a fresh private directory’s `layouts` child with `--layouts` or take the child from `--duplicate`. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to the parent and `TASKOVSKY_ACCOUNT_CAPTURES` to an empty directory. Run `swift test --disable-sandbox --filter testInboxLayouts` once per seed. Reject a blank title, cancel, switch List → Board → Timeline offline and reopen with Weeks selected. Repeat the lost request. Download into a clean profile, check Timeline with Days, then switch back to List. Compare all eight images with an independent reader. Only the Inbox version advances from 1 to 4. Inspect the March boundary and both 799 and 800 point hosts. Run `--filter testProjectLayout` for stale, unsupported, range and midnight cases.

## Board positions

For Board card positions, seed the `board-ranks` child of a fresh private directory with `--board-ranks` or use the child from `--duplicate`. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to the parent and `TASKOVSKY_ACCOUNT_CAPTURES` to an empty directory. Run `swift test --disable-sandbox --filter testBoardRankInsertion` once per seed. Check the held insertion line, column highlight, Escape, Space, restart and title edit. Re-read the v3 snapshot independently. Only B-move reaches version 6, with rank 1536 and title Inspect outer breakwater. Run `--filter testBoardMove` for dense ranks, hidden peers, repeating heads and stale targets.

## Column names

For Board column names, use a separate `board-columns` child seeded with `--board-ranks` or use `--duplicate`. Set the same two environment variables and run `swift test --disable-sandbox --filter testBoardColumnRename` once per seed. Check double-click, Escape, blank, duplicate and reserved names, Return, canceled transfer and removal, lost response and clean download. Independently compare all seven images. Only B-watch changes to Morning watch at version 2. Recheck `testSectionTransferKeyboardSearch` and `testSectionRemovalChoices` with their own fixtures.

## Board display

For Board display options, seed the `board-options` child with `--board-options` or use `--duplicate`. Set the same two environment variables and run `swift test --disable-sandbox --filter testBoardDisplay`. With the presentation clock on 2026-03-02, check 282 → 242 → 342 points, paired badges, due-only and midnight captions, hidden drafts, Escape, stale controls and offline restart. The new local profile should start at Medium. Independently check all ten server images for exact equality.

## List display

For list display, seed a fresh private directory’s `display` child with `--display` or use the one from `--duplicate`. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to the parent and `TASKOVSKY_ACCOUNT_CAPTURES` to an empty directory. Run `swift test --disable-sandbox --filter 'testSidebarCountsCanExcludeNotes|testListDisplaySettings'`. Compare the same four All rows with counts hidden, including notes and tasks only. Check the closed title and its first body line in Second station and All. Compare a separate snapshot with all seven records in `display/populated.json`.

## Completed pages

For completed pages, seed the `completed-pages` child of a fresh private directory with `--completed-pages` or use the child supplied by `--duplicate`. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to the parent and `TASKOVSKY_ACCOUNT_CAPTURES` to an empty directory. Run `swift test --disable-sandbox --filter testCompletedPages`. Inspect Inbox counts 5, 55 and 57, the selection and the folded and hidden states. At 55 select receipts 57 and 56, scroll down, extend through 03 and scroll back. Check a single highlight below the heading, the count 55 and anchor 57. Shrink the range and cancel without writes. Test gaps and scope boundaries with `swift test --disable-sandbox --filter testBatchHighlightStops`. Look for one completion in Second station. Compare a separate snapshot against all 61 records in `completed-pages/populated.json`.

## Scoped order

For scoped list order, seed a fresh private directory’s `scoped-order` child with `--scoped-order`, or use the child created by `--duplicate`. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to the parent and `TASKOVSKY_ACCOUNT_CAPTURES` to an empty directory. Run `swift test --disable-sandbox --filter testScopedOrder`. Inspect the two Berth check rows in both directions, the reset list and the independent Today date heading. Check a separate v3 snapshot for five project writes and one Today write. Compare all seven original records, including versions and description bytes, with `scoped-order/populated.json`. Reseed before repeating the test.

## Write in immersive and separate views

Use a fresh `writing-views` child from `--duplicate` or seed it with `--writing-views`. Run [the independent reader](../../../scripts/check-parity-notes.mjs) on the child with `--views-initial`, run [the window regression](../../../Tests/TaskovskyMacTests/AccountWritingViewTests.swift) with its parent as `TASKOVSKY_DISPOSABLE_FIXTURE`, then use `--views-replay`. Expect three revisions and ten complete records. The saves before opening and on closing are distinct.

- In Logbook reference, select the second line. Open Format and the first corner button. Replace the selection with `Measured in immersive view`, Undo, Redo, shrink to 400 pt and append ` after resize`. Escape must keep the draft and selection. Reopen the view using the corner button. Check the active editor and cursor.
- Open More → Open in New Window. Repeating the action must return the same window. Blank the title and try ⌘W and quit. Check that validation keeps the window open. Cancel, append a newline and `Confirmed in separate detail` to the body. Resize and switch the main selection. Close and reopen after restart. Check the saved frame belongs to this profile and record only.
- In Tidal observations go to the end, enter immersive writing and append ` verified` on the last line. In both views the checked final line must clear the toolbar. Save and close an older dirty editor. Check its exact source in Parked drafts. Test protected content, archived list, Trash, Board ownership, offline relaunch, lost sync reply, retry and fresh download.

## Toggle inline styles

Seed a fresh `inline-writing` child with `--inline-writing` or use `--duplicate`. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to the parent and `TASKOVSKY_ACCOUNT_CAPTURES` to an empty private directory. Run [the reader](../../../scripts/check-parity-notes.mjs) against the child with `--inline-initial`, then `swift test --disable-sandbox --filter 'testInlineWriting|MarkdownFormatTests'` and the reader with `--inline-replay`. Require exactly one highlighted Salinity log revision and eight complete records.

In a separate seed open Range highlight and select all. In Salinity log apply each of the six [commands](../../parity/groups/NOTE2.md#note2-06) to the same phrase. Inspect selected markers, button state, rendering off the line, Undo, Redo, removal and the next typed letter. Try a composed character, a word, the space after it, stacked delimiters and a slash. Cancel a pending edit. Check stale selection, protected content, archived list, denied edit and no change to the other records. Repeat via More on a compact editor and the full strip on a wide page. For `--inline-steps` use a separate fresh account. Save Bold, Undo, Redo and remove. Apply and remove italic, underline, strikethrough and code. Finish with highlight. Wait for each save. Require 13 revisions and the other seven records unchanged after relaunch. Verify an offline restart, lost reply, retry and fresh sign-in.

## Insert blocks

Seed a fresh `block-writing` child with `--block-writing` or use `--duplicate`. Run [the reader](../../../scripts/check-parity-notes.mjs) on that child with `--block-initial`. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to the parent and `TASKOVSKY_ACCOUNT_CAPTURES` to an empty private directory. Run `swift test --disable-sandbox --filter 'testBlockWriting|MarkdownBlockTests'` and read back with `--block-replay`. Require six revisions and eight complete records.

On a separate seed inspect the two Harbor observations notes by body. Leave the Before the test sample unchanged. In Watch the gauge, follow [NOTE2-07](../../parity/groups/NOTE2.md#note2-07). Save Quote, an empty Code Block at the end, the text `pressure = 42`, Horizontal Line at the end, Undo and reinsertion. Wait for each save. Use the same reader. Check the exact caret, line breaks, six revisions, unmodified sample, unrelated data and access after restart. Try compact More, Escape, stale selection, denied changes, typed slash, composition, offline restart, dropped receipt and retry. Inspect longer fences, literal URLs and checkboxes, unclosed fences, wrapping, dark appearance, reduced motion and both locales.

## Edit web links

Seed a fresh `web-writing` child with `--web-writing` or use `--duplicate`. Run [the reader](../../../scripts/check-parity-notes.mjs) on the child with `--web-initial`. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to its parent and `TASKOVSKY_ACCOUNT_CAPTURES` to a private empty directory. Run `swift test --disable-sandbox --filter 'testWebWriting|MarkdownLinkTests'`. Read back with `--web-replay`. Check five revisions and all eight full records.

On a second seed select all of Tide web link, open ⌘K, verify URL focus, fill the URL, select the name and Escape. In Harbor observations select only Tide log below the divider. Reject `invalid`, then save `https://example.invalid/tide`. Reopen, change the name and cancel. Reopen and save Buoy data at `https://example.invalid/data(v1)`. Remove Link, Undo, relaunch and remove again. Allow each change to sync. Check focus and exact source after each step, including angle brackets and unchanged line endings. Repeat the readback.

Exercise [alternate routes](../../parity/groups/NOTE2.md#note2-08) separately. Test a slash, empty name, mailto, escaped brackets, unsupported source, lost permission, stale content, composition, offline relaunch, missing receipt and retry. Check English and Russian errors, button fit, focus and selection in light and dark appearance, compact windows and reduced motion.
