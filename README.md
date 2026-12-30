# Sét Nhí Desktop Pets

A tiny warrior robot called **Sét Nhí** ("Little Lightning"), a chubby **corgi** and a goofy **cat** that live on your desktop. They wander around, play and fight, shock each other, and help you get work done. All characters are original and drawn entirely in code.

![Sét Nhí and his 15 transformations](docs/transformations.gif)

## Superheroes

Every shock charges a pet by a third. Once it is full, the next one turns it into a superhero: **Cẩu Sấm** ("Thunder Hound") the corgi and **Miêu Vuốt** ("Clawed Cat").

![The corgi and the cat as superheroes](docs/superheroes.gif)

- **Sparring with Sét Nhí:** first to four hits wins. The loser sulks for a moment, then they make up. Click on a fighter to cheer for it.
- **Rogue office machines** raid the desktop now and then: a printer that jams, a vacuum cleaner the cat likes to ride, and the boss, an alarm clock called **Deadline**. It takes the Superpet Tower to beat it: Sét Nhí on the corgi, the cat on his head.

![A printer, a vacuum cleaner and an alarm clock on the loose](docs/rogues.gif)

## Fun

| | |
|---|---|
| ![Shock](docs/shock.gif) | ![Corgi ride](docs/corgi-ride.gif) |
| **Static shock.** Any pet he brushes past gets zapped. | **Corgi ride.** A few laps, then he is thrown off. |
| ![Levitation](docs/levitation.gif) | ![Concert](docs/concert.gif) |
| **Levitation.** The mage lifts a pet into the air. | **Concert.** He drums, everybody dances. |

**Games for all of them:** hide and seek behind your windows, a laser dot that follows your cursor, a conga line, pushing a cup off a window, tug of war (click the one you want to help), a cardboard box that creeps up on the corgi, and a lion dance around the lunar new year. The corgi also buries a bone and digs it up on another day.

**Comedy.** Twelve little sketches with a punchline: an urgent meeting that decides nothing, a group photo that takes three attempts, a skipping rope that is too much for short legs, a banana peel that gets both of them, a rain cloud with a grudge, statues that creep up on your cursor while it rests, a magic trick without a second half, contagious hiccups, the cat repeating everything the corgi says, fainting for attention (cured by your cursor), sunglasses, and exercise with a glass of water at the end.

![A banana peel, a rain cloud, sunglasses and a very sick corgi](docs/comedy.gif)

There is also petting, chasing the robot, the cat pouncing on him, and what the corgi and the cat do together: chases, boxing, ambushes, races, naps and playing ball.

**Bug hunting.** Now and then a bug crawls onto the screen. Sét Nhí keeps changing form until it is beaten.

![Fighting a bug](docs/bug-fight.gif)

**Shooting deleted text.** Press Delete and he blasts the letter that just vanished. The explosion matches the text size.

![Shooting deleted text](docs/shooting-text.gif)

**A life of their own.** They follow the cursor with their heads, sit and lie down properly, blink at odd moments, dream, and walk around each other. They learn which tricks you like (pet them right after one), develop a character over time, notice when you are back after a break, and keep calm while you type. During a focus session or a film in full screen they lie still in a corner.

**They notice things.** Shake the mouse and they run to it. Click the same button ten times and the corgi does breathing exercises with you. They have a comment on a lost connection, a hand on the keyboard, twenty open windows, Gradle, Monday morning, Friday evening and the days left until Tết. When you come back too early, they were not doing anything at all.

## Out of your way

Nobody stands on, walks across or covers a text field, with speech bubbles or otherwise, not even in the middle of a fight. Click into a chat box or start typing, and whoever is there hops aside, faintly visible on the way. The rest of the screen stays theirs, and the field moves along with its window.

- With the Accessibility permission macOS tells where the fields are. Without it the app works it out from where you click and type.
- In a page-filling editor they keep away from the line you are writing.
- They lie still during films, presentations and calls, and vanish while you take a screenshot (⌘⇧4, ⌘⇧5).

Each of these has its own switch.

## Useful

