# Dawnline: design

A native iPhone app that walks you through your morning one task at a time, with a to-do list beside it.
Approved from the "Clean version" mockups on 2026-12-23.

## Why

Get moving in the morning without having to decide what comes next.

## What it does

**Routine**
- Tasks run in order. Each has a set time, and the screen counts it down.
- Between two tasks there is a cooldown: 1 minute at first, 10 seconds to 30 minutes, or none. It starts when a task is done or its time is up, and then the next task starts by itself. A task that was not marked done stays unfinished. One whose time ran out can still be confirmed during its cooldown, or on the last page, with "I did it".
- Done early: the time that was left is gone. During a cooldown a minute can be added, or the next task started right away.
- A new cooldown length counts from the next cooldown on. Totals, the end in Calendar and the clash warning include the cooldowns.
- "+1 min" pushes everything after it back. "Skip" starts the next task now, without a cooldown.
- Pause stops the clock, and with it every later start and notification. The page counts up how long the pause has lasted and says what is left of the task. A notification comes every 5 minutes until it goes on, for two hours at most (24 of the 64 iOS allows). Settings can switch that off. A pause from the day before that lasted over 4 hours ends the run.
- Each task has a name, an icon, a length, a cooldown and the weekdays it runs on.
- There is one way to change a task: a tap on it. It opens as a card over the page, with the other tasks beside it to slide to. The strip in place of the tab bar shows all of them. The page stays to be seen behind the card, only a touch out of focus and hardly darker (`.showsCards`). The cards themselves are never see-through. Nothing has to be saved. Settings can switch to one plain page per task.
- The list shows no cooldowns. They belong to each task and are on its card.
- Edit beside the title brings out a grip beside each task. Without it nothing can be moved, because it happened by accident. The grip slides a task to another place. The others make room, and the page scrolls on when the finger is close to its end. Tasks for other weekdays keep their place in the routine and are in Other days, below today's.
- The run follows the clock, so it stays right while the phone is locked or the app is closed.
- The sky follows the day: night, dawn, morning, day and dusk, with the sun from left to right between sunrise and sunset, then the moon in its real phase. The times are worked out from the city of the phone's time zone, so nothing asks for a location. While a routine runs, the sun or moon follows the task's time instead, and the sky stays that of the hour.
- The page greets by the time of day. Once the routine was done it says "Routine complete" instead, or "Done for today" with how many tasks were finished, until the next day. A routine that was ended early, or in which nothing was ticked, does not count. Each profile has its own.

**Water** is a kind of routine task: bottle size, daily goal, and a drop to tap for each bottle.
Bottles can also be added outside the routine, from the start screen.

**Themes**

- A theme changes the whole app: its colours, how things are drawn, and how they move. `Look` is saved with the data ("dawn", "classic", "ink"), and `Appearance` knows which one is on. All colours come from `Palette`, which asks there, so a page never asks for a theme only to get a colour.
- Original: what lies ahead is night, what is done is day. Horizon: the sun crosses the sky. Lines (`Look.ink` in the code): always dark, with one colour that shines, white or gold (`InkTone`).
- On the Theme page each one goes round by itself in a small picture (`ThemeRound`). It shows a running task, because that is where they differ most. The two colours of Lines can be chosen below.
- Lines has one idea: time is water made of fine lines. A task fills the screen with them, "Done" fills it in one go, the cooldown drains it (`InkMotion`, tested picture by picture: nothing ever jumps). `InkSurface.line` says where each of the 45 lines is. They are close together at the surface and further apart below.
- No grey areas, no gradients and nothing large that is bright. The page behind the lines stays as dark as it is, and behind words the lines step back softly.
- Cards are barely lighter than the page and have a thin rim. Symbols are outlines (`InkSymbol`) on a round ground, in the one colour. Buttons are solid.
- With very large text the running page scrolls, as in the other themes, and with "Reduce Motion" only the time moves the lines.
- "Lines at night" (off until someone wants it) shows Original by day and Lines from sunset to sunrise. `AppModel.look` is what is shown, `AppData.look` what was chosen. It never changes in the middle of a routine.

**Dynamic Island and Lock Screen**

