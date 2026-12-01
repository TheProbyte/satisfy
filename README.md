# Tidewater

A cozy factory-automation game for Android in soft, painterly 3D, built with Godot 4.
You land on a small tidal island with a lighthouse. Chop trees and rocks for your first
materials, put Pump Drills on ore nodes, and run conveyors through kilns, presses and
sawmills to fill the lighthouse's shipments. Each shipment unlocks more to build. Later,
a Tide Mill on the shore turns the tide into power: drive shafts make machines run faster,
more so at high tide. The tide only ever helps, it never floods your builds.

No combat. You build, optimise, and expand.

## Current build: v0.27 (portrait, and PC)

**Power matters.** Like Satisfactory, machines need power now, and you get going by hand first.
- **Dig by hand:** tap an ore node, then tap it again to dig 2 (3 from a rich node); keep tapping
  to dig more. Slow, but it's how you start.
- **Wood Burner** (Power drawer, from the start): burns wood for 4 power. Give it wood from its
  panel or by conveyor; it only burns while something on its shafts is working, so a backed-up line
  doesn't eat your wood.
- **Drive shafts and gearboxes from the start**, costing wood. Drag a shaft from the burner's brass
  knob to a machine's.
- **Machines need power:** drills, kilns, presses, sawmills, assemblers and foundries stop without
  it ("Needs power"), and slow down when power is short. The Woodcutter's Hut works by hand.
  Powered machines run at their normal speed (the old "up to 2x" is gone).
- **Pump Drills cost 3 iron ingots**, so the start is: a Burner and a Kiln on a shaft, dig ironsand
  by hand, smelt it, then build drills. The Landfall card tells you the next step.
- **The Tide Mill** (after Harbor) is the big upgrade: free power from the tide, no wood. At low
  tide it still makes 60%, enough to run a normal line at full speed.
- **Your existing island:** a card explains the change once, and you get wood and stone for two
  Wood Burners.
- Tapping a machine always opens it, even with a drive shaft running into it.

## v0.26 (portrait, and PC)

**The check ends build mode.** Tapping ✓ builds the thing and puts you back in normal mode, so your
next tap selects things again. That goes for buildings, conveyors and drive shafts. To carry on a
conveyor from its loose end, pick Conveyor again and drag from the ring at its end. (On a PC, hold
Shift when you click to keep placing.)

## v0.25 (portrait, and PC)

**Feels like a PC game.**
- **Placing follows the mouse:** pick a building and its ghost follows your cursor; a click builds
  it (and you keep placing until Esc or a right-click). R still turns it.
- **Hover:** point at a building and it gets an outline and a little tooltip with its name and
  whether it's working, waiting, full or off.
- **Zoom toward the mouse:** the wheel zooms in on whatever is under the cursor.
- **Settings (PC):** a **UI size** (Small / Normal / Large) and a **Controls** list.
- v0.25.1 fixes: taking a splitter or merger down isn't put on the undo list (it heals the belt,
  so there's nothing to put back; drag a new branch instead); "Ask for another" answers as soon as
  you press it; a skipped order is saved; an island that had already shipped Lantern gets NEW
  badges for the Assembler and Foundry; the Stores open above the tilt slider.

## v0.24 (portrait, and now PC)

**Tidewater on a PC.** Every release now also has **tidewater-windows.exe** and
**tidewater-linux.x86_64** (one file each) beside the APK. On a PC it opens as a landscape window
and plays as a PC game:
- **Layout:** the build bar and tool bars are centred and compact, the build drawer is card-width,
  the machine panel is a card at the bottom right, and the Stores open as a column on the left;
  extra width just shows more island. The UI never gets smaller than 1.25 screen pixels per unit.
- **Mouse:** left-drag pans, the wheel zooms, right-drag turns the view, **middle-drag pans (even
  while placing)**, and a short **right-click** cancels / closes / deselects.
- **Keys:** **WASD** or arrows move, **Q / E** turn, **1-5** open the build drawers, **R** rotates
  what you're placing, **Enter** builds it, **Esc** cancels or closes, **Delete** removes what's
  selected, **Ctrl+Z** undoes, **Tab** opens the Stores, **F11** goes full screen.
- Phone-only settings (Vibration, Corner fit) are hidden, hints say "click" rather than "tap", and
  "Download" in Settings opens the release page.
- The phone game is unchanged; a phone (and every test) stays in phone mode.

## v0.23

