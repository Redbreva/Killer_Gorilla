---
title: Killer Gorilla
subtitle: macOS Native Edition, version 1.3
cover: ../11_micro.png
cover_alt: BBC Micro mode
palette: 4E3524 8D6239 F2E9E0
---
A native macOS reworking of the BBC Micro classic Killer Gorilla, the home-micro take on the Donkey Kong arcade game, built in Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics — zero external dependencies.

You climb the girders, jump the rolling barrels and swing your hammer to reach Pauline at the top, with the gorilla throwing everything it can down at you. The game is played in a fixed 4:3 picture over a strip of twelve red BBC Micro function keys, as an authentic **BBC Micro** picture with 8-bit pixel sprites or in sharp **Hi-Res**.

# Gallery

| ![Title page (Hi-Res)](../00_title.png) | ![BBC Micro title page](../10_title_micro.png) |
|---|---|
| ![25M Girder Site](../02_girders.png) | ![50M Conveyor Foundry](../03_foundry.png) |
| ![75M Elevator Tower](../04_elevators.png) | ![100M Rivet Summit](../05_rivets.png) |
| ![100M Rivet Summit on the BBC Micro](../11_micro.png) | ![Scoring page (F7)](../09_scoring.png) |

# The screen

The game fills a fixed 4:3 picture (1024 × 768) with a strip of twelve red BBC function keys under it. The window is 1024 × 832 and keeps its shape when you resize it or go full screen, with black bars round it.

- **The score line** runs along the top of the picture: **SCORE**, **HIGH** and **HEIGHT** (25M, 50M, 75M or 100M).
- **Spare heroes** sit along the bottom left, with the round (and the rivets left on the 100M stage) in the middle and the bonus counting down on the right.
- **The function-key strip** shows what each key does now. Press the key on the keyboard or click it on the strip. A key that can't be used is dimmed; a key that is on (the page you are looking at, PLAYING, PAUSE, HI-RES) is blue.
- **The mouse pointer** always stays visible, and a click never starts a game.

# The title page

The title page shows the first stage with the KILLER GORILLA logo, **PRESS SPACE OR F1 TO PLAY** and the top three scores, on dark panels. Press **Space**, **Return** or **F1** to play. **F5** shows the whole high-score table, **F6** the controls and **F7** what everything is worth; press the key again or **Esc** to close the page.

In the BBC Micro picture the title is a period one: a blocky KILLER GORILLA built from 8 × 8 character cells in MODE 2 colours, with the page's text in the BBC font.

| ![High scores page (F5)](../07_high_scores.png) | ![Controls page (F6)](../08_controls.png) |
|---|---|

# Pausing

**F2**, **Esc** or **P** pauses the game and shows a plain **PAUSED** screen. **F2**, **Esc** or **F1** (RESUME) carries on; **F11** goes back to the title page. You can change the control with **F8** while paused.

# Visual & Audio Presentation

Rebuilt around an HDR Metal pipeline (rgba16Float scene buffer, 6-level Gaussian bloom, ACES filmic tone mapping) pairing high-resolution 3D CG character art with an authentic 1981 arcade / BBC Micro 8-bit sprite set:
- **High-Resolution 3D CG Characters & Props (Hi-Res)**: Detailed 3D-rendered Killer Gorilla poses (idle, beatingChest, grabbingBarrel, throwingBarrel, falling, knockedOut), Hero workman (walk, climb, jump, hammer swing), and Pauline + "HELP!" callouts alongside riveted Warren-truss steel girders, oak & plasma barrels, animated oil drum & foundry furnace flames, coiled springs, and golden structural rivets.
- **Nocturnal Skyline & Dynamic Lighting**: Procedural metropolitan skyline, sweeping industrial searchlights, foundry catwalks, drifting embers, and up to 6 dynamic point lights illuminating the backdrop from flames, golden hammer swings, fireballs, and explosions.
- **Two Pictures** (F12):
  - **Hi-Res** — high-resolution 3D CG characters, HDR bloom, dynamic lighting, subtle edge chromatic aberration, vignette, and fine film grain
  - **BBC Micro** — authentic 1981 arcade / BBC Micro 8-bit pixel sprites on a jet-black playfield with crisp nearest-neighbor scaling, the BBC font, and a blocky MODE 2 title on the title page