- **Notification alerts** when an app shows a badge in the Dock. Click the robot to open that app.
- **Reminders** you set yourself, and regular breaks.
- **Focus mode:** he stands guard and holds back notifications until the time is up.
- **Dev server watch:** tells you when a server starts, stops, or shares a port with another project.
- **Drop files on him:** pictures become lighter copies, everything else a zip. Originals stay untouched.
- **Warnings** for low battery, a busy processor and a full disk.

![Control panel](docs/control-panel.png)

Each character has its own switch. The app's interface is in Vietnamese.

## Install on macOS

Needs macOS 13 or later and the Command Line Tools (`xcode-select --install`).

```bash
./run.sh
```

- Click the icon in the menu bar, or right-click a character, to open the control panel.
- Click a character to poke it, drag to carry it, fling to throw it.
- To uninstall, choose **Thoát** (Quit) in the control panel and delete this folder.

### Share it with another Mac

`./tools/pack_mac.sh` creates `dist/SetNhi-Mac.zip` with the app for Apple silicon and Intel and a short guide. The app is not notarized by Apple, so the other Mac asks for confirmation once, under System Settings > Privacy & Security > Open Anyway.

## Install on Windows

The Windows 10/11 edition has the corgi and the cat only.

1. On a Mac, run `./tools/pack_windows.sh` to create `dist/CorgiCursor-Windows.zip`.
2. On Windows, extract the whole zip and double-click `install.bat`. Remove it with `uninstall.bat`.

The current Windows version (0.4) has not been compiled and tested yet.

## Privacy

- Everything runs on your computer. Nothing is sent over the network.
- Key presses are only counted, never read. Notification contents are never read.
- To know when you usually stop working, the app keeps the minutes of activity per hour of the week on this Mac, nothing else.
- One permission is optional: System Settings > Privacy & Security > Accessibility. **Shooting deleted text** needs it, and **keeping text fields free** is more exact with it. The app reacts to the Delete key alone and asks for the position of fields and caret, never for the text.
- Whether some app uses the microphone, and whether there is a network, is all it knows about your calls and your connection.
- After a rebuild, macOS may want that permission switched off and on again, so `run.sh` rebuilds only when the code has changed.

### Accurate shots in VS Code and Cursor

These editors reveal the caret only in screen reader mode, which changes how they work. By default he therefore aims at the place you last clicked. For exact shots, add this to the editor's `settings.json` and restart Sét Nhí:

```json
"editor.accessibilitySupport": "off"
```

## Code

| Where | What |
|---|---|
| `SetNhi/RobotBrain.swift`, `RobotForm.swift` | Behaviour and forms of the robot |
| `SetNhi/PetBrain.swift`, `PetMind.swift`, `Lines.swift` | Behaviour, needs and speech of the corgi and the cat |
| `SetNhi/Encounters.swift` | Robot and pets: shocks and shared games |
| `SetNhi/Battle.swift`, `Rogue.swift` | Superheroes, sparring and the rogue machines |
| `SetNhi/Party.swift`, `Comedy.swift`, `ToyPanel.swift` | Group games, sketches and their toys |
| `SetNhi/Director.swift`, `Presence.swift` | What is played when, and when to keep quiet |
| `SetNhi/Wits.swift`, `Senses.swift` | What they notice in your day, and what they say about it |
| `SetNhi/Clearing.swift`, `InputWatcher.swift` | Where the text fields are, and how to keep off them |
| `SetNhi/Duo.swift`, `Ball.swift`, `Foe.swift` | Corgi and cat, the ball, the bugs |
| `SetNhi/DeleteWatcher.swift`, `ShotPanel.swift` | Shooting deleted text |
| `SetNhi/BadgeWatcher.swift`, `ServerWatcher.swift`, `SystemWatcher.swift`, `Reminders.swift`, `FileHelper.swift` | Work helpers |
| `SetNhi/*Panel.swift`, `FX.swift`, `AppDelegate.swift` | Windows, effects, control panel |
| `SetNhi/SheetStore.swift` | Sprite sheets, decoded and shrunk in the background |
| `windows/` | Windows edition in C# 5 |
| `tools/*_render.c` | 3D models of the characters, baked into sprites |

Simulate hours of behaviour without opening a window:

```bash
./tools/check.sh
```

Bake all sprites again from code:

```bash
./tools/render_all.sh
```

## Author

[TranLinh101h](https://github.com/TranLinh101h)