- One Live Activity, one thing at a time: the routine first, then a tracked time, then the quick task that ends first. The number of open tasks only when nothing runs, and only for those who switched it on.
- There is no server, so nobody can change it while the app sleeps. Everything that follows by the clock is in it from the start (`Island`), and iOS counts. Fresh, it shows the current task with a big clock. Once that time is up and the app could not say what came then, it shows a ring for each task instead: each one waits and fills when it is its turn. That is right at any moment, however long nobody touches the iPhone. Never show a name as "now" there that could be wrong.
- `IslandFace` decides about words, clock and buttons for all sizes, and is tested. `Widgets` only draws. The card on the Lock Screen may be 160 points high, more is cut off.
- A button runs `IslandPress` inside of the app, without opening it. "Done" and "Start now" know the task they were drawn for, so a late tap never finishes the next one. "Pause" counts for what goes on when it arrives.
- From the tap on, the words and the clock are dimmed until the card has changed. While the iPhone is locked, iOS runs a button only once it has recognized the person.
- For every tap iOS first starts a helper of its own (`BackgroundShortcutRunner`). An iPhone does that at once. On a GitHub Mac it took 27 to 94 seconds, and the app answered within about a second after it. So a slow answer there says nothing about the app, and the tests wait for minutes.
- After every change iOS draws the whole card anew, and it stops the card's process when that takes longer than about 11 seconds (`ChronodWidgetExtensionWatchdog`). Keep the card light.
- iOS lets an app start one only while it is open. Changing and ending works at any time. Wiped off the Lock Screen, it stays away until something new begins.
- A finished routine leaves the island at once and stays on the Lock Screen for 5 minutes as "Routine complete".
- The colours are those of the app at night, on every wallpaper. The island itself is always black.

**Track my time**

- It answers one question: how long does this really take me? So it is its own thing, apart from the running routine, and one task at a time.
- It uses the cards of the routine. First the time the task has now, then a clock that goes up, then both times beside each other and the question. All three are equally high, with the big button in the same place.
- The routine only changes when someone says so. "Keep 10 min" is as easy as "Use this time".
- The time is a start date (`TimeTrack`), so it goes on while the iPhone is locked or the app is closed. While it runs, the app opens with its card.
- Stopped within 5 seconds, it was a slip and nothing is asked. After twice the time of the task, and at least 10 minutes more than it, a reminder comes. After 3 hours it is forgotten. An answer can wait for a day, in a row under Start.
- When the routine starts in the middle of it, the clock stops there, and the question waits until the routine is over.
- A new task can take its time while it is made ("Track it now"). Saved in the middle of it, the clock goes on in the routine and asks there. The same goes for a task that is changed on its page.
- "Custom time" opens two wheels, minutes and seconds (`TimeWheels`), for a task and for a cooldown.
- A task keeps whole minutes and, only when it needs them, the seconds beside them (`RoutineTask.length`). Files and packs of earlier versions stay the same, and an earlier version reads the minutes of a new pack.

**Quick**
- For what only matters now: turn the pizza, call back in ten minutes. A task here always has an end, and then it is gone. It leaves the page, is not in the bin, and pays no XP: anyone could make as many as they like.
- What is over is in the history behind the round button (`QuickRecord`), for 30 days and at most 200. A tick on its badge means that someone finished it, without one its time ran out. One that was stopped is not in there. The button on each starts the same one again.
- A tap on the ring has to count at once: the row leaves after 0.2 seconds, with its tick on all the way out. It used to wait 0.65 seconds and lost the tick before it went, and the owner thought it stayed.
- It has to be faster than doing it from memory. One tap on a time starts it, a name is optional (`QuickTask`).
- It looks like the to-do page. The owner did not want a picture of its own here: a first idea with small setting suns had too many colours. Time shows in one place only, the ring around the empty tick. In the last minute the clock turns orange.
- When the time is up it says so for 10 seconds, with the buttons for more time, and leaves. From its notification it can still be brought back for an hour ("5 more minutes").
- The next one to end is on top, and its time stands in the tab bar instead of the word Quick, so it can be seen from every page.
- Notifications: on the way and at the end, 16 at most for all quick tasks together, right after the routine's.