- **Real-Time 48 kHz Chip Synthesiser**: Band-limited polyBLEP square, warm low-pass filtered triangle & sine voices, and LFSR-noise percussion with hall reverb, lower-register arcade title theme, warm hammer power-up pulse, and authentic stage fanfares.

\pagebreak

# Classic Arcade Gameplay (KillerGorillaCore)
- **All 4 Classic Stages Cycling Across Endless Rounds**, each laid out landscape to fill the picture:
  - **25M Girder Site**: Sloped steel I-beams, broken & solid ladders, rolling oak barrels, blue plasma barrels igniting the Oil Drum into patrolling fireballs, 2 sledgehammer powerups hanging at jump height (jump to grab them), and jump-over +100 scoring.
  - **50M Conveyor Foundry**: Reversing conveyor belts shifting both Hero and cement/pie tubs, central furnace, and rhythmically retracting ladders.
  - **75M Elevator Tower**: Vertical cable-driven elevators across open skyscraper shafts, bouncing springs arching across the upper span, and bonus collectibles (Purse, Parasol, Hat).
  - **100M Rivet Summit**: Pop all 8 Golden Rivets across 4 tower decks (+100 each + open structural gaps) to collapse the tower and rescue Pauline.

- **Scoring**: leap a barrel +100, smash a barrel +300, smash a fireball or pie tub +500, pop a rivet +100, and 300-800 for the purse, parasol or hat; the bonus that is left when you reach the top is yours. An extra hero at 7,000 points, then every 20,000.
- **High scores**: top 8 with initials, on the title page (top three) and the F5 page, saved to `~/Library/Application Support/KillerGorilla/highscores.json`.

# Controls

The game starts with the keyboard only. **F8** (on the title page or when paused) chooses **KEYS** or **JOYSTICK**; the choice is remembered between runs, and a controller only plays when chosen. The keyboard always works. There is no mouse control in this game.

| Action | Keyboard | DualSense (F8 JOYSTICK) | Xbox (F8 JOYSTICK) |
|---|---|---|---|
| Walk & climb | Arrows or W A S D | Left stick or D-pad | Left stick or D-pad |
| Jump | Space, Z, J or Shift | ✕, □ or R1 | A, X or RB |
| Pause | F2, Esc or P | Options | Menu |

Space, Return or F1 start a game; a click never does. Controllers add CoreHaptics rumble and DualSense lightbar status feedback.

# Function keys

| Key | What | Key | What |
|---|---|---|---|
| F1 | Play (Resume when paused) | F7 | Scoring page (title page) |
| F2 | Pause | F8 | Control: KEYS / JOYSTICK (title page or paused) |
| F3 | Sound on/off | F9 | Not used |
| F4 | Music on/off | F10 | Full screen (also ⌃⌘F) |
| F5 | High scores page (title page) | F11 | Back to the title page |
| F6 | Controls page (title page) | F12 | Hi-Res on/off (off is the BBC Micro picture) |

Keys that can't be used are dimmed; a key that is on is blue.

# Installing a release
1. Download `Killer-Gorilla-v1.3-macOS-arm64.dmg` (or the `.zip`) from the [Releases](https://github.com/Redbreva/Killer_Gorilla/releases) page. It needs a Mac with Apple silicon and macOS 14 or later.
2. Open the disk image and drag **Killer Gorilla** into **Applications**.
3. The app is ad-hoc signed, not notarised, so macOS blocks it the first time. Try to open it once, then go to **System Settings → Privacy & Security** and click **Open Anyway**. Or run `xattr -dr com.apple.quarantine "/Applications/Killer Gorilla.app"` in Terminal.

# Building & Running

Everything builds outside iCloud Drive, in `~/Developer/Builds/Killer_Gorilla` (`KILLER_GORILLA_BUILD_DIR` to change it).

```
./bundle_app.sh
open ~/Developer/Builds/Killer_Gorilla/"Killer Gorilla.app"
```

## Run Unit Tests

```
./run_tests.sh
```

Make release packages (DMG, zip, checksums in `~/Developer/Builds/Killer_Gorilla/dist/`):

```
./package_release.sh 1.3
```

## Render Screenshots & Icon

```
~/Developer/Builds/Killer_Gorilla/.build/release/KillerGorillaApp --snapshot ~/Developer/Builds/Killer_Gorilla/snapshots
~/Developer/Builds/Killer_Gorilla/.build/release/KillerGorillaApp --icon assets/AppIcon.png
```
