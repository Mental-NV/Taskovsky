# Mac resources and window sizes

[Technical index](README.md) · [Desktop](desktop.md) · [Tracker](../tracker.md) · [Windows provenance](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Provenance.md)

## Window inventory

This inventory covers all 42 WPF Window roots under `client/Windows`. Values are Windows device-independent units. Trace the active v3 route and owner in the code-behind. A declaration alone cannot add a screen. For Mac sizing, anchoring and wrapping use [measured TickTick content in points](../ticktick-qa.md#capture-and-report). If a matching window is unavailable, use related Mac controls and document the adaptation. Keep action bars reachable when content scrolls.

| Window source | Width × height | Minimum | Max height |
| --- | ---: | ---: | ---: |
| [ApplicationFailureWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ApplicationFailureWindow.xaml) | 500 × 350 | 360 × 260 | — |
| [BoardDisplayWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/BoardDisplayWindow.xaml) | 492 × auto | — | — |
| [CommandMenuWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/CommandMenuWindow.xaml) | 600 × auto | — | — |
| [ConfirmationDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ConfirmationDialog.xaml) | 460 × auto | — | — |
| [CountdownDetail.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Countdown/CountdownDetail.xaml) | 392 × auto | — | 560 |
| [CountdownEditor.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Countdown/CountdownEditor.xaml) | 440 × auto | — | — |
| [CountdownPreview.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Countdown/CountdownPreview.xaml) | 400 × auto | — | — |
| [CountdownRemarkDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Countdown/CountdownRemarkDialog.xaml) | 440 × 388 | — | — |
| [DuplicateProjectDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/DuplicateProjectDialog.xaml) | 550 × auto | — | — |
| [EditProjectDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/EditProjectDialog.xaml) | 774 × 460 | — | — |
| [FilterDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/FilterDialog.xaml) | 440 × auto | — | — |
| [SavedFilterPreview.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterPreview.xaml) | 685 × auto | — | — |
| [SavedFilterWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Filters/SavedFilterWindow.xaml) | 574 × auto | — | — |
| [FocusPresetDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Focus/FocusPresetDialog.xaml) | 460 × 344 | 340 × 280 | — |
| [FolderDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/FolderDialog.xaml) | 380 × auto | — | — |
| [GlobalCaptureWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/GlobalCaptureWindow.xaml) | 640 × auto | — | — |
| [HabitEditor.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Habits/HabitEditor.xaml) | 440 × auto | — | — |
| [MaintenanceWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/MaintenanceWindow.xaml) | 475 × 508 | 350 × 310 | — |
| [QuadrantEditor.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Matrix/QuadrantEditor.xaml) | 574 × auto | — | — |
| [MergeTagDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/MergeTagDialog.xaml) | 456 × auto | — | — |
| [NetworkWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/NetworkWindow.xaml) | 460 × 369.6 | 385 × 330 | — |
| [OccurrenceScopeDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/OccurrenceScopeDialog.xaml) | 460 × auto | — | — |
| [OrganizationDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/OrganizationDialog.xaml) | 380 × auto | — | — |
| [PrivacyWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Privacy/PrivacyWindow.xaml) | 440 × 540 | 340 × 330 | — |
| [ReminderDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ReminderDialog.xaml) | 350 × auto | — | — |
| [RepeatDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/RepeatDialog.xaml) | 310 × auto | — | — |
| [PrintPreviewWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Reports/PrintPreviewWindow.xaml) | 936 × 642.4 | 500 × 380 | — |
| [ScheduleAdjustmentDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ScheduleAdjustmentDialog.xaml) | 330 × auto | — | — |
| [SearchDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/SearchDialog.xaml) | 600 × 500 | — | — |
| [SectionDeletionWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/SectionDeletionWindow.xaml) | 460 × auto | — | — |
| [InviteLinkWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Sharing/InviteLinkWindow.xaml) | 460 × auto | — | — |
| [InviteMembersWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Sharing/InviteMembersWindow.xaml) | 460 × auto | — × 220 | — |
| [JoinListWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Sharing/JoinListWindow.xaml) | 440 × auto | — | — |
| [SharedTaskWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Sharing/SharedTaskWindow.xaml) | 540 × 540 | 370 × 320 | — |
| [SharingWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Sharing/SharingWindow.xaml) | 820 × 595 | 550 × 380 | — |
| [Shell.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Shell.xaml) | 1140 × 780 | 400 × 400 | — |
| [TagEditorDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TagEditorDialog.xaml) | 380 × auto | — | — |
| [TemplateLibraryWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TemplateLibraryWindow.xaml) | 584 × 500 | 400 × 300 | — |
| [TemplateNameWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/TemplateNameWindow.xaml) | 500 × auto | — | — |
| [WorkspaceSearchWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/WorkspaceSearchWindow.xaml) | 600 × 500 | — | — |
| [WorkspaceSettingsWindow.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/WorkspaceSettingsWindow.xaml) | 800 × 700 | — | — |
| [ZonePickerDialog.xaml](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/ZonePickerDialog.xaml) | 332 × 420 | 285 × 265 | — |
## Media inventory

The pinned [Windows resources](https://github.com/Mental-NV/TaskovskyNet/tree/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Resources) contain 201 tracked files. Use their runtime bindings to identify expected images and variants. Use TickTick for visual comparison only. Never extract its assets, ship its branding or reproduce Premium indicators such as crowns and upgrade badges. Keep original key names in the implementation inventory so a reviewer can trace a rendered icon to its source. Ship only project-approved resources or independently drawn equivalents. The Windows provenance file records unresolved public redistribution for adopted inputs. An implementation comparison does not establish redistribution clearance.

| Source under Resources | Count | Apple treatment and check |
| --- | ---: | --- |
| Countdown PNGs | 105 | Resolve CountdownIcons.json to the card, editor and picker. Preserve aspect, transparency, icon choice and holiday identity after reload. |
| Habits PNGs | 66 | Use HabitNames.json for catalog lookup. Check small and selected samples in editor, strip, card and widget against the same stored icon. |
| Guide PNGs | 8 | Six feature images, starter-list image and bottom illustration. Aspect-fit the original composition. Hide the preview only under the documented narrow or list-selection conditions. |
| Top-level PNGs | 6 | CustomColor, DefaultAvatar, KanbanPreviewLight, ListPreviewLight, TimelinePreviewLight and ListPreviewDark. Keep the dark preview out of the default-light target. Compare avatar crop and selected layout thumbnails. |
| XAML resource dictionaries | 10 | Light and ReferenceControls define styles. Convert approved geometry and empty art from BatchGeometry, CommandGeometry, CourseIcons, EmptyStates, ListMenus, QuickInput, SettingsGeometry and SmartListGeometry. Also inventory inline shapes in the live controls. |
| Catalogs | 5 | Four JSON catalogs for countdowns, emoji, habit names and template defaults, plus EmojiSearch.txt. Preserve ordering, keys, skin-tone sequences, search terms and localized labels. Use only enabled templates. |
| Taskovsky.ico | 1 | Supply the Taskovsky identity in Mac app icon sizes and a legible menu bar template. Check at small and large Dock sizes. No foreign branding. |

## Empty personal lists on Mac

[AccountEmptyList.swift](../../../Sources/Taskovsky/AccountEmptyList.swift) draws four independent 200-point SwiftUI illustrations. For NAV2-04 and project navigation, the `client/Windows/Resources/EmptyStates.xaml` keys `Empty.Inbox`, `Empty.List`, `Empty.Notes` and `Empty.Completed` correspond to a tray and paper plane, checklist, notebook and hand. Use the light drawing on a white surface and adjust the background and accent in dark mode. No Windows drawing data is packaged. The headings and hints follow `Shell.xaml.cs` and switch between English and Russian. Run `MacAccountTests.testProjectEmptyStateArtworkAndLocalizedHintsFit` for the four states and `testInboxReplacementCancelsBeforeSaveAndCapturesOnlyToReplacementAfterRestart` for the live empty destination and first capture. Compare the rendered Mac states with the corresponding TickTick states separately.

## Calendar countdown icons on Mac

[CAL2-02](../groups/CAL2.md#cal2-02) uses the keys from [CountdownIcons.json](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Resources/CountdownIcons.json). [CalendarCountdownGlyph](../../../Sources/Taskovsky/CalendarCountdownGlyph.swift) maps 105 keys to distinct system-rendered characters. [CalendarItemIcon](../../../Sources/Taskovsky/AccountCalendarVisibility.swift) uses the local app icon for the remaining key. Preserve literal custom text. [Test](../../../Tests/TaskovskyMacTests/CalendarDisplayTests.swift) the mapping and compare its keys to the pin on catalog changes. Visual approval of the Mac equivalents remains open. No Windows PNGs or TickTick assets ship with this change.

## List icons on Mac

[The generator](../../../scripts/generate-list-icons.py) builds the checked-in [picker data](../../../Sources/TaskovskySync/ListIcons/catalog.json) from [Emoji 11](https://www.unicode.org/Public/emoji/11.0/emoji-test.txt), [Emoji 12](https://www.unicode.org/Public/emoji/12.0/emoji-test.txt) and English [CLDR annotations](https://github.com/unicode-org/cldr/blob/release-35-1/common/annotations/en.xml) with [derived names](https://github.com/unicode-org/cldr/blob/release-35-1/common/annotationsDerived/en.xml). Keep the [Unicode license](../../../Sources/TaskovskySync/ListIcons/LICENSE) with the data in the bundle. Mac supplies the glyphs and category symbols. No Windows artwork, fonts or keyword files ship in the app.

Run `python3 scripts/generate-list-icons.py --unicode DIRECTORY` at the repository root with the filenames and digests in the script. Normal builds work offline. Run `python3 scripts/generate-list-icons.py --compare ../TaskovskyNet` to check the ordered categories and variant sequences against the pinned Git object. The comparison prints all variant differences. See the [icon checkpoint](../history/README.md#account-list-icons) for search coverage and outstanding discrepancies.

## Appearance and media tests

- Measure TickTick’s light palette on Mac. The Windows v3 runtime provides the following comparison values for tracing semantic roles. White window and sidebar, `#FAFAFA` rail, planning canvas and weekends, `#F9F9F9` capture, `#F1F1F1` selected task or navigation, `#4772FA` accent, `#A0A0A0` inactive rail, `#191919` primary, `#676767` secondary, `#757575` muted, `#B6302F` overdue, `#E8E8E8` and `#F3F3F3` separators. Preserve alpha for overlays. Never substitute system accent or invert a semantic priority.
- Use system SF with width, weight, baseline and line-height adjustments measured against TickTick on Mac. Preserve wrapping, toolbar density and ellipsis points. Include Cyrillic, mixed scripts, a composed emoji and a multi-day title. Keep user-selected display font and reading size separate from chrome. Do not bundle system fonts from another OS.
- Prefer vector paths or single-scale PDF for controls. Match viewBox, fill rule, optical center and stroke on the pixel grid at 1× and 2×. Preserve the actual completion shapes, date 1–31 and seven weekday symbols, grip direction, empty, hover, pressed, disabled and selected states. SF Symbols are acceptable only where the result matches or macOS owns the control. Avoid icon-font placeholders.
- Use generated thumbnail caches keyed by scope, digest and size. Accept valid PNG, JPG/JPEG, GIF, BMP, TIFF/TIF and WebP for Windows image routes. Verify actual decode. Pasted bitmap creates a PNG. Preserve supplied file bytes and use a generic file presentation for other supported attachments. Confirm aspect fit, save, copy and removal at each preview size.
- Port the tone recipes in [FocusEndSounds.cs](https://github.com/Mental-NV/TaskovskyNet/blob/b4c6ce0533d97a83ac60b3f542e4bbab5270cf59/client/Windows/Focus/FocusEndSounds.cs). Preserve the 14 choices including silence, note sequences, segment durations and decay. At full volume the Windows default uses the system Asterisk cue. Use the corresponding native sound for that case. Test preview, mute, lock and exactly one completion cue without changing system volume.
- During implementation keep a mapping of Windows path or resource key, consuming workflow, Apple asset name or generation rule, variant, source approval and test. Verify the packaged app on a clean machine with no reference checkout. Fail on a missing enabled resource, wrong icon key, substituted artwork, remote asset dependency or unreadable label. Validate all static catalogs programmatically and sample representative renders for each family.
