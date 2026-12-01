extends Node
## The factory: items riding conveyors, machines crafting by recipe, drills on
## resource nodes, the lighthouse collecting into the stores, building costs,
## shipments and what they unlock.
##
## Belts carry a queue of items (front = closest to the end). Every frame items
## slide forward and stop behind the one in front; the front item is handed to
## whatever the belt ends in (a machine input, the lighthouse, or the next belt).
## Machines run at a steady 10 ticks a second.

const IL = preload("res://src/v4/island.gd")
const P4 = preload("res://src/v4/props4.gd")
const SH = preload("res://src/v4/shaders4.gd")

const SPEED := 1.4          # tiles per second along a belt
const SPACING := 0.45       # gap between items on a belt
const TICK := 0.1
const IN_MAX := 6           # items a machine holds per input
const OUT_MAX := 4          # finished items a machine holds before it waits
const SEEN_FOR := 12.0     # seconds an item stays on the panel after it was last used

const ITEMS := {
	"wood": ["Wood", Color("#b07a4a")],
	"stone": ["Stone", Color("#a3a0b2")],
	"fiber": ["Fiber", Color("#76b852")],
	"ironsand": ["Ironsand", Color("#6f6a86")],
	"copper_ore": ["Copper ore", Color("#e0874e")],
	"clay": ["Clay", Color("#c9805a")],
	"iron_ingot": ["Iron ingot", Color("#c9d0dc")],
	"copper_ingot": ["Copper ingot", Color("#e8995c")],
	"brick": ["Brick", Color("#c2603f")],
	"plank": ["Plank", Color("#d9b07a")],
	"iron_plate": ["Iron plate", Color("#aeb7c6")],
	"iron_rod": ["Iron rod", Color("#8f98a8")],
	"wire": ["Copper wire", Color("#e3a15f")],
	"frame": ["Frame", Color("#9aa7b8")],
	"motor": ["Motor", Color("#5f8fa8")],
	"steel": ["Steel", Color("#7d879c")],
	"glass": ["Glass", Color("#8fd3dc")],
	"shells": ["Shells", Color("#f2c9b0")],
}

## What each node gives a drill.
const NODE_ITEM := {"ironsand": "ironsand", "copper": "copper_ore", "clay": "clay", "stone": "stone"}
const DRILL_TIME := 2.5      # seconds per item (rich nodes are faster)
const RICH_TIME := 1.5
const WOODCUT_TIME := 4.0    # with four or more trees nearby
const WOODCUT_RANGE := 3.5

## Crafting recipes. "need" names an unlock the recipe waits for; "set" is a
## choice the player makes on the machine (the Press makes plates or rods).
const RECIPES := {
	"smelter": [
		{"in": {"ironsand": 1}, "out": {"iron_ingot": 1}, "time": 2.0},
		{"in": {"copper_ore": 1}, "out": {"copper_ingot": 1}, "time": 2.0},
		{"in": {"clay": 2}, "out": {"brick": 1}, "time": 3.0, "need": "bricks"},
	],
	"constructor": [
		{"in": {"iron_ingot": 1}, "out": {"iron_plate": 1}, "time": 2.5, "set": "plates"},
		{"in": {"iron_ingot": 1}, "out": {"iron_rod": 1}, "time": 2.0, "set": "rods"},
		{"in": {"copper_ingot": 1}, "out": {"wire": 2}, "time": 2.5, "need": "wire"},
	],
	"sawmill": [
		{"in": {"wood": 1}, "out": {"plank": 2}, "time": 3.0},
	],
	# two inputs: belt one into each side
	"assembler": [
		{"in": {"iron_plate": 2, "iron_rod": 2}, "out": {"frame": 1}, "time": 4.0},
		{"in": {"frame": 1, "wire": 4}, "out": {"motor": 1}, "time": 6.0},
	],
	# runs on power alone (see POWER_ONLY)
	"foundry": [
		{"in": {"iron_ingot": 2, "stone": 1}, "out": {"steel": 1}, "time": 4.0},
		{"in": {"stone": 3}, "out": {"glass": 1}, "time": 4.0},
	],
}
## Machines that only run when a drive shaft brings them power (at full power,
## base speed; no power, they wait).
const POWER_ONLY := ["foundry"]
const MACHINES := ["miner", "woodcutter", "smelter", "constructor", "sawmill", "assembler", "foundry"]

