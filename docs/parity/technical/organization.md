# Smart lists, tags and sections

[Technical index](README.md) · [Persistence](architecture.md#persistent-boundary) · [Record semantics](data.md)

## Smart lists and Inbox

[PersonalSmartLists](../../../Sources/TaskovskySync/PersonalSmartLists.swift) projects the same personal planning records as the list hierarchy. Its flat rows share the tag and identity handling of personal history. The caller supplies the device clock and instant. [Mac navigation](../../../Sources/Taskovsky/AccountNavigation.swift) keeps sidebar visibility and the selected route in the profile directory. Neither operation creates a viewSort. Day and zone changes rebuild the projection. A dirty editor stays on the current row until its text is saved or cancelled.

[PersonalSmartOrder](../../../Sources/TaskovskySync/PersonalSmartOrder.swift) derives the viewSort key from the route and trailing slash with a null target. [PersonalViewOrderDraft](../../../Sources/TaskovskySync/PersonalViewOrderDraft.swift) shares validation and rank merging between those routes and [personal List views](../../../Sources/TaskovskySync/PersonalListOrder.swift), which use `project/` followed by the list ID. Recheck the version, original payload, generation, account and applicable layout before saving. A manual move checks each source row, merges visible ranks into existing slots and leaves hidden IDs in place. Serialize changes after a pending list creation and earlier edits to the same view. Keep local folds separate for each smart route and project. [Sidebar preferences](../../../Sources/Taskovsky/AccountSmartPreferences.swift) migrate the earlier per-profile visibility set and keep pins and shortcut order out of the outbox.

[Assigned to Me](../../../Sources/TaskovskySync/SharedReview.swift) reads the same verified joined records as search. Rows use shared/list/task identities. Preserve the original separate keys on the wire. An older search cache lacks project visibility, so await a fresh detail before including that list. Check the current projection again inside the manual ordering transaction. Keep the saved sidebar choices separate from both shared membership and the personal viewSort.

Inbox remains a project. Its Smart Lists entry cannot be pinned and has no viewSort identity. The replacement sheet uses [makeDefault](../../../Sources/TaskovskySync/PersonalSync.swift) with the expected Inbox ID. Persist the local hide and navigate only after the account transaction succeeds. A stale target or concurrent default change leaves the shortcut visible. Project quick capture resolves the active list by ID unless a destination is already explicit.

## Task membership and sections

[PersonalTaskTags](../../../Sources/TaskovskySync/PersonalTaskTags.swift) retains the original records and current checks. The local write verifies each task image, tag and destination, then enqueues only changed payloads in one transaction. Each task still has its own server receipt. [AccountTaskTags](../../../Sources/Taskovsky/AccountTaskTags.swift) presents single and batch choices and reuses the nested tag editor. Multi-selection stays local to the visible rows.

[PersonalTaskLifecycle](../../../Sources/TaskovskySync/PersonalTaskLifecycle.swift) rechecks the trashed occurrence, owner and series before queuing restoreRepeatingTask. Store the request separately from the projected series in the existing repeat command field. A linked task is a local effect of that command. Its predecessor can be a section deletion.

[PersonalSectionRemoval](../../../Sources/TaskovskySync/PersonalSectionRemoval.swift) requires sectionActions. Bind the prompt to the profile, generation, layout, column and direct membership stamp. Use a single removeSection command with a tombstone projection. A transfer instead projects the full column. [AccountSectionRemoval](../../../Sources/Taskovsky/AccountSectionRemoval.swift) presents the native choices.

[PersonalSectionTransfer](../../../Sources/TaskovskySync/PersonalSectionTransfer.swift) requires the service’s moveSections capability. Format 11 backs up the old profile before adding a section command to the outbox and parked drafts. Keep the requested view, destination and membership stamp separate from the projected column. [AccountSectionTransfer](../../../Sources/Taskovsky/AccountSectionTransfer.swift) owns the Mac picker. A stale membership rejection is valid only for a matching frozen v3 section command. Preserve the rejected draft and the original receipt.

[PersonalListSection](../../../Sources/TaskovskySync/PersonalListSection.swift) checks the active list, grouping, original column and neighbor inside the replica transaction. Use the existing rank allocator and queue any required peer changes first. Section capture checks membership again and waits for a pending column. [AccountTaskSections](../../../Sources/Taskovsky/AccountTaskSections.swift) keeps focus, menus and error text on Mac.

## Tag hierarchy

[PersonalListMove](../../../Sources/TaskovskySync/PersonalListMove.swift) checks tag endpoints and parent IDs before assigning ranks. [AccountTagRemovalSheet](../../../Sources/Taskovsky/AccountTagMerge.swift) confirms one delete. For local projection use the same reference rules as a merge with no destination. Refuse more than 63 secondary changes and restore the records on conflict.

[PersonalTagMerge](../../../Sources/TaskovskySync/PersonalTagMerge.swift) predicts all related images in one local transaction, including retired tag order and nested saved filters. Format 10 adds the merge request to outbox and parked drafts. Keep the tombstone as the desired image. Send one `mergeTag` after any queued destination and preserve the original bytes until confirmation. A conflict restores the visible records and parks dependent edits. [AccountTagMerge](../../../Sources/Taskovsky/AccountTagMerge.swift) presents the native destination selector.

[PersonalTag](../../../Sources/TaskovskySync/PersonalTag.swift) checks name, color, depth and the original image, then repeats validation against the current personal snapshot before enqueue. A new child waits on its parent. [AccountTagSheet](../../../Sources/Taskovsky/AccountTagSheet.swift) keeps edits local until Save and shares the list color palette. The sidebar stores the selected ID and fold state in account navigation. The task projection indexes membership by the union of a task’s direct tags and their parents.
