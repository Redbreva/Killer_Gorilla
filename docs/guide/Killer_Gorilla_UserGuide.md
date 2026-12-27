---
title: Killer Gorilla
subtitle: macOS Native Edition — Version 1.8
cover: ../02_girders.png
cover_alt: Killer Gorilla 25M Girder Site in Hi-Res
palette: 4E3524 8D6239 F2E9E0
---
Climb the steel girders, leap the rolling barrels, and swing your sledgehammer to rescue Pauline across all four classic stages — while the towering **Killer Gorilla** hurls everything he can down at you.

Play in the **2027 Hi-Res** HDR edition with 3D-rendered characters, riveted trusses, and dynamic firelight, or switch live (**F12**) to the authentic **BBC Micro** 8-bit pixel picture. Supports keyboard and DualSense / Xbox game controllers.

# Background

A beloved BBC Micro conversion of the 1981 arcade phenomenon *Donkey Kong*, **Killer Gorilla** brought four distinct vertical stages of escalating timing and platforming skill to British homes.

This native macOS edition brings all four stages into the collection's standard BBC function-key frame, pairing detailed 3D CG characters and an HDR metropolitan skyline with an authentic 8-bit BBC Micro display mode and warm stereo chip synthesis.

# Gallery

| ![Title page (Hi-Res)](../00_title.png) | ![BBC Micro title page](../10_title_micro.png) |
|---|---|
| ![25M Girder Site](../02_girders.png) | ![50M Conveyor Foundry](../03_foundry.png) |
| ![75M Elevator Tower](../04_elevators.png) | ![100M Rivet Summit](../05_rivets.png) |
| ![100M Rivet Summit on the BBC Micro](../11_micro.png) | ![Scoring page (F7)](../09_scoring.png) |

# How to Play

- **Goal:** Ascend all four stages cycling across endless rounds to reach Pauline and collapse the gorilla's tower.
  - **25M Girder Site:** BBC-faithful sloped girders with side overhangs, twin tall ladders beside the damsel perch, wide barrel stack, solid and broken ladders, rolling oak & blue plasma barrels, Oil Drum fireballs, and two jump-height hammers.
  - **50M Conveyor Foundry:** Reversing conveyor belts carrying both Hero and cement/pie tubs past a central furnace, outer retracting ladders, and all three bonus items (*Purse*, *Parasol*, *Hat*).
  - **75M Elevator Tower:** Cable-driven vertical elevators across open skyscraper shafts, bouncing springs arching overhead, and bonus items (*Purse*, *Parasol*, *Hat*).
  - **100M Rivet Summit:** Symmetric ladder pyramid, **8 Golden Rivets**, two hammers, and all three bonus items — pop every rivet to collapse the summit and rescue Pauline.
- **Scoring:** Leap a barrel **+100** · Smash a barrel **+300** · Smash a fireball or pie tub **+500** · Pop a rivet **+100** · Bonus collectibles **300–800**, plus remaining stage bonus when you reach the top.
- **Extra Lives:** Awarded at **7,000 points**, then every **20,000 points**.

| ![High scores page (F5)](../07_high_scores.png) | ![Controls page (F6)](../08_controls.png) |
|---|---|

\pagebreak

# The Screen & Function Keys

The game fills a fixed **4:3 picture (1024 × 768)** above a strip of twelve red BBC function keys, inside an aspect-locked window that letterboxes cleanly in full screen.

- **Top bar:** your **SCORE** (left), the **HIGH** score (centre), and the current stage **HEIGHT** (`25M`, `50M`, `75M`, or `100M`) (right).
- **Bottom bar:** spare heroes (left), round and remaining rivets on 100M (centre), and the live stage **BONUS** countdown (right).
- **Function-key strip:** press a function key or click it directly. Blue keys are active; dimmed keys are unavailable right now.

## Function Keys

| Key | What It Does |
|---|---|
| F1 | **PLAY** from the title screen; **RESUME** when paused |
| F2 | **PAUSE** and resume gameplay |
| F3 | **SOUND** effects on / off (also **M**) |
| F4 | **MUSIC** on / off |
| F5 | **HI-SCORES:** view the top 8 scores (title screen) |
| F6 | **CONTROLS:** view keyboard and controller bindings (title screen) |
| F7 | **SCORING:** view points and stage rules (title screen) |
| F8 | **CONTROL:** switch between **KEYS** and **JOYSTICK** (title screen or paused) |
| F9 | Not used |
| F10 | **FULLSCRN:** toggle full screen (also **⌃⌘F**) |
| F11 | **END GAME / TITLE:** end the current run and return to the title screen |
| F12 | **HI-RES:** switch live between **2027 Hi-Res** and **BBC Micro** modes (also **G**) |

\pagebreak

# Controls & Game Controllers

The keyboard always works. When a DualSense or Xbox controller is connected, press **F8** (on the title screen or while paused) to switch to **JOYSTICK** mode with CoreHaptics rumble and DualSense light-bar status feedback. If a controller disconnects or runs flat mid-game, **Killer Gorilla pauses automatically** — reconnect to resume on controller, or keep playing on keyboard. A non-blocking low-battery banner appears when charge drops to **20% or below**. You can also pause or end a game from the **Game** menu in the macOS menu bar.

| Action | Keyboard | DualSense (F8 JOYSTICK) | Xbox (F8 JOYSTICK) |
|---|---|---|---|
| Start | Space, Return, or F1 | ✕ | A |
| Walk & climb | Arrows or W A S D | Left stick or D-pad | Left stick or D-pad |
| Jump | Space, Z, J, or Shift | ✕, □, or R1 | A, X, or RB |
| Pause / Resume | F2, Esc, or P | Options | Menu |
| Sound / Music | F3 or M · F4 | — | — |
| Display / Full Screen | F12 or G · F10 or ⌃⌘F | — | — |
| End Game | F11 | — | — |

# Display, Audio & Saves

- **Display Modes:** Press **F12** (or **⌘G**) at any time to switch between **Hi-Res** (3D CG characters, riveted trusses, nocturnal skyline, searchlights, HDR bloom, dynamic point lights) and **BBC Micro** (authentic 8-bit pixel sprites on a jet-black playfield with the BBC font and MODE 2 block title). The first time you play, the game starts in the BBC Micro picture; after that it starts in whichever you used last.
- **Audio:** Real-time 48 kHz stereo synthesis combining warm low-pass filtered triangle and sine voices, polyBLEP leads, and LFSR-noise percussion through hall reverb.
- **High Scores:** Top 8 scores with initials are saved automatically to `~/Library/Application Support/KillerGorilla/highscores.json`.

# Credits

- **Original inspiration:** *Killer Gorilla* (BBC Micro) and *Donkey Kong* (1981).
- **macOS Edition:** Native Swift, AppKit, Metal, AVFoundation, GameController, and CoreHaptics build with zero external runtime dependencies.
