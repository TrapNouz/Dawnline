# Dawnline

An iPhone app that walks you through your morning one task at a time, with a to-do list beside it.

- **Routine:** each task has a set time until the next one starts. Finish early and the rest is free time.
- **Water:** a routine task that counts bottles towards a daily goal.
- **Ready-made routines:** ten to choose from in Settings. They are only suggested on the start screen if you switch that on.
- **To-do:** reminders, repeating to-dos and lists, sorted into folders that open like sections.
- **Apple's Reminders:** connect it, and each of its lists becomes a folder. Changes go both ways.
- **Apple's Calendar:** today's events under your routine, with a word when the two would overlap, and your to-dos and mornings in a Dawnline calendar. Google and Outlook calendars on the iPhone work too.
- **Obsidian:** connect your vault, and your to-dos and routine live in two notes there. Tick or edit them in either app.
- **Bin:** deleted to-dos drop into a bin, can be put back, and are deleted forever after a time you choose.
- **Icons:** over 400, picked from the words you type: "clean my clothes" gets a washing machine.
- **Mornings:** a reminder at your time, or a Shortcuts automation that opens the app and starts the routine.

Needs iOS 26 or later. No account and no servers: what you write stays on the phone, and in Apple's Calendar, Reminders or your Obsidian vault if you connect them.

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
