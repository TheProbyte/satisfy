extends RefCounted
## Static game data: terrain, items, recipes, buildings and tier goals.

# --- Terrain classes -------------------------------------------------------
const DEEP := 0
const SHALLOW := 1
const FLATS := 2      # tidal flats: dry at low tide, flooded at high tide
const SAND := 3
const GRASS := 4
const HIGH := 5       # rocky highland meadow
const FLOODED := 6    # render-only: flats under water

const TERRAIN_NAMES := ["Deep water", "Shallows", "Tidal flats", "Beach", "Meadow", "Highland"]

## Raised tiles (beach, meadow, highland) sit this many pixels above sea level.
const LAND_H := 4

# Directions on the grid: 0 = +x (screen down-right), 1 = +y (down-left),
# 2 = -x (up-left), 3 = -y (up-right).
const DIRS: Array[Vector2i] = [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)]

# --- Items -----------------------------------------------------------------
const ITEMS := {
	"ironsand": {"name": "Ironsand"},
	"copper_ore": {"name": "Copper Ore"},
	"kelp": {"name": "Kelp"},
	"iron_ingot": {"name": "Iron Ingot"},
	"copper_ingot": {"name": "Copper Ingot"},
	"iron_plate": {"name": "Iron Plate"},
	"iron_rod": {"name": "Iron Rod"},
	"wire": {"name": "Wire"},
	"kelp_fiber": {"name": "Kelp Fiber"},
}
const ITEM_ORDER := ["iron_ingot", "iron_plate", "iron_rod", "copper_ingot", "wire",
	"kelp_fiber", "ironsand", "copper_ore", "kelp"]

## Resource node kinds -> item a miner/harvester extracts.
const NODES := {
	"ironsand": {"name": "Ironsand node", "item": "ironsand", "machine": "miner"},
	"copper": {"name": "Copper node", "item": "copper_ore", "machine": "miner"},
	"kelp": {"name": "Kelp bed", "item": "kelp", "machine": "harvester"},
}

# --- Recipes ---------------------------------------------------------------
const RECIPES := {
	"iron_ingot": {"machine": "smelter", "in": {"ironsand": 1}, "out": {"iron_ingot": 1}, "time": 2.0, "tier": 0},
	"copper_ingot": {"machine": "smelter", "in": {"copper_ore": 1}, "out": {"copper_ingot": 1}, "time": 2.0, "tier": 2},
	"iron_plate": {"machine": "constructor", "in": {"iron_ingot": 3}, "out": {"iron_plate": 2}, "time": 4.0, "tier": 1},
	"iron_rod": {"machine": "constructor", "in": {"iron_ingot": 1}, "out": {"iron_rod": 1}, "time": 2.0, "tier": 1},
	"wire": {"machine": "constructor", "in": {"copper_ingot": 1}, "out": {"wire": 2}, "time": 2.0, "tier": 2},
	"kelp_fiber": {"machine": "constructor", "in": {"kelp": 2}, "out": {"kelp_fiber": 1}, "time": 3.0, "tier": 2},
}

# --- Buildings -------------------------------------------------------------
const BUILDINGS := {
	"belt": {"name": "Belt", "size": 1, "cost": {"iron_ingot": 1}, "tier": 0,
		"desc": "Moves items. Drag to lay a line."},
	"miner": {"name": "Miner", "size": 1, "cost": {"iron_ingot": 5}, "tier": 0,
		"desc": "Place on an ore node. Stops when flooded."},
	"smelter": {"name": "Smelter", "size": 2, "cost": {"iron_ingot": 10}, "tier": 0,
		"desc": "Smelts ore into ingots."},
	"constructor": {"name": "Constructor", "size": 2, "cost": {"iron_ingot": 20}, "tier": 1,
		"desc": "Shapes ingots into parts."},
	"harvester": {"name": "Kelp Harvester", "size": 1, "cost": {"iron_plate": 6, "iron_rod": 4}, "tier": 2,
		"desc": "Floats on a kelp bed. Needs water."},
	"hub": {"name": "Tide Hub", "size": 3, "cost": {}, "tier": 99,
		"desc": "Receives shipments. Feed it to complete tiers."},
}
const BUILD_ORDER := ["belt", "miner", "smelter", "constructor", "harvester"]

const SPEED := {"miner": 2.0, "harvester": 2.5}  # seconds per extracted item
const BELT_SPEED := 1.5     # tiles per second
const BELT_SPACING := 0.34  # min distance between items on a belt (tiles)

# --- Tier goals ------------------------------------------------------------
# `tier` in game state = number of completed tiers. Content with "tier": n is
# available once n tiers are complete.
const TIERS := [
	{"name": "Landfall", "goal": {"iron_ingot": 25},
		"unlocks": "Constructor, Iron Plate, Iron Rod"},
	{"name": "Foothold", "goal": {"iron_plate": 30, "iron_rod": 20},
		"unlocks": "Copper smelting, Wire, Kelp Harvester, Kelp Fiber"},
	{"name": "Tideline", "goal": {"wire": 50, "kelp_fiber": 20, "iron_plate": 40},
		"unlocks": "Tide Turbines + power grid (coming in the next build)"},
]

const START_INVENTORY := {"iron_ingot": 60}

const TIDE_PERIOD := 150.0  # seconds for a full low -> high -> low cycle


static func item_name(id: String) -> String:
	return ITEMS[id]["name"] if ITEMS.has(id) else id


static func recipes_for(machine: String, tier: int) -> Array:
	var out := []
	for id in RECIPES:
		var r: Dictionary = RECIPES[id]
		if r["machine"] == machine and tier >= int(r["tier"]):
			out.append(id)
	return out


static func is_land(t: int) -> bool:
	return t == SAND or t == GRASS or t == HIGH
