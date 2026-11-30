# Tidewater

An isometric, pixel-art factory-automation game for Android, built with Godot 4.
You land on a tidal ocean world, tap ore out of the reefs, and belt it through
smelters and constructors into the **Tide Hub** to complete shipment tiers.
The twist: **the tide comes in and out**. Tidal flats flood at high tide, which
stops any miners on them, while kelp beds only yield when they are under water.

No combat. You build, optimise, and expand.

## Current build: v0.2 Style Lab (portrait)

The current APK opens a **Style Lab**: a live diorama used to lock in the art direction before more features are built.
Tap the three buttons at the top to flip between:

- **VIEW:** Top-down 3/4, Isometric, or Low angle (the same scene, re-painted for each camera)
- **TIME:** Day, Sunset, Night, Dawn, or a full Cycle
- **SKY:** Clear, Rain, Fog, or Storm

Drag to look around and pinch to change the pixel zoom. The build drawer at the bottom is a mockup for now.

**Locked style choices:** fine-detail pixel art, bright tropical palette, retro brass-and-teal machines, coloured outlines,
cozy and hopeful tone (Stardew / Eastward / Ghibli seaside), a drone buddy, a day/night cycle with glowing lights,
weather, gentle tides, animated wildlife, a portrait brass-and-pixel UI with a bottom build drawer.

The v0.1 landscape factory prototype is still in the repo (`main.tscn`) and runs in CI as the simulation self-test.

## Install a test build on your phone

Every push to GitHub builds an APK automatically:

1. Open the repo's **Releases** page on your phone and find **"Tidewater test build"**
   (tag `latest-apk`). Download `tidewater.apk`.
   *(It's also attached as an artifact to each run under the **Actions** tab.)*
2. Open the file. Android will ask you to allow installs from your browser/files app. Allow it once.
3. Updates install over the top and keep your save, because every build is signed with the same test key.

## How to play (v0.1)

| Action | Touch |
|---|---|
| Pan | drag with one finger |
| Zoom | pinch (3 pixel-perfect zoom levels) |
| Build a machine | pick it in the bottom bar, tap a tile to preview, tap again (or **BUILD**) to place |
| Lay belts | pick **Belt**, then drag a line. It bends once (L-shape). Use two fingers to pan while in belt mode. |
| Rotate | **ROTATE** button (changes the output side, shown by yellow arrows) |
| Inspect / pick recipe | tap a machine with no tool selected |
| Remove | **Demolish**, then tap. Refunds are 100%, and this also clears trees and rocks. |

**Loop:** Miner on an ore node → belt → Smelter → belt → Tide Hub. Then open the hub and **Launch Shipment** when the goal is met.

### Tiers
| Tier | Goal | Unlocks |
|---|---|---|
| 0 Landfall | 25 Iron Ingot | Constructor, Iron Plate, Iron Rod |
| 1 Foothold | 30 Iron Plate, 20 Iron Rod | Copper smelting, Wire, Kelp Harvester, Kelp Fiber |
| 2 Tideline | 50 Wire, 20 Kelp Fiber, 40 Iron Plate | Tide Turbines + power (next build) |

## Design pillars

- **Detailed like a PC game, playable with thumbs.** The world renders at low resolution and scales up with nearest-neighbour filtering, so everything is crisp pixel art. The UI renders at full resolution for readability.
- **All art is generated in code** (`src/art.gd`). An isometric rasteriser paints boxes and cylinders with rim lighting and outlines. There are no image assets to manage, and new machines are just a few lines of code.
- **The tide is the core twist.** It changes what you can build where, and when.

## Roadmap (ideas)

- **Power:** Tide Turbines (output follows the tide), Kelp Burners, power poles and a grid overlay.
- **Logistics:** splitters and mergers, storage, belt tiers, floating belts over deep water, cargo boats.
- **Tide tech:** stilts or sea-walls to keep flats dry, a pump station to drain an area.
- **Content:** alternate recipes found in shipwrecks, new islands to explore, more tiers, and an endgame megaproject (a "Tide Lighthouse").
- **Polish:** day/night tint, sound, minimap, production stats, blueprint copy/paste, undo.

## Project layout

```
project.godot / main.tscn     Godot project (everything is built from code)
src/main.gd                   game state, simulation, input, save/load
src/data.gd                   items, recipes, buildings, tiers (tune balance here)
src/art.gd                    procedural pixel-art painter
src/world_gen.gd              island + tidal flats + ore node generator
src/hud.gd                    touch UI
src/building.gd               machine logic + animation
src/terrain_layer.gd          terrain + animated water shader
src/belt_layer.gd             belts and items
src/overlay.gd                ghosts, selection, seagulls
lab.tscn, src/lab/            v0.2 Style Lab: projection-agnostic painter (paint.gd),
                              heightmap terrain/water shader (ground.gd), UI skin (skin.gd)
assets/fonts/                 Pixelify Sans (SIL Open Font License, see OFL.txt)
.github/workflows/android.yml CI: self-test + APK export + release
android/debug.keystore        TEST-ONLY signing key (password "android"; not for Play Store)
```

### Running on a desktop

Install Godot 4.4.1 and open the folder, or run `godot --path .`. A mouse works like touch.
Useful flags: `godot --path . -- --demo` (pre-built factory) and `godot --headless -- --selftest` (simulation test).
