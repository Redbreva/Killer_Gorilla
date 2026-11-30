# Killer Gorilla (macOS Native PBR Edition)

A standalone native macOS recreation of the Acornsoft BBC Micro classic **Killer Gorilla** (*Donkey Kong* arcade), built in Swift with **AppKit**, **Metal**, **AVAudioEngine**, **GameController**, and **CoreHaptics** — with zero external dependencies.

## Features

- **All 4 Classic Stages Cycling Across Endless Rounds**:
  - **25m Girder Site**: Sloped riveted steel I-beams, broken & solid ladders, rolling oak barrels, blue plasma barrels igniting the Oil Drum into patrolling fireballs, 2 sledgehammer powerups, jump-over `+100` scoring.
  - **50m Conveyor Foundry**: Alternating conveyor belts shifting both Hero and cement/pie tubs, central Oil Furnace, rhythmically retracting ladders.
  - **75m Elevator Tower**: Vertical cable-driven elevators across open skyscraper shafts, bouncing springs arching across the upper span, bonus collectibles (Purse, Parasol, Hat).
  - **100m Rivet Summit**: Pop all 8 gleaming Golden Rivets across 4 tower decks (`+100` each + open structural gaps) to collapse the tower and rescue Pauline.
- **5-Pass Native Retina PBR Metal Engine**:
  - `1800×1920` `rgba16Float` HDR offscreen pipeline up to 120 FPS with a `2048×2048` procedural Albedo + Sobel Tangent-Space Normal Map + Emissive/Shininess atlas (512×512 sculpted Gorilla poses, realistic multi-jointed workman Hero, oak barrels, living flame fireballs), nocturnal metropolitan construction skyline backdrop, up to 32 dynamic point lights, separable Gaussian HDR bloom, ACES filmic tone mapping, and 3 display modes (`G`): **Modern HD**, **Neo-Arcade CRT**, and **Ultra Crisp**.
- **48 kHz Stereo BBC/Arcade Procedural Audio**:
  - Footsteps, ladder clinks, jump pitch-sweeps, frantic hammer-smash rhythm loop, barrel/fireball smashes, spring boings, rivet pops, and stage fanfares.
- **Full Multi-Device Controls**:
  - **Mouse / Trackpad**: Guide Hero toward cursor horizontally and climb nearby ladders; Click = Jump.
  - **Keyboard**: `Arrows` / `WASD` walk & climb, `Space` / `Z` / `Shift` / `J` Jump, `P` / `Esc` Pause, `G` Display Mode, `M` Mute, `F` Fullscreen.
  - **PS5 DualSense / DualShock 4 & Xbox Wireless (Bluetooth)**: Stick or D-pad to move/climb; `Cross`/`A` or `Square`/`X` or `R1`/`RB` Jump; `Options`/`Menu` Pause; plus `CoreHaptics` rumble and dynamic DualSense lightbar feedback.

## Download Prebuilt Release

Download `Killer-Gorilla-v1.0-macOS-arm64.dmg` (or `.zip`) from [GitHub Releases](https://github.com/Redbreva/Killer_Gorilla/releases), open it, and drag **Killer Gorilla.app** to **Applications** (since it is ad-hoc signed, right-click → **Open** on first launch if Gatekeeper prompts).

## Building & Running

```zsh
./bundle_app.sh
open "Killer Gorilla.app"
```

### Run Unit Tests
```zsh
swift test
```
