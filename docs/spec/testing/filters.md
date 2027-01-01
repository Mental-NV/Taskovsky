# Test cases · Search and filters

[Fixture setup](fixtures.md) · [Recipes](README.md) · [FIND1](../../parity/groups/FIND1.md) · [FIND2](../../parity/groups/FIND2.md)

## Tied results

Use `--search` by itself for the search fixture with tied titles, a protected description and two date boundaries.

## Joined search

The [joined search fixture](../../../Tests/TaskovskyMacTests/SharedSearchFixture.swift) creates its own owner and reader on the same disposable service for each run. Both lists use one task ID. Exercise assignment, comments, files, offline restart, a role change and removal at both points in the refresh.

## Same-title tasks and notes

For [NOTE1-03](../../parity/groups/NOTE1.md#note1-03), use a fresh `note-filter` child from `--note-filter` or `--duplicate`. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to its parent and `TASKOVSKY_ACCOUNT_CAPTURES` to a private empty directory. Run `swift test --disable-sandbox --filter testMixedListNoteFilter` once. Check both Station names rows in List and Board. Only N-radio can complete. Preview Task alone, both types, then Note alone. Escape must retain the draft. Reject invalid and dismissed drafts. Verify that only N-station remains after Save, offline restart and replay.

For live readback use `node scripts/check-parity-notes.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/note-filter" --filtered`. Expect three revisions and eleven records. For a fresh packaged-app run, check `--filter-initial`, `--filter-board` and `--filter-list` before saving. Use Harbor notes with Lists set to Harbor reference and Type to Note. Check `--filtered` after Save, relaunch and cancelling removal.

## Normal creation

For Normal filter creation, seed a new `saved-filter` child with `--search` or use a fresh `--duplicate` parent. Point `TASKOVSKY_DISPOSABLE_FIXTURE` at the parent and `TASKOVSKY_ACCOUNT_CAPTURES` at an empty private directory. Run `swift test --disable-sandbox --filter testNormalSavedFilter`. Check rejection, name focus, Escape, Return, icon prefix, Search seeding, matching and replay. Run `node scripts/check-parity-filters.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/saved-filter"` to [compare the two puts and all 48 original entities](../../../scripts/check-parity-filters.mjs).

Use a separate new `--search` account for server rejection checks. Run `node scripts/check-parity-filters.mjs "$separate_seed" --rejections` on its untouched fixture directory. This sends 25 invalid puts to the loopback service. Verify the error code for each mutation and compare all original entities after the request.

## Normal conditions

For Normal conditions, seed a fresh `scoped-filter` child with `--scoped-filter` or use a fresh `--duplicate` parent. Seed and run on the same local date. Run `swift test --disable-sandbox --filter 'testNormal(ScopedFilter|Filter)'` with the same environment. Check the selected folder, explicit siblings, open and reversed dates, midnight selection, revoked references and lost-reply restart. Run `node scripts/check-parity-filters.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/scoped-filter" --scoped` to verify the folder, tag presence, offsets and 51 original records.

## Advanced filters

For Advanced filters, use a fresh `--duplicate` parent with the same environment, or seed `advanced-filter` with `--scoped-filter` and `member-filter` with `--search` separately. Run `swift test --disable-sandbox --filter testAdvancedFilter`. The membership test creates another disposable owner at the fixed loopback origin. Check a joined read-only member before and after revocation. Use `node scripts/check-parity-filters.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/advanced-filter" --advanced` to verify one version-two rule with an AND group, OR and NOT and all 51 original records intact.

## Preview

For Preview, seed `preview-filter` using `--scoped-filter` and `member-filter` using `--search` under a fresh parent or use `--duplicate`. With the parent and capture variables above, run `swift test --disable-sandbox --filter 'testFilterPreview|testAdvancedFilterJoined'`. Check list and branch folding, empty and populated results, loss of membership while open and return to the unsaved name. Run `node scripts/check-parity-filters.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/preview-filter" --preview` after saving Harbor review.

## Deletion

For filter deletion use `--delete-filter` under `delete-filter` or seed with `--duplicate`. Run `swift test --disable-sandbox --filter testFilterRemoval` with fresh disposable fixtures and capture directories. Check the named warning, Escape, Cancel, Return, pending changes, stale confirmation, conflict, offline restart and lost response. Run `node scripts/check-parity-filters.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/delete-filter" --delete` to check the change group and all surviving records.
