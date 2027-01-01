# iPhone interactions

[Local data rules](local.md) · [Simulator tests](ci-cd.md#iphone) · [Compatibility matrix](../parity/iphone.md)

- [Navigation](../../Sources/TaskovskyMobile/TaskovskyMobileApp.swift) switches between Tasks, Calendar and Search. The drawer provides list, tag and filter management, templates and settings. Tasks open in [detail](../../Sources/TaskovskyMobile/PhoneTaskSheet.swift).
- [Capture](../../Sources/TaskovskyMobile/PhoneCaptureSheet.swift) creates tasks and notes, including from templates. [Text edits](../../Sources/TaskovskyMobile/PhoneFieldEditor.swift) and [formatted descriptions](../../Sources/TaskovskyMobile/PhoneRichFieldEditor.swift) use explicit saves. Resuming a saved draft never submits it. Recovery can restore only the last saved draft.
- [Schedule](../../Sources/TaskovskyMobile/PhoneScheduleSheet.swift) opens a duration editor from the date and time cards. Cancel or tap outside to discard that popup’s edits. Done stages a valid range in Schedule. Cancel there to discard the draft or choose Done to [save the schedule](../../Sources/TaskovskyMobile/PhoneWorkspaceModel.swift#L1186-L1188). Moving an all-day range changes both endpoints together.
- [Calendar](../../Sources/TaskovskyMobile/MobileCalendarPreview.swift) supports date navigation, scheduling from the focused day and [Arrange](../../Sources/TaskovskyMobile/PhoneCalendarArrange.swift). [View settings](../../Sources/TaskovskyMobile/PhoneCalendarPreferences.swift) include source filters, colors and time zones.

The list and tag colors come from the [shared Calendar palette](ui-ux.md#calendar-display).