## Building costs (paid from the stores, refunded in full when taken down).
const COSTS := {
	"miner": {"iron_ingot": 3, "wood": 4, "stone": 2},
	"smelter": {"stone": 8, "wood": 4},
	"woodcutter": {"wood": 8, "stone": 2},
	"constructor": {"wood": 6, "stone": 4, "iron_ingot": 6},
	"sawmill": {"wood": 6, "iron_ingot": 4},
	"foundation": {"stone": 2},
	"foundation2": {"stone": 6},
	"lamp": {"wood": 2, "iron_ingot": 1},
	"laundry": {"wood": 1, "fiber": 2},
	"tidemill": {"plank": 16, "brick": 10, "iron_plate": 6},
	"gearbox": {"wood": 4, "stone": 2},
	"burner": {"wood": 6, "stone": 6},
	"assembler": {"iron_plate": 8, "brick": 6, "plank": 6},
	"foundry": {"brick": 16, "iron_plate": 6, "stone": 10},
	"flag": {"plank": 2, "fiber": 3},
	# decor bought with shells from boat orders
	"bench": {"shells": 6},
	"planter": {"shells": 5},
	"bunting": {"shells": 8},
	"fountain": {"shells": 20},
	"splitter": {"wood": 2, "stone": 1},
	"merger": {"wood": 2, "stone": 1},
}
## Belt junctions: made when you drag a belt from (splitter) or onto (merger) the
## middle of another belt. They hold a couple of items and pass them on in turn.
const JUNCTIONS := ["splitter", "merger"]
const JUNCTION_BUF := 2
const SHAFT_TILES_PER_PLANK := 2.0

# --- power ------------------------------------------------------------------
## A Tide Mill makes more power the higher the water is; machines on its
## shafts run up to twice as fast. Unpowered machines just run at base speed,
## and a network that's short slows everything on it evenly (never below base).
const MILL_MAX := 8.0
const MILL_MIN_SHARE := 0.6       # at low water a mill still gives 60% (the tide never makes things annoying)
## The Wood Burner: early power from wood you chop. It burns one log at a time,
## and only while something on its shafts is actually making something.
const BURNER_POWER := 4.0
const BURN_TIME := 10.0           # seconds a log lasts
const BURNER_MAX := 10            # logs it holds
const DRAW := {"miner": 1.0, "woodcutter": 1.0, "smelter": 2.0, "constructor": 2.0, "sawmill": 2.0, "assembler": 2.0, "foundry": 3.0}
const BELT_TILES_PER_WOOD := 2.0
## What a fresh island's supply crate holds.
const START_STORES := {"wood": 12, "stone": 8}

## Built from the start; everything else comes with a shipment.
const START_UNLOCKS := ["miner", "smelter", "woodcutter", "belt", "foundation", "lamp", "tree", "palm", "bush", "rock", "laundry", "splitter", "merger",
	"burner", "shaft", "gearbox"]

var game
var free_build := false      # tests and the demo factory build without paying
var unlocked := {}           # key -> true
var _acc := 0.0
var clock := 0.0          # factory time (seconds), for "used lately"
var _pool := {}              # item -> [MeshInstance3D] waiting to be reused
var _meshes := {}
var produced := {}           # item -> count made (drills, woodcutters, crafting)
var delivered := {}          # item -> count that reached the lighthouse
var dirty := false           # something worth saving happened


func setup(g) -> void:
	game = g
	for k in START_UNLOCKS:
		unlocked[k] = true


# ---------------------------------------------------------------------------
# Costs and unlocks
# ---------------------------------------------------------------------------
func cost_of(key: String, variant: int = 0) -> Dictionary:
	if free_build:
		return {}
	if key in ["palm", "tree", "bush", "rock"]:
		# planting costs exactly what chopping gives back: never a free profit
		return game._nature_yield({"key": key, "var": variant})
	return COSTS.get(key, {})


func belt_cost(length: float) -> Dictionary:
	if free_build:
		return {}
	return {"wood": maxi(1, int(ceil(length / BELT_TILES_PER_WOOD)))}


## What's missing from the stores for a cost ({} when affordable).
func missing(cost: Dictionary) -> Dictionary:
	var out := {}
	for it in cost:
		var short: int = int(cost[it]) - int(game.inv.get(it, 0))
		if short > 0:
			out[it] = short
	return out


func pay(cost: Dictionary) -> bool:
	if not missing(cost).is_empty():
		return false
	for it in cost:
		game.inv[it] = int(game.inv.get(it, 0)) - int(cost[it])
	game._goal_dirty = true
	return true


func refund(cost: Dictionary) -> void:
	for it in cost:
		game._add_inv(it, int(cost[it]))


func is_unlocked(key: String) -> bool:
	return free_build or unlocked.has(key)


func recipe_ok(r: Dictionary) -> bool:
	return not r.has("need") or unlocked.has("recipe:" + r["need"]) or free_build


static func cost_text(cost: Dictionary) -> String:
	var parts := []
	for it in cost:
		parts.append("%d %s" % [cost[it], ITEMS[it][0].to_lower()])
	return ", ".join(parts)


# ---------------------------------------------------------------------------
# Machines
# ---------------------------------------------------------------------------
func is_junction(e: Dictionary) -> bool:
	return e["key"] in JUNCTIONS


## A junction's state: the items it holds and whose turn it is.
func jstate(e: Dictionary) -> Dictionary:
	if not e.has("j"):
		e["j"] = {"buf": [], "rr": 0, "last_in": -1}
	return e["j"]


func is_machine(e: Dictionary) -> bool:
	return e["key"] in MACHINES