**To-do**
- To-dos have an icon, notes, date, time, reminder, repeat and priority.
- The page has a section for each kind of thing, with a title, an icon and a number: Tasks, Folders, Lists, Upcoming, Done. The same icon and colour stand for the same thing everywhere, also in the menu at the top (`TodoPart`).
- Whatever belongs together lies on one card, whatever the chosen corners do with single rows (`onOneCard`). An open folder is one card with small titles: Tasks, Lists. Before 2.4.0 the folder, its tasks, its Upcoming, its lists and its add button were all the same bar, and nobody could tell them apart.
- A task is round, a list has corners: its icon, its ticks and the empty box where the next item goes. The ticks are in the colour of the list. An empty one says "Empty list". So a list can be told from a task without its title.
- Folders and lists work the same way (`CardHeader`): a tap opens and closes them, the dots hold everything else. The names in a card begin at the same place, whatever the size of the icon.
- A button says what it adds: Task or List in a folder, "Add an item" in a list, where the keyboard is there right away.
- Repeating to-dos come back on their next date the day after they are ticked.
- The page is called Today, so it shows what is for today, late or without a date.
- All that comes later is in one place, Upcoming, at the end of the page. A folder only says how many wait. It is closed at first and says how many there are and when the next one is, but not which. Open, every day has its date on the left, and the days hang together on a thin line. On its day a to-do moves up into its folder, at midnight if the app is open.
- What opens near the end of the page moves the page up until it can be seen. Something long stops with its title in the upper third.
- Everything has a tag with its folder (`FolderTag`), or "No folder". Without any folder there are no tags.
- From 1.6.1 to 2.3.0 each folder had an Upcoming of its own, and two or three of them on one page were confusing. Who prefers it can switch it on in the menu at the top (`keepsUpcomingInFolders`). It then stands in the folder under its own small title.
- A folder says how much is left and how much is for today, and with nothing for today how many are upcoming.
- A list can remove its ticked items. They leave after 2 seconds, so a tick on the wrong one can be taken back, and do not go to the bin: a week of groceries would bury everything else in it.
- The button at the top hides sections. Nothing in them changes, and their notifications still come. The button is orange while something is hidden.
- Deleting puts things in the bin, with no question first, because they can be put back. The bin's place in the bottom bar is fixed, so the row can fly into it. A shorter time that would delete something at once asks first.
- Finished to-dos can drop into the bin as well. Off by default; repeating ones and ones from Reminders never do.

**Apple's Reminders** (off by default)
- Reminders is always right: changes made here are sent first, then its state is taken over.
- Copying makes own to-dos and turns the connection off. Reminders stays as it was. What was copied is remembered, so copying or connecting again shows nothing twice.
- Only fields that were changed are written, so places, subtasks and unusual repeats survive.
- Icon, colour and folder exist only in Dawnline. A list becomes a folder once; moving a to-do to another folder here is kept.
- Apple's app does the reminding for these, so nothing rings twice.
- To-dos added in Dawnline stay in Dawnline. Something put back from the bin comes back as Dawnline's own.

**Apple's Calendar** (off by default)
- Three switches: show events here, add to-dos there, add the routine there. Events are not saved in the app.
- Shows what is left of today: all-day events first, then by time. Declined and cancelled ones stay away.
- When a routine started now would end after the next event begins, a line says so. It never moves or shortens the routine.
- Tasks go one way, into a calendar of their own named Dawnline. No other calendar is ever written to.
- In there: open to-dos with a date (30 minutes when they have a time) and the next 14 mornings once there is a start time. Items from Apple's Reminders stay out, since Calendar shows those itself.
- They have no alert. The notification comes from Dawnline, and Calendar would add its own default one.
- Each event carries a `dawnline://` link, which opens the app and is how it is recognised. Anything else in that calendar is left alone.
- Deleting the calendar switches this off. Switching it off removes the events, and the calendar if nothing else is in it.

