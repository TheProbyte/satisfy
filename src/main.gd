extends Node
## Tidewater — game root. Owns world state, simulation, input and save/load.

const Data = preload("res://src/data.gd")
const Art = preload("res://src/art.gd")
const WorldGen = preload("res://src/world_gen.gd")
const TerrainLayer = preload("res://src/terrain_layer.gd")
const BeltLayer = preload("res://src/belt_layer.gd")
const Building = preload("res://src/building.gd")
const Overlay = preload("res://src/overlay.gd")
const Hud = preload("res://src/hud.gd")

const SAVE_PATH := "user://save.json"
const ZOOMS := [1.0, 2.0, 3.0]
const SIM_STEP := 1.0 / 30.0

# --- map ---------------------------------------------------------------
var seed := 0
var map_w := 0
var map_h := 0
var terr := PackedByteArray()
var flood_at := PackedFloat32Array()
var flooded := PackedByteArray()
var flats_idx := PackedInt32Array()
var nodes := {}
var decor := {}
var cleared := []
var hub_cell := Vector2i.ZERO

# --- state -------------------------------------------------------------
var time := 0.0
var tide := 0.0
var tier := 0
var inventory := {}
var buildings := []
var occ := {}
var belts := {}
var hub = null

# --- ui state ----------------------------------------------------------
var mode := "none"   # none | build | demolish
var build_kind := ""
var build_dir := 0
var ghost_cell = null
var belt_preview := []
var belt_drag_start = null
var selected = null

# --- textures ----------------------------------------------------------
var tex_terrain: Texture2D
var tex_foam: Array
var tex_node_decal: Dictionary
var tex_belt: Array
var tex_items: Dictionary
var tex_buildings: Dictionary
var tex_decor: Dictionary
var tex_ui: Dictionary

# --- scene -------------------------------------------------------------
var svc: SubViewportContainer
var sv: SubViewport
var world: Node2D
var water_layer
var land_layer
var belt_layer
var objects: Node2D
var overlay
var camera: Camera2D
var hud
var decor_nodes := {}
var crystal_nodes := {}

# --- input -------------------------------------------------------------
var touches := {}
var touch_start := {}
var gesture := ""
var tap_ok := false
var pinch_d0 := 1.0
var pinch_z0 := 1.0
var zoom_i := 1

var _acc := 0.0
var _flood_t := 0.0
var _hud_t := 0.0
var _save_t := 0.0
var _args := {}


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	get_tree().set_quit_on_go_back(false)
	_make_textures()
	_build_scene()
	if _args.has("selftest"):
		_selftest()
		return
	if _args.has("inputtest"):
		_inputtest()
		return
	if _args.has("demo") or not load_game():
		new_game(int(_args.get("seed", str(randi() % 100000))))
	if _args.has("demo"):
		_demo()
	hud.rebuild()
	if _args.has("shot"):
		_screenshot_later(float(_args.get("after", "3")), _args["shot"])


# ======================================================================
# Setup
# ======================================================================
func _make_textures() -> void:
	tex_terrain = Art.terrain_atlas()
	tex_foam = Art.foam_textures()
	tex_node_decal = Art.node_decals()
	tex_belt = Art.belt_textures()
	tex_items = Art.item_icons()
	tex_buildings = Art.building_sprites()
	tex_decor = Art.decor_sprites()
	tex_ui = Art.ui_icons()


func _build_scene() -> void:
	svc = SubViewportContainer.new()
	svc.stretch = true
	svc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(svc)
	svc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	sv = SubViewport.new()
	sv.snap_2d_transforms_to_pixel = true
	sv.snap_2d_vertices_to_pixel = true
	sv.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	sv.handle_input_locally = false
	svc.add_child(sv)
	world = Node2D.new()
	sv.add_child(world)
	water_layer = TerrainLayer.new()
	water_layer.setup(self, true)
	world.add_child(water_layer)
	land_layer = TerrainLayer.new()
	land_layer.setup(self, false)
	world.add_child(land_layer)
	belt_layer = BeltLayer.new()
	belt_layer.game = self
	world.add_child(belt_layer)
	objects = Node2D.new()
	objects.y_sort_enabled = true
	world.add_child(objects)
	overlay = Overlay.new()
	overlay.game = self
	world.add_child(overlay)
	camera = Camera2D.new()
	world.add_child(camera)
	camera.make_current()
	var layer := CanvasLayer.new()
	add_child(layer)
	hud = Hud.new()
	hud.game = self
	layer.add_child(hud)


func new_game(s: int) -> void:
	_clear_world()
	seed = s
	var m := WorldGen.generate(s)
	_apply_map(m)
	time = 0.0
	tier = 0
	inventory = Data.START_INVENTORY.duplicate()
	cleared = []
	_spawn_hub()
	_center_camera()
	_update_flood(true)


