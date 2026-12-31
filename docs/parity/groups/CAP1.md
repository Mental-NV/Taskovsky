# CAP1 · Quick Add

P0 · Phase 1 · Fixture Inbox and task editors · [Tracker](../tracker.md#cap1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/CAP1.md)

Reuse capture UI with one parser and an independent draft per entry point. Render token spans over literal text. Port SmartDate behavior using the same locale cases. Discard late URL or recognition results if the draft has changed.

**Windows and Core** · [Shell.QuickAdd.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.QuickAdd.cs) · [QuickTokenEditor.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/QuickTokenEditor.cs) · [Shell.CaptureRecognition.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.CaptureRecognition.cs) · [GlobalCaptureWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/GlobalCaptureWindow.xaml) · [BoardCaptureBox.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/BoardCaptureBox.xaml) · [SmartDateInput.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/SmartDateInput.cs) · [Replica.CaptureDefaults.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.CaptureDefaults.cs)

**Account path** · [AccountCaptureField.swift](../../../Sources/Taskovsky/AccountCaptureField.swift) · [AccountCaptureDate.swift](../../../Sources/Taskovsky/AccountCaptureDate.swift) · [AccountComposer.swift](../../../Sources/Taskovsky/AccountComposer.swift) · [AccountBoard.swift](../../../Sources/Taskovsky/AccountBoard.swift) · [CaptureDraft.swift](../../../Sources/TaskovskySync/CaptureDraft.swift) · [CaptureReference.swift](../../../Sources/TaskovskySync/CaptureReference.swift) · [CaptureMoment.swift](../../../Sources/TaskovskySync/CaptureMoment.swift)

**Other Apple references** · [QuickEntry.swift](../../../Sources/Taskovsky/QuickEntry.swift) · [App.swift](../../../Sources/Taskovsky/App.swift) · [TaskCreation.swift](../../../Sources/TaskovskyDomain/TaskCreation.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="cap1-01"></a>

### CAP1-01 · Accept, undo and cancel inline slash and priority tokens

Type a partial slash command. Choose High by click then keyboard, check priority 5 and literal remainder, Undo and Redo. Dismiss suggestions then cancel without an insert.

<details><summary>53 Windows case keys</summary>

`capture-commands` · `ru-capture-commands` · `capture-command-priority` · `ru-capture-command-priority` · `capture-accepted` · `capture-token-wide-slash` · `capture-token-wide-priority` · `capture-token-wide-redo` · `capture-token-wide-cancel` · `capture-token-compact-slash` · `capture-token-compact-priority` · `capture-token-compact-redo` · `capture-token-compact-cancel` · `ru-capture-token-compact-redo` · `capture-token-wide-accepted` · `capture-token-wide-undo` · `capture-token-compact-accepted` · `capture-token-compact-undo` · `ru-capture-token-wide-slash` · `ru-capture-token-wide-priority` · `ru-capture-token-wide-accepted` · `ru-capture-token-wide-undo` · `ru-capture-token-wide-redo` · `ru-capture-token-wide-cancel` · `ru-capture-token-compact-slash` · `ru-capture-token-compact-priority` · `ru-capture-token-compact-accepted` · `ru-capture-token-compact-undo` · `ru-capture-token-compact-cancel` · `capture-token-wide-slash-100` · `capture-token-wide-priority-100` · `capture-token-wide-accepted-100` · `capture-token-wide-undo-100` · `capture-token-wide-redo-100` · `capture-token-wide-cancel-100` · `capture-token-compact-slash-100` · `capture-token-compact-priority-100` · `capture-token-compact-accepted-100` · `capture-token-compact-undo-100` · `capture-token-compact-redo-100` · `capture-token-compact-cancel-100` · `ru-capture-token-wide-slash-100` · `ru-capture-token-wide-priority-100` · `ru-capture-token-wide-accepted-100` · `ru-capture-token-wide-undo-100` · `ru-capture-token-wide-redo-100` · `ru-capture-token-wide-cancel-100` · `ru-capture-token-compact-slash-100` · `ru-capture-token-compact-priority-100` · `ru-capture-token-compact-accepted-100` · `ru-capture-token-compact-undo-100` · `ru-capture-token-compact-redo-100` · `ru-capture-token-compact-cancel-100`

</details>

<a id="cap1-02"></a>

### CAP1-02 · Resolve Tomorrow from the inline date suggestions

Freeze the day near midnight. Accept Tomorrow, inspect the picker, remove and retype with recognition off. Compare saved all-day date and retained text in English and Russian.

<details><summary>48 Windows case keys</summary>

`capture-day-suggestions` · `ru-capture-day-suggestions` · `capture-date` · `ru-capture-date` · `capture-tomorrow-wide-suggestions` · `capture-tomorrow-wide-accepted` · `capture-tomorrow-wide-picker` · `capture-tomorrow-wide-removed` · `capture-tomorrow-compact-suggestions` · `capture-tomorrow-compact-accepted` · `capture-tomorrow-compact-picker` · `capture-tomorrow-compact-removed` · `ru-capture-tomorrow-wide-suggestions` · `ru-capture-tomorrow-wide-accepted` · `ru-capture-tomorrow-wide-picker` · `ru-capture-tomorrow-wide-removed` · `ru-capture-tomorrow-compact-suggestions` · `ru-capture-tomorrow-compact-accepted` · `ru-capture-tomorrow-compact-picker` · `ru-capture-tomorrow-compact-removed` · `capture-tomorrow-wide-suggestions-100` · `capture-tomorrow-wide-accepted-100` · `capture-tomorrow-wide-picker-100` · `capture-tomorrow-wide-undo-100` · `capture-tomorrow-wide-removed-100` · `capture-tomorrow-compact-suggestions-100` · `capture-tomorrow-compact-accepted-100` · `capture-tomorrow-compact-picker-100` · `capture-tomorrow-compact-undo-100` · `capture-tomorrow-compact-removed-100` · `ru-capture-tomorrow-wide-suggestions-100` · `ru-capture-tomorrow-wide-accepted-100` · `ru-capture-tomorrow-wide-picker-100` · `ru-capture-tomorrow-wide-undo-100` · `ru-capture-tomorrow-wide-removed-100` · `ru-capture-tomorrow-compact-suggestions-100` · `ru-capture-tomorrow-compact-accepted-100` · `ru-capture-tomorrow-compact-picker-100` · `ru-capture-tomorrow-compact-undo-100` · `ru-capture-tomorrow-compact-removed-100` · `capture-tomorrow-wide-undo-125` · `capture-tomorrow-compact-undo-125` · `ru-capture-tomorrow-wide-undo-125` · `ru-capture-tomorrow-compact-undo-125` · `ru-capture-tomorrow-wide-suggestions-workspace` · `ru-capture-tomorrow-compact-suggestions-workspace` · `ru-capture-tomorrow-wide-suggestions-workspace-100` · `ru-capture-tomorrow-compact-suggestions-workspace-100`

</details>

<a id="cap1-03"></a>

### CAP1-03 · Accept list and tag suggestions and paste a task link

Pick a spaced list and a nested tag. Paste a copied task address, then try an unresolved prefix. Verify destination, IDs, literal fallback and link after restart.

<details><summary>17 Windows case keys</summary>

`capture-inline-tag-in-workspace` · `ru-capture-destination-compact-list-100` · `capture-destination-wide-list-100` · `capture-destination-compact-tag-100` · `ru-capture-destination-wide-tag-100` · `ru-capture-destination-compact-tag-100` · `capture-destination-wide-tag-100` · `capture-destination-compact-list-100` · `ru-capture-destination-wide-list-100` · `ru-capture-destination-wide-list` · `capture-destination-wide-tag` · `capture-destination-compact-tag` · `capture-destination-wide-list` · `capture-destination-compact-list` · `ru-capture-destination-wide-tag` · `ru-capture-destination-compact-list` · `ru-capture-destination-compact-tag`

</details>

<a id="cap1-04"></a>

### CAP1-04 · Keep separate list and global capture drafts

Start ⌘N in a list and a separate menu bar draft. Cycle focus both ways, Escape and reopen each. Save one offline, lose its reply and recover exactly one item with the right description.

<details><summary>31 Windows case keys</summary>

`capture-window-empty` · `capture-window-title` · `capture-window-tab` · `capture-window-reopened` · `capture-global-empty` · `capture-global-title` · `capture-global-tab` · `capture-window-empty-100-en` · `capture-window-title-100-en` · `capture-window-tab-100-en` · `capture-window-reopened-100-en` · `capture-global-empty-100-en` · `capture-global-title-100-en` · `capture-global-tab-100-en` · `capture-global-empty-125-en-tray` · `capture-global-title-125-en-tray` · `capture-global-tab-125-en-tray` · `capture-window-empty-100-ru` · `capture-window-title-100-ru` · `capture-window-tab-100-ru` · `capture-window-reopened-100-ru` · `capture-global-empty-100-ru` · `capture-global-title-100-ru` · `capture-global-tab-100-ru` · `capture-window-empty-125-ru` · `capture-window-title-125-ru` · `capture-window-tab-125-ru` · `capture-window-reopened-125-ru` · `capture-global-empty-125-ru` · `capture-global-title-125-ru` · `capture-global-tab-125-ru`

</details>

<a id="cap1-05"></a>

### CAP1-05 · Apply capture defaults or override them from the toolbar

Set destination, priority, duration, reminder and tags. Override one capture via its toolbar. A fresh draft still inherits the saved defaults and insertion position.

<details><summary>8 Windows case keys</summary>

`capture-options` · `capture-options-compact` · `ru-capture-options` · `ru-capture-options-compact` · `capture-options-100` · `capture-options-compact-100` · `ru-capture-options-100` · `ru-capture-options-compact-100`

</details>

<a id="cap1-06"></a>

### CAP1-06 · Capture in a board column and retain the insertion point

Use the column add affordance between cards. Submit once, cancel the second draft and return focus to that column. Verify column ID and neighbor ranks on reload.

<details><summary>8 Windows case keys</summary>

`board-inline-draft` · `board-inline-draft-compact` · `ru-board-inline-draft` · `ru-board-inline-draft-compact` · `board-inline-draft-100` · `board-inline-draft-compact-100` · `ru-board-inline-draft-100` · `ru-board-inline-draft-compact-100`

</details>