**Obsidian** (off by default)
- Works on `Dawnline/Tasks.md` and `Dawnline/Routine.md` in the vault. No other note is opened. The vault has to be in the Files app: iCloud Drive or On My iPhone.
- To-dos are ordinary checkboxes with the Tasks plugin's marks for dates, times, repeats and priority. A `##` heading is a folder, a bullet with checkboxes under it is a list. Routine tasks are `- Name (5 min, Mon Wed)`.
- Each line gets an Obsidian block ID (`^dl-…`), so renaming or moving it is seen as that and not as a new task.
- Both notes are remembered as last seen, so each change is known to come from one side. When both changed the same detail, Obsidian wins. A change counts more than a deletion, and what was deleted in Obsidian goes to the bin.
- Only lines that changed are rewritten. Other text, unknown marks, code blocks and comments stay as they are. A missing or blank note is written again and never empties the app.
- A sync is all or nothing: notes are compared once more right before saving, and the data here only changes after they are saved. Two iCloud versions of a note are merged.
- Icon, colour and "remind me" exist only in Dawnline. Items from Apple's Reminders stay out of the vault.
- iOS gives no dependable way to sync while the app is closed. It syncs on opening, every few seconds while open, and on leaving.

**Icons**
- `Core/IconCatalog.swift` maps English words and phrases to symbols. A whole phrase beats a word, a telling word beats a common one.
- The icon follows the name until one is picked by hand. Symbols that stand for Apple's own products are left out.

**Packs** are routines in a small JSON file ending in `.dawnline`, sent with the share sheet and opened from any app.

- A pack holds names, icons, times, weekdays and water goals. It never holds results, to-dos, settings or anything that runs.
- Opening one only shows it. Routines become routines of the day by default, or new profiles when one of them is for certain weekdays; one routine can also join or replace an existing one, with a question before replacing.
- Weekdays and start times are sent only if the maker switches that on, and used only if the receiver does. They never take a weekday from another profile.
- A file can come from anyone, so every value is limited and cleaned: at most 1 MB, 20 routines and 100 tasks each, known icons only, no hidden characters.
- The first number in the file is its format. A file from a newer app says so instead of opening wrongly. Format 1 must keep opening forever.
- A pack made here points at profiles, so sharing it again sends the tasks as they are then.

**Presets** are never added or suggested unasked. The suggestion row is a setting, off by default.

**Several routines a day** (nothing shows until a second one is made, except a row under the tasks that adds it)
- They are the parts of a day. Profiles are kinds of days, and each has routines of its own.
- The line of the day lies under Start: a stop for each, with its start time, or how long it takes without one. A tap on another stop shows it, a tap on the chosen one opens it. The plus at the end adds one.
- The light (`LightGlide`): 0.62 seconds on its way, a little over its goal, and half a second in which its wave calms down. Only behind it does the line move. A finger can pull it along from the sun itself, so the page still scrolls everywhere else. In Lines there is no sun: eight lines part around the stop. With Reduce Motion it is just there.
- Which one is shown: the latest that is due (from an hour before its start time) and not done; else the first one without a start time; else the last one that is done; else the next one. One that was picked by hand stays until the app was away for ten minutes.
- After a routine the light is still on it, gets a tick, and goes on to the next one a moment later.
- The first routine of a profile has the profile's ID, and its start time is the one from Settings. Deleting it moves the next one up. The last one can't be deleted.
- XP stays capped per day, whatever the number of routines.
- In Obsidian each further routine is a `##` heading: "Evening", or "Work: Evening" for one of another profile.

**Profiles** (nothing shows until a second one is made)
- Each is a routine of its own, for any purpose. The first one is called Personal and can be renamed.
- Which one a day has: the one chosen for that date, else the one for that weekday, else the one in use. A weekday belongs to one profile.
- Picking another on the start screen lasts until the next pick, or for that day only when a date or weekday decides.
- A profile can have its own start time. Copying tasks into a new profile makes them separate tasks.
- In Obsidian's routine note a profile is a `##` heading with its name. A heading that is no profile stays the writer's own, and its tasks belong to the first one.

