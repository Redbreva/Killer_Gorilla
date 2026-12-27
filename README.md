# Killer Gorilla (macOS Native Edition) — v1.8

A standalone native macOS arcade reimagining of the Micro Power BBC Micro classic **Killer Gorilla** (*Donkey Kong* arcade), built in Swift with **AppKit**, **Metal**, **AVAudioEngine**, **GameController**, and **CoreHaptics** — with zero external dependencies.

## Gallery

| Title page (Hi-Res) | Title page (BBC Micro) | 25M Girder Site |
|---|---|---|
| ![Title page (Hi-Res)](docs/00_title.png) | ![BBC Micro title page](docs/10_title_micro.png) | ![25M Girder Site](docs/02_girders.png) |

| 50M Conveyor Foundry | 75M Elevator Tower | 100M Rivet Summit |
|---|---|---|
| ![50M Conveyor Foundry](docs/03_foundry.png) | ![75M Elevator Tower](docs/04_elevators.png) | ![100M Rivet Summit](docs/05_rivets.png) |

| 100M Rivet Summit (BBC Micro) | High scores (F5) | Controls (F6) |
|---|---|---|
| ![100M Rivet Summit on the BBC Micro](docs/11_micro.png) | ![High scores page](docs/07_high_scores.png) | ![Controls page](docs/08_controls.png) |

