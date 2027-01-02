# NOTE2 · Writing and links

P1 · Phase 4 · Fixture Inbox and task editors · [Tracker](../tracker.md#note2) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/NOTE2.md)

Treat stored Markdown as authoritative. Map displayed selections to UTF-16 source ranges and keep unsupported syntax verbatim. Test content equality on Windows after every Apple edit.

**Windows and Core** · [MarkdownEditor.xaml.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs) · [MarkdownEditor.FormatMenu.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.FormatMenu.cs) · [MarkdownEditor.Links.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.Links.cs) · [MarkdownEditor.WritingActions.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.WritingActions.cs) · [TaskDetail.Writing.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Writing.cs) · [TaskDetail.Windows.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Windows.cs)

**Account integration points** · [AccountDescriptionField.swift](../../../Sources/Taskovsky/AccountDescriptionField.swift) · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [PersonalTaskText.swift](../../../Sources/TaskovskySync/PersonalTaskText.swift) · [WireValue.swift](../../../Sources/TaskovskySync/WireValue.swift)

Keep the original source bytes outside the edited range.

**Other Apple references** · [RichBodyEditor.swift](../../../Sources/Taskovsky/RichBodyEditor.swift) · [TaskDetail.swift](../../../Sources/Taskovsky/TaskDetail.swift) · [RichTextRender.swift](../../../Sources/TaskovskyCore/RichTextRender.swift) · [RichBodyEdit.swift](../../../Sources/TaskovskyDomain/RichBodyEdit.swift)

## Acceptance on Mac

[Acceptance rules](../verification.md#five-gates-per-mac-workflow) · [Apple baseline](../../spec/README.md) · [Design](../design/writing.md)

<a id="note2-01"></a>

### NOTE2-01 · Apply bold to selected text and insert a slash-command heading

Bold a range, undo and redo, then use slash heading insertion. Verify surrounding delimiters, caret and the literal saved source.

**Pinned handler map**

- [Detail Format](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Reading.cs#L46-L85) → [adaptive commands](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Writing.cs#L19-L61) and [editing shortcuts](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L114-L151) → active account detail in [AccountPanel](../../../Sources/Taskovsky/AccountPanel.swift) and [AccountDescriptionField](../../../Sources/Taskovsky/AccountDescriptionField.swift). [AccountWriting](../../../Sources/Taskovsky/AccountWriting.swift) binds them to [source edits](../../../Sources/TaskovskySync/MarkdownFormat.swift). Focus, menus, pending slash, selection and Undo are local to the item.
- [Toggle](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L153-L173) selects the replacement including both delimiters. [Slash](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.FormatMenu.cs#L24-L69) opens at the caret only on a typed slash at the start or after whitespace. Escape leaves it literal. Picking a heading removes the slash and applies [Lines](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L206-L231) in a single Undo. Check the [desktop sequence](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7658-L7677) including Redo.
- [MacAccount](../../../Sources/Taskovsky/MacAccount.swift) debounces the active personal detail. [PersonalTaskText](../../../Sources/TaskovskySync/PersonalTaskText.swift) supplies the original task key, version and changed source to the normal conditional save. Check [service limits](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L13-L128) on content and encoded payload independently. Selection, unsupported sources and dismissed choices must never issue formatting writes.

<details><summary>4 Windows case keys</summary>

`task-format` · `task-format-100` · `task-format-compact-selection-100` · `task-format-compact-selection-125`

</details>

<a id="note2-02"></a>

### NOTE2-02 · Edit lists, checkboxes and pasted text in the writing area

Paste multi-scalar Unicode, indent numbered and bullet lines and toggle two checkboxes by pointer and keyboard. Undo and reload. Task checklist progress does not change.

**Pinned handler map**

- [Unicode paste and tab settings](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L28-L45) and [pasting handler](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L103-L114) → [account description](../../../Sources/Taskovsky/AccountDescriptionField.swift). Insert Unicode text in place, keep line endings, ignore rich clipboard flavors and group the edit for Undo.
- [Command bindings](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L142-L145) → [Lines](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L206-L231) → [shared source edits](../../../Sources/TaskovskySync/MarkdownFormat.swift). Keep indentation and number from one. Clear matching lists when every selected prefix already matches. Keyboard Toggle check maps the exact checked dash prefix to unchecked, and everything else to checked. Tab indents selected rows by four spaces.
- [List item parser](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownPresentation.cs#L174-L184) → [checkbox handler](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownPresentation.cs#L356-L375) → [writing controls](../../../Sources/Taskovsky/AccountWriting.swift). Attach checkbox identity to the UTF-16 marker offset and replace only the state character after checking the live marker and write permission. Strike through checked text. Keep this separate from [task checklist conversion](../../../Sources/TaskovskySync/PersonalChecklistConversion.swift).
- The [Survey selection](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7711-L7739) has two independent check states. The [desktop sequence](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7911-L7960) changes only content. Save through [MacAccount](../../../Sources/Taskovsky/MacAccount.swift) and [PersonalTaskText](../../../Sources/TaskovskySync/PersonalTaskText.swift) with the [same service limits](#note2-01). Compare the original checklist, status, progress and untouched records by identity.

Windows · `writing-checklist-selection` · `writing-checklist-selection-100`

<a id="note2-03"></a>

### NOTE2-03 · Insert and follow a task link

Insert a copied task address and use the double-bracket picker, cancel and choose. Edit display text, copy, follow and remove. Check current origin and account before resolving.

[State plan](../evidence/NOTE2-03.json) · [Reference controls](../design/writing.md#task-links)

**Pinned handler map**

- [Detail More](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Windows.cs#L28-L40) and [context menu](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.Links.cs#L105-L137) → [Mac detail More](../../../Sources/Taskovsky/AccountTaskProperties.swift), [row menu](../../../Sources/Taskovsky/AccountTaskMove.swift) and [writing editor](../../../Sources/Taskovsky/AccountWriting.swift). Copy the trusted task URL. Keep ordinary [description paste](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L103-L114) literal. Only [Quick Add](../../../Sources/TaskovskySync/CaptureReference.swift) uses the pinned [capture transformation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.TaskWindows.cs#L60-L71).
- [Address and parser](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.TaskWindows.cs#L21-L38) → [read the current account](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Stickies.cs#L19-L26) using the task ID even after a move. Verify origin, path, query and credentials before resolving. Distinguish personal and [shared IDs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/FilterConditions.cs#L8-L12). No network fetch to resolve an internal address.
- [Search picker and suggestions](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.TaskWindows.cs#L40-L80) → [ReviewEntities](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.SharedReview.cs#L30-L45) and [shared reviews](../../../Sources/TaskovskySync/SharedReview.swift). Offer nonblank active titles in unarchived lists. Match case-insensitive substrings. Sort open first, then by localized title. [Type at the caret](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.Links.cs#L139-L228) after whitespace or at the start of a line using `[[` or `【【`. Wrap arrows, accept with Return or click, dismiss with Escape and keep the literal query. Recheck the exact range and resolve the selected ID again. [Insert at selection](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L75-L80) as one Undo.
- [Find a link](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownPresentation.cs#L42-L51) → [Insert, edit and remove](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.Links.cs#L17-L93). Preserve escaped text and delimiters. With a caret immediately after a link, edit that link. Reject an invalid URL in place. Cancel restores the selection. Remove keeps the displayed text. Require unchanged original content before replacing.
- [Follow](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.TaskWindows.cs#L81-L107) only after target resolution and successful source save. Missing and trashed tasks are unavailable. [OpenTaskInWorkspace](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Tasks.cs#L262-L279) → [MacAccount](../../../Sources/Taskovsky/MacAccount.swift) and [navigation](../../../Sources/Taskovsky/AccountNavigation.swift). Reveal the current project and expand ancestors for an open task. Select the appropriate history for a closed task. Keep shared tasks in their own scope. List invitation handling belongs to sharing.
- Check the [offline sequence](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7339-L7445) and [selected task link](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7748-L7761). Compare source bytes after cancel, save, Undo, Redo, reopen and follow using the same [service limits](#note2-01). Keep unrelated fields and records unchanged.

<details><summary>4 Windows case keys</summary>

`writing-task-link-selection` · `writing-task-link-selection-100` · `writing-task-link-selection-compact-125` · `writing-task-link-selection-compact-100`

</details>

<a id="note2-04"></a>

### NOTE2-04 · Use emoji and spelling actions from the editor

Insert a composed emoji beside styled text. Use a spelling suggestion on a fixture word and Undo. Preserve the emoji and selection boundary.

Windows · `writing-spelling-menu` · `writing-spelling-menu-100`

[State plan](../evidence/NOTE2-04.json) · [Reference controls](../design/writing.md#emoji-and-spelling)

**Pinned handler map**

- [TaskDetail](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.xaml.cs#L195-L204) → [personal account description](../../../Sources/Taskovsky/AccountDescriptionField.swift). Only offer writing commands in a writable v3 task or note. Hide them for archived, trashed, update-required or protected source.
- [Editor context menu](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.WritingActions.cs#L16-L79) → [AppKit editor](../../../Sources/Taskovsky/AccountWriting.swift). Use the pointer or keyboard offset on its line. Check only that word in the input language. Offer up to eight distinct suggestions and Ignore. Ignore is per editor and case insensitive. Recheck the word at its original offset. Replace once, leave the caret at the end and return focus. Keep the [spelling switch](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/ReminderSchedule.cs#L176-L191) on by default and persist changes in [account navigation](../../../Sources/Taskovsky/AccountNavigation.swift), never the task payload.
- [Insert emoji](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.WritingActions.cs#L81-L96) → [same catalog picker](../../../Sources/Taskovsky/AccountListIconPicker.swift) as list icons. [Search, skin tone and recents](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ProjectIconPicker.xaml.cs#L192-L240) share the 12 latest distinct choices with lists. Random previews an option without closing. A confirmed glyph [replaces the selection](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L75-L80). Return focus on dismissal. Escape retains the previous source.
- [Spelling case and joined glyph exercise](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7762-L7806) → [same content save, limits and replay](#note2-01). Preserve exact unrelated bytes and the selected record through cancellation, Undo, correction and restart.

<a id="note2-05"></a>

### NOTE2-05 · Edit in immersive and separate detail views

Switch immersive, compact and detached detail while editing. Retain selection, caret, scroll and unsaved draft. Closing a second view does not replace a newer edit.

<details><summary>4 Windows case keys</summary>

`note-immersive-active-caret` · `note-immersive-active-caret-100` · `note-long-immersive-bottom-100` · `note-long-immersive-bottom-125`

</details>

[State plan](../evidence/NOTE2-05.json) · [Reference controls](../design/writing.md#writing-views)

**Pinned handler map**

- [Writing toolbar](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Writing.cs#L19-L82) and [workspace transition](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Writing.cs#L87-L105) → Format in the active [account detail](../../../Sources/Taskovsky/AccountPanel.swift). Keep the same document and Undo manager, hide other panes and detail chrome, retain the toolbar and focus the body. Windows [centers the page](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.xaml#L668-L673) at a maximum 595 units and requires 595 minimum workspace width. On Mac keep the existing 400 pt floor so a narrow window can adapt. Keep the selection and final checklist line clear of the toolbar after either transition. [Escape](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.xaml.cs#L738-L743) returns to detail before ordinary draft cancellation.
- [Test route](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L247-L257) uses Shift-F10 on TaskMore for [Open in new window](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Windows.cs#L11-L25). Expose the command in [Mac More](../../../Sources/Taskovsky/AccountTaskProperties.swift) and [card or row actions](../../../Sources/Taskovsky/AccountTaskMove.swift) for the [row menu](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.TaskActions.cs#L218-L226). [Save the source](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.TaskWindows.cs#L97-L123) and verify the latest active v3 record before opening. Joined addresses use the scoped results owner. Sticky notes are separate.
- [One window per task](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.TaskWindows.cs#L123-L155) with local [placement](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.SecondaryWindows.cs#L40-L76). Reopening activates the same window. [Board activation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Board.cs#L370-L381) uses the owner-bound reading pane. Keep the [dimensions](../technical/desktop.md) distinct. Use ⌘W for Control-W. [Validate on close](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.xaml.cs#L54-L78). Keep invalid drafts open, refresh clean copies and [guard a changed record](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.TaskWindows.cs#L157-L191) against stale writes. The Mac [window owner](../../../Sources/Taskovsky/MacAccount.swift#L2403-L2466) coordinates [Board](../../../Sources/Taskovsky/AccountBoard.swift), [window drafts](../../../Sources/Taskovsky/AccountTaskWindow.swift), [local placement](../../../Sources/Taskovsky/AccountNavigation.swift) and [quit](../../../Sources/Taskovsky/App.swift#L191-L200). Use the existing [account text save](../../../Sources/TaskovskySync/AccountClient.swift#L685-L692) and [parked draft rules](../../../Sources/TaskovskySync/PersonalSync.swift#L1182-L1209).
- [Logbook and Tidal observations](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7807-L7857) → select the second line, enter immersive, replace, narrow, append, return, open separately and append a final line. Verify exact source on the service and after restart. Repeat at the bottom of a 66-line note with a checked final line.

<a id="note2-06"></a>

### NOTE2-06 · Toggle inline styles on a selected range

Toggle bold, italic, underline, strike and highlight on the same selection. Compare exact delimiters, Undo, Redo, removal and next typed character.

Windows · `writing-highlight-range` · `writing-highlight-range-100`

**Pinned handler map**

- [Format strip and overflow](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Writing.cs#L19-L62), [input bindings and context menu](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L114-L151) and [slash choice](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.FormatMenu.cs#L15-L66) → [active writing field](../../../Sources/Taskovsky/AccountWriting.swift) for the [main](../../../Sources/Taskovsky/AccountPanel.swift) and [detached](../../../Sources/Taskovsky/AccountTaskWindow.swift) editors. Check the same note before each command. [Mac control order](../design/writing.md#inline-styles) follows the connected observation.
- [Toggle](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L153-L173) → [source edit](../../../Sources/TaskovskySync/MarkdownFormat.swift). Select the full result including delimiters. Empty selection expands only when positioned **on** a letter, decimal digit, underscore or star. Otherwise place the caret between empty markers. Single star and tilde commands wrap a double prefix but remove the outside pair on a triple prefix.
- [Inline presentation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownPresentation.cs#L202-L247) and [decoration pairing](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownPresentation.cs#L105-L124) → [source ranges](../../../Sources/TaskovskySync/MarkdownInline.swift). Keep code literal and protect unknown structure. Check [Unicode, original newlines and hidden markers](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/MarkdownChecks.cs#L18-L45). Use [Select All on the saved highlight](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7722-L7748) and [apply, Undo, Redo and remove](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7911-L7939) on Salinity signal. Include inline Code through More.
- [Editability](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.xaml.cs#L156-L159), [conditional save](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.xaml.cs#L59-L78), [Core write](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.cs#L234-L241) and [payload validation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/src/Server/Payloads.cs#L125-L131) → [permissions and Undo](../../../Sources/Taskovsky/AccountDescriptionField.swift), [text limits and unchanged fields](../../../Sources/TaskovskySync/PersonalTaskText.swift) and [replay](../../../Sources/TaskovskySync/PersonalSync.swift#L1182-L1209). Stale menu choices and protected content must remain inert. Check the [test recipe](../../spec/testing/lists.md#toggle-inline-styles).

<a id="note2-07"></a>

### NOTE2-07 · Insert a quote, code block and horizontal line

Insert quote, fenced code and horizontal rule. Type where allowed, Undo and reopen. Check block separators and cursor after each insertion.

Windows · `writing-code-block` · `writing-code-block-100` · `writing-code-block-compact`

[Block plan](../evidence/NOTE2-07.json) · [Connected controls and adaptations](../design/writing.md#quotes-code-blocks-and-dividers) · [Local checks](../../spec/testing/lists.md#insert-blocks)

- [Overflow](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Writing.cs#L54-L62), [keyboard and context bindings](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L146-L151) and [slash menu](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.FormatMenu.cs#L15-L66) → [Format, More, text menu and ⇧⌘U](../../../Sources/Taskovsky/AccountWriting.swift) in the [main or immersive pane](../../../Sources/Taskovsky/AccountPanel.swift) and [detached detail](../../../Sources/Taskovsky/AccountTaskWindow.swift).
- [Lines and InsertBlock](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L174-L230) → [prefix replacement](../../../Sources/TaskovskySync/MarkdownFormat.swift) and [block edits](../../../Sources/TaskovskySync/MarkdownBlock.swift). Count CRLF as one break. Use the current line ending, previous delimiter on the last line or CRLF for a single line. Pad to two breaks unless at the very start. Size the fence one longer than the longest backtick run with a minimum of three. Preserve selection inside code and place the rule after it.
- [Quote and code ranges](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownPresentation.cs#L161-L175) and [block presentation](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownPresentation.cs#L297-L334) → [Mac drawing](../../../Sources/Taskovsky/AccountWritingBlocks.swift). Check [saved source](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7711-L7748) separately from the [compact editing sequence](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7860-L7886). Retain the [same authority, validation and conditional save path](#note2-06) through Core, server and replay. No writes on stale choices or cancellation.

<a id="note2-08"></a>

### NOTE2-08 · Insert and edit a URL with display text

Save a labeled URL, cancel one edit, then change the destination and remove the link. Inspect literal source and focus after each step.

Windows · `writing-web-link-editor` · `writing-web-link-editor-100`

[Plan](../evidence/NOTE2-08.json) · [Connected controls and adaptations](../design/writing.md#web-links) · [Local checks](../../spec/testing/lists.md#edit-web-links)

- [More](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Writing.cs#L58-L61), [Ctrl+K](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.xaml.cs#L136), [Format and slash](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.FormatMenu.cs#L15-L66) and [Edit Link](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.Links.cs#L106-L119) → [account editor](../../../Sources/Taskovsky/AccountWriting.swift) in [detail and immersive](../../../Sources/Taskovsky/AccountPanel.swift#L1017), [results](../../../Sources/Taskovsky/AccountResultsView.swift#L218) and [detached](../../../Sources/Taskovsky/AccountTaskWindow.swift#L214) views. Use ⌘K, the chain icon in the strip, Format → Link or the slash menu. The [field coordinator](../../../Sources/Taskovsky/AccountDescriptionField.swift) checks editability and routes the update to the correct owner. Edit Link requires a named link. Match the saved source and selection before applying a menu choice.
- [EditLink and FormatLink](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownEditor.Links.cs#L17-L92) and [preview text](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Editor/MarkdownPresentation.cs#L55-L98) → [shared draft](../../../Sources/TaskovskySync/MarkdownLink.swift), [window ownership](../../../Sources/Taskovsky/AccountLinkControls.swift) and [panel](../../../Sources/Taskovsky/AccountLinkForm.swift). Open on the selection or an existing link under or immediately before a caret. A slash supplies an empty form and a single replacement character. Cancel restores the original range. Refuse stale or unauthorized saves.
- Follow the [selection and focus cases](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7711-L7779) and [edit sequence](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Tests/desktop.test.mjs#L7887-L7910). Preserve outside bytes and the [same conditional write and replay path](#note2-06). Remove uses the current name. Undo restores the full link. Keep [task navigation](#note2-03) separate.
