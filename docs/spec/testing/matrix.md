# Test cases · Eisenhower Matrix

[Fixture setup](fixtures.md) · [Recipes](README.md) · [MATRIX1](../../parity/groups/MATRIX1.md) · [MATRIX2](../../parity/groups/MATRIX2.md)

## Presets

For Matrix presets use `--matrix` in a new `matrix` child of the disposable fixture root or use `--duplicate`. Run the `testMatrix` cases with the parent as `TASKOVSKY_DISPOSABLE_FIXTURE`. Keep the host on the same civil day from seeding through readback. Run [the independent reader](../../../scripts/check-parity-matrix.mjs) with that child and `complex simple complex toggle toggle` to verify every version, unchanged source records and replay. Use a fresh account for a repeat.

## Upgrade

For older Matrix accounts, seed separate `legacy-matrix` and `reserved-matrix` children with `--legacy-matrix` and `--reserved-matrix`. Both are included in `--duplicate`. Run the `testMatrix` cases, then run `node scripts/check-parity-matrix.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/legacy-matrix" --legacy`. Check the reserved-ID rejection on its separate account. Never reuse an upgraded account as the initial v1 fixture.

## Creation

For quadrant capture seed a new `matrix-capture` child with `--matrix-capture` or use `--duplicate`. Run the `testMatrixCapture` cases with the parent directory in `TASKOVSKY_DISPOSABLE_FIXTURE`. Then run `node scripts/check-parity-matrix.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/matrix-capture" --capture`. Expect three versions of one task and two visibility changes with both originals intact. Use another new account for the signed application.

## Order

For Matrix order, seed a fresh `matrix-order` child with `--matrix-order` or use `--duplicate`. Run `testMatrixOrder` with its parent as `TASKOVSKY_DISPOSABLE_FIXTURE`. Run `node scripts/check-parity-matrix.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/matrix-order" --order` against that child. Check all fourteen settings versions and seven unchanged originals. Use a separate account for interactive checks.

## Editor

For the quadrant editor, seed a fresh `matrix-editor` child using `--matrix-editor` or use `--duplicate`. Run the `testMatrixEdit` cases with the parent in `TASKOVSKY_DISPOSABLE_FIXTURE`. Run `node scripts/check-parity-matrix.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/matrix-editor" --editor` on that child. Check all three edits, the seven unchanged records and preserved ranks. Repeat in a separate synthetic account for the signed app.

## Branch transfer

For Matrix branch transfer, seed a fresh `matrix-transfer` child with `--matrix-transfer` or use `--duplicate`. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to the parent. Run `testMatrixTransfer` and then `node scripts/check-parity-matrix.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/matrix-transfer" --transfer`. The test clock gives a next-week start of March 8, 2026. For a separate signed session, pass the expected next Sunday as `YYYY-MM-DD` after `--transfer`. Check the two rule saves, list cascade, child update, manual ranks and tag merge.

## Group and position

For Matrix group and position, create the `matrix-swap` directory with `--matrix-swap` or run `--duplicate`. Run `testMatrixSwap` with the parent set as `TASKOVSKY_DISPOSABLE_FIXTURE`. Then use `node scripts/check-parity-matrix.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/matrix-swap" --swap`. Verify both writes and seven unchanged records. For a signed pass use a second account, swap one and four, reopen and swap them back.

## Mixed drops

For a rejected or cancelled mixed drop, seed `matrix-batch` with `--matrix-batch` or use `--duplicate`. Set `TASKOVSKY_DISPOSABLE_FIXTURE` to its parent, run `testMatrixBatch` and run `node scripts/check-parity-matrix.mjs "$TASKOVSKY_DISPOSABLE_FIXTURE/matrix-batch" --batch`. Expect no server changes. Check all four quadrant bounds during rejection and cancellation. Verify the same results in a separate signed profile.