func state(e: Dictionary) -> Dictionary:
	if not e.has("m"):
		e["m"] = {"in": {}, "out": [], "prog": 0.0, "busy": null, "tick": 0.0, "status": "", "working": false,
			"set": e.get("set", "plates"), "made": 0, "pick": e.get("pick", "")}
	return e["m"]


## The node a drill sits on (or null).
func node_under(e: Dictionary) -> Variant:
	for nd in game.nodes:
		if (nd["pos"] as Vector2).distance_to(e["pos"]) < 0.3:
			return nd
	return null


func drill_item(e: Dictionary) -> String:
	var nd = node_under(e)
	if nd != null:
		return NODE_ITEM[nd["type"]]
	# the old demo factory's drills stand beside their ore; tests use them
	return e.get("product", "") if free_build else ""


func trees_near(e: Dictionary) -> int:
	var n := 0
	for o in game.placed:
		if o["key"] in ["tree", "palm"] and (o["pos"] as Vector2).distance_to(e["pos"]) < WOODCUT_RANGE:
			n += 1
	return n


func _recipes_for(e: Dictionary) -> Array:
	var out := []
	var m := state(e)
	for r in RECIPES.get(e["key"], []):
		if not recipe_ok(r):
			continue
		if r.has("set") and r["set"] != m["set"]:
			continue
		# a recipe picked on the machine: only that one (Auto: whatever comes in)
		if str(m.get("pick", "")) != "" and not (r["out"] as Dictionary).has(m["pick"]):
			continue
		out.append(r)
	return out


func is_burner(e: Dictionary) -> bool:
	return e["key"] == "burner"


## Would this machine take one more of `item` right now?
func accepts(e: Dictionary, item: String) -> bool:
	if is_burner(e):
		return item == "wood" and int(state(e)["in"].get("wood", 0)) < BURNER_MAX
	if not is_machine(e):
		return false
	var m := state(e)
	for r in _recipes_for(e):
		if (r["in"] as Dictionary).has(item):
			return int(m["in"].get(item, 0)) < IN_MAX
	return false


func _tick_machine(e: Dictionary, dt0: float) -> void:
	var m := state(e)
	var dt := dt0
	if needs_power(e):
		# no power, no work; short of power, slower
		var share := mult_of(e)
		if share < 0.02:
			m["working"] = false
			m["status"] = power_need_text(e)
			m["state"] = "off"
			return
		dt = dt0 * share
	m["working"] = false
	match e["key"]:
		"miner":
			var item := drill_item(e)
			if item == "":
				m["status"] = "Not on a node - move it onto ore, clay or stone"
				m["state"] = "off"
				return
			var nd = node_under(e)
			var period := RICH_TIME if nd != null and nd["rich"] else DRILL_TIME
			_produce(e, m, item, period, dt)
		"woodcutter":
			var n := trees_near(e)
			if n == 0:
				m["status"] = "No trees nearby"
				m["state"] = "off"
				return
			_produce(e, m, "wood", WOODCUT_TIME / minf(1.0, n / 4.0), dt)
		_:
			var budget := dt   # time to spend this tick (left-over progress carries on)
			while true:
				if m["busy"] == null and not _start_craft(e, m):
					var wants := []
					for r in _recipes_for(e):
						for it in r["in"]:
							if not (ITEMS[it][0].to_lower() in wants):
								wants.append(ITEMS[it][0].to_lower())
					m["status"] = "Waiting for " + " or ".join(wants)
					m["state"] = "waiting"
					m["prog"] = 0.0
					return
				var rb: Dictionary = m["busy"]
				var need: float = rb["time"] - m["prog"]
				if budget < need:
					m["prog"] += budget
					m["working"] = true
					m["status"] = "Making " + ITEMS[(rb["out"] as Dictionary).keys()[0]][0].to_lower()
					m["state"] = "working"
					return
				var n_out := 0
				for it in rb["out"]:
					n_out += int(rb["out"][it])
				if m["out"].size() + n_out > OUT_MAX:
					m["prog"] = rb["time"]
					m["status"] = "Output full - connect a conveyor to its output"
					m["state"] = "full"
					return
				budget -= need
				m["working"] = true
				for it in rb["out"]:
					for k in range(int(rb["out"][it])):
						m["out"].append(it)
					produced[it] = int(produced.get(it, 0)) + int(rb["out"][it])
					m["made"] += int(rb["out"][it])
				m["busy"] = null
				m["prog"] = 0.0


## Take the inputs for the first recipe that has them (false if none does).
func _start_craft(e: Dictionary, m: Dictionary) -> bool:
	for r in _recipes_for(e):
		var ok := true
		for it in r["in"]:
			ok = ok and int(m["in"].get(it, 0)) >= int(r["in"][it])
		if ok:
			for it in r["in"]:
				m["in"][it] = int(m["in"][it]) - int(r["in"][it])
			m["busy"] = r
			m["prog"] = 0.0
			m["last"] = (r["out"] as Dictionary).keys()[0]   # what the panel shows when it's idle
			if not m.has("seen"):
				m["seen"] = {}
			for it2 in r["in"]:
				m["seen"][it2] = clock
			for it3 in r["out"]:
				m["seen"][it3] = clock
			return true
	return false


