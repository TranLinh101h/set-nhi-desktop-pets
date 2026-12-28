# Sét Nhí Desktop Pets

A tiny warrior robot called **Sét Nhí** ("Little Lightning"), a chubby **corgi** and a goofy **cat** that live on your desktop. They wander around, play and fight, shock each other, and help you get work done. All characters are original and drawn entirely in code.

![Sét Nhí and his 15 transformations](docs/transformations.gif)

## Fun

| | |
|---|---|
| ![Shock](docs/shock.gif) | ![Corgi ride](docs/corgi-ride.gif) |
| **Static shock.** Any pet he brushes past gets zapped. | **Corgi ride.** A few laps, then he is thrown off. |
| ![Levitation](docs/levitation.gif) | ![Concert](docs/concert.gif) |
| **Levitation.** The mage lifts a pet into the air. | **Concert.** He drums, everybody dances. |

There is also petting, chasing the robot, the cat pouncing on him, and what the corgi and the cat do together: chases, boxing, ambushes, races, naps and playing ball.

**Bug hunting.** Now and then a bug crawls onto the screen. Sét Nhí keeps changing form until it is beaten.

![Fighting a bug](docs/bug-fight.gif)

**Shooting deleted text.** Press Delete and he blasts the letter that just vanished. The explosion matches the text size.

![Shooting deleted text](docs/shooting-text.gif)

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
- Only **shooting deleted text** needs a permission: System Settings > Privacy & Security > Accessibility. The app reacts to the Delete key alone and asks for the position of the caret, not for the text.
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