**Boat orders.** After the Beacon shipment the game keeps going: passing boats (The Puffin, Little
Heron, Sea Biscuit...) ask for a couple of things you make, and pay in **shells**.
- The goal card shows the boat, what it wants, and what it pays; ship it like a shipment.
- Not keen on an order? **Ask for another** (nothing is lost). Orders grow a little as you go.
- **Shells buy decor** in the Decor drawer: a **Bench**, a **Planter** of flowers, **Bunting**, and a
  little stone **Fountain** (all unlocked by Beacon).
- Orders are saved: the same order is waiting when you come back.

## v0.22

**Sound.** The island has a voice now, all of it soft:
- **The sea** rolls in and out the whole time, and **gulls** call now and then.
- **A workshop hum** rises with how many machines are working on screen (and fades when you zoom out).
- **Effects:** a woody thunk when you chop a tree, a knock for rocks, a rustle for bushes; a soft
  thud and chime when you build, a rattle when a belt goes down, a poof when you take something
  down, a pop when you take items from a machine, and a gentle click on buttons.
- **Shipping:** the boat sounds its horn as it leaves, then a little chime for what you unlocked.
- **Settings** has an **Effects** and an **Ambience** volume (slide to the left for off); they're saved.
- The sounds are made by `tools/make_sounds.py` (synthesised, so no recordings to licence).
- Also: the machine panel's MAKES chips sit on one line under their label (short names), so they
  never wrap or shift the slots below.

## v0.21

**The Assembler and the Foundry.** Shipping Lantern now unlocks two new machines and the game goes
on with two more shipments, **Breakwater** (20 frames, 20 steel) and **Beacon** (20 motors, 30 glass,
40 steel).
- **Assembler** (Process drawer): two inputs side by side, so belt one item into each. Frames are 2
  iron plates and 2 iron rods (rods finally have a use); motors are a frame and 4 copper wire.
- **Foundry:** runs on power alone. Run a drive shaft to it from a Tide Mill; without one it waits.
  Steel is 2 iron ingots and a stone; glass is 3 stone (drill a stone node).
- **Pick a recipe:** the Kiln, Assembler and Foundry panels have a MAKES row: Auto (whatever comes
  in, as before) or one recipe, so a machine only takes what that recipe needs. Saved with the
  machine. The Press keeps its Plates / Rods switch.
- Breakwater unlocks a **Flag** to put up (Decor).

## v0.20

**See your island.**
- **Zoom out further** (half as far again as before) to see more of the island.
- **Ore pins:** zoomed out, every free ore node gets a pin in its colour (ironsand purple, copper
  orange, clay red-brown, stone grey); rich nodes have a white centre.
- **Where does it come from?** Tap an item on the goal card (say Iron ingot) and the nodes it
  starts from get pulsing pins for a while, at any zoom, with how many are free and which way the
  nearest is. Wood and fiber say where they come from instead. Tapping the card's heading still
  folds it.
- **Stuck machines show:** a small dot floats over any machine that's waiting (amber), full
  (orange) or off (grey), so you can spot the one holding things up.
- **Production in the Stores:** under your items, "Making now" lists what's being made and shipped
  to the lighthouse per minute, over the last two minutes.

## v0.19

**Belts that branch, re-routing, and undo.**
- **Split a belt:** with the Conveyor tool, start your drag on the middle of a belt. A see-through
  block shows where a **Splitter** goes; when you tap the check it cuts the belt and your new belt
  leaves from its side. It shares items between its outputs in turn, and if one way is full or
  blocked the rest go the other way.
- **Join a belt:** end your drag on the middle of a belt and a **Merger** joins your belt onto it,
  taking each input in turn. (A splitter or merger costs 2 wood and 1 stone.)
- Branch from a straight stretch, not right at a belt's end or on a bend. Take a junction down and
  the belt it cut becomes one belt again; whatever it held goes back to your stores.
- **Re-route a belt:** tap a belt and press Move. Its ends become handles again: drag them, flip the
  corner, then tap the check (you pay only the difference). X puts the old belt back untouched.
- **Undo:** an Undo button appears bottom-left after you build, move or remove something. It takes
  back builds (refunded), moves, removals (paid for again, belts plugged back in), belts, branches
  and re-routes, newest first.
- A belt that's stopped because its machine can never use the item on it (an easy mix-up with
  mergers) says so when you tap it.

## v0.18

**Smooth edges.**
- **New app icon:** Gear Tide, a gear sinking into the tide (with a themed version for Pixel icons).
- **The view never jumps:** picking the Pump Drill or Tide Mill no longer glides the camera. If the
  nearest free node (or shore spot) is on screen, the ghost starts on it; otherwise an arrow at the
  edge of the screen points the way ("Ironsand", "Shore"). Tap the arrow to go there.
