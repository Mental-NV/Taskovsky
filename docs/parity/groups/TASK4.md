# TASK4 · Comments and activity

P1 · Phase 4 · Fixture Inbox and task editors · [Tracker](../tracker.md#task4) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/TASK4.md)

Add a task thread and task or list activity pane. Distinguish provisional local changes, committed personal activity pages and shared discussion. Match by owner and sequence.

**Windows and Core** · [TaskDetail.Comments.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Comments.cs) · [TaskDetail.Files.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TaskDetail.Files.cs) · [PersonalActivityPane.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/PersonalActivityPane.xaml) · [Replica.Activity.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Activity.cs) · [TaskovskyProfile.Activity.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskovskyProfile.Activity.cs)

**Account integration points** · [AccountPanel.swift](../../../Sources/Taskovsky/AccountPanel.swift) · [AccountTaskHistory.swift](../../../Sources/Taskovsky/AccountTaskHistory.swift) · [AccountRecords.swift](../../../Sources/TaskovskySync/AccountRecords.swift) · [SharedReview.swift](../../../Sources/TaskovskySync/SharedReview.swift)

Local completion history cannot establish server comment or activity coverage.

**Other Apple references** · [TaskDetail.swift](../../../Sources/Taskovsky/TaskDetail.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="task4-01"></a>

### TASK4-01 · Post a comment and recover it with its task

Submit multiline text from an empty thread, cancel a later edit and reopen offline. Recover the same comment ID, order and task after lost-reply replay.

Windows · `task-comments` · `comment-populated-compact-125`

<a id="task4-02"></a>

### TASK4-02 · Display and remove a comment attachment

Cancel the picker, attach and open a file, then remove the comment. Verify the file reference and download authorization disappear with its parent.

Windows · `comment-thread-file` · `comment-deleted-compact-125`

<a id="task4-03"></a>

### TASK4-03 · Follow task and list activity after an offline move

Move a task offline. Show pending once, reconnect and compare actor, server time, field names and order in task and both lists. Navigate back to the current owner without duplicating history.

**Capture needed.** Record the synthetic TaskovskyNet route and outcome. Capture the matching TickTick and Mac states or document the missing comparison and retry condition.