func _apply_map(m: Dictionary) -> void:
	map_w = m["w"]
	map_h = m["h"]
	terr = m["terr"]
	flood_at = m["flood_at"]
	nodes = m["nodes"]
	decor = m["decor"]
	hub_cell = m["hub"]
	flooded = PackedByteArray()
	flooded.resize(map_w * map_h)
	flats_idx = PackedInt32Array()
	for i in range(map_w * map_h):
		if terr[i] == Data.FLATS:
			flats_idx.append(i)
	for c in decor:
		_spawn_decor(c)
	for c in nodes:
		var k: String = nodes[c]
		var spr: Dictionary = tex_decor["crystal_" + k][0]
		var s := Sprite2D.new()
		s.texture = spr["tex"]
		s.centered = false
		s.offset = Vector2(-spr["ox"], -spr["oy"] - 8.0)
		s.position = _iso(Vector2(c) + Vector2(0.5, 0.5)) - Vector2(0, height_at(c))
		objects.add_child(s)
		crystal_nodes[c] = s
	water_layer.queue_redraw()
	land_layer.queue_redraw()


func _spawn_decor(c: Vector2i) -> void:
	var d: Dictionary = decor[c]
	var variants: Array = tex_decor[d["kind"]]
	var spr: Dictionary = variants[int(d["v"]) % variants.size()]
	var s := Sprite2D.new()
	s.texture = spr["tex"]
	s.centered = false
	s.offset = Vector2(-spr["ox"], -spr["oy"] - 8.0)
	s.position = _iso(Vector2(c) + Vector2(0.5, 0.5)) - Vector2(0, height_at(c))
	objects.add_child(s)
	decor_nodes[c] = s


func _spawn_hub() -> void:
	hub = _add_building("hub", hub_cell, 1)


func _clear_world() -> void:
	for b in buildings:
		b.queue_free()
	buildings.clear()
	occ.clear()
	belts.clear()
	for c in decor_nodes:
		decor_nodes[c].queue_free()
	decor_nodes.clear()
	for c in crystal_nodes:
		crystal_nodes[c].queue_free()
	crystal_nodes.clear()
	selected = null
	hub = null


func _center_camera() -> void:
	var c := Vector2(hub_cell) + Vector2(1.5, 3.5)
	camera.position = _iso(c)
	zoom_i = 1
	camera.zoom = Vector2.ONE * ZOOMS[zoom_i]


# ======================================================================
# Queries
# ======================================================================
func _iso(c: Vector2) -> Vector2:
	return Vector2((c.x - c.y) * 16.0, (c.x + c.y) * 8.0)


func in_bounds(c: Vector2i) -> bool:
	return c.x >= 0 and c.y >= 0 and c.x < map_w and c.y < map_h


func terrain_at(c: Vector2i) -> int:
	if not in_bounds(c):
		return Data.DEEP
	return terr[c.y * map_w + c.x]


func is_flooded(c: Vector2i) -> bool:
	return in_bounds(c) and terr[c.y * map_w + c.x] == Data.FLATS and flooded[c.y * map_w + c.x] == 1


func is_wet(c: Vector2i) -> bool:
	var t := terrain_at(c)
	return t == Data.SHALLOW or t == Data.DEEP or is_flooded(c)


func height_at(c: Vector2i) -> float:
	return float(Data.LAND_H) if Data.is_land(terrain_at(c)) else 0.0


func footprint_height(c: Vector2i, s: int) -> float:
	var hgt := 0.0
	for j in range(s):
		for i in range(s):
			hgt = maxf(hgt, height_at(c + Vector2i(i, j)))
	return hgt


func view_rect() -> Rect2:
	var inv := sv.get_canvas_transform().affine_inverse()
	var a: Vector2 = inv * Vector2.ZERO
	var b: Vector2 = inv * Vector2(sv.size)
	return Rect2(a, b - a)


func screen_to_world(p: Vector2) -> Vector2:
	return sv.get_canvas_transform().affine_inverse() * p


func world_to_cell(wp: Vector2) -> Vector2i:
	# Try as raised land first, then as sea level.
	for lift in [Data.LAND_H, 0]:
		var q: Vector2 = wp + Vector2(0, lift)
		var u := (q.x / 16.0 + q.y / 8.0) * 0.5
		var v := (q.y / 8.0 - q.x / 16.0) * 0.5
		var c := Vector2i(floori(u), floori(v))
		if lift == 0 or height_at(c) > 0.0:
			return c
	return Vector2i.ZERO


func can_afford(cost: Dictionary, mult: int = 1) -> bool:
	for k in cost:
		if int(inventory.get(k, 0)) < int(cost[k]) * mult:
			return false
	return true


func pay(cost: Dictionary, mult: int = 1) -> void:
	for k in cost:
		inventory[k] = int(inventory.get(k, 0)) - int(cost[k]) * mult


