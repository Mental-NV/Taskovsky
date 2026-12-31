# TEMP1 · Templates

P1 · Phase 4 · Fixture Inbox and task editors · [Tracker](../tracker.md#temp1) · [Windows register](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/docs/parity/groups/TEMP1.md)

Keep built-in defaults apart from account taskTemplate rows. Bind nested details through typedTemplates and sharedTemplates. Allocate fresh instance IDs, steps and reminders on each use.

**Windows and Core** · [TemplateLibraryPane.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TemplateLibraryPane.xaml) · [TemplateLibraryWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TemplateLibraryWindow.xaml) · [TemplateNameWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TemplateNameWindow.xaml) · [Shell.Templates.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.Templates.cs) · [Replica.Templates.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/Replica.Templates.cs) · [TaskTemplates.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Core/TaskTemplates.cs)

**Account integration points** · [AccountComposer.swift](../../../Sources/Taskovsky/AccountComposer.swift) · [AccountCaptureField.swift](../../../Sources/Taskovsky/AccountCaptureField.swift) · [CaptureDraft.swift](../../../Sources/TaskovskySync/CaptureDraft.swift) · [AccountRecords.swift](../../../Sources/TaskovskySync/AccountRecords.swift)

Use the target profile and independent IDs when expanding a template.

**Other Apple references** · [TemplatePicker.swift](../../../Sources/Taskovsky/TemplatePicker.swift) · [TemplatePreview.swift](../../../Sources/Taskovsky/TemplatePreview.swift) · [TaskTemplateChange.swift](../../../Sources/TaskovskyDomain/TaskTemplateChange.swift)

## Acceptance on Mac

Use pinned TaskovskyNet for all features and outcomes. Windows case keys describe setups. Classify Mac UI states for [local TickTick comparison or native review](../ticktick-qa.md). Keep missing proof blocked. Omit Premium cues and keep every supported action. Apply the [desktop rules](../desktop.md) and [verification matrix](../verification.md).

<a id="temp1-01"></a>

### TEMP1-01 · Save a task or note as a named template

Save a task then note as a named template. Cancel name entry, try a duplicate and inspect persisted type, body, schedule and tag names.

Windows · `template-name` · `template-name-100`

<a id="temp1-02"></a>

### TEMP1-02 · Browse, preview and edit the template library

Open the library, preview without applying, edit a saved template and cancel an additional change. Verify selection, preview and unaffected originals on restart.

Windows · `template-selected-preview` · `template-selected-preview-100`

<a id="temp1-03"></a>

### TEMP1-03 · Apply independent copies of a nested template

Apply twice to a personal list and to a joined list where supported. Verify child order, tags, priority and repeat. Edit one copy and replay. Others and the template remain independent.

Windows · `template-chooser-during-capture` · `template-chooser-during-capture-100`
