# Taskovsky

Taskovsky is a native task, note and calendar app for macOS and iPhone. Schedule a task in Calendar and the same task changes in Tasks. Mac supports [TaskovskyNet accounts](docs/README.md#where-data-lives) with offline edits and sync for supported actions. Existing local Mac workspaces remain separate. The iPhone still uses its local workspace. Neither app connects to external calendar services.

## Run on a Mac

Use macOS 14 or later with Xcode and a Swift 6 toolchain. From the repository root, run

```sh
./scripts/build-app.sh
open build/Taskovsky.app
```

The script builds and locally signs the app. For a development launch, use `swift run --disable-sandbox Taskovsky`.

Use ⌘N for a task, ⇧⌘N for a note, ⇧⌘L for a list and ⌘F for search.

## Run on an iPhone simulator

Open [TaskovskyMobile.xcodeproj](TaskovskyMobile.xcodeproj), select the `TaskovskyMobile` scheme and choose an installed iPhone simulator. The deployment target is iOS 17.

## Understand the app

- [Source map and local storage](docs/README.md)
- [Current feature rules and interactions](docs/spec/README.md)
- [Tests and disposable workspaces](docs/spec/ci-cd.md)
- [Mac delivery and QA](docs/parity/README.md) · [Resume work](docs/parity/goal.md)
