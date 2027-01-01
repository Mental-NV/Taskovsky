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

<details><summary>4 Windows case keys</summary>

`writing-task-link-selection` · `writing-task-link-selection-100` · `writing-task-link-selection-compact-125` · `writing-task-link-selection-compact-100`

</details>

<a id="note2-04"></a>

### NOTE2-04 · Use emoji and spelling actions from the editor

Insert a composed emoji beside styled text. Use a spelling suggestion on a fixture word and Undo. Preserve the emoji and selection boundary.

Windows · `writing-spelling-menu` · `writing-spelling-menu-100`

<a id="note2-05"></a>

### NOTE2-05 · Edit in immersive and separate detail views

Switch immersive, compact and detached detail while editing. Retain selection, caret, scroll and unsaved draft. Closing a second view does not replace a newer edit.

<details><summary>4 Windows case keys</summary>

`note-immersive-active-caret` · `note-immersive-active-caret-100` · `note-long-immersive-bottom-100` · `note-long-immersive-bottom-125`

</details>

<a id="note2-06"></a>

### NOTE2-06 · Toggle inline styles on a selected range

Toggle bold, italic, underline, strike and highlight on the same selection. Compare exact delimiters, Undo, Redo, removal and next typed character.

Windows · `writing-highlight-range` · `writing-highlight-range-100`

<a id="note2-07"></a>

### NOTE2-07 · Insert a quote, code block and horizontal line

Insert quote, fenced code and horizontal rule. Type where allowed, Undo and reopen. Check block separators and cursor after each insertion.

Windows · `writing-code-block` · `writing-code-block-100` · `writing-code-block-compact`

<a id="note2-08"></a>

### NOTE2-08 · Insert and edit a URL with display text

Save a labeled URL, cancel one edit, then change the destination and remove the link. Inspect literal source and focus after each step.

Windows · `writing-web-link-editor` · `writing-web-link-editor-100`
