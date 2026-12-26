# Dawnline

An iPhone app that walks you through your morning one task at a time, with a to-do list beside it.

- **Night turns into day:** what lies ahead is night, what is done is daylight, and a glowing line climbs between them. Finish a task, and its sun jumps into the tick. In the evening the light goes out instead.
- **Routine:** each task has a set time. When you finish it, or the time is up, a cooldown runs and then the next task starts. Slide the tasks into the order you want. A tap opens one as a card, and you slide on to the next; each has its own cooldown. Pause any time; a reminder comes every 5 minutes until you go on.
- **Track my time:** do a task while the clock runs, and your routine can use exactly the time it took. That also works while you create a new one. Or set any time you like, down to the second.
- **Dynamic Island and Lock Screen:** the running task and its time stay in sight when you leave the app, with Done and Pause. On request also how many of today's tasks are left.
- **Several routines a day:** the morning, the gym, the evening or anything else, each with its own tasks and start time. They lie on a line that a small sun travels along, and the one that fits the time is shown by itself.
- **Profiles:** other routines for work days, weekends or holidays. Switch by hand, by weekday, or for one date.
- **Water:** a routine task that counts bottles towards a daily goal.
- **Ready-made routines:** ten to choose from in Settings. They are only suggested on the start screen if you switch that on.
- **Packs:** your routines in a file, to share with anyone who has Dawnline. You see what is in a pack before anything is added.
- **To-do:** tasks, folders and lists, each in a section of its own. A folder holds its tasks and lists on one card. What comes later waits in Upcoming, day by day, until its day. You choose which sections show.
- **Quick:** a task for a few minutes. One tap starts it, a ring shows the time, and it is gone when the time is up. A history shows what you did, and starts it again.
- **Apple's Reminders:** connect it, and each of its lists becomes a folder. Changes go both ways. Or copy your reminders once and use only Dawnline.
- **Apple's Calendar:** today's events under your routine, with a word when the two would overlap, and your to-dos and mornings in a Dawnline calendar. Google and Outlook calendars on the iPhone work too.
- **Obsidian:** connect your vault, and your to-dos and routine live in two notes there. Tick or edit them in either app.
- **Journey:** your own comet, which gets brighter with every level and becomes a crystal. XP pays for time that really went by, up to 100 a day, so it can't be rushed. The comet also carries you from tab to tab.
- **Bin:** deleted to-dos drop into a bin, can be put back, and are deleted forever after a time you choose.
- **Icons:** over 900, picked from the words you type: "clean my clothes" gets a washing machine.
- **Start time:** a notification when your routine starts, repeated every 2 minutes until you open the app if you want that. The routine begins when you open it.
- **Hands-free:** a shower ends by itself when the water stops, brushing your teeth when you put the toothbrush away. Dawnline hears it, on your iPhone only. Off until you switch it on for a task.
- **You're up:** a notification as soon as you are out of bed, from your first steps, your alarm, waking up or your charger. Off until you set it up.
- **Themes:** Original, whose sky follows the real sun, Horizon with a sun that crosses the sky, and Lines, always dark, in which the time of a task rises as fine white or golden lines.
- **App icons:** the sun behind a line of frosted glass, and twenty-one others to choose from.
- **Corners:** six styles for every card, row and button, from smooth like the iPhone to cut.

Built for iOS 27. No account and no servers: what you write stays on the phone, and in Apple's Calendar, Reminders or your Obsidian vault if you connect them.

## Build

`Core/` holds the rules and runs on any machine with Swift:

```sh
swift test
```

Two quick checks for the app itself also run without a Mac, and print nothing when all is well:

```sh
Tools/app-check/check.sh          # the types of the whole app
Tools/screen-test-check/check.sh  # the types of the screen tests
```

The app in `App/` needs a Mac with Xcode 27:

```sh
brew install xcodegen
xcodegen generate
open Dawnline.xcodeproj
```

The "Build, test and IPA" workflow does the same on GitHub and makes an unsigned `.ipa` for SideStore, Feather or AltStore.

The design is in [docs/design.md](docs/design.md). The app icons are drawn by `Tools/make_glass_icons.py` and `Tools/make_icons.py`.

## Licence

Copyright (c) 2026 TrapNouz. All rights reserved. The code is here to be viewed; copying, changing, building or sharing it needs written permission. See [LICENSE](LICENSE).
