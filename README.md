# Killer Gorilla (macOS Native Edition) — v1.2

A standalone native macOS arcade reimagining of the Acornsoft BBC Micro classic **Killer Gorilla** (*Donkey Kong* arcade), built in Swift with **AppKit**, **Metal**, **AVAudioEngine**, **GameController**, and **CoreHaptics** — with zero external dependencies.

## Gallery

| Title screen | 25M Girder Site | 50M Conveyor Foundry |
|---|---|---|
| ![Title screen](docs/00_title.png) | ![25M Girder Site](docs/02_girders.png) | ![50M Conveyor Foundry](docs/03_foundry.png) |

| 75M Elevator Tower | 100M Rivet Summit | Arcade CRT |
|---|---|---|
| ![75M Elevator Tower](docs/04_elevators.png) | ![100M Rivet Summit](docs/05_rivets.png) | ![Arcade CRT](docs/10_crt.png) |

| BBC Micro |
|---|
| ![BBC Micro](docs/11_micro.png) |

## Downloads

| Release | What | Files |
|---|---|---|
| **v1.2** | Current version (this code) | `Killer-Gorilla-v1.2-macOS-arm64.dmg`, `Killer-Gorilla-v1.2-macOS-arm64.zip` |
| **v1.1** | Previous release | `Killer-Gorilla-v1.1-macOS-arm64.dmg`, `Killer-Gorilla-v1.1-macOS-arm64.zip` |
| **v1.0** | First release | `Killer-Gorilla-v1.0-macOS-arm64.dmg`, `Killer-Gorilla-v1.0-macOS-arm64.zip` |

Both are on the [Releases](../../releases) page. The app is ad hoc signed, not notarised: the first time, right-click **Killer Gorilla.app** and choose **Open** (or allow it in **System Settings › Privacy & Security**).

## Key Features

### Visual & Audio Presentation

Rebuilt around an HDR Metal pipeline (`rgba16Float` scene buffer, 6-level Gaussian bloom, ACES filmic tone mapping) pairing high-resolution 3D CG character art with an authentic 1981 arcade / BBC Micro 8-bit sprite set:

- **High-Resolution 3D CG Characters & Props (Modern HD)**: Detailed 3D-rendered Killer Gorilla poses (`idle`, `beatingChest`, `grabbingBarrel`, `throwingBarrel`, `falling`, `knockedOut`), Hero workman (`walk`, `climb`, `jump`, `hammer` swing), and Pauline + `"HELP!"` callouts alongside riveted Warren-truss steel girders, oak & plasma barrels, animated oil drum & foundry furnace flames, coiled springs, and golden structural rivets.
- **Nocturnal Skyline & Dynamic Lighting**: Procedural metropolitan skyline, sweeping industrial searchlights, foundry catwalks, drifting embers, and up to 6 dynamic point lights illuminating the backdrop from flames, golden hammer swings, fireballs, and explosions.
- **Three Display Modes** (`G` key or Display menu):
  - **Modern HD** — high-resolution 3D CG characters, HDR bloom, dynamic lighting, subtle edge chromatic aberration, vignette, and fine film grain
  - **Arcade CRT** — authentic 1981 arcade / BBC Micro 8-bit pixel sprites with nearest-neighbor crispness, barrel curvature, scanlines, RGB aperture grille mask, and phosphor glow
  - **BBC Micro** — authentic 1981 arcade / BBC Micro 8-bit pixel sprites on a jet-black arcade playfield with crisp nearest-neighbor scaling
- **Real-Time 48 kHz Chip Synthesiser**: Band-limited polyBLEP square, warm low-pass filtered triangle & sine voices, and LFSR-noise percussion with hall reverb, lower-register arcade title theme, warm hammer power-up pulse, and authentic stage fanfares.

### Classic Arcade Gameplay (`KillerGorillaCore`)

- **All 4 Classic Stages Cycling Across Endless Rounds**:
  - **25M Girder Site**: Sloped steel I-beams, broken & solid ladders, rolling oak barrels, blue plasma barrels igniting the Oil Drum into patrolling fireballs, 2 sledgehammer powerups, and jump-over `+100` scoring.
  - **50M Conveyor Foundry**: Reversing conveyor belts shifting both Hero and cement/pie tubs, central furnace, and rhythmically retracting ladders.
  - **75M Elevator Tower**: Vertical cable-driven elevators across open skyscraper shafts, bouncing springs arching across the upper span, and bonus collectibles (Purse, Parasol, Hat).
  - **100M Rivet Summit**: Pop all 8 Golden Rivets across 4 tower decks (`+100` each + open structural gaps) to collapse the tower and rescue Pauline.

## Controls

- **Keyboard**: `Arrows` / `WASD` walk & climb, `Space` / `Z` / `Shift` / `J` jump, `P` / `Esc` pause, `G` cycle display mode, `M` mute, `F` fullscreen.
- **Mouse / Trackpad**: Cursor guides Hero horizontally and climbs nearby ladders; Click = Jump (or select menu items).
- **PS5 DualSense / DualShock 4 / Xbox Controller**: Stick or D-pad walk & climb, `Cross`/`A` / `Square`/`X` / `R1`/`RB` jump, `Options`/`Menu` pause, plus `CoreHaptics` rumble and DualSense lightbar status feedback.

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
./package_release.sh 1.2
```

### Render Screenshots & Icon

```zsh
~/Developer/Builds/Killer_Gorilla/.build/release/KillerGorillaApp --snapshot ~/Developer/Builds/Killer_Gorilla/snapshots
~/Developer/Builds/Killer_Gorilla/.build/release/KillerGorillaApp --icon assets/AppIcon.png
```

## Project Structure

| Path | What |
|---|---|
| `Sources/KillerGorillaCore/` | The game: engine (`GameEngine.swift`), entities, the four stages (`StageLayouts.swift`), high scores |
| `Sources/KillerGorillaApp/` | The Mac app: Metal renderer and shaders (`Renderer.swift`, `Shaders.swift`), art and sprite atlas, screens and effects, audio, input, app icon and `--snapshot` |
| `Tests/KillerGorillaCoreTests/` | The tests |
| `assets/` | The app icon |
| `docs/` | The gallery pictures, and `guide/` (the user guide's source) |
| `bundle_app.sh`, `run_tests.sh`, `package_release.sh` | Build the app, run the tests, make the release downloads |