func refund(cost: Dictionary) -> void:
	for k in cost:
		inventory[k] = int(inventory.get(k, 0)) + int(cost[k])


func cost_text(cost: Dictionary) -> String:
	var parts := []
	for k in cost:
		parts.append("%d %s" % [cost[k], Data.item_name(k)])
	return ", ".join(parts)


func unlocked(kind: String) -> bool:
	return tier >= int(Data.BUILDINGS[kind]["tier"])


# ======================================================================
# Placement
# ======================================================================
func can_place(kind: String, anchor: Vector2i) -> Dictionary:
	if not unlocked(kind):
		return {"ok": false, "why": "Locked until tier %d" % Data.BUILDINGS[kind]["tier"]}
	var s: int = Data.BUILDINGS[kind]["size"]
	for j in range(s):
		for i in range(s):
			var c := anchor + Vector2i(i, j)
			if not in_bounds(c):
				return {"ok": false, "why": "Out of bounds"}
			if occ.has(c) or belts.has(c):
				return {"ok": false, "why": "Something is already here"}
			if decor.has(c):
				return {"ok": false, "why": "Clear plants/rocks first (Demolish)"}
			var t := terrain_at(c)
			var nk = nodes.get(c)
			match kind:
				"miner":
					if nk != "ironsand" and nk != "copper":
						return {"ok": false, "why": "Miners go on an ore node"}
				"harvester":
					if nk != "kelp":
						return {"ok": false, "why": "Harvesters go on a kelp bed"}
				_:
					if nk != null:
						return {"ok": false, "why": "Keep ore nodes free for miners"}
					if t == Data.DEEP or t == Data.SHALLOW:
						return {"ok": false, "why": "Can't build on open water"}
	var cost: Dictionary = Data.BUILDINGS[kind]["cost"]
	if not can_afford(cost):
		return {"ok": false, "why": "Need " + cost_text(cost)}
	return {"ok": true, "why": ""}


func can_place_belt(c: Vector2i) -> String:
	if not in_bounds(c):
		return "Out of bounds"
	if occ.has(c):
		return "A building is here"
	if decor.has(c):
		return "Clear plants/rocks first"
	if nodes.has(c):
		return "Keep ore nodes free"
	if terrain_at(c) == Data.DEEP:
		return "Too deep for belts"
	return ""


func place_building(kind: String, anchor: Vector2i, d: int) -> bool:
	var chk := can_place(kind, anchor)
	if not chk["ok"]:
		hud.toast(chk["why"], true)
		return false
	pay(Data.BUILDINGS[kind]["cost"])
	var b = _add_building(kind, anchor, d)
	hud.refresh()
	return b != null


func _add_building(kind: String, anchor: Vector2i, d: int):
	var b = Building.new()
	b.setup(self, kind, anchor, d)
	objects.add_child(b)
	buildings.append(b)
	for c in b.footprint():
		occ[c] = b
		if crystal_nodes.has(c):
			crystal_nodes[c].visible = false
	b.flooded = _building_flooded(b)
	_refresh_belts_near(b.footprint() + b.output_cells())
	return b


func remove_building(b) -> void:
	if b == hub:
		return
	refund(Data.BUILDINGS[b.kind]["cost"])
	for it in b.inbuf:
		inventory[it] = int(inventory.get(it, 0)) + int(b.inbuf[it])
	for it in b.outbuf:
		inventory[it] = int(inventory.get(it, 0)) + int(b.outbuf[it])
	for c in b.footprint():
		occ.erase(c)
		if crystal_nodes.has(c):
			crystal_nodes[c].visible = true
	buildings.erase(b)
	if selected == b:
		selected = null
		hud.hide_inspect()
	var cells: Array = b.footprint() + b.output_cells()
	b.queue_free()
	_refresh_belts_near(cells)


func _building_flooded(b) -> bool:
	for c in b.footprint():
		if is_flooded(c):
			return true
	return false


# --- belts -------------------------------------------------------------
func compute_belt_path(a: Vector2i, z: Vector2i) -> Array:
	var cells := [a]
	var cur := a
	var dv := z - a
	var x_first := absi(dv.x) >= absi(dv.y)
	var axes := [0, 1] if x_first else [1, 0]
	for ax in axes:
		while (cur.x if ax == 0 else cur.y) != (z.x if ax == 0 else z.y):
			if ax == 0:
				cur.x += signi(z.x - cur.x)
			else:
				cur.y += signi(z.y - cur.y)
			cells.append(cur)
	var out := []
	var budget := int(inventory.get("iron_ingot", 0))
	var blocked := false
	for i in range(cells.size()):
		var d := build_dir
		if i < cells.size() - 1:
			d = _dir_of(cells[i + 1] - cells[i])
		elif i > 0:
			d = _dir_of(cells[i] - cells[i - 1])
		var why := can_place_belt(cells[i])
		var ok := why == "" and not blocked
		if ok and not belts.has(cells[i]):
			if budget <= 0:
				ok = false
			else:
				budget -= 1
		if not ok:
			blocked = true
		out.append([cells[i], d, ok])
	return out


