# FILE1 · Task attachments

P1 · Phase 4 · Fixture Inbox and task editors · [Tracker](../tracker.md#file1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/FILE1.md)

Add a native picker, pasteboard and drag destinations, file chips and preview actions. Stage immutable bytes with the intended parent. Keep unpublished rows distinct from verified remote attachments.

**Windows and Core** · [AttachmentDraftPicker.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/AttachmentDraftPicker.cs) · [AttachmentImages.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/AttachmentImages.cs) · [TaskDetail.Files.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Files.cs) · [TaskDetail.Comments.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Comments.cs) · [GlobalCaptureWindow.Tools.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/GlobalCaptureWindow.Tools.cs) · [Replica.Files.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Files.cs) · [TaskovskyProfile.Files.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskovskyProfile.Files.cs)

**Account integration points** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountCaptureField.swift](../../../Sources/Taskovsky/AccountCaptureField.swift) · [AccountRecords.swift](../../../Sources/TaskovskySync/AccountRecords.swift) · [ServerTransport.swift](../../../Sources/TaskovskySync/ServerTransport.swift)

Check owning scope, authorization and byte transfer separately from metadata.

**Other Apple references** · [TaskDetail.swift](../../../Sources/Taskovsky/TaskDetail.swift) · [QuickEntry.swift](../../../Sources/Taskovsky/QuickEntry.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="file1-01"></a>

### FILE1-01 · Select files from task detail, Quick Add and a comment

Select a binary file and an image in detail and capture, cancel once and create a file-only comment. Reopen offline, resume partial transfer and compare ownership and exact bytes on a clean profile.

Windows · `pending-task-attachment` · `pending-task-attachment-100` · `pending-task-attachment-compact`

<a id="file1-02"></a>

### FILE1-02 · Preview, copy, save and remove an attachment

Change preview size, copy and Save As offline with a verified cache. Cancel then remove an attachment. Test a denied shared read and verify no unauthorized preview or leftover accessible cache.

Windows · `task-selected-image-preview` · `task-selected-image-preview-100` · `task-selected-image-preview-compact`

<a id="file1-03"></a>

### FILE1-03 · Paste or drop an image into a task or comment

Paste bitmap and PNG, drop a supported image file including a non-default format, then malformed bytes. Compare thumbnail, name, cancel and correct task or comment owner. Reject a bad image without a half-created post.

<details><summary>6 Windows case keys</summary>

`quick-add-dropped-image-draft` · `ru-quick-add-dropped-image-draft` · `quick-add-dropped-image-draft-100` · `ru-quick-add-dropped-image-draft-100` · `quick-add-dropped-image-draft-compact-100` · `ru-quick-add-dropped-image-draft-compact-100`

</details>
