extends Node2D
## A placed machine. Holds its simulation state and draws its animated sprite,
## smoke and status light. Simulation is driven from main.gd.

const Data = preload("res://src/data.gd")

var game
var kind := ""
var cell := Vector2i.ZERO   # anchor (top) tile of the footprint
var size := 1
var dir := 0                # output direction
var recipe := ""
var inbuf := {}
var outbuf := {}
var progress := 0.0
var crafting := false
var status := "idle"        # working | idle | blocked | flooded | norecipe | dry
var flooded := false
var sprite: Dictionary
var _puffs := []
var _anim := 0.0
var _puff_timer := 0.0
var _rr := 0                # round-robin output port


func setup(g, k: String, c: Vector2i, d: int) -> void:
	game = g
	kind = k
	cell = c
	dir = d
	size = Data.BUILDINGS[k]["size"]
	sprite = g.tex_buildings[k]
	var centre := Vector2(c) + Vector2(size, size) * 0.5
	position = Vector2((centre.x - centre.y) * 16.0, (centre.x + centre.y) * 8.0 - game.footprint_height(c, size))
	var recs := Data.recipes_for(kind, game.tier)
	if recs.size() > 0 and (kind == "smelter"):
		recipe = recs[0]


func footprint() -> Array:
	var out := []
	for j in range(size):
		for i in range(size):
			out.append(cell + Vector2i(i, j))
	return out


## Cells just outside the front face, where output belts must sit.
func output_cells() -> Array:
	var out := []
	var dv: Vector2i = Data.DIRS[dir]
	for k in range(size):
		var c: Vector2i
		match dir:
			0: c = cell + Vector2i(size, k)
			1: c = cell + Vector2i(k, size)
			2: c = cell + Vector2i(-1, k)
			3: c = cell + Vector2i(k, -1)
		out.append(c)
	return out


func accepts(item: String) -> bool:
	if kind == "hub":
		return true
	if recipe == "" or (kind != "smelter" and kind != "constructor"):
		return false
	var r: Dictionary = Data.RECIPES[recipe]
	if not r["in"].has(item):
		return false
	var cap: int = maxi(int(r["in"][item]) * 2, 4)
	return int(inbuf.get(item, 0)) < cap


func receive(item: String) -> void:
	if kind == "hub":
		game.deliver(item)
		return
	inbuf[item] = int(inbuf.get(item, 0)) + 1


func out_count() -> int:
	var n := 0
	for k in outbuf:
		n += int(outbuf[k])
	return n


func tick(dt: float) -> void:
	_anim += dt
	match kind:
		"hub":
			status = "working"
		"miner", "harvester":
			var node_kind = game.nodes.get(cell)
			if node_kind == null:
				status = "idle"
				return
			if kind == "miner" and flooded:
				status = "flooded"
			elif kind == "harvester" and not game.is_wet(cell):
				status = "dry"
			elif out_count() >= 4:
				status = "blocked"
			else:
				status = "working"
				progress += dt / float(Data.SPEED[kind])
				if progress >= 1.0:
					progress -= 1.0
					var item: String = Data.NODES[node_kind]["item"]
					outbuf[item] = int(outbuf.get(item, 0)) + 1
		"smelter", "constructor":
			if recipe == "":
				status = "norecipe"
			elif flooded:
				status = "flooded"
			else:
				var r: Dictionary = Data.RECIPES[recipe]
				if not crafting:
					var ok := true
					for it in r["in"]:
						if int(inbuf.get(it, 0)) < int(r["in"][it]):
							ok = false
					var room := true
					for it in r["out"]:
						if int(outbuf.get(it, 0)) + int(r["out"][it]) > 10:
							room = false
					if ok and room:
						for it in r["in"]:
							inbuf[it] = int(inbuf[it]) - int(r["in"][it])
						crafting = true
						progress = 0.0
					else:
						status = "blocked" if not room else "idle"
				if crafting:
					status = "working"
					progress += dt / float(r["time"])
					if progress >= 1.0:
						crafting = false
						progress = 0.0
						for it in r["out"]:
							outbuf[it] = int(outbuf.get(it, 0)) + int(r["out"][it])
	_push_outputs()
	_update_fx(dt)


func _push_outputs() -> void:
	if outbuf.is_empty():
		return
	var ports := output_cells()
	for item in outbuf.keys():
		if int(outbuf[item]) <= 0:
			outbuf.erase(item)
			continue
		for k in range(ports.size()):
			var c: Vector2i = ports[(k + _rr) % ports.size()]
			if game.belt_insert(c, item, dir):
				outbuf[item] = int(outbuf[item]) - 1
				_rr += 1
				break
		if int(outbuf.get(item, 0)) <= 0:
			outbuf.erase(item)


func set_recipe(r: String) -> void:
	if r == recipe:
		return
	# return buffered inputs to the hub so nothing is lost
	for it in inbuf:
		for i in range(int(inbuf[it])):
			game.deliver(it, false)
	inbuf.clear()
	crafting = false
	progress = 0.0
	recipe = r


func _update_fx(dt: float) -> void:
	if kind == "smelter" and status == "working":
		_puff_timer -= dt
		if _puff_timer <= 0.0:
			_puff_timer = 0.35
			_puffs.append({"p": Vector2(0, -44) + Vector2(randf_range(-1, 1), 0), "age": 0.0})
	for pf in _puffs:
		pf["age"] += dt
		pf["p"] += Vector2(4.0 + sin(pf["age"] * 3.0) * 2.0, -10.0) * dt
	_puffs = _puffs.filter(func(pf): return pf["age"] < 2.2)
	queue_redraw()


func _draw() -> void:
	var frames: Array = sprite["frames"]
	var fi := 0
	if status == "working" or kind == "hub" or kind == "harvester":
		fi = int(_anim * 6.0) % frames.size()
	var off := Vector2(-sprite["ox"], -sprite["oy"] - size * 8.0)
	var mod := Color(1, 1, 1, 1)
	if flooded:
		mod = Color(0.75, 0.9, 1.0)
	draw_texture(frames[fi], off.round(), mod)
	# water ring when flooded
	if flooded:
		var r := size * 14.0
		for i in range(10):
			var a := i * TAU / 10.0 + _anim * 0.8
			draw_rect(Rect2(Vector2(cos(a) * r, sin(a) * r * 0.5 + size * 2.0).round(), Vector2(2, 1)), Color(0.9, 1, 1, 0.8))
	# smoke
	for pf in _puffs:
		var t: float = pf["age"] / 2.2
		var rad := 1.0 + t * 3.0
		draw_circle(pf["p"].round(), rad, Color(0.92, 0.9, 0.95, 0.75 * (1.0 - t)))
	# hub beacon
	if kind == "hub" and fmod(_anim, 1.2) < 0.5:
		draw_rect(Rect2(Vector2(15, -60), Vector2(2, 2)), Color("#ff4d6d"))
	# status light
	if kind != "hub":
		var col := Color("#5dff7a")
		match status:
			"idle", "norecipe", "dry":
				col = Color("#ffd23f")
			"blocked":
				col = Color("#ff5d5d")
			"flooded":
				col = Color("#4dc9ff")
		var lp := Vector2(size * 10.0, -sprite["oy"] - size * 8.0 + 6.0).round()
		if kind == "miner" or kind == "harvester":
			lp = Vector2(9, -18)
		draw_rect(Rect2(lp - Vector2(1, 1), Vector2(4, 4)), Color("#1e1530"))
		draw_rect(Rect2(lp, Vector2(2, 2)), col)