func _dir_of(v: Vector2i) -> int:
	for i in range(4):
		if Data.DIRS[i] == v:
			return i
	return 0


func commit_belts(path: Array) -> void:
	var placed := 0
	var touched := []
	for step in path:
		if not step[2]:
			continue
		var c: Vector2i = step[0]
		if belts.has(c):
			belts[c]["dir"] = step[1]
		else:
			pay({"iron_ingot": 1})
			belts[c] = {"dir": step[1], "in": step[1], "items": []}
			placed += 1
		touched.append(c)
	if path.size() > 0:
		build_dir = path[path.size() - 1][1]
	if touched.size() < path.size():
		var why := ""
		for step in path:
			if not step[2]:
				why = can_place_belt(step[0])
				if why == "":
					why = "Not enough Iron Ingot"
				break
		hud.toast("Some belts not placed: " + why, true)
	_refresh_belts_near(touched)
	hud.refresh()


func remove_belt(c: Vector2i) -> void:
	if not belts.has(c):
		return
	for it in belts[c]["items"]:
		inventory[it[0]] = int(inventory.get(it[0], 0)) + 1
	belts.erase(c)
	refund({"iron_ingot": 1})
	_refresh_belts_near([c])


func _refresh_belts_near(cells: Array) -> void:
	var seen := {}
	for c in cells:
		for d in [Vector2i.ZERO, Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n: Vector2i = c + d
			if belts.has(n) and not seen.has(n):
				seen[n] = true
				belts[n]["in"] = _belt_in_dir(n)


func _belt_in_dir(c: Vector2i) -> int:
	var d: int = belts[c]["dir"]
	var back: Vector2i = c - Data.DIRS[d]
	if belts.has(back) and belts[back]["dir"] == d:
		return d
	var bb = occ.get(back)
	if bb != null and bb.dir == d:
		return d
	for side in [(d + 1) % 4, (d + 3) % 4]:
		var sc: Vector2i = c - Data.DIRS[side]
		if belts.has(sc) and belts[sc]["dir"] == side:
			return side
		var sb = occ.get(sc)
		if sb != null and sb.dir == side and sb.output_cells().has(c):
			return side
	return d


func belt_insert(c: Vector2i, item: String, from_dir: int) -> bool:
	var b = belts.get(c)
	if b == null:
		return false
	if b["dir"] == (from_dir + 2) % 4:
		return false
	var items: Array = b["items"]
	if items.size() >= 3:
		return false
	if items.size() > 0 and items[items.size() - 1][1] < Data.BELT_SPACING:
		return false
	items.append([item, 0.0, from_dir])
	return true


# ======================================================================
# Simulation
# ======================================================================
func _process(dt: float) -> void:
	_acc += minf(dt, 0.25)
	while _acc >= SIM_STEP:
		_acc -= SIM_STEP
		_sim(SIM_STEP)
	_hud_t -= dt
	if _hud_t <= 0.0:
		_hud_t = 0.25
		hud.refresh()
	_save_t += dt
	if _save_t > 30.0 and not _args.has("demo"):
		_save_t = 0.0
		save_game()


func _sim(dt: float) -> void:
	time += dt
	tide = 0.5 - 0.5 * cos(TAU * time / Data.TIDE_PERIOD)
	_flood_t -= dt
	if _flood_t <= 0.0:
		_flood_t = 0.5
		_update_flood(false)
	for b in buildings:
		b.tick(dt)
	_tick_belts(dt)


func _update_flood(force: bool) -> void:
	var changed := force
	for i in flats_idx:
		var f := 1 if tide >= flood_at[i] else 0
		if flooded[i] != f:
			flooded[i] = f
			changed = true
	if changed:
		water_layer.queue_redraw()
		land_layer.queue_redraw()
		for b in buildings:
			b.flooded = _building_flooded(b)


func _tick_belts(dt: float) -> void:
	var adv := Data.BELT_SPEED * dt
	for c in belts:
		var b: Dictionary = belts[c]
		var items: Array = b["items"]
		if items.is_empty():
			continue
		var limit := 1.0
		for it in items:
			var np := minf(it[1] + adv, limit)
			if np > it[1]:
				it[1] = np
			limit = it[1] - Data.BELT_SPACING
		var front: Array = items[0]
		if front[1] >= 1.0:
			var nc: Vector2i = c + Data.DIRS[b["dir"]]
			var moved := false
			if belts.has(nc):
				moved = belt_insert(nc, front[0], b["dir"])
			else:
				var bld = occ.get(nc)
				if bld != null and bld.accepts(front[0]):
					bld.receive(front[0])
					moved = true
			if moved:
				items.remove_at(0)


func deliver(item: String, count_stat: bool = true) -> void:
	inventory[item] = int(inventory.get(item, 0)) + 1


func current_goal() -> Dictionary:
	if tier < Data.TIERS.size():
		return Data.TIERS[tier]
	return {}


func can_launch() -> bool:
	var g := current_goal()
	if g.is_empty():
		return false
	return can_afford(g["goal"])


func launch() -> void:
	if not can_launch():
		return
	var g := current_goal()
	pay(g["goal"])
	tier += 1
	hud.toast("TIER %d \"%s\" COMPLETE!  Unlocked: %s" % [tier - 1, g["name"], g["unlocks"]])
	hud.rebuild()
	save_game()


# ======================================================================
# Input
# ======================================================================
func set_mode(m: String, kind: String = "") -> void:
	mode = m
	build_kind = kind
	ghost_cell = null
	belt_preview = []
	belt_drag_start = null
	if m != "none":
		selected = null
		hud.hide_inspect()
	hud.update_mode()


func rotate_build() -> void:
	build_dir = (build_dir + 1) % 4


func confirm_ghost() -> void:
	if mode == "build" and ghost_cell != null and build_kind != "belt":
		if place_building(build_kind, ghost_cell, build_dir):
			pass


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		_on_touch(ev)
	elif ev is InputEventScreenDrag:
		_on_drag(ev)
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			_set_zoom(zoom_i + 1, ev.position)
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			_set_zoom(zoom_i - 1, ev.position)
	elif ev is InputEventKey and ev.pressed and not ev.echo:
		match ev.keycode:
			KEY_R:
				rotate_build()
			KEY_ESCAPE:
				set_mode("none")


func _on_touch(ev: InputEventScreenTouch) -> void:
	if ev.pressed:
		touches[ev.index] = ev.position
		touch_start[ev.index] = ev.position
		if touches.size() == 1:
			tap_ok = true
			gesture = ""
			if mode == "build" and build_kind == "belt":
				var c := world_to_cell(screen_to_world(ev.position))
				belt_drag_start = c
				ghost_cell = c
				gesture = "belt"
				belt_preview = compute_belt_path(c, c)
		elif touches.size() == 2:
			tap_ok = false
			belt_preview = []
			belt_drag_start = null
			gesture = "pinch"
			var ps: Array = touches.values()
			pinch_d0 = maxf((ps[0] - ps[1]).length(), 1.0)
			pinch_z0 = float(zoom_i)
	else:
		var was_single := touches.size() == 1
		touches.erase(ev.index)
		touch_start.erase(ev.index)
		if was_single:
			if gesture == "belt" and not belt_preview.is_empty():
				commit_belts(belt_preview)
			elif tap_ok:
				_on_tap(ev.position)
			belt_preview = []
			belt_drag_start = null
			gesture = ""
		elif touches.size() == 1:
			gesture = "pan"
			tap_ok = false


func _on_drag(ev: InputEventScreenDrag) -> void:
	touches[ev.index] = ev.position
	if touches.size() >= 2:
		var ps: Array = touches.values()
		var d: float = (ps[0] - ps[1]).length()
		var ratio: float = d / pinch_d0
		var target := zoom_i
		if ratio > 1.45 and zoom_i < ZOOMS.size() - 1 and float(zoom_i) == pinch_z0:
			target = zoom_i + 1
		elif ratio < 0.69 and zoom_i > 0 and float(zoom_i) == pinch_z0:
			target = zoom_i - 1
		if target != zoom_i:
			_set_zoom(target, (ps[0] + ps[1]) * 0.5)
		camera.position -= ev.relative / camera.zoom / 2.0
		_clamp_camera()
		return
	if gesture == "belt" and belt_drag_start != null:
		var c := world_to_cell(screen_to_world(ev.position))
		ghost_cell = c
		belt_preview = compute_belt_path(belt_drag_start, c)
		return
	if tap_ok and touch_start.has(ev.index) and (ev.position - touch_start[ev.index]).length() > 6.0:
		tap_ok = false
		gesture = "pan"
	if gesture == "pan":
		camera.position -= ev.relative / camera.zoom
		_clamp_camera()


func _set_zoom(i: int, focus: Vector2) -> void:
	i = clampi(i, 0, ZOOMS.size() - 1)
	if i == zoom_i:
		return
	var before := screen_to_world(focus)
	zoom_i = i
	camera.zoom = Vector2.ONE * ZOOMS[i]
	pinch_z0 = -1.0  # one zoom step per pinch
	camera.force_update_scroll()
	var vs := Vector2(sv.size)
	camera.position = before - (focus - vs * 0.5) / camera.zoom
	_clamp_camera()


func _clamp_camera() -> void:
	var p := camera.position
	p.x = clampf(p.x, -map_h * 16.0, map_w * 16.0)
	p.y = clampf(p.y, 0.0, (map_w + map_h) * 8.0)
	camera.position = p


func _on_tap(pos: Vector2) -> void:
	var c := world_to_cell(screen_to_world(pos))
	match mode:
		"build":
			var s: int = Data.BUILDINGS[build_kind]["size"]
			var anchor := c - Vector2i((s - 1) / 2, (s - 1) / 2)
			if ghost_cell != null and ghost_cell == anchor:
				place_building(build_kind, anchor, build_dir)
			else:
				ghost_cell = anchor
				var chk := can_place(build_kind, anchor)
				hud.set_hint("Tap again or press BUILD to place" if chk["ok"] else chk["why"], not chk["ok"])
		"demolish":
			var b = occ.get(c)
			if b != null and b != hub:
				remove_building(b)
				hud.toast("Removed " + Data.BUILDINGS[b.kind]["name"] + " (refunded)")
			elif belts.has(c):
				remove_belt(c)
			elif decor.has(c):
				decor.erase(c)
				cleared.append([c.x, c.y])
				decor_nodes[c].queue_free()
				decor_nodes.erase(c)
			hud.refresh()
		_:
			var b = occ.get(c)
			if b != null:
				selected = b
				hud.show_inspect(b)
			else:
				selected = null
				hud.hide_inspect()
				if nodes.has(c):
					var nk: String = nodes[c]
					hud.toast("%s: place a %s here" % [Data.NODES[nk]["name"],
						Data.BUILDINGS[Data.NODES[nk]["machine"]]["name"]])
				elif belts.has(c):
					var n: int = belts[c]["items"].size()
					hud.toast("Belt carrying %d item%s" % [n, "" if n == 1 else "s"])


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		if hub != null and not _args.has("demo"):
			save_game()
	elif what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if mode != "none":
			set_mode("none")
		elif hud.close_panels():
			pass
		else:
			save_game()
			get_tree().quit()


# ======================================================================
# Save / load
# ======================================================================
func save_game() -> void:
	var bl := []
	for b in buildings:
		if b == hub:
			continue
		bl.append([b.kind, b.cell.x, b.cell.y, b.dir, b.recipe])
	var be := []
	for c in belts:
		be.append([c.x, c.y, belts[c]["dir"]])
	var d := {"v": 1, "seed": seed, "time": time, "tier": tier, "inv": inventory,
		"cleared": cleared, "b": bl, "belts": be,
		"cam": [camera.position.x, camera.position.y, zoom_i]}
	var f := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(d))


