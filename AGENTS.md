# Working on Taskovsky

Read the [source map](docs/README.md) and the relevant [business rules](docs/spec/business.md) and [platform behavior](docs/spec/ui-ux.md). The checked-out code defines the baseline. Use the requested change to determine scope. Report discrepancies and keep unresolved defects distinct from intended behavior.

- Check the branch, remote base and working tree first. Use a separate branch for each bounded change. Preserve other work and never reset someone else's checkout.
- Keep shared rules separate from platform UI. Preserve unsupported rich text and unrelated stored fields when editing. Never use personal data for testing.
- Update the affected baseline documentation with the change. Keep plans, progress reports and test output out of the baseline. Open a draft PR unless instructed otherwise. A PR request alone does not authorize merging or deployment.

## Verification

Follow the [test guide](docs/spec/ci-cd.md). Report the commit, environment, results and checks skipped in the PR.

- For Mac code, run `swift test --disable-sandbox` and `./scripts/build-app.sh`.
- For UI changes, exercise the affected flows with disposable data. Check keyboard controls, resizing, interruption, Cancel and Escape, reload, Undo, dark appearance and reduced motion where applicable. Report builds, automated tests and native observations separately.
- For documentation alone, edit Markdown only. Check paths, links, anchors, labels and the file list. Documentation checks do not establish runtime behavior.
