# Dawnline: design

A native iPhone app that walks you through your morning one task at a time, with a to-do list beside it.
Approved from the "Clean version" mockups on 2026-12-23.

## Why

Get moving in the morning without having to decide what comes next.

## What it does

**Routine**
- Tasks run in order. Each has a set time, and the screen counts down until the next task starts.
- At zero the next task starts by itself. A task that was not marked done stays unfinished.
- Done early: the rest of the time is free time. The next task can also be started right away.
- "+1 min" pushes everything after it back. "Skip" starts the next task now.
- Each task has a name, an icon, a length and the weekdays it runs on.
- The run follows the clock, so it stays right while the phone is locked or the app is closed.

**Water** is a kind of routine task: bottle size, daily goal, and a drop to tap for each bottle.
Bottles can also be added outside the routine, from the start screen.

**To-do**
- To-dos have an icon, notes, date, time, reminder, repeat and priority.
- Lists (such as groceries) have an icon and items to tick off.
- Repeating to-dos come back on their next date the day after they are ticked.
- Folders are sections: a to-do or list in a folder shows there, whatever its date. The folder says how much is left and how much is for today.
- Deleting puts things in the bin, with no question first, because they can be put back. The bin's place in the bottom bar is fixed, so the row can fly into it. A shorter time that would delete something at once asks first.
- Finished to-dos can drop into the bin as well. Off by default; repeating ones and ones from Reminders never do.

**Apple's Reminders** (off by default)
- Reminders is always right: changes made here are sent first, then its state is taken over.
- Only fields that were changed are written, so places, subtasks and unusual repeats survive.
- Icon, colour and folder exist only in Dawnline. A list becomes a folder once; moving a to-do to another folder here is kept.
- Apple's app does the reminding for these, so nothing rings twice.
- To-dos added in Dawnline stay in Dawnline. Something put back from the bin comes back as Dawnline's own.

**Icons**
- `Core/IconCatalog.swift` maps English words and phrases to symbols. A whole phrase beats a word, a telling word beats a common one.
- The icon follows the name until one is picked by hand. Symbols that stand for Apple's own products are left out.

**Presets** are never added or suggested unasked. The suggestion row is a setting, off by default.

**Mornings**
- A notification at the chosen time. Tapping it starts the routine.
- A "Start routine" action for Shortcuts, so an automation can open the app at a set time. The app shows how to set it up.
- No alarm. iOS may refuse to open an app while the phone is locked; the notification covers that.

## Look

- From Apple: open space, light numerals, soft sky, glass navigation, system font and SF Symbols.
- From Google: scalloped badges, a rippling progress line, tinted buttons that change shape when pressed, lists as connected tiles.
- The sun moves along the horizon as the timer, and the sky brightens through the morning.
- Follows light and dark mode, text size and Reduce Motion.

## Approaches considered

1. **Native SwiftUI (chosen).** Smoothest motion, real glass, SF Symbols, Shortcuts support.
2. React Native or Flutter. Would also cover Android, but glass and Shortcuts need native code anyway.
3. Web app. Quickest, but has no reliable local notifications and no Shortcuts action.

## Structure

- `Core/`: rules with no UI (run clock, repeats, water, reminder planning, saving). Tested on any machine with Swift.
- `App/`: SwiftUI screens, notifications and the Shortcuts action. iOS 26 or later.
- Everything is stored in one JSON file on the phone. No account, no network. New values are optional in the file, so older files keep opening.

## Not in version 1

Alarm sounds, streaks, widgets, Live Activities, syncing, Android.