func load_game() -> bool:
	if not FileAccess.file_exists(SAVE_PATH):
		return false
	var txt := FileAccess.get_file_as_string(SAVE_PATH)
	var d = JSON.parse_string(txt)
	if typeof(d) != TYPE_DICTIONARY or int(d.get("v", 0)) != 1:
		return false
	_clear_world()
	seed = int(d["seed"])
	var m := WorldGen.generate(seed)
	for cc in d.get("cleared", []):
		m["decor"].erase(Vector2i(int(cc[0]), int(cc[1])))
	_apply_map(m)
	cleared = d.get("cleared", [])
	time = float(d["time"])
	tier = int(d["tier"])
	inventory = {}
	for k in d["inv"]:
		inventory[k] = int(d["inv"][k])
	_spawn_hub()
	for e in d.get("b", []):
		var b = _add_building(e[0], Vector2i(int(e[1]), int(e[2])), int(e[3]))
		b.recipe = e[4]
	for e in d.get("belts", []):
		belts[Vector2i(int(e[0]), int(e[1]))] = {"dir": int(e[2]), "in": int(e[2]), "items": []}
	_refresh_belts_near(belts.keys())
	var cam: Array = d.get("cam", [])
	_center_camera()
	if cam.size() == 3:
		camera.position = Vector2(cam[0], cam[1])
		zoom_i = clampi(int(cam[2]), 0, ZOOMS.size() - 1)
		camera.zoom = Vector2.ONE * ZOOMS[zoom_i]
	tide = 0.5 - 0.5 * cos(TAU * time / Data.TIDE_PERIOD)
	_update_flood(true)
	return true