**Hands-free**
- A task can end by the sound it makes, so that nobody has to touch the phone with wet hands. Off for every task until someone switches it on, on its card.
- Three sounds: running water, a toothbrush and a vacuum cleaner. iOS knows them by name (`SNClassifySoundRequest`, on the iPhone itself). Which one a task has depends on its icon, not on its name, so it works in every language (`SoundSign`).
- The rules are plain values in `Core/HandsFree.swift`: some sound in all before its end means anything (30 seconds, teeth 20), a quiet time (45 seconds, teeth 20), then a few seconds in which "Not yet" waits twice as long (15, teeth 10).
- How sure iOS has to be is measured, not guessed. The app's settings were tried on ESC-50, 2000 public recordings of 50 everyday sounds, also softer and with songs over them. It hardly ever takes anything else for a toothbrush or a vacuum cleaner, so 7 and 5 % are enough. For water it takes 30 %, and 12 % beside music, which on its own never sounds like water.
- A fan that runs on after the shower sounds a little like water as well. Below 50 % it only counts when it is about as loud as the shower was.
- Whole tasks played with these recordings through the real rules, most of them over a minute after the sound stops:

| | never noticed | ended too early | still going 4 minutes later |
| --- | --- | --- | --- |
| Shower | 3 % | 0 % | 0 % |
| Shower, a fan goes on | 1 % | 0 % | 6 % |
| Shower, music as loud | 7 % | 0 % | 2 % |
| Shower, music four times as loud | 43 % | 2 % | 3 % |
| Toothbrush | 2 % | 0 % | 0 % |
| Vacuum cleaner | 3 % | 0 % | 1 % |

- When nothing is noticed, the task simply runs until its time is up, like any other.
- Between the two round buttons stands what is heard: listening, running, off, done in a few seconds.
- The microphone runs only while such a task runs, also with the screen off, and music goes on. Each second of sound is looked at once and forgotten.
- iOS opens the microphone only for an app that is on the screen. So it is open already in the cooldown right before such a task ("Ready to listen", nothing counts yet), and the iPhone can be locked on the way to the shower. When Dawnline sleeps anyway, the notification at the start of the task asks to open it.
- After a pause or a phone call the quiet starts anew: whoever comes back is not done yet.
- When the microphone changes in the wrong moment (a call, headphones), iOS ends an app that tries to open it, and Swift can't catch that. So the few calls that can do this are in `App/OpenMicrophone.m`, where it is an answer like any other. Then it tries again: after one second, two, four, and every ten.
- A task whose time ran out is still heard out during its cooldown, and then counts as done.

**When you get up**
- A notification that the routine is ready, as soon as someone is out of bed. Nothing of it is on before they set it up.
- iOS lets an app sleep all night, and tells it about steps only about once an hour. So the signal comes from an automation in Apple's Shortcuts app: an alarm that is stopped, waking up, or an iPhone that leaves its charger. The action is "I'm up".
- Since iOS 27 an action may go on for hours. "Wait for my first steps" runs a little before someone gets up, looks at the steps every ten seconds, and speaks up after 15 of them. It ends after the hours that were chosen, or when the routine was started. iOS shows meanwhile that it is waiting.
- It is said once a morning (`Core/WakeUp.swift`): from 4 hours before to 6 hours after the start time, or between 3:00 and 14:00 without one. A second alarm counts again after ten minutes. Never when the routine was started or nothing is planned.
- The page shows a small lock screen where the notification drops in, the steps to set it up, a way to try it, and when the last signal came.

**App icon**
- Dawn is the app's own: black, with the sun behind a line of frosted glass. White is the same without colour, and Steps are three steps up to the sun. All three are pictures.
- The Rising switch was the app's own up to 2.0: steps from night to morning, with the last one switched on. It has four looks: dark, light, auto (follows the Home Screen) and glass. They are Icon Composer files, so iOS adds the glass, the clear and the tinted look itself. Each takes about 5 MB, so all the others are flat pictures.
- White lines and Gold lines belong to the theme Lines: a sun that sinks into six lines, in one solid colour.
- Everything but the first five waits behind "Show more icons", which is open when one of them is in use.

**Mornings**
- Off until switched on, in the introduction or in Settings. The introduction shows once and can be skipped.
- A notification at the start time says the routine is starting. The routine itself begins when the app is opened, so no time is lost while the phone lies there.
- It can come back every 2 minutes until the app is opened. iOS has no such thing and keeps at most 64 notifications, so 30 are planned ahead (an hour) for each of the next two mornings, and 16 places are kept for to-dos. Every morning gets the first one, however long the app stays closed.
- Opening the app at or after the start time answers them for that day. A start time moved to later the same day counts again.
- They are time sensitive, like Calendar's, so that a Focus or a summary does not hold them back in the morning. That needs the Time Sensitive permission when the app is signed; without it iOS treats them as normal ones.
- Optionally, opening the app starts the routine: once a day, from an hour before the start time until four hours after. Not when it was opened for a to-do.
- A "Start routine" action for Shortcuts, so an automation can open the app at a set time. The app shows how to set it up.
- No alarm. iOS may refuse to open an app while the phone is locked; the notification covers that.