func _produce(e: Dictionary, m: Dictionary, item: String, period: float, dt: float) -> void:
	if m["out"].size() >= OUT_MAX:
		m["status"] = "Output full - connect a conveyor to its output"
		m["state"] = "full"
		return
	m["tick"] += dt
	m["working"] = true
	m["status"] = "Making " + ITEMS[item][0].to_lower()
	m["state"] = "working"
	if m["tick"] >= period:
		m["tick"] -= period   # keep the remainder, so the rate is exact
		m["out"].append(item)
		produced[item] = int(produced.get(item, 0)) + 1
		m["made"] += 1


## What a machine makes per minute at its current speed ({item: rate}).
func rate_per_min(e: Dictionary) -> Dictionary:
	var mult := shown_speed(e)
	var out := {}
	match e["key"]:
		"miner":
			var item := drill_item(e)
			if item != "":
				var nd = node_under(e)
				out[item] = 60.0 / (RICH_TIME if nd != null and nd["rich"] else DRILL_TIME) * mult
		"woodcutter":
			var n := trees_near(e)
			if n > 0:
				out["wood"] = 60.0 / (WOODCUT_TIME / minf(1.0, n / 4.0)) * mult
		_:
			var m := state(e)
			var r = m["busy"]
			if r == null:
				var rs := _recipes_for(e)
				r = rs[0] if not rs.is_empty() else null
			if r != null:
				for it in r["out"]:
					out[it] = 60.0 / float(r["time"]) * int(r["out"][it]) * mult
	return out


## Every recipe a machine knows, for the info sheet: [{r, ok, active, why}].
func recipes_info(e: Dictionary) -> Array:
	var m := state(e)
	var out := []
	for r in RECIPES.get(e["key"], []):
		var ok := recipe_ok(r)
		var chosen: bool = not r.has("set") or r["set"] == m["set"]
		var why := ""
		if not ok:
			why = "after a later shipment"
		elif not chosen:
			why = "switch the Press to use this"
		out.append({"r": r, "ok": ok and chosen, "active": m["busy"] == r, "why": why})
	return out


func state_of(e: Dictionary) -> String:
	if is_burner(e):
		return state(e).get("state", "off")
	if not is_machine(e):
		return ""
	return state(e).get("state", "idle")


func status_of(e: Dictionary) -> String:
	if is_burner(e):
		return str(state(e).get("status", "Out of wood - give it some"))
	if not is_machine(e):
		return ""
	return state(e)["status"]


## Pick the recipe a machine makes ("" = Auto). Saved with the machine.
func set_pick(e: Dictionary, out_item: String) -> void:
	var m := state(e)
	m["pick"] = out_item
	e["pick"] = out_item
	dirty = true


## The recipes the panel can offer to pick from (unlocked ones).
func pickable(e: Dictionary) -> Array:
	var out := []
	for r in RECIPES.get(e["key"], []):
		if recipe_ok(r) and not r.has("set"):
			out.append(r)
	return out


func cycle_setting(e: Dictionary) -> void:
	var m := state(e)
	m["set"] = "rods" if m["set"] == "plates" else "plates"
	e["set"] = m["set"]
	dirty = true


# ---------------------------------------------------------------------------
# The machine panel: what goes in and out, by hand
# ---------------------------------------------------------------------------
## Input kinds for the panel, in recipe order: the recipe it's on (or would
## run next) plus anything else actually sitting in it. Nothing it isn't using.
func input_items(e: Dictionary) -> Array:
	var out := []
	if not is_machine(e) or not RECIPES.has(e["key"]):
		return out
	var m := state(e)
	var cur = current_recipe(e)
	for r in RECIPES[e["key"]]:
		for it in r["in"]:
			if not out.has(it) and (r == cur or int(m["in"].get(it, 0)) > 0 or _recent(m, it)):
				out.append(it)
	return out


## Output kinds for the panel: what the current recipe makes (drills and huts:
## their one product) plus anything finished that's still waiting in it.
func output_items(e: Dictionary) -> Array:
	var out := []
	if not is_machine(e):
		return out
	var m := state(e)
	match e["key"]:
		"miner":
			var it := drill_item(e)
			if it != "":
				out.append(it)
		"woodcutter":
			out.append("wood")
		_:
			var cur = current_recipe(e)
			for r in RECIPES[e["key"]]:
				for it2 in r["out"]:
					if not out.has(it2) and (r == cur or m["out"].has(it2) or _recent(m, it2)):
						out.append(it2)
	for it3 in m["out"]:
		if not out.has(it3):
			out.append(it3)
	return out


## Used in the last few seconds (a mixed feed alternates recipes; this keeps
## its tiles from popping in and out between crafts).
func _recent(m: Dictionary, item: String) -> bool:
	return m.has("seen") and m["seen"].has(item) and clock - float(m["seen"][item]) < SEEN_FOR