func reset_game() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE_PATH))
	new_game(randi() % 100000)
	set_mode("none")
	hud.rebuild()
	hud.toast("A new island rises from the sea...")


# ======================================================================
# Demo / testing helpers
# ======================================================================
## Breadth-first belt route from `start` to any cell next to `target`'s footprint.
func _route(start: Vector2i, target, clear_decor: bool) -> Array:
	var goal := {}
	for c in target.footprint():
		for d in range(4):
			var n: Vector2i = c - Data.DIRS[d]
			if not occ.has(n):
				goal[n] = d
	var prev := {start: start}
	var q := [start]
	var end = null
	while not q.is_empty():
		var c: Vector2i = q.pop_front()
		if goal.has(c):
			end = c
			break
		for d in range(4):
			var n: Vector2i = c + Data.DIRS[d]
			if prev.has(n):
				continue
			var passable := can_place_belt(n) == "" and not belts.has(n)
			if not passable and clear_decor and decor.has(n) and in_bounds(n) and not nodes.has(n) \
					and not occ.has(n) and not belts.has(n) and terrain_at(n) != Data.DEEP:
				passable = true
			if not passable:
				continue
			prev[n] = c
			q.append(n)
	if end == null:
		return []
	var cells := [end]
	while cells[0] != start:
		cells.push_front(prev[cells[0]])
	var path := []
	for i in range(cells.size()):
		var d: int = goal[end] if i == cells.size() - 1 else _dir_of(cells[i + 1] - cells[i])
		path.append([cells[i], d, true])
	return path