**Cooldowns**
- Each belongs to the task before it. A task without one of its own has the usual one, which Settings sets. A new task goes along with the others in its routine.
- The one after the last task is remembered but never runs, so moving tasks loses nothing.
- The routine shows only its tasks. The cooldown of each is on its card, with the usual lengths one tap away.
- Choosing one also counts for a routine that is running, from its next cooldown on.

**Corners**
- Six styles, named after how they look and not after a company. The rules are in `Core/Corners.swift`; `CornerShape` draws them.
- In Smooth, Crisp and Cut, rows that belong together lie on one card with thin lines between them. In Stacked, Round and Leaf each has a card of its own.
- Lists in Settings are iOS's own and keep its look.

## Night turns into day

The look that is Dawnline's own: what lies ahead is night, what is done is daylight. A glowing line, bent like the edge of the earth, lies between them.

**Routine**
- At the start night falls over the page. From then on the line climbs with the time, from above the buttons to below the top. Long tasks take more of the way than short ones, and each gets at least the room for its own mark (`Core/DawnLine.swift`).
- Words are there twice, once in the colours of each side, and the line cuts between them. So everything can be read wherever the light is. In front of the sun they are dark.
- The sun crosses the line from left to right while a task goes on. Done sends it into the tick of its task, and the next sun comes up only then. A task that is skipped or runs out of time lets it set. During a cooldown the line rests, and the sky gets brighter where the next sun will be.
- After the last task the line sweeps over the whole page. The page stays day until it gets dark outside.
- A routine started in the evening does the opposite: a bright sky ahead, night below, and dark at the end.
- Everything that moves is worked out in `Core/DawnMotion.swift` from the clock, as plain values. A test plays a whole routine picture by picture and fails when anything jumps.
- For minutes at a time only the stars move. The rest is drawn again when it has moved by a pixel, so an hour of routine does not cost much battery.

**To-do**
- What is open lies in the night, what was ticked today in the light below the line, the last one first. What was done before is folded up below that.
- A ticked row turns to day from its tick outwards, waits long enough to take it back (0.4 seconds), and drops into the light. Unticked, it goes back.
- A list goes there when all of it is ticked. One that is in a folder stays in its folder. A to-do from a folder says in the light where it belongs.
- When something was done today and nothing is left, the whole page is day. That also counts when finished to-dos go to the bin.

- The line then leaves its sun in the sky, above "All done".

**Introduction**
- It begins at night with the line low. With every page the line climbs, and at the end the day takes the whole screen before the app is there.

**Limits**
- Very large text looks like Horizon, because those pages have to scroll. With Reduce Motion the line stands where it belongs and nothing flies.
- On a dark iPhone the day is softer, and once everything is done the sky is deep blue at the top, on both pages, so that the clock can be read on it. All four tabs show the sky of the hour (`HourSky`), by the real sun and not by the setting of the iPhone: light while it is up, dark once it has set, exactly at sunset. What is done lies in the light by day and in warm lamplight at night. On a dark iPhone the day is a little softer.
- Settings > Theme switches to another look.

## Glass
- The app's own bars and buttons use `.onGlass(in:)`, never `.glassEffect` directly. `Core/GlassTone.swift` turns the place of the slider (-1 clear, 0 as on the iPhone, 1 dark) into the kind of glass and how much colour lies in it.
- From a certain point on the glass is dark, and what lies on it has the colours of a dark iPhone. The greys in between are skipped, because nothing can be read well on them. A test checks the contrast for every place of the slider on every kind of ground.
- Menus and sheets belong to iOS and follow the iPhone.

## Look

