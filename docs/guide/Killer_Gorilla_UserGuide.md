---
title: Killer Gorilla
subtitle: macOS Native Edition, version 1.2
cover: ../11_micro.png
cover_alt: BBC Micro mode
palette: 4E3524 8D6239 F2E9E0
---
A native macOS reworking of the BBC Micro classic Killer Gorilla, the home-micro take on the Donkey Kong arcade game, built in Swift with AppKit, Metal, AVFoundation, GameController and CoreHaptics — zero external dependencies.

You climb the girders, jump the rolling barrels and swing your hammer to reach Pauline at the top, with the gorilla throwing everything it can down at you. Play in the authentic BBC Micro 8-bit mode, or switch at any time to Modern HD or an Arcade CRT.

# Gallery

| ![Title screen](../00_title.png) | ![25M Girder Site](../02_girders.png) | ![50M Conveyor Foundry](../03_foundry.png) |
|---|---|---|
| ![75M Elevator Tower](../04_elevators.png) | ![100M Rivet Summit](../05_rivets.png) | ![Arcade CRT](../10_crt.png) |
| ![BBC Micro](../11_micro.png) |  |  |

# Visual & Audio Presentation

Rebuilt around an HDR Metal pipeline (rgba16Float scene buffer, 6-level Gaussian bloom, ACES filmic tone mapping) pairing high-resolution 3D CG character art with an authentic 1981 arcade / BBC Micro 8-bit sprite set:
- **High-Resolution 3D CG Characters & Props (Modern HD)**: Detailed 3D-rendered Killer Gorilla poses (idle, beatingChest, grabbingBarrel, throwingBarrel, falling, knockedOut), Hero workman (walk, climb, jump, hammer swing), and Pauline + "HELP!" callouts alongside riveted Warren-truss steel girders, oak & plasma barrels, animated oil drum & foundry furnace flames, coiled springs, and golden structural rivets.
- **Nocturnal Skyline & Dynamic Lighting**: Procedural metropolitan skyline, sweeping industrial searchlights, foundry catwalks, drifting embers, and up to 6 dynamic point lights illuminating the backdrop from flames, golden hammer swings, fireballs, and explosions.
- **Three Display Modes** (G key or Display menu):
  - **Modern HD** — high-resolution 3D CG characters, HDR bloom, dynamic lighting, subtle edge chromatic aberration, vignette, and fine film grain
  - **Arcade CRT** — authentic 1981 arcade / BBC Micro 8-bit pixel sprites with nearest-neighbor crispness, barrel curvature, scanlines, RGB aperture grille mask, and phosphor glow
  - **BBC Micro** — authentic 1981 arcade / BBC Micro 8-bit pixel sprites on a jet-black arcade playfield with crisp nearest-neighbor scaling
- **Real-Time 48 kHz Chip Synthesiser**: Band-limited polyBLEP square, warm low-pass filtered triangle & sine voices, and LFSR-noise percussion with hall reverb, lower-register arcade title theme, warm hammer power-up pulse, and authentic stage fanfares.

# Classic Arcade Gameplay (KillerGorillaCore)
- **All 4 Classic Stages Cycling Across Endless Rounds**:
  - **25M Girder Site**: Sloped steel I-beams, broken & solid ladders, rolling oak barrels, blue plasma barrels igniting the Oil Drum into patrolling fireballs, 2 sledgehammer powerups, and jump-over +100 scoring.
  - **50M Conveyor Foundry**: Reversing conveyor belts shifting both Hero and cement/pie tubs, central furnace, and rhythmically retracting ladders.
  - **75M Elevator Tower**: Vertical cable-driven elevators across open skyscraper shafts, bouncing springs arching across the upper span, and bonus collectibles (Purse, Parasol, Hat).
  - **100M Rivet Summit**: Pop all 8 Golden Rivets across 4 tower decks (+100 each + open structural gaps) to collapse the tower and rescue Pauline.

# Controls
- **Keyboard**: Arrows / WASD walk & climb, Space / Z / Shift / J jump, P / Esc pause, G cycle display mode, M mute, F fullscreen.
- **Mouse / Trackpad**: Cursor guides Hero horizontally and climbs nearby ladders; Click = Jump (or select menu items).
- **PS5 DualSense / DualShock 4 / Xbox Controller**: Stick or D-pad walk & climb, Cross/A / Square/X / R1/RB jump, Options/Menu pause, plus CoreHaptics rumble and DualSense lightbar status feedback.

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
./package_release.sh 1.2
```

## Render Screenshots & Icon

```
~/Developer/Builds/Killer_Gorilla/.build/release/KillerGorillaApp --snapshot ~/Developer/Builds/Killer_Gorilla/snapshots
~/Developer/Builds/Killer_Gorilla/.build/release/KillerGorillaApp --icon assets/AppIcon.png
```