func _clear_decor_at(c: Vector2i) -> void:
	if decor.has(c):
		decor.erase(c)
		cleared.append([c.x, c.y])
		decor_nodes[c].queue_free()
		decor_nodes.erase(c)


func _find_spot(kind: String, around: Vector2i, rmin: int, rmax: int):
	for r in range(rmin, rmax):
		for j in range(-r, r + 1):
			for i in range(-r, r + 1):
				var a := around + Vector2i(i, j)
				var s: int = Data.BUILDINGS[kind]["size"]
				var fine := true
				for y in range(-1, s + 1):
					for x in range(-1, s + 1):
						var c := a + Vector2i(x, y)
						if occ.has(c) or belts.has(c) or nodes.has(c) or not Data.is_land(terrain_at(c)):
							fine = false
				if fine:
					for y in range(s):
						for x in range(s):
							_clear_decor_at(a + Vector2i(x, y))
					if can_place(kind, a)["ok"]:
						return a
	return null


func _build_chain(node_kind: String, machine: String, recipe: String) -> bool:
	var best = null
	var bd := 1e9
	for c in nodes:
		if nodes[c] != node_kind or occ.has(c) or is_flooded(c):
			continue
		var dd := Vector2(c - hub_cell).length()
		if dd < bd:
			bd = dd
			best = c
	if best == null:
		return false
	var spot = _find_spot(machine, hub_cell + Vector2i(1, 1), 4, 9)
	if spot == null:
		return false
	inventory["iron_ingot"] = int(inventory.get("iron_ingot", 0)) + 200
	var m_ok := place_building(machine, spot, 0)
	if not m_ok:
		return false
	var mach = occ[spot]
	mach.recipe = recipe
	# point machine output toward the hub
	var dv: Vector2i = hub_cell + Vector2i(1, 1) - spot
	mach.dir = (0 if dv.x > 0 else 2) if absi(dv.x) >= absi(dv.y) else (1 if dv.y > 0 else 3)
	# miner facing toward machine
	var mv: Vector2i = spot - best
	var md := (0 if mv.x > 0 else 2) if absi(mv.x) >= absi(mv.y) else (1 if mv.y > 0 else 3)
	for dtry in [md, (md + 1) % 4, (md + 3) % 4, (md + 2) % 4]:
		var oc: Vector2i = best + Data.DIRS[dtry]
		_clear_decor_at(oc)
		if can_place_belt(oc) == "":
			md = dtry
			break
	place_building("miner", best, md)
	var p1 := _route(best + Data.DIRS[md], mach, true)
	for st in p1:
		_clear_decor_at(st[0])
	commit_belts(p1)
	var outs: Array = mach.output_cells()
	var p2 := []
	for oc in outs:
		_clear_decor_at(oc)
		if can_place_belt(oc) == "":
			p2 = _route(oc, hub, true)
			if not p2.is_empty():
				break
	for st in p2:
		_clear_decor_at(st[0])
	commit_belts(p2)
	return true


func _demo() -> void:
	_build_chain("ironsand", "smelter", "iron_ingot")
	tier = 2
	_build_chain("ironsand", "smelter", "iron_ingot")
	inventory = {"iron_ingot": 48, "iron_plate": 12, "iron_rod": 9, "copper_ingot": 3}
	# fast-forward so belts are full and machines busy
	for i in range(int(float(_args.get("ff", "40")) / SIM_STEP)):
		_sim(SIM_STEP)
	time = float(_args.get("tide_time", "20"))
	tide = 0.5 - 0.5 * cos(TAU * time / Data.TIDE_PERIOD)
	_update_flood(true)
	_center_camera()
	if _args.has("zoom"):
		zoom_i = int(_args["zoom"])
		camera.zoom = Vector2.ONE * ZOOMS[zoom_i]
	if _args.has("select"):
		for b in buildings:
			if b.kind == "smelter":
				selected = b
				hud.call_deferred("show_inspect", b)
				break
	if _args.has("buildmode"):
		set_mode("build", "constructor")
		ghost_cell = hub_cell + Vector2i(-3, 4)