func in_count(e: Dictionary, item: String) -> int:
	return int(state(e)["in"].get(item, 0)) if is_machine(e) or is_burner(e) else 0


func out_count(e: Dictionary, item: String) -> int:
	if not is_machine(e):
		return 0
	return state(e)["out"].count(item)


## Fill an input from the stores, up to what the machine holds. Same rules as a
## conveyor (accepts()), so nothing locked or unchosen goes in. Returns how many.
func fill_from_stores(e: Dictionary, item: String) -> int:
	var n := 0
	while int(game.inv.get(item, 0)) > 0 and accepts(e, item):
		game.inv[item] = int(game.inv[item]) - 1
		var m := state(e)
		m["in"][item] = int(m["in"].get(item, 0)) + 1
		n += 1
	if n > 0:
		game._goal_dirty = true
		game._changed()
	return n


## Take finished items (one kind, or every kind) into the stores.
func take_out(e: Dictionary, item: String = "") -> Dictionary:
	var got := {}
	if not is_machine(e):
		return got
	var m := state(e)
	var keep := []
	for it in m["out"]:
		if item == "" or it == item:
			got[it] = int(got.get(it, 0)) + 1
		else:
			keep.append(it)
	m["out"] = keep
	for it2 in got:
		game._add_inv(it2, got[it2])
	if not got.is_empty():
		game._changed()
	return got


## Take everything waiting in its slots (a craft already under way carries on).
func take_all(e: Dictionary) -> Dictionary:
	var got := take_out(e)
	if not is_machine(e) and not is_burner(e):
		return got
	var m := state(e)
	for it in m["in"]:
		var n := int(m["in"][it])
		if n > 0:
			got[it] = int(got.get(it, 0)) + n
			game._add_inv(it, n)
	m["in"] = {}
	if not got.is_empty():
		game._changed()
	return got


## The recipe the panel shows: the one it's making; else the one with the most
## inputs waiting; else what it made last; else (a new machine) the first one
## you have the ingredients for in your stores; else its first recipe.
func current_recipe(e: Dictionary) -> Variant:
	if not RECIPES.has(e["key"]):
		return null
	var m := state(e)
	if m["busy"] != null:
		return m["busy"]
	var can := _recipes_for(e)
	if can.is_empty():
		return null
	var best = null
	var best_n := 0
	for r in can:
		var n := 0
		for it in r["in"]:
			n += int(m["in"].get(it, 0))
		if n > best_n:
			best_n = n
			best = r
	if best != null:
		return best
	var last := str(m.get("last", ""))
	for r2 in can:
		if (r2["out"] as Dictionary).has(last):
			return r2
	for r3 in can:
		var have := true
		for it2 in r3["in"]:
			have = have and int(game.inv.get(it2, 0)) >= int(r3["in"][it2])
		if have:
			return r3
	return can[0]


## How far along the current item is, 0..1 (a burner: how much log is left).
func progress(e: Dictionary) -> float:
	if is_burner(e):
		return clampf(float(state(e).get("burn", 0.0)) / BURN_TIME, 0.0, 1.0)
	if not is_machine(e):
		return 0.0
	var m := state(e)
	match e["key"]:
		"miner":
			var nd = node_under(e)
			return clampf(m["tick"] / (RICH_TIME if nd != null and nd["rich"] else DRILL_TIME), 0.0, 1.0)
		"woodcutter":
			var n := trees_near(e)
			return clampf(m["tick"] / (WOODCUT_TIME / minf(1.0, maxf(n, 1) / 4.0)), 0.0, 1.0)
	if m["busy"] == null:
		return 0.0
	return clampf(m["prog"] / float(m["busy"]["time"]), 0.0, 1.0)


## Per-minute rates at the current speed for its current recipe: {"in": {}, "out": {}}.
func io_rates(e: Dictionary) -> Dictionary:
	var res := {"in": {}, "out": {}}
	var r = current_recipe(e)
	if r == null:
		res["out"] = rate_per_min(e)   # drills and huts
		return res
	var mult := shown_speed(e)
	for it in r["in"]:
		res["in"][it] = 60.0 / float(r["time"]) * int(r["in"][it]) * mult
	for it2 in r["out"]:
		res["out"][it2] = 60.0 / float(r["time"]) * int(r["out"][it2]) * mult
	return res


## How many of `item` sit in machines' slots across the island (inputs and finished).
func held_in_machines(item: String) -> int:
	var n := 0
	for e in game.placed:
		if not e.has("m"):
			continue
		n += int(e["m"]["in"].get(item, 0)) + (e["m"]["out"] as Array).count(item)
	return n


