# Dawnline

An iPhone app that walks you through your morning one task at a time, with a to-do list beside it.

- **Routine:** each task has a set time until the next one starts. Finish early and the rest is free time.
- **Water:** a routine task that counts bottles towards a daily goal.
- **To-do:** reminders, repeating to-dos and lists, each with its own icon.
- **Mornings:** a reminder at your time, or a Shortcuts automation that opens the app and starts the routine.

Needs iOS 26 or later. Everything stays on the phone: no account, no network.

## Build

`Core/` holds the rules and runs on any machine with Swift:

```sh
swift test
```

The app in `App/` needs a Mac with Xcode 26 or later:

```sh
brew install xcodegen
xcodegen generate
open Dawnline.xcodeproj
```

The "Build, test and IPA" workflow does the same on GitHub and makes an unsigned `.ipa` for SideStore, Feather or AltStore.

The design is in [docs/design.md](docs/design.md). The app icon is drawn by `Tools/icon.html`.

## Licence

Copyright (c) 2026 TrapNouz. All rights reserved. The code is here to be viewed; copying, changing, building or sharing it needs written permission. See [LICENSE](LICENSE).