- From Apple: open space, light numerals, soft sky, glass navigation, system font and SF Symbols.
- From Google: scalloped badges, a rippling progress line, tinted buttons that change shape when pressed.
- The sun moves along the horizon as the timer, and the sky brightens through the morning.
- Follows light and dark mode, text size and Reduce Motion.
- Motion: the routine is one page all along. Its words and buttons change in place, and the sun glides to where it belongs next. The two pages lie side by side. What changes behind a page waits until the page is out of the way. Rows, cards and sections settle in and out, and what a switch turns on comes out from behind it. A page grows out of the button or row that opened it, fills the screen, and goes back in there when it is closed or pulled down. What it came from stays until then, even if the page made it needless. What opens from a menu or from another app slides up as a sheet. Pages that grow are never sheets: iOS lets those jump up when they are let go. iOS also hides what a page grows out of, and has had bugs where it stays hidden, so that is a barely visible copy behind the button, never the button itself. iOS doesn't find a copy that is quite clear. With Reduce Motion nothing grows: pages slide up, and the rest only fades.

## Approaches considered

1. **Native SwiftUI (chosen).** Smoothest motion, real glass, SF Symbols, Shortcuts support.
2. React Native or Flutter. Would also cover Android, but glass and Shortcuts need native code anyway.
3. Web app. Quickest, but has no reliable local notifications and no Shortcuts action.

**Journey** is XP and levels. The rules are in `Core/Journey.swift`, and each way to cheat has a test in `JourneyTests`.
- At most 100 XP a day: routine tasks 60, the whole routine 10, to-dos 15, water 5, days in a row 10.
- A task pays 2 XP for every planned minute, 10 at most, in full once half of its time really went by. Pauses don't count. Only a task marked done pays, once a day.
- The whole routine pays when it has 3 or more tasks and all of them paid in full.
- A to-do pays 3, five a day at most, once it was on the list for 10 minutes. One that repeats pays once a day, any other once ever. Items in a list pay nothing.
- Days in a row pay 2 more each day, up to 10. Days without tasks don't break the row.
- XP never goes down, and is never read from a pack, the vault or Reminders.
- While the phone stays on, only the time that really went by counts, whatever the date was set to. That uses the time since the phone was switched on, which nobody can set. After a restart the date is believed again, so moving the date takes a restart for every single day, and the tasks still take their real time.
- From level n to the next costs 20 + 17n, up to level 50 (21,805 XP): about a year for someone with five tasks on six days a week, and 219 days at the very fastest. After that every 1,900 XP adds a small crystal, and twelve of them make a sun.

- The page shows the comet in its sky, the level, the way to the next one, days in a row and today's XP. The seven stages are in a row below; tapping one shows how it flies, also before it is reached.
- The comet is drawn from simple shapes (`Core/CometArt.swift`). How it flies is in `Core/CometScene.swift`, how it jumps between the tabs in `Core/CometJump.swift`. The app only paints the shapes, so both can be tested and filmed without a Mac.
- The jump takes the same time at every stage; only its strength grows. Dawn Crystal is calmer than Crystal and brings the light of dawn instead, because people switch tabs dozens of times a day.
- Level 50 is celebrated once, for about five seconds, when no routine runs and no page is open (`Core/DawnMoment.swift`). From then on the crystal is in the sky of the Routine page, across from the sun, unless that is switched off on Journey. The Dawn Crystal app icon is the only one that has to be unlocked.
- After level 50 there are no more levels, and nothing is taken away. The crystals have six colours that come round again (`Core/Crystals.swift`).
- The tab bar stands still between jumps, so it costs no battery. From Bright Comet on, a shine goes over the chosen tab every nine seconds.

## Structure

- `Core/`: rules with no UI (run clock, repeats, water, reminder planning, saving). Tested on any machine with Swift.
- `App/`: SwiftUI screens, notifications and the Shortcuts action. Built with the iOS 27 tools; also runs on the version before.
- Nothing slow happens on the main thread: saving, planning notifications and merging the vault run in the background, one at a time, always with the latest state. iOS is asked for a little more time when the app is left.
- A file iOS does not give out yet (before the first unlock) is waited for, never replaced.
- Everything is stored in one JSON file on the phone, and in the two notes when a vault is connected. No account, no network. New values are optional in the file, so older files keep opening.

## Not in version 1

Alarm sounds, widgets, Live Activities, syncing between devices, Android, Notion.
