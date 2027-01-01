# Board

[Apple behavior](README.md) · [Tests](testing/README.md) · [BOARD1](../parity/groups/BOARD1.md) · [CAP1](../parity/groups/CAP1.md)

## Account rules

[Personal boards](../../Sources/TaskovskySync/PersonalBoard.swift) use one column per saved section on active v3 boards. With no sections the board has one Unassigned column. Otherwise cards without a matching section display in the first column and keep their original section field. Open subtasks appear as individual cards. Column order uses the section rank and card order uses the card rank. Ties use the record ID.

A [Board move](../../Sources/TaskovskySync/PersonalBoardMove.swift) keeps the card ID, task order, parent and content. Moving between displayed columns also changes the section. Place the card before or after its neighbor using the complete destination order, including hidden closed cards. Dropping in an empty part of the column appends it. With no gap between adjacent ranks, redistribute peer ranks in steps of 268,435,456 before inserting. A stale source or a moved target cancels the write. The ordinary move rejects changes to repeating heads, including during redistribution.

Adding a card uses the selected section unless an accepted list token changes the destination. The Mac rechecks the list and section at save time. With placement support, the top or bottom preference applies to card order in the displayed column and sibling order among roots in the stored section. Active completed items still participate in ranking. Without placement support a column capture sets only the card rank at the top. If a rank reaches its limit, the Mac queues the necessary rank changes with the new task in one local transaction. It refuses to renumber linked series heads.

An active personal Board can rename a stored column even if List groups by another field. Check the heading, owner, current layout and original column before saving. A rename changes only the trimmed name. Keep the column ID, its order, all cards and their contents. Unassigned has no column to rename.

[Board display options](../../Sources/Taskovsky/AccountBoardDisplay.swift) are local to the Mac account profile and apply across its personal Boards. Start at 282 points with Task Time and the input box hidden. Use the due date when present, otherwise the start. Countdown counts civil days from today, including a due time at midnight on its actual date. Undated cards have no caption. Tags and dates remain visible when previews are hidden.

## Mac controls

On an active v3 [personal Kanban board](../../Sources/Taskovsky/AccountBoard.swift), scroll horizontally between columns and vertically through cards. Select a card to open a [writing sheet](tasks.md) attached to the Board window. Use the plus in a column header to open a title field just below it. A different column’s plus switches fields and keeps unfinished text on the open board. Use the calendar to select a day. Return accepts a suggestion or, with the suggestions closed, adds one card and leaves the field ready for the next. Escape dismisses suggestions first, then discards the visible draft and returns to its plus.

[Drag a card](../../Sources/Taskovsky/AccountBoardDrop.swift) to the upper or lower half of another card. An accent line shows the insertion point. Drop on the background of a highlighted column to move to its end. Hold near a viewport edge to scroll. Press Escape before releasing to cancel. Press Space on a focused card to open its details. Finish a column draft before moving cards.

Double-click a Board column name or choose **More → Rename**. The [section editor](../../Sources/Taskovsky/AccountTaskSections.swift) opens in the heading. Press Return to save or Escape to cancel. Correct a blank, duplicate or invalid name in place. Finish an open card draft before renaming.

Choose **More → View Options** above the Board. Set **Kanban Size** to Small (242 points), Medium (282) or Large (342). **Show Date by** switches between Task Time and Countdown. **Show Input Box** replaces each plus with a permanent field. Hiding the fields keeps their drafts while the board stays open. Escape in a field clears that column’s draft after closing any suggestions. The sheet applies changes immediately. Escape or Close dismisses it.