## Everything a machine is holding (refunded when it's taken down).
func contents(e: Dictionary) -> Dictionary:
	var out := {}
	if e.has("j"):
		for it in e["j"]["buf"]:
			out[it] = int(out.get(it, 0)) + 1
	if not e.has("m"):
		return out
	var m: Dictionary = e["m"]
	for it in m["in"]:
		if int(m["in"][it]) > 0:
			out[it] = int(m["in"][it])
	for it in m["out"]:
		out[it] = int(out.get(it, 0)) + 1
	if m["busy"] != null:
		for it in m["busy"]["in"]:
			out[it] = int(out.get(it, 0)) + int(m["busy"]["in"][it])
	return out


# ---------------------------------------------------------------------------
# Belts
# ---------------------------------------------------------------------------
func on_belt_geometry(bl: Dictionary) -> void:
	# cumulative lengths so items find their spot without walking the whole belt
	var pts: Array = bl["pts"]
	var cum := PackedFloat32Array()
	cum.resize(pts.size())
	var acc := 0.0
	cum[0] = 0.0
	for i in range(1, pts.size()):
		acc += (pts[i] - pts[i - 1]).length()
		cum[i] = acc
	bl["cum"] = cum
	if not bl.has("flow"):
		bl["flow"] = []
	var L: float = bl["len"]
	# items already riding it stay on (a moved machine re-routes the belt)
	var lim := L
	for it in bl["flow"]:
		it["s"] = minf(it["s"], lim)
		lim = maxf(it["s"] - SPACING, 0.0)
		it["c"] = 0


## Take everything off a belt (they go back into the stores).
func clear_belt(bl: Dictionary) -> Dictionary:
	var out := {}
	for it in bl.get("flow", []):
		out[it["it"]] = int(out.get(it["it"], 0)) + 1
		_release(it)
	bl["flow"] = []
	return out


func _next_belt(bl: Dictionary) -> Variant:
	for o in game.belts:
		if o.get("from", -1) == bl["id"]:
			return o
	return null


func _room_at_start(bl: Dictionary) -> bool:
	var f: Array = bl.get("flow", [])
	return f.is_empty() or f[f.size() - 1]["s"] >= SPACING


func _push(bl: Dictionary, item: String, node = null) -> void:
	if not bl.has("flow"):
		bl["flow"] = []
	var it := {"it": item, "s": 0.0, "c": 0, "n": node if node != null else _take(item)}
	bl["flow"].append(it)


## Hand the front item of a belt to whatever it ends in.
func _deliver(bl: Dictionary, it: Dictionary) -> bool:
	if bl["lb"] != null:
		var e = game._entry_by_id(bl["lb"]["id"])
		if e == null:
			return false
		if is_junction(e):
			var js := jstate(e)
			if js["buf"].size() >= JUNCTION_BUF:
				return false
			# a merger takes its inputs in turn when more than one is waiting
			if e["key"] == "merger" and js["last_in"] == bl["id"] and js["buf"].size() > 0 and _other_waiting(e, bl):
				return false
			js["buf"].append(it["it"])
			js["last_in"] = bl["id"]
			_release(it)
			return true
		if e["key"] == "hub":
			game._add_inv(it["it"], 1)
			delivered[it["it"]] = int(delivered.get(it["it"], 0)) + 1
			dirty = true
			_release(it)
			return true
		if accepts(e, it["it"]):
			var m := state(e)
			m["in"][it["it"]] = int(m["in"].get(it["it"], 0)) + 1
			_release(it)
			return true
		return false
	var nb = _next_belt(bl)
	if nb != null and _room_at_start(nb):
		_push(nb, it["it"], it["n"])
		return true
	return false


func _move_items(dt: float) -> void:
	for bl in game.belts:
		var f: Array = bl.get("flow", [])
		if f.is_empty():
			continue
		var L: float = bl["len"]
		var lim := L
		for it in f:
			it["s"] = clampf(it["s"] + SPEED * dt, 0.0, maxf(lim, it["s"]))
			lim = it["s"] - SPACING
		if f[0]["s"] >= L - 0.001 and _deliver(bl, f[0]):
			f.pop_front()


func _feed_outputs() -> void:
	var outs_of := {}   # junction id -> its output belts
	for bl in game.belts:
		if bl["la"] == null:
			continue
		var e = game._entry_by_id(bl["la"]["id"])
		if e == null:
			continue
		if is_junction(e):
			if not outs_of.has(e["id"]):
				outs_of[e["id"]] = [e, []]
			outs_of[e["id"]][1].append(bl)
			continue
		if not e.has("m"):
			continue
		var m: Dictionary = e["m"]
		if not m["out"].is_empty() and _room_at_start(bl):
			_push(bl, m["out"].pop_front())
	# junctions hand items to their outputs in turn, skipping any that are full
	for jid in outs_of:
		var e2: Dictionary = outs_of[jid][0]
		var obs: Array = outs_of[jid][1]
		obs.sort_custom(func(x, y): return int(x["la"]["port"]) < int(y["la"]["port"]))
		var js := jstate(e2)
		for k in range(obs.size()):
			if js["buf"].is_empty():
				break
			var i: int = (int(js["rr"]) + k) % obs.size()
			if _room_at_start(obs[i]):
				_push(obs[i], js["buf"].pop_front())
				js["rr"] = (i + 1) % obs.size()
				break