| Scoring (F7) | Paused |
|---|---|
| ![Scoring page](docs/09_scoring.png) | ![Paused](docs/12_pause.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.8** | Controller pause button fixed (this code) | `Killer-Gorilla-v1.8-macOS-arm64.dmg`, `Killer-Gorilla-v1.8-macOS-arm64.zip` |
| **v1.7** | Original BBC stage layouts and ladders | `Killer-Gorilla-v1.7-macOS-arm64.dmg`, `Killer-Gorilla-v1.7-macOS-arm64.zip` |
| **v1.6** | Clearer title page and a clean start | `Killer-Gorilla-v1.6-macOS-arm64.dmg`, `Killer-Gorilla-v1.6-macOS-arm64.zip` |
| **v1.5** | Remembered display | `Killer-Gorilla-v1.5-macOS-arm64.dmg`, `Killer-Gorilla-v1.5-macOS-arm64.zip` |
| **v1.4** | Controller pause and low-battery warning | `Killer-Gorilla-v1.4-macOS-arm64.dmg`, `Killer-Gorilla-v1.4-macOS-arm64.zip` |
| **v1.3** | The BBC frame and function-key strip | `Killer-Gorilla-v1.3-macOS-arm64.dmg`, `Killer-Gorilla-v1.3-macOS-arm64.zip` |
| **v1.2** | Earlier release | `Killer-Gorilla-v1.2-macOS-arm64.dmg`, `Killer-Gorilla-v1.2-macOS-arm64.zip` |
| **v1.1** | Earlier release | `Killer-Gorilla-v1.1-macOS-arm64.dmg`, `Killer-Gorilla-v1.1-macOS-arm64.zip` |
| **v1.0** | First release | `Killer-Gorilla-v1.0-macOS-arm64.dmg`, `Killer-Gorilla-v1.0-macOS-arm64.zip` |

Both are on the [Releases](../../releases) page. The app is ad hoc signed, not notarised: the first time, right-click **Killer Gorilla.app** and choose **Open** (or allow it in **System Settings › Privacy & Security**).

## What's New in v1.8

- **The controller's pause button works**: with JOYSTICK chosen on `F8`, pressing Options (or Menu) paused the game and resumed it at once, so it seemed to do nothing. Now it pauses, and a second press resumes.

## What Was New in v1.7

- **25M Girder Site matches the BBC Micro screen**: wider left/right girder overhangs, the damsel perch positioned slightly left of centre, the two tall non-playable ladders left of the perch, the wider two-stack barrel pile behind the gorilla, authentic 13 playable solid and broken ladder positions, both hammers moved to their original locations (lower-right above deck 1, upper-left above deck 4), and no purse pickup on 25M.
- **50M Conveyor Foundry**: removed the two middle bypass ladders between floors 3 and 4 so the two outer retracting ladders are the true route up to the gorilla's conveyor, and added the parasol pickup alongside the purse and hat.
- **100M Rivet Summit**: symmetric ladder pyramid around the centre line, lower hammer shifted clear of the centre ladder, and the hat pickup added to complete the bonus trio.
- **Refreshed gallery screenshots and user guide** reflecting all updated stage layouts.

## What Was New in v1.6

- **A clearer Hi-Res title page**: the game behind the lettering is darker and a little out of focus.
- **A clean start**: the key or button that starts a game is no longer also taken as your first move or shot in it.

## What Was New in v1.5

- **The game remembers your display**: it now starts in the BBC Micro picture the first time (it always started in Hi-Res), then in whichever you last chose with `F12`.

The game is unchanged.

## What Was New in v1.4

- **Losing the controller pauses the game**, and the pause screen says when it has reconnected. `Space` or `F1` carries on with the keyboard.
- **Low-battery warning** for the controller.
- **A clearer pause screen**, showing which controls are chosen and that `F11` ends the game.
- **New app icon**, with a lighter sunset skyline.

## What Was New in v1.3

- **The BBC frame**: a fixed 4:3 picture (1024 × 768) over a strip of twelve red BBC function keys. The window is
  1024 × 832 and keeps its shape when resized, with black bars round it. The side panels, the grid and the in-game
  menus have gone.
- **Score line and lives**: SCORE, HIGH and HEIGHT along the top of the picture; spare heroes, the round and the bonus
  along the bottom.
- **Function keys**: **F1** Play / Resume, **F2** Pause, **F3** Sound, **F4** Music, **F5** High scores, **F6** Controls,
  **F7** Scoring, **F8** Control, **F10** Full screen, **F11** Title, **F12** Hi-Res on/off. Keys that can't be used are
  dimmed; a key that is on is blue. Click them on the strip or press them on the keyboard.
- **F8 chooses the control: KEYS or JOYSTICK**. Keyboard only to start with; the choice is remembered. Change it on
  the title page or when paused. A controller only plays when chosen (there is no mouse control in this game).
- **The pointer always stays visible**, and a click never starts a game: Space, Return or F1 do.
- **A new title page** (logo, PRESS SPACE OR F1 TO PLAY, the top three scores, on dark panels), **High scores**,
  **Controls** and **Scoring** pages on F5, F6 and F7, and a plain **PAUSED** screen.
- **A period BBC Micro title**: in the BBC Micro picture the title page has a blocky KILLER GORILLA built from
  8 × 8 character cells in MODE 2 colours, with its text in the BBC font.
- **A landscape play field**: all four stages are laid out afresh to fill the 4:3 picture, and the hammers now hang at
  jump height, so you jump to grab them.
- **Two pictures, not three**: the Arcade CRT mode has gone; F12 switches between Hi-Res and the BBC Micro picture.
- **Fixed**: page backgrounds are solid (rectangles no longer fade at their edges), and the streaks behind the title logo
  have gone.
- **Smaller screenshots** in this README and the user guide.

## Key Features

### Visual & Audio Presentation

Rebuilt around an HDR Metal pipeline (`rgba16Float` scene buffer, 6-level Gaussian bloom, ACES filmic tone mapping) pairing high-resolution 3D CG character art with an authentic 1981 arcade / BBC Micro 8-bit sprite set:

- **High-Resolution 3D CG Characters & Props (Hi-Res)**: Detailed 3D-rendered Killer Gorilla poses (`idle`, `beatingChest`, `grabbingBarrel`, `throwingBarrel`, `falling`, `knockedOut`), Hero workman (`walk`, `climb`, `jump`, `hammer` swing), and Pauline + `"HELP!"` callouts alongside riveted Warren-truss steel girders, oak & plasma barrels, animated oil drum & foundry furnace flames, coiled springs, and golden structural rivets.
- **Nocturnal Skyline & Dynamic Lighting**: Procedural metropolitan skyline, sweeping industrial searchlights, foundry catwalks, drifting embers, and up to 6 dynamic point lights illuminating the backdrop from flames, golden hammer swings, fireballs, and explosions.
- **The BBC Frame**: the game is played in a fixed 4:3 picture (1024 × 768) over a strip of twelve red BBC function keys, with the score line (SCORE, HIGH, HEIGHT) along the top and the spare heroes, round and bonus along the bottom.
- **Two Pictures** (`F12`):
  - **Hi-Res** — high-resolution 3D CG characters, HDR bloom, dynamic lighting, subtle edge chromatic aberration, vignette, and fine film grain
  - **BBC Micro** — authentic 1981 arcade / BBC Micro 8-bit pixel sprites on a jet-black playfield with crisp nearest-neighbor scaling, the BBC font, and a blocky MODE 2 title on the title page
- **Real-Time 48 kHz Chip Synthesiser**: Band-limited polyBLEP square, warm low-pass filtered triangle & sine voices, and LFSR-noise percussion with hall reverb, lower-register arcade title theme, warm hammer power-up pulse, and authentic stage fanfares.

### Classic Arcade Gameplay (`KillerGorillaCore`)

- **All 4 Classic Stages Cycling Across Endless Rounds**, each laid out landscape to fill the picture:
  - **25M Girder Site**: Sloped steel I-beams, broken & solid ladders, rolling oak barrels, blue plasma barrels igniting the Oil Drum into patrolling fireballs, 2 sledgehammer powerups hanging at jump height (jump to grab them), and jump-over `+100` scoring.
  - **50M Conveyor Foundry**: Reversing conveyor belts shifting both Hero and cement/pie tubs, central furnace, and rhythmically retracting ladders.
  - **75M Elevator Tower**: Vertical cable-driven elevators across open skyscraper shafts, bouncing springs arching across the upper span, and bonus collectibles (Purse, Parasol, Hat).
  - **100M Rivet Summit**: Pop all 8 Golden Rivets across 4 tower decks (`+100` each + open structural gaps) to collapse the tower and rescue Pauline.

## Controls

The game starts with the keyboard only. `F8` (on the title page or when paused) chooses **KEYS** or **JOYSTICK**; the choice is remembered between runs, and a controller only plays when chosen. The keyboard always works. `Space`, `Return` or `F1` start a game; a click never does.

- **Keyboard**: `Arrows` / `WASD` walk & climb, `Space` / `Z` / `Shift` / `J` jump, `F2` / `Esc` / `P` pause.
- **PS5 DualSense / DualShock 4 / Xbox Controller** (`F8` JOYSTICK): Stick or D-pad walk & climb, `Cross`/`A` / `Square`/`X` / `R1`/`RB` jump, `Options`/`Menu` pause, plus `CoreHaptics` rumble and DualSense lightbar status feedback.

### Function Keys

| Key | What | Key | What |
|---|---|---|---|
| `F1` | Play (Resume when paused) | `F7` | Scoring page (title page) |
| `F2` | Pause | `F8` | Control: KEYS / JOYSTICK (title page or paused) |
| `F3` | Sound on/off | `F9` | Not used |
| `F4` | Music on/off | `F10` | Full screen |
| `F5` | High scores page (title page) | `F11` | Back to the title page |
| `F6` | Controls page (title page) | `F12` | Hi-Res on/off (off is the BBC Micro picture) |

Press the key on the keyboard or click it on the strip. Keys that can't be used are dimmed; a key that is on is blue.

## User Guide

The illustrated user guide, `Killer_Gorilla_UserGuide.pdf`, is packed beside the app in the release downloads.

It is built from `docs/guide/Killer_Gorilla_UserGuide.md` by `python3 docs/guide/build_guide.py` (it needs `wordcraft-cli`, and Swift to check the page layout). Edit the Markdown, not the PDF: the PDF is not kept in the repository, and `./package_release.sh` rebuilds it.

## Building & Testing

Everything builds outside iCloud Drive, in `~/Developer/Builds/Killer_Gorilla` (`KILLER_GORILLA_BUILD_DIR` to change it).

```zsh
./bundle_app.sh
open ~/Developer/Builds/Killer_Gorilla/"Killer Gorilla.app"
```

### Run Unit Tests

```zsh
./run_tests.sh
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Killer_Gorilla/dist/`):