func _screenshot_later(after: float, path: String) -> void:
	await get_tree().create_timer(after).timeout
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	img.save_png(path)
	print("SHOT ", path)
	get_tree().quit()


func _selftest() -> void:
	# Deterministic chain on generated map: miner -> smelter -> hub.
	new_game(1234)
	var ok := _build_chain("ironsand", "smelter", "iron_ingot")
	var start := int(inventory.get("iron_ingot", 0))
	for i in range(int(60.0 / SIM_STEP)):
		_sim(SIM_STEP)
	var got := int(inventory.get("iron_ingot", 0)) - start
	print("SELFTEST chain_built=%s ingots_delivered=%d belts=%d buildings=%d" % [ok, got, belts.size(), buildings.size()])
	for b in buildings:
		print("  ", b.kind, " ", b.cell, " dir=", b.dir, " status=", b.status, " in=", b.inbuf, " out=", b.outbuf)
	print("SELFTEST ", "PASS" if ok and got > 5 else "FAIL")
	get_tree().quit(0 if ok and got > 5 else 1)


func _touch(base_pos: Vector2, pressed: bool, idx: int = 0) -> void:
	var ev := InputEventScreenTouch.new()
	ev.index = idx
	ev.pressed = pressed
	ev.position = get_viewport().get_final_transform() * base_pos
	Input.parse_input_event(ev)
	await get_tree().process_frame
	await get_tree().process_frame


func _drag(base_from: Vector2, base_to: Vector2, idx: int = 0) -> void:
	var xf := get_viewport().get_final_transform()
	var steps := 8
	var prev := base_from
	for i in range(1, steps + 1):
		var p := base_from.lerp(base_to, float(i) / steps)
		var ev := InputEventScreenDrag.new()
		ev.index = idx
		ev.position = xf * p
		ev.relative = xf.basis_xform(p - prev)
		Input.parse_input_event(ev)
		prev = p
		await get_tree().process_frame


func _cell_to_base(c: Vector2i) -> Vector2:
	var wp := _iso(Vector2(c) + Vector2(0.5, 0.5)) - Vector2(0, height_at(c))
	return sv.get_canvas_transform() * wp


## Drives the real input path with synthetic touches (needs a display).
func _inputtest() -> void:
	new_game(1234)
	hud.rebuild()
	await get_tree().process_frame
	await get_tree().process_frame
	var fails := []
	# 1) tap-to-preview, tap-again-to-build a smelter
	var spot = _find_spot("smelter", hub_cell + Vector2i(1, 1), 4, 9)
	camera.position = _iso(Vector2(spot))
	await get_tree().process_frame
	set_mode("build", "smelter")
	var p := _cell_to_base(spot)
	await _touch(p, true)
	await _touch(p, false)
	if ghost_cell != spot:
		fails.append("ghost at %s expected %s" % [ghost_cell, spot])
	await _touch(p, true)
	await _touch(p, false)
	if not (occ.get(spot) != null and occ[spot].kind == "smelter"):
		fails.append("smelter not placed")
	# 2) drag a belt line
	set_mode("build", "belt")
	var a: Vector2i = spot + Vector2i(-1, 3)
	var z: Vector2i = a + Vector2i(-4, 0)
	for x in range(-6, 1):
		_clear_decor_at(a + Vector2i(x, 0))
	var before := belts.size()
	await _touch(_cell_to_base(a), true)
	await _drag(_cell_to_base(a), _cell_to_base(z))
	await _touch(_cell_to_base(z), false)
	var placed := belts.size() - before
	if placed < 3:
		fails.append("belt drag placed %d" % placed)
	# 3) pan with one finger in normal mode
	set_mode("none")
	var cam0 := camera.position
	await _touch(Vector2(300, 200), true)
	await _drag(Vector2(300, 200), Vector2(200, 150))
	await _touch(Vector2(200, 150), false)
	if camera.position.distance_to(cam0) < 20:
		fails.append("pan did not move camera")
	# 4) pinch to zoom in
	var z0 := zoom_i
	await _touch(Vector2(250, 180), true, 0)
	await _touch(Vector2(350, 180), true, 1)
	await _drag(Vector2(350, 180), Vector2(450, 180), 1)
	await _touch(Vector2(450, 180), false, 1)
	await _touch(Vector2(250, 180), false, 0)
	if zoom_i == z0:
		fails.append("pinch did not zoom")
	# 5) tap a machine to inspect
	camera.position = _iso(Vector2(spot))
	await get_tree().process_frame
	var p2 := _cell_to_base(spot)
	await _touch(p2, true)
	await _touch(p2, false)
	if selected == null:
		fails.append("tap did not select")
	print("INPUTTEST belts_placed=%d zoom=%d->%d selected=%s" % [placed, z0, zoom_i, selected != null])
	print("INPUTTEST ", "PASS" if fails.is_empty() else "FAIL " + str(fails))
	get_tree().quit(0 if fails.is_empty() else 1)