## Why a belt has stopped, if it's because the machine at its end can never
## take the item at the front (a mixed belt): "" otherwise.
func stuck_why(bl: Dictionary) -> String:
	var f: Array = bl.get("flow", [])
	if f.is_empty() or float(f[0]["s"]) < float(bl["len"]) - 0.001 or bl["lb"] == null:
		return ""
	var e = game._entry_by_id(bl["lb"]["id"])
	if e == null or not is_machine(e) or e["key"] in ["miner", "woodcutter"]:
		return ""
	var item: String = f[0]["it"]
	for r in _recipes_for(e):
		if (r["in"] as Dictionary).has(item):
			return ""
	return "Stuck: the %s can't use %s" % [game.NAMES.get(e["key"], e["key"]), ITEMS[item][0].to_lower()]


## Is another belt into this junction holding an item at its end?
func _other_waiting(e: Dictionary, bl: Dictionary) -> bool:
	for o in game.belts:
		if o == bl or o["lb"] == null or o["lb"]["id"] != e["id"]:
			continue
		var f: Array = o.get("flow", [])
		if not f.is_empty() and float(f[0]["s"]) >= float(o["len"]) - 0.001:
			return true
	return false


## Advance the whole factory by dt seconds (the game calls this every frame;
## tests call it directly to fast-forward).
func step(dt: float) -> void:
	clock += dt
	_move_items(dt)
	_acc += dt
	while _acc >= TICK:
		_acc -= TICK
		_power_tick()
		for e in game.placed:
			if is_machine(e):
				_tick_machine(e, TICK)
		_feed_outputs()


# ---------------------------------------------------------------------------
# Power networks
# ---------------------------------------------------------------------------
var power_dirty := true
var nets := []           # [{ids: [entry ids], mills: [entries], users: [entries], gen, use, s}]
var _net_of := {}        # entry id -> net


func cost_of_shaft(length: float) -> Dictionary:
	if free_build:
		return {}
	return {"wood": maxi(1, int(ceil(length / SHAFT_TILES_PER_PLANK)))}


## How much a mill makes right now (0..MILL_MAX), from the tide height.
func mill_output() -> float:
	return MILL_MAX * (MILL_MIN_SHARE + (1.0 - MILL_MIN_SHARE) * game.tide01())


func _rebuild_nets() -> void:
	power_dirty = false
	nets = []
	_net_of = {}
	var parent := {}
	var find := func(x: int) -> int:
		var r := x
		while parent.get(r, r) != r:
			r = parent[r]
		return r
	for sh in game.shafts:
		var ra: int = find.call(sh["a"])
		var rb: int = find.call(sh["b"])
		if ra != rb:
			parent[ra] = rb
	var groups := {}
	for sh in game.shafts:
		for id in [sh["a"], sh["b"]]:
			var r: int = find.call(id)
			if not groups.has(r):
				groups[r] = {}
			groups[r][id] = true
	for r in groups:
		var net := {"ids": groups[r].keys(), "mills": [], "burners": [], "users": [], "gen": 0.0, "use": 0.0, "s": 0.0, "shafts": []}
		for id in net["ids"]:
			var e = game._entry_by_id(id)
			if e == null:
				continue
			if e["key"] == "tidemill":
				net["mills"].append(e)
			elif e["key"] == "burner":
				net["burners"].append(e)
			elif DRAW.has(e["key"]):
				net["users"].append(e)
			_net_of[id] = net
		nets.append(net)
	for sh in game.shafts:
		var n = _net_of.get(sh["a"])
		if n != null:
			n["shafts"].append(sh)


func _power_tick() -> void:
	if power_dirty:
		_rebuild_nets()
	var out := mill_output()
	for net in nets:
		var fueled := 0
		for b in net["burners"]:
			if burner_fueled(b):
				fueled += 1
		net["gen"] = out * net["mills"].size() + BURNER_POWER * fueled
		var use := 0.0
		for e in net["users"]:
			# only machines actually making something draw (one stuck on a full output doesn't)
			if e.has("m") and e["m"]["working"]:
				use += DRAW[e["key"]]
		net["use"] = use
		net["s"] = 0.0 if net["gen"] <= 0.0 else (1.0 if use <= 0.0 else minf(1.0, net["gen"] / use))
		for b2 in net["burners"]:
			_burn(b2, use > 0.0)
		for sh in net["shafts"]:
			sh["s"] = net["s"]
	# burners on no shaft at all sit idle
	for e2 in game.placed:
		if e2["key"] == "burner" and not _net_of.has(e2["id"]):
			_burn(e2, false)


func burner_fueled(b: Dictionary) -> bool:
	var m := state(b)
	return float(m.get("burn", 0.0)) > 0.0 or int(m["in"].get("wood", 0)) > 0