- **Keep placing:** after you build something, a new ghost of the same thing appears beside it (a
  drill hops to the next free node on screen). Tap X when you're done. A new ghost never starts on
  top of a building.
- **Where's my stuff:** when you're short, it says how many your machines are holding ("Your
  machines hold 6 iron ingot: tap one to take"); short of stone, it suggests a drill on a stone node.
  A build that would leave the current shipment short says so in the hint.
- **Shipped!** A card shows what the shipment unlocked; new buildings get a NEW badge in their
  drawer and a dot on the dock until you pick them.
- **Settings:** a **Larger text** switch; "Start over" (it was "Start a new island" but gives the
  same island); the panel no longer runs off the right edge or sits under the tilt slider.
- The build's own checks now run the game's real test suites before every release.

## v0.17

**Simpler machine panels.** Tap a machine and its panel opens at the bottom; the view stays where it
is. One row, like Satisfactory: **input -> progress arrow -> output**, for the recipe it's actually
running. A kiln making iron shows ironsand and iron ingots only, not copper or clay.
- Each slot shows the item, how many are in it, and its rate per minute at the current speed; the
  arrow fills as it works, with the seconds per item under it.
- **Tap the input** to add from your stores (a small **+** shows when you can). **Tap the output** to
  take it (it turns green when there's something to take). **Take all** empties both.
- A status pill (Working / Waiting / Full / Off) and, only when it isn't working, one short line on
  what it needs. Power shows when it's on a drive shaft.
- When it's idle it shows what it made last (remembered in your save). A brand-new kiln shows
  ironsand, or the first recipe you have the ingredients for. A mixed feed shows both inputs, and the
  tiles stay put while it works through them.
- Drills and woodcutters show where their things come from (the node, or trees nearby).
- The Press keeps its **Plates / Rods** switch; **Move** and **Remove** at the bottom.

## v0.16

Machine panels first appeared (tap to take outputs, tap inputs to fill from your stores, Take all).
Hand-filling means hand-chopped wood can feed a Sawmill.

**Feel:** dragging a conveyor or shaft gives a light tick for every tile it grows and a firmer one
when it clicks onto a port or knob.

## v0.15

**UI, round two.**
- **Tap bubbles** have a coloured status dot (green working, amber waiting, orange full, grey off)
  and a power line with a little bolt. Machines get an **Info** button: a sheet with what it makes
  as icons (in -> out, with times; the recipe it's on is highlighted, locked ones dimmed), how many a
  minute at its current speed, its power, and what it's holding.
- **Drawer cards** show each cost as an icon and amount; when you're short it turns red and shows
  have/need, and the numbers update while the drawer is open. Locked cards have a padlock. The row
  fades at the edges when there's more to scroll to.
- **Tap the goal card** to fold it into a small progress pill (it remembers).
- **Tide gauge** beside the settings button: how high the water is and whether it's rising; tap it for
  when the next high or low tide comes.
- A **light tick** of vibration on button taps (the Vibration switch turns it off).
- One set of text styles and button text across every panel; only one panel is open at a time.

## v0.14

**UI, round one.**
- **Top left:** the goal card shows only the next shipment (bigger icons, have/need, Ship it!). Under it
  the **Stores** pill shows wood, stone and planks (and how many other kinds you have); tap it for a
  grid of everything in the stores. Gathered things fly to it.
- **Top right:** one small **settings** button (a red dot means an update is waiting). Settings holds
  Start a new island, Updates, Corner fit and a **Vibration** switch.
- **Day, night and weather run by themselves:** about ten minutes of daylight, a short moonlit night,
  and the weather drifting between clear spells, showers, mist and the odd storm (always clearing up).
- Messages and hints sit in soft pills so they read over the map.

## v0.13

**Power (unlocked by the Harbor shipment).**
- **Tide Mill:** a stone mill on the shore with a water wheel at the end of a little jetty. It goes
  where the wheel reaches the sea (picking it up jumps the ghost to the nearest shore spot that
  works). It makes more power the higher the water: full at high tide, 40% at low tide.
- **Drive shafts:** Power, then Drive Shaft. Drag from one brass knob to another: a Tide Mill, a
  **Gearbox** (branches and turns shafts, four knobs) or a machine (every drill, hut, kiln, press and
  sawmill has one). Shafts run straight or turn once through a gearbox at the corner (tap to flip).
  They ride on posts, so they cross conveyors freely. 1 plank per 2 tiles.
- **Machines never stop for lack of power.** On their own they run at base speed; on a shaft from a
  Tide Mill they run up to **twice as fast**. If a mill has more machines than it can drive (say at
  low tide), they all slow down together, never below base speed. Shafts visibly turn with the power.
  Tap a machine to see its speed, or the mill for what it makes and what's being used.
- **Lantern** shipment (60 plates, 60 wire, 40 bricks, 40 planks) comes after Harbor; the Assembler
  and Foundry arrive next.

## v0.12

**Production is real now.** Conveyors carry actual items, machines turn them into new ones, and
everything you deliver to the **lighthouse** goes into the **stores** (shown under the goal card).

- **Pump Drills** go on resource nodes: picking one up jumps the ghost to the nearest free node the
  current shipment needs (and rings every free node, coloured by what it gives); one drill per node. Ironsand
  gives ironsand, copper nodes copper ore, clay banks clay, quarries stone. Rich nodes are faster.
- **Woodcutter's Hut** gathers wood from the trees around it (more trees, faster; it never cuts them down).
- **Stone Kiln** smelts whatever arrives: ironsand into iron ingots, copper ore into copper ingots,
  later clay into bricks. **Press Works** turns iron ingots into plates or rods (tap it, then the
  switch), later copper ingots into wire. **Sawmill** turns wood into planks.
- Machines stand still when they're waiting; tap one to see why ("Waiting for ironsand",
  "Output full - connect a conveyor", "Not on a node").
- **Building costs** come out of the stores (shown on every card, red when you're short) and you get it
  all back when you take something down, along with anything it was holding. Conveyors cost 1 wood per
  2 tiles. Planting a tree costs what chopping it gives, so there's no free wood loop.
- **Shipments:** the goal card is the next shipment to the mainland. When the stores have it, tap
  **Ship it!**: the boat sails and you unlock new things.
  1. **Landfall** (15 iron ingots): Press Works, Sawmill, Big Foundation
  2. **Foothold** (20 iron plates, 10 iron rods, 20 planks): copper wire and bricks
  3. **Harbor** (30 wire, 20 bricks, 30 iron plates): the Tide Mill and drive shafts come next update
- A fresh island's supply crate starts you with 12 wood and 8 stone; chop and break rocks for the rest.
- Items on conveyors and inside machines are saved with the island.

## Earlier in v0.11

**The island** is now 64 by 64 tiles (almost 7 times the old one): a forest of round broadleaf trees
to the north-west, a meadow in the middle with the start pad, highlands to the north-east, a rocky
headland to the south-west, a lagoon with tidal flats to the south-east, a little harbour (pier and
boat) south of the start, and two islets offshore. **Resource nodes** (ironsand, copper, clay, stone;
some "rich") sit around the island; tap one to see what it is. Drills will go on them once production
arrives.

**Fresh start:** a new island begins with just the lighthouse hub, a supply crate and a lamp. The
goal card (top-left) gives you the first goals, and the row under it shows your **stores**.

**Tapping things** shows a small bubble right above it instead of jumping into move mode:
- **Trees, palms, bushes, rocks:** tap the **axe** (or just tap the tree again) to chop it. It
  shudders and falls, chips and leaves fly, the phone gives a little buzz and the wood, fiber or stone
  flies up into your stores. **Drag the axe** across trees to chop a whole row in one swipe. Move
  picks it up to put it somewhere else.
- **Buildings:** Move or take down (the lighthouse and supply crate can only move).
- **Conveyors:** remove. **Resource nodes:** what they are.

Anything you build or a conveyor you lay over nature **clears it automatically**; the ghost turns
yellow and says what it will clear and what you'll get. Plant more from Decor.

**UI that fits the phone:** the panels in the screen corners (goal card, the time/weather/menu pill,
the bottom bar) are rounded **concentric with your phone's own screen corners**, read from Android
(12 and newer). If the phone doesn't say, Menu has a **Corner fit** slider (Auto goes back to the
phone's value).

**The tide** never wrecks anything: ground is only buildable if it stays dry at high tide, kelp rafts
only go where the water stays deep at low tide, and rafts ride up and down with the tide.

**Saving:** the island saves by itself a moment after every change and when you leave the app. If a
save can't be read, or a save never finished loading, you get a fresh island instead of a crash.
**Menu** (top right, the dots) has "Start a new island" (tap twice).

### Look, camera and building

The art direction is soft, painterly 3D in the spirit of cozy builders. Smooth rounded shapes, warm golden light with soft shadows, lush
swaying grass and flowers, a sea that runs to the horizon under a real sky, no pixel jitter.

**Camera:** one finger drags to pan (it glides). Two fingers: **twist to rotate**, **pinch to zoom**,
**move together to pan**. The slim slider at the lower right **tilts** (top-down to low), so
rotating never changes the perspective by accident.

**Building:** pick a card, then the ghost appears. Drag anywhere to slide it (like a trackpad, so your
finger never hides it) or tap to jump it; pinching/twisting to look closer never moves it. Spin it
with the round handle or the rotate buttons. **Snap** toggles Grid (quarter tiles, 15 degrees, painted
on the ground so it follows every slope) and Free. Things **magnet** flush against, or into line with,
nearby objects. Colours work like Satisfactory: **green** clear, **yellow** touching something but
still allowed (conveyors only ever go yellow), **red** not allowed (water, off the map, or deep inside
another building). Nothing is built until you press the check. **Foundations** (Logistics) click
edge-to-edge, and anything placed on one snaps to its grid, height and rotation. Tap something you
built to move, rotate or remove it.

**Floating controls:** goal card top-left; time (Morning, Noon, Sunset, Night, Cycle) and sky
(Clear, Rain, Mist, Storm) buttons top-right; five round category buttons at the bottom.
Tap one, or swipe up on it, to float up a row of cards with spinning 3D previews. Tap outside to close.

**Build feel demo:** tap a card, drag the glowing ghost where you want it, lift your finger, and the
building pops up with a bounce and a puff of dust.

**Conveyors:** Logistics, then Conveyor. Green rings mark free outputs (and loose belt ends), blue
rings free inputs. **Drag** from an output to an input and lift your finger: the belt stays as a
preview. Drag either **round end** to adjust it, **tap the belt** (or the flip button) to swap which way
the corner goes, then tap the **check** to build. Dragging from an input draws backwards, and dragging
from a loose belt end continues that line. The bin throws the preview away; two fingers always move the
camera and never draw. Belts are **right-angled** by default (straight out, rounded 90-degree corners,
straight in: L, Z and U shapes); the Square/Curved button switches to smooth curves, and ports that
aren't at right angles get the smoothest path that fits. Every machine has framed **input and output
hoods** with arrows (green out, blue in). Tap a building to move or rotate it and its belts re-route;
tap a belt to remove it.

**Graphics:** a single smooth mode (no MSAA, lighter grass and shadows).

**Style choices so far:** cozy and hopeful; wood, stone, plaster and shingle cottages and workshops
with brass/copper machinery and gentle steam; drone buddy; day/night with lamp-lit nights;
weather; gentle tides; wildlife (crabs, butterflies, gulls, jumping fish, fireflies). No drone.

**Performance notes:** night lights are faked with additive glows (real lights redraw the whole
scene once per light on this renderer); the sky only re-renders when it changes; rain animates on
the GPU; and if the frame rate dips the 3D renders a little smaller while the UI stays sharp.

The v0.1 landscape factory prototype is still in the repo (`main.tscn`) and runs in CI as the simulation self-test.

## Install a test build on your phone

**Updates (from v0.12.2):** the game checks GitHub for a newer build each time it starts. When there
is one, the Menu button gets a red dot and **Menu → Updates → Download** fetches it; tap the
downloaded file and Android asks to confirm the install (your island is kept). "Check for updates"
checks again by hand. Android never lets an app install itself silently, so that one confirm tap
always remains.

**First install:**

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
lab4.tscn, src/v4/            current game: soft shaders (shaders4.gd), rounded-mesh kit (kit.gd),
                              cozy props (props4.gd), ground/sea/grass (world4.gd), the 64x64 island
                              layout (island.gd), placing (placer.gd), conveyors (belts.gd),
                              scene + UI + saving (lab4.gd)
assets/fonts/Fredoka-*        Fredoka (SIL Open Font License, see OFL-Fredoka.txt)
lab3d.tscn, src/v3/           v0.3 3D Style Lab: pixel toon shaders (shaders.gd), terraced island +
                              sea (terrain3d.gd), steampunk props (props3d.gd), UI bits (ui3.gd)
lab.tscn, src/lab/            v0.2 2D Style Lab (kept for reference; UI skin skin.gd still used)
assets/fonts/                 Pixelify Sans (SIL Open Font License, see OFL.txt)
.github/workflows/android.yml CI: self-test + APK export + release
android/debug.keystore        TEST-ONLY signing key (password "android"; not for Play Store)
```

### Running on a desktop

Install Godot 4.4.1 and open the folder, or run `godot --path .`. A mouse works like touch.
Useful flags: `godot --path . -- --demo` (pre-built factory) and `godot --headless -- --selftest` (simulation test).