```zsh
./package_release.sh 1.8
```

### Render Screenshots & Icon

```zsh
~/Developer/Builds/Killer_Gorilla/.build/release/KillerGorillaApp --snapshot ~/Developer/Builds/Killer_Gorilla/snapshots
~/Developer/Builds/Killer_Gorilla/.build/release/KillerGorillaApp --icon assets/AppIcon.png
```

### In a browser

`Web` builds the same game for a web browser, from the same source: see [Web/README.md](Web/README.md). It is not part of the
Mac downloads, and the Mac app doesn't need it.

## Project Structure

| Path | What |
|---|---|
| `Sources/KillerGorillaCore/` | The game: engine (`GameEngine.swift`), entities, the four stages (`StageLayouts.swift`), high scores |
| `Sources/KillerGorillaApp/` | The Mac app: Metal renderer and shaders (`Renderer.swift`, `Shaders.swift`), art and sprite atlas, screens and effects, audio, input, app icon and `--snapshot`, the BBC frame and function-key strip (`BBCFrame.swift`) and the BBC Micro block title (`BBCTitle.swift`) |
| `Web/` | The browser version: its own shaders and settings; the rest is shared, in BBCGameKit |
| `Tests/KillerGorillaCoreTests/` | The tests |
| `assets/` | The app icon |
| `docs/` | The gallery pictures, and `guide/` (the user guide's source) |
| `bundle_app.sh`, `run_tests.sh`, `package_release.sh` | Build the app, run the tests, make the release downloads |