## A burner keeps its log going only while something it powers is working.
func _burn(b: Dictionary, needed: bool) -> void:
	var m := state(b)
	var burn := float(m.get("burn", 0.0))
	if needed:
		burn -= TICK
		if burn <= 0.0:
			if int(m["in"].get("wood", 0)) > 0:
				m["in"]["wood"] = int(m["in"]["wood"]) - 1
				burn += BURN_TIME
			else:
				burn = 0.0
	m["burn"] = burn
	m["working"] = needed and burn > 0.0
	if not burner_fueled(b):
		m["status"] = "Out of wood - give it some"
		m["state"] = "off"
	elif not _net_of.has(b["id"]):
		m["status"] = "Run a drive shaft from it to a machine"
		m["state"] = "waiting"
	elif needed:
		m["status"] = "Burning: %d power" % int(BURNER_POWER)
		m["state"] = "working"
	else:
		m["status"] = "Ready: nothing on its shafts is working"
		m["state"] = "waiting"


func burner_text(b: Dictionary) -> String:
	var net = _net_of.get(b["id"])
	var t := "Burns 1 wood every %d s while a machine on its shafts is working." % int(BURN_TIME)
	if net != null:
		t += " Using %.1f of %.1f power." % [net["use"], net["gen"]]
	return t


## Machines that work without power (a woodcutter is a person with an axe).
const NO_POWER := ["woodcutter"]


func needs_power(e: Dictionary) -> bool:
	return is_machine(e) and not (e["key"] in NO_POWER)


## How fast a machine runs: 1 at full power, less when power is short, 0 with
## none. (The old demo factory the tests use runs unpowered machines at 1.)
func mult_of(e: Dictionary) -> float:
	if not needs_power(e):
		return 1.0
	var net = _net_of.get(e["id"])
	if net == null or float(net["gen"]) <= 0.0:
		return 1.0 if free_build else 0.0
	return float(net["s"])


## The speed to show rates and times at (an unpowered machine shows its normal ones).
func shown_speed(e: Dictionary) -> float:
	var m := mult_of(e)
	return m if m >= 0.02 else 1.0


func power_need_text(e: Dictionary) -> String:
	var net = _net_of.get(e["id"])
	if net == null:
		return "Needs power: run a drive shaft to it from a Wood Burner"
	return "No power: the Wood Burner on its shaft needs wood" if net["mills"].is_empty() else "No power on its shaft"


func power_text(e: Dictionary) -> String:
	if not DRAW.has(e["key"]) or not needs_power(e):
		return ""
	var net = _net_of.get(e["id"])
	if net == null:
		return "Needs power: a drive shaft from a Wood Burner or Tide Mill"
	if float(net["gen"]) <= 0.0:
		return "No power on its shaft (a Wood Burner needs wood)"
	var sv := float(net["s"])
	return "Powered" if sv >= 0.99 else ("Power short: %d%% speed" % int(round(sv * 100.0)))


func mill_text(e: Dictionary) -> String:
	var net = _net_of.get(e["id"])
	var made := mill_output()
	var use: float = net["use"] if net != null else 0.0
	var gen: float = net["gen"] if net != null else made
	return "Making %.1f power (%s) - using %.1f of %.1f" % [made, game.tide_word(), use, gen]


# ---------------------------------------------------------------------------
# Item visuals (pooled, positioned from cumulative belt lengths)
# ---------------------------------------------------------------------------
func _take(item: String) -> MeshInstance3D:
	var pool: Array = _pool.get(item, [])
	if not pool.is_empty():
		var n: MeshInstance3D = pool.pop_back()
		n.visible = true
		return n
	if not _meshes.has(item):
		_meshes[item] = P4.item_mesh(item)
	var mi := MeshInstance3D.new()
	mi.mesh = _meshes[item]
	mi.material_override = SH.prop_material()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	game.world.add_child(mi)
	return mi


func _release(it: Dictionary) -> void:
	var n = it.get("n")
	if n == null or not is_instance_valid(n):
		return
	(n as Node3D).visible = false
	if not _pool.has(it["it"]):
		_pool[it["it"]] = []
	_pool[it["it"]].append(n)
	it["n"] = null


func update_visuals() -> void:
	for bl in game.belts:
		var f: Array = bl.get("flow", [])
		if f.is_empty():
			continue
		var pts: Array = bl["pts"]
		var cum: PackedFloat32Array = bl["cum"]
		var last := pts.size() - 1
		for it in f:
			var c: int = it["c"]
			var s: float = it["s"]
			while c < last - 1 and cum[c + 1] < s:
				c += 1
			it["c"] = c
			var seg: float = cum[c + 1] - cum[c] if c < last else 0.0
			var k := clampf((s - cum[c]) / seg, 0.0, 1.0) if seg > 0.0001 else 0.0
			var p: Vector3 = (pts[c] as Vector3).lerp(pts[mini(c + 1, last)], k)
			var n: Node3D = it["n"]
			if n != null:
				n.position = p + Vector3(0, 0.105, 0)


func items_on_belts() -> int:
	var n := 0
	for bl in game.belts:
		n += bl.get("flow", []).size()
	return n
