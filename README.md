# Taskovsky

Taskovsky is a native task, note and calendar app for macOS and iPhone. Schedule a task in Calendar and the same task changes in Tasks. Each app saves its own workspace locally. There are no accounts, cross-device sync or external calendar connections.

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
- [Task and Calendar rules](docs/spec/business.md)
- [Mac and iPhone interactions](docs/spec/ui-ux.md)
- [Tests and disposable workspaces](docs/spec/ci-cd.md)
- [Mac QA with TaskovskyNet and local TickTick](docs/parity/ticktick-qa.md)
