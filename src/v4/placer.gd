extends Node
## Mobile placement mode: a ghost you slide around like a trackpad, rotate
## with a handle or step buttons, snap to a fine grid / whole tiles / nothing,
## and click onto foundations. Nothing is built until the player taps ✓.

const P4 = preload("res://src/v4/props4.gd")
const IL = preload("res://src/v4/island.gd")

# footprint size (tiles) and the footprint centre inside the builder's frame
const FOOT := {
	"miner": [Vector2(1, 1), Vector2(0.5, 0.5)],
	"harvester": [Vector2(1, 1), Vector2(0.5, 0.5)],
	"smelter": [Vector2(2, 2), Vector2(1, 1)],
	"constructor": [Vector2(2, 2), Vector2(1, 1)],
	"lamp": [Vector2(0.3, 0.22), Vector2(0.58, 0.5)],
	"laundry": [Vector2(1.8, 0.4), Vector2(1.0, 0.5)],
	"palm": [Vector2(0.35, 0.35), Vector2(0.5, 0.5)],
	"tree": [Vector2(0.4, 0.4), Vector2(0.5, 0.5)],
	"bush": [Vector2(0.5, 0.5), Vector2(0.5, 0.5)],
	"rock": [Vector2(0.6, 0.5), Vector2(0.55, 0.55)],
	"foundation": [Vector2(1, 1), Vector2(0.5, 0.5)],
	"foundation2": [Vector2(2, 2), Vector2(1, 1)],
	"hub": [Vector2(3, 3), Vector2(1.5, 1.5)],
	"crate": [Vector2(1, 1), Vector2(0.5, 0.5)],
	"woodcutter": [Vector2(1, 1), Vector2(0.5, 0.5)],
	"sawmill": [Vector2(2, 2), Vector2(1, 1)],
	"tidemill": [Vector2(2, 2), Vector2(1, 1)],
	"gearbox": [Vector2(0.6, 0.6), Vector2(0.5, 0.5)],
	"burner": [Vector2(1, 1), Vector2(0.5, 0.5)],
	"assembler": [Vector2(2, 2), Vector2(1, 1)],
	"foundry": [Vector2(2, 2), Vector2(1, 1)],
	"flag": [Vector2(0.3, 0.3), Vector2(0.5, 0.5)],
	"bench": [Vector2(1.0, 0.4), Vector2(0.5, 0.5)],
	"planter": [Vector2(0.7, 0.7), Vector2(0.5, 0.5)],
	"bunting": [Vector2(2.0, 0.3), Vector2(1.0, 0.5)],
	"fountain": [Vector2(1.4, 1.4), Vector2(1.0, 1.0)],
	"splitter": [Vector2(0.7, 0.7), Vector2(0.5, 0.5)],
	"merger": [Vector2(0.7, 0.7), Vector2(0.5, 0.5)],
}
## Drive-shaft sockets (the brass knobs), centre-relative like PORTS, and how
## many shafts each takes. Kept apart from PORTS: they have no conveyor hood.
const SOCKETS := {
	"tidemill": [Vector2(-1.0, 0.0), 4],
	"gearbox": [Vector2(0.0, 0.0), 4],
	"miner": [Vector2(-0.15, 0.5), 2],
	"woodcutter": [Vector2(-0.1, -0.5), 2],
	"smelter": [Vector2(0.0, 1.0), 2],
	"constructor": [Vector2(0.0, 1.0), 2],
	"sawmill": [Vector2(0.0, 1.0), 2],
	"burner": [Vector2(0.25, 0.5), 4],
	"assembler": [Vector2(0.0, 1.0), 2],
	"foundry": [Vector2(0.0, 1.0), 2],
}
## Where a Tide Mill's wheel dips into the sea (centre-relative): at the end
## of a short jetty, since the beaches shelve gently.
const WHEEL := [Vector2(2.4, -0.35), Vector2(2.4, 0.35)]
const WHEEL_WATER := 0.45
## Things you can move but never remove.
const KEEP := ["hub", "crate"]
# Machine ports in the footprint's own frame (centre-relative, before rotation).
# `d` points outward from the machine. Belts leave "out" ports and enter "in" ports.
const PORTS := {
	# each port sits where the building has room for a mouth/hood
	"miner": [{"p": Vector2(0.5, -0.2), "d": Vector2(1, 0), "k": "out"}],
	"smelter": [{"p": Vector2(-1, 0.15), "d": Vector2(-1, 0), "k": "in"}, {"p": Vector2(1, 0.25), "d": Vector2(1, 0), "k": "out"}],
	"constructor": [{"p": Vector2(-1, -0.1), "d": Vector2(-1, 0), "k": "in"}, {"p": Vector2(1, 0.65), "d": Vector2(1, 0), "k": "out"}],
	"hub": [{"p": Vector2(-1.5, -0.5), "d": Vector2(-1, 0), "k": "in"}, {"p": Vector2(0.2, 1.5), "d": Vector2(0, 1), "k": "in"},
		{"p": Vector2(1.5, -0.95), "d": Vector2(1, 0), "k": "in"}, {"p": Vector2(1.5, 0.05), "d": Vector2(1, 0), "k": "in"},
		{"p": Vector2(0.7, -1.5), "d": Vector2(0, -1), "k": "in"}],
	"woodcutter": [{"p": Vector2(0.5, -0.15), "d": Vector2(1, 0), "k": "out"}],
	"sawmill": [{"p": Vector2(-1, 0.0), "d": Vector2(-1, 0), "k": "in"}, {"p": Vector2(1, 0.3), "d": Vector2(1, 0), "k": "out"}],
	"burner": [{"p": Vector2(-0.5, 0.0), "d": Vector2(-1, 0), "k": "in"}],
	# two inputs side by side on the back, one output
	"assembler": [{"p": Vector2(-1, -0.45), "d": Vector2(-1, 0), "k": "in"}, {"p": Vector2(-1, 0.45), "d": Vector2(-1, 0), "k": "in"},
		{"p": Vector2(1, 0.25), "d": Vector2(1, 0), "k": "out"}],
	"foundry": [{"p": Vector2(-1, -0.45), "d": Vector2(-1, 0), "k": "in"}, {"p": Vector2(-1, 0.45), "d": Vector2(-1, 0), "k": "in"},
		{"p": Vector2(1, 0.25), "d": Vector2(1, 0), "k": "out"}],
	# junctions (made by the belt tool): back, front, left, right
	"splitter": [{"p": Vector2(-0.35, 0), "d": Vector2(-1, 0), "k": "in"}, {"p": Vector2(0.35, 0), "d": Vector2(1, 0), "k": "out"},
		{"p": Vector2(0, -0.35), "d": Vector2(0, -1), "k": "out"}, {"p": Vector2(0, 0.35), "d": Vector2(0, 1), "k": "out"}],
	"merger": [{"p": Vector2(0.35, 0), "d": Vector2(1, 0), "k": "out"}, {"p": Vector2(-0.35, 0), "d": Vector2(-1, 0), "k": "in"},
		{"p": Vector2(0, -0.35), "d": Vector2(0, -1), "k": "in"}, {"p": Vector2(0, 0.35), "d": Vector2(0, 1), "k": "in"}],
}
## Trees, bushes and rocks: movable, choppable, and cleared by anything built over them.
const NATURE := ["palm", "tree", "bush", "rock"]
const SNAPS := ["Grid", "Free"]
const STEP := {"Grid": 0.25, "Free": 0.0}
const ROT_STEP := {"Grid": 15.0, "Free": 15.0}
const MAGNET := 0.22      # tiles: how close an edge must be to pull flush
const OK := 0
const TOUCHING := 1       # yellow: physically touching something, still allowed
const BLOCKED := 2        # red: not allowed

var game
var active := false
var key := ""
var editing = null        # placed record being moved, or null
var raw := Vector2.ZERO   # unsnapped centre (follows the finger)
var pos := Vector2.ZERO   # snapped centre
var rot := 0.0            # radians, around +y
var raw_rot := 0.0
var y := 0.0
var valid := false
var state := OK
var raw_at_touch := Vector2.ZERO
var multi := false        # a second finger joined this gesture: ignore it for the ghost
var snap_i := 0
var on_foundation = null
var clears := []          # nature this placement would clear on confirm
var drill_node = null     # the resource node a drill ghost sits on
var block_why := ""       # why it's red (shown in the hint)
var cost := {}            # what building it costs (empty when moving)
var ghost_var := 0        # variant of a new tree/bush/rock (so the ghost matches the result)
var geo_ok := false       # the spot itself is fine (it may still be too dear)
var repeat := false       # keep placing after a build (a PC with Shift held does)
var placed_count := 0     # builds since begin() (tests)

var ghost: Node3D
var ghost_inner: Node3D
var ghost_mat: StandardMaterial3D
var grid: MeshInstance3D
var grid_mat: ShaderMaterial
var outline: MeshInstance3D
var outline_mat: ShaderMaterial

# ui
var bar: Control
var snap_btn: Button
var place_btn: Button
var remove_btn: Button
var handle: Control
var hint: Label
var _rotating := false
var _drag_moved := 0.0

const GRID_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec2 origin = vec2(0.0);
uniform float rot = 0.0;
uniform float step = 0.25;
uniform vec2 centre = vec2(0.0);
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	vec2 d = wpos.xz - origin;
	float c = cos(-rot); float s = sin(-rot);
	vec2 l = vec2(d.x * c - d.y * s, d.x * s + d.y * c);
	vec2 g = abs(fract(l / step + 0.5) - 0.5) * step;
	float w = fwidth(l.x) * 1.2;
	float line = 1.0 - smoothstep(0.0, max(w, 0.012), min(g.x, g.y));
	vec2 gt = abs(fract(l + 0.5) - 0.5);
	float major = 1.0 - smoothstep(0.0, max(w, 0.016), min(gt.x, gt.y));
	float fade = 1.0 - smoothstep(1.2, 3.6, length(wpos.xz - centre));
	ALBEDO = vec3(1.0);
	ALPHA = max(line * 0.28, major * 0.5) * fade;
}
"""

const OUTLINE_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform vec2 half_size = vec2(0.5);
uniform vec4 tint : source_color = vec4(0.4, 1.0, 0.7, 1.0);
void fragment() {
	vec2 p = (UV - 0.5) * 2.0 * (half_size + 0.08);
	vec2 q = abs(p) - half_size + 0.06;
	float dist = length(max(q, 0.0)) + min(max(q.x, q.y), 0.0) - 0.06;
	float edge = 1.0 - smoothstep(0.0, 0.035, abs(dist));
	float fill = (1.0 - smoothstep(-0.02, 0.0, dist)) * 0.18;
	ALBEDO = tint.rgb;
	ALPHA = max(edge * 0.95, fill);
}
"""


func setup(g) -> void:
	game = g
	grid = MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(8, 8)
	grid.mesh = pm
	grid_mat = ShaderMaterial.new()
	var gs := Shader.new()
	gs.code = GRID_SHADER
	grid_mat.shader = gs
	grid.material_override = grid_mat
	grid.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	grid.visible = false
	game.world.add_child(grid)
	outline = MeshInstance3D.new()
	outline.mesh = PlaneMesh.new()
	outline_mat = ShaderMaterial.new()
	var os := Shader.new()
	os.code = OUTLINE_SHADER
	outline_mat.shader = os
	outline.material_override = outline_mat
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outline.visible = false
	game.world.add_child(outline)
	_build_ui()


# ---------------------------------------------------------------------------
func begin(k: String, edit_rec = null) -> void:
	cancel(false)
	if key != k:
		placed_count = 0
	key = k
	editing = edit_rec
	active = true
	ghost = Node3D.new()
	game.world.add_child(ghost)
	ghost_inner = Node3D.new()
	ghost.add_child(ghost_inner)
	if editing == null:
		ghost_var = randi() % 3
	game._build_prop_full(key, ghost_inner, editing.get("var", 0) if editing != null else ghost_var)
	var f: Array = FOOT[key]
	ghost_inner.position = -Vector3(f[1].x, 0, f[1].y)
	ghost_mat = StandardMaterial3D.new()
	ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	ghost_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	ghost_mat.albedo_color = Color(0.7, 1.0, 0.85, 0.55)
	var stack: Array = [ghost_inner]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		stack.append_array(nd.get_children())
		if nd is MeshInstance3D:
			(nd as MeshInstance3D).material_override = ghost_mat
			(nd as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if editing != null:
		raw = editing["pos"]
		raw_rot = editing["rot"]
		editing["pivot"].visible = false
	else:
		var hit: Vector3 = game._screen_to_ground(game.get_viewport().get_visible_rect().size * Vector2(0.5, 0.45))
		raw = Vector2(hit.x, hit.z)
		raw_rot = rot if rot != 0.0 else 0.0
	_node_rings(key == "miner")
	grid.visible = true
	outline.visible = true
	bar.visible = true
	handle.visible = true
	remove_btn.visible = editing != null and not (key in KEEP)
	remove_btn.get_meta("icon").queue_redraw()
	_update()
	if editing == null and not geo_ok and key != "miner" and key != "tidemill":
		raw = find_free_near(raw)
		_update()


## Is this ground point on screen, clear of the top cards and the bottom bar?
func on_screen(p: Vector2) -> bool:
	var p3 := Vector3(p.x, game.gy(p.x, p.y), p.y)
	if game.cam.is_position_behind(p3):
		return false
	var sp: Vector2 = game.cam.unproject_position(p3)
	var vs: Vector2 = game.get_viewport().get_visible_rect().size
	return sp.x > 24.0 and sp.x < vs.x - 24.0 and sp.y > game.top_panels_bottom() + 10.0 and sp.y < vs.y - game.bar_top - 70.0


## The nearest spot to `p` (on screen) where the ghost fits; `p` if none does.
func find_free_near(p: Vector2) -> Vector2:
	var keep_raw := raw
	var b: Basis = game.cam.global_transform.basis
	var right := Vector2(b.x.x, b.x.z).normalized()
	var fwd := Vector2(-b.z.x, -b.z.z).normalized()
	var f: Array = FOOT[key]
	var stepd := maxf(f[0].x, f[0].y) + 0.4
	for ring in range(0, 4):
		var n := 1 if ring == 0 else 8
		for i in range(n):
			var a := TAU * i / n
			var c: Vector2 = p + (right * cos(a) + fwd * sin(a)) * stepd * ring
			raw = c
			_update()
			if geo_ok and on_screen(pos):
				return c
	raw = keep_raw
	return p


## After a build, the next ghost goes beside it (screen right, left, behind, in
## front), or for a drill onto the next free node that's on screen.
func _beside(p: Vector2, r: float) -> Vector2:
	if key == "miner":
		var best = null
		for nd in game.nodes:
			if game._node_drilled(nd) or not on_screen(nd["pos"]):
				continue
			if best == null or p.distance_to(nd["pos"]) < p.distance_to(best["pos"]):
				best = nd
		return best["pos"] if best != null else p
	var b: Basis = game.cam.global_transform.basis
	var right := Vector2(b.x.x, b.x.z).normalized()
	var fwd := Vector2(-b.z.x, -b.z.z).normalized()
	var f: Array = FOOT[key]
	var d := maxf(f[0].x, f[0].y) + 0.3
	raw_rot = r
	for dir in [right, -right, fwd, -fwd]:
		raw = p + dir * d
		_update()
		if geo_ok and on_screen(pos):
			return raw
	return find_free_near(p)


var _rings := []


## While placing a drill, ring every node that's still free (coloured by what it gives).
func _node_rings(on: bool) -> void:
	for m in _rings:
		m.queue_free()
	_rings.clear()
	if not on:
		return
	var cols := {"ironsand": Color("#b9b4e8"), "copper": Color("#f0a070"), "clay": Color("#e0a07a"), "stone": Color("#e8e4dc")}
	for nd in game.nodes:
		if game._node_drilled(nd):
			continue
		var m := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.62
		tm.outer_radius = 0.72
		tm.rings = 24
		tm.ring_segments = 6
		m.mesh = tm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = cols.get(nd["type"], Color.WHITE)
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var p: Vector2 = nd["pos"]
		m.position = Vector3(p.x, game.gy(p.x, p.y) + 0.08, p.y)
		game.world.add_child(m)
		_rings.append(m)


func cancel(notify: bool = true) -> void:
	_node_rings(false)
	if ghost:
		ghost.queue_free()
		ghost = null
	if editing != null and is_instance_valid(editing["pivot"]):
		editing["pivot"].visible = true
	editing = null
	active = false
	if game and game.has_method("set_ground_grid"):
		game.set_ground_grid(false, 0.25, Vector2.ZERO)
	if grid:
		grid.visible = false
		outline.visible = false
		bar.visible = false
		handle.visible = false
	if game and notify:
		game._placing_changed(false)


func confirm() -> void:
	if not valid:
		game._toast("Can't build here")
		return
	var k := key
	var p := pos
	var r := rot
	var yy := y
	var old = editing
	var clear_now := clears.duplicate()
	if old != null:
		# move in place: same object, so belts attached to it can follow
		editing = null
		cancel()
		game._clear_many(clear_now)
		game.remember({"t": "move", "id": old["id"], "pos": old["pos"], "rot": old["rot"], "y": old["y"], "what": "moving the " + game.NAMES.get(old["key"], "thing")})
		game._move_placed(old, p, r, yy)
		if game.sound:
			game.sound.play("place", -6.0)
		game._changed()
		return
	var price := cost.duplicate()
	if not game.factory.pay(price):
		game._toast(game.short_text(game.factory.missing(price)))
		return
	# the check builds it and ends placing; on a PC, Shift keeps going
	var again: bool = (repeat or (game.desktop and Input.is_key_pressed(KEY_SHIFT))) and k != "tidemill"
	cancel(not again)
	game._clear_many(clear_now)
	var extra := {"var": ghost_var} if k in NATURE else {}
	var built: Dictionary = game._build_placed(k, p, r, yy, true, extra)
	built["paid"] = price
	game.remember({"t": "build", "id": built["id"], "what": game.NAMES.get(k, k)})
	if game.sound:
		game.sound.play("place", -3.0)
	game._changed()
	if again:
		# keep going: a fresh ghost of the same thing, beside the one just built
		begin(k)
		placed_count += 1
		raw = _beside(p, r)
		_update()


func remove_selected() -> void:
	if editing == null:
		return
	var old = editing
	editing = null
	cancel()
	if old["key"] in NATURE:
		game._chop(old)   # chopped: it gives wood, fiber or stone
	else:
		game._remove_placed(old, true)
	game._changed()


# ---------------------------------------------------------------------------
func _snap_name() -> String:
	return SNAPS[snap_i]


func rotate_step(sign: float) -> void:
	var st: float = deg_to_rad(ROT_STEP[_snap_name()])
	if on_foundation != null:
		st = PI / 2.0
	raw_rot = snappedf(rot + st * sign, st)
	_update()


func cycle_snap() -> void:
	snap_i = (snap_i + 1) % SNAPS.size()
	snap_btn.text = _snap_name()
	_update()


## Recompute the snapped transform, height and validity, then move visuals.
func _update() -> void:
	if not active:
		return
	var f: Array = FOOT[key]
	var size: Vector2 = f[0]
	var snap := _snap_name()
	var step: float = STEP[snap]
	var is_found := key.begins_with("foundation")
	rot = raw_rot
	pos = raw
	on_foundation = null
	var frame_origin := Vector2.ZERO
	var frame_rot := 0.0
	if not is_found:
		for o in game.obstacles:
			if o["kind"] == "foundation" and _point_in(raw, o):
				on_foundation = o
				break
	if on_foundation != null:
		frame_rot = on_foundation["rot"]
		var half: Vector2 = on_foundation["half"]
		frame_origin = on_foundation["pos"] - _rot2(half, frame_rot)
		var rel := wrapf(raw_rot - frame_rot, -PI, PI)
		rot = frame_rot + snappedf(rel, PI / 2.0)
		if step == 0.0:
			step = 0.25
	elif snap != "Free":
		rot = snappedf(raw_rot, deg_to_rad(ROT_STEP[snap]))
	if step > 0.0:
		pos = _grid_snap(raw, size, rot, frame_origin, frame_rot, step)
	# Magnet: pull flush against / line up with nearby things (both modes).
	var mag := _magnet(pos, size * 0.5, rot)
	pos = mag[0]
	rot = mag[1]
	# drills click onto the nearest resource node
	drill_node = null
	if key == "miner":
		var best := 1.4
		for nd in game.nodes:
			var d: float = (nd["pos"] as Vector2).distance_to(raw)
			if d < best:
				best = d
				drill_node = nd
		if drill_node != null:
			pos = drill_node["pos"]
	# New foundations click edge-to-edge onto nearby foundations.
	if is_found:
		var best := 1e9
		for o in game.obstacles:
			if o["kind"] != "foundation":
				continue
			if editing != null and o.get("rec") == editing:
				continue
			var oh: Vector2 = o["half"]
			for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				var off := Vector2(d.x * (oh.x + size.x * 0.5), d.y * (oh.y + size.y * 0.5))
				var slot: Vector2 = o["pos"] + _rot2(off, o["rot"])
				var dd := slot.distance_to(raw)
				if dd < 0.55 * maxf(size.x, size.y) and dd < best:
					best = dd
					pos = slot
					rot = o["rot"]
	if on_foundation != null:
		y = on_foundation["top"]
	elif key == "harvester":
		y = game.water_y() - 0.02
	else:
		y = game.gy(pos.x, pos.y)
	block_why = ""
	state = _check(pos, size, rot, is_found)
	geo_ok = state != BLOCKED
	cost = {}
	if editing == null and state != BLOCKED:
		cost = game.factory.cost_of(key, ghost_var)
		var miss: Dictionary = game.factory.missing(cost)
		if not miss.is_empty():
			state = BLOCKED
			block_why = game.short_text(miss)
	valid = state != BLOCKED
	var tints := [Color(0.7, 1.0, 0.85), Color(1.0, 0.9, 0.45), Color(1.0, 0.5, 0.45)]
	var edges := [Color(0.45, 1.0, 0.75), Color(1.0, 0.85, 0.3), Color(1.0, 0.45, 0.4)]
	var tint: Color = tints[state]
	ghost.position = Vector3(pos.x, y + 0.02, pos.y)
	ghost.rotation = Vector3(0, -rot, 0)
	ghost_mat.albedo_color = Color(tint.r, tint.g, tint.b, 0.55)
	outline.position = Vector3(pos.x, y + 0.03, pos.y)
	outline.rotation = Vector3(0, -rot, 0)
	(outline.mesh as PlaneMesh).size = size + Vector2(0.16, 0.16)
	outline_mat.set_shader_parameter("half_size", size * 0.5)
	outline_mat.set_shader_parameter("tint", edges[state])
	# grid: painted onto the terrain (visible on every height); a flat
	# overlay is only used on top of a foundation
	var show_grid := snap != "Free" or on_foundation != null
	var gstep := step if step > 0.0 else 0.25
	game.set_ground_grid(show_grid and on_foundation == null, gstep, pos)
	grid.visible = show_grid and on_foundation != null
	grid.position = Vector3(pos.x, y + 0.012, pos.y)
	grid_mat.set_shader_parameter("origin", frame_origin)
	grid_mat.set_shader_parameter("rot", frame_rot)
	grid_mat.set_shader_parameter("step", gstep)
	grid_mat.set_shader_parameter("centre", pos)
	place_btn.get_meta("icon").queue_redraw()
	var msg := "On a foundation" if on_foundation != null else "Drag to slide, tap to jump"
	if editing != null and key in NATURE:
		msg = "Drag to move it, or chop it (%s)" % game._yield_text(game._nature_yield(editing))
	if state == TOUCHING:
		msg = "Touching something - you can still place it"
		if not clears.is_empty():
			msg = "Clears %s" % game._clear_summary(clears)
	elif state == BLOCKED:
		msg = block_why if block_why != "" else "Can't build here"
	elif not cost.is_empty():
		msg = "Costs " + game.factory.cost_text(cost)
	if key == "miner" and drill_node != null and state != BLOCKED:
		var nm: String = IL.NODE_NAMES[drill_node["type"]]
		msg = "On %s%s" % [nm.to_lower(), (". Costs " + game.factory.cost_text(cost)) if not cost.is_empty() else ""]
	if state != BLOCKED and not cost.is_empty():
		# building it would leave the current shipment short
		var eats: Array = game.shipment_eats(cost)
		if not eats.is_empty():
			msg += ". %s needs that %s too" % [game.goal_name(), " and ".join(eats.map(func(it): return game.ITEMS[it][0].to_lower()))]
	hint.text = game.say(msg)


## Pull the footprint flush against, or into line with, nearby objects.
func _magnet(p: Vector2, gh: Vector2, r: float) -> Array:
	var best_x := MAGNET
	var best_y := MAGNET
	var out := p
	var out_rot := r
	for o in game.obstacles:
		if editing != null and o.get("rec") == editing:
			continue
		if o["kind"] == "belt" or o["kind"] == "shaft" or o["kind"] == "nature" or o.has("node"):
			continue   # belts re-route, trees and nodes are scattered: never a magnet
		if (o["pos"] as Vector2).distance_to(p) > (o["half"] as Vector2).length() + gh.length() + 0.6:
			continue
		var orot: float = o["rot"]
		var rel := wrapf(r - orot, -PI, PI)
		var off90 := absf(fposmod(rel + PI / 4.0, PI / 2.0) - PI / 4.0)
		var quarter := off90 < 0.03
		var near_rot := off90 < deg_to_rad(10.0)
		if not near_rot:
			continue
		var op: Vector2 = o["pos"]
		var oh: Vector2 = o["half"]
		if op.distance_to(p) > oh.length() + gh.length() + 0.6:
			continue
		var l := _rot2(p - op, -orot)
		var odd := absf(fposmod(rel + PI / 4.0, PI) - PI / 2.0) < PI / 4.0
		var g2 := Vector2(gh.y, gh.x) if odd else gh
		var nl := l
		var moved := false
		if absf(l.y) < oh.y + g2.y + 0.3:
			for cx in [oh.x + g2.x, -(oh.x + g2.x), 0.0, oh.x - g2.x, -(oh.x - g2.x)]:
				if absf(l.x - cx) < best_x:
					best_x = absf(l.x - cx)
					nl.x = cx
					moved = true
		if absf(l.x) < oh.x + g2.x + 0.3:
			for cy in [oh.y + g2.y, -(oh.y + g2.y), 0.0, oh.y - g2.y, -(oh.y - g2.y)]:
				if absf(l.y - cy) < best_y:
					best_y = absf(l.y - cy)
					nl.y = cy
					moved = true
		if moved:
			out = op + _rot2(nl, orot)
			if not quarter:
				out_rot = orot + snappedf(rel, PI / 2.0)
	return [out, out_rot]


static func _rot2(v: Vector2, a: float) -> Vector2:
	return Vector2(v.x * cos(a) - v.y * sin(a), v.x * sin(a) + v.y * cos(a))


func _grid_snap(p: Vector2, size: Vector2, r: float, origin: Vector2, frame_rot: float, step: float) -> Vector2:
	# work in the frame's local space; align the footprint's corner to grid lines
	var local := _rot2(p - origin, -frame_rot)
	var rel := wrapf(r - frame_rot, -PI, PI)
	var quarter := absf(fmod(absf(rel) + 0.001, PI) - PI / 2.0) < 0.1
	var s := Vector2(size.y, size.x) if quarter else size
	var aligned := absf(fmod(absf(rel) + 0.001, PI / 2.0)) < 0.02
	if not aligned:
		local = (local / step).round() * step
	else:
		local = ((local - s * 0.5) / step).round() * step + s * 0.5
	return origin + _rot2(local, frame_rot)


func _point_in(p: Vector2, o: Dictionary) -> bool:
	var l := _rot2(p - o["pos"], -o["rot"])
	var h: Vector2 = o["half"]
	return absf(l.x) <= h.x and absf(l.y) <= h.y


## Separating-axis test for two rotated rectangles.
static func obb_overlap(p1: Vector2, h1: Vector2, r1: float, p2: Vector2, h2: Vector2, r2: float) -> bool:
	var axes := [Vector2(cos(r1), sin(r1)), Vector2(-sin(r1), cos(r1)), Vector2(cos(r2), sin(r2)), Vector2(-sin(r2), cos(r2))]
	var d := p2 - p1
	for ax in axes:
		var a := ax as Vector2
		var ra := absf(h1.x * Vector2(cos(r1), sin(r1)).dot(a)) + absf(h1.y * Vector2(-sin(r1), cos(r1)).dot(a))
		var rb := absf(h2.x * Vector2(cos(r2), sin(r2)).dot(a)) + absf(h2.y * Vector2(-sin(r2), cos(r2)).dot(a))
		if absf(d.dot(a)) > ra + rb - 0.02:
			return false
	return true


func _check(p: Vector2, size: Vector2, r: float, is_found: bool) -> int:
	var half := size * 0.5
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(-1, 1), Vector2(1, 1), Vector2.ZERO]
	for c in corners:
		var q: Vector2 = p + _rot2(c * half * 0.9, r)
		if q.x < 0.5 or q.y < 0.5 or q.x > game.N - 0.5 or q.y > game.N - 0.5:
			return BLOCKED
		var e: float = game.sample.call(q.x, q.y)
		# judged against the tide's extremes, so nothing ever floods or runs aground later
		if key == "harvester":
			if e > IL.LOW_WATER - 0.005:
				return BLOCKED
		elif e < IL.HIGH_WATER + 0.005 and on_foundation == null:
			return BLOCKED
	if key == "tidemill":
		for w in WHEEL:
			var q: Vector2 = p + _rot2(w, r)
			if game.sample.call(q.x, q.y) > WHEEL_WATER:
				block_why = "Put it on the shore with its wheel in the sea"
				return BLOCKED
	if key == "miner" and not game.factory.free_build:
		if drill_node == null:
			block_why = "Drills go on ore, clay or stone nodes"
			return BLOCKED
		for e in game.placed:
			if e["key"] == "miner" and e != editing and (e["pos"] as Vector2).distance_to(drill_node["pos"]) < 0.3:
				block_why = "This node already has a drill"
				return BLOCKED
	var st := OK
	clears = []
	var reach := half.length()
	var self_nat := key in NATURE
	for o in game.obstacles:
		if (o["pos"] as Vector2).distance_to(p) > reach + (o["half"] as Vector2).length():
			continue
		if editing != null and o.get("rec") == editing:
			continue
		if o.has("node"):
			if key == "miner" and o["node"] == drill_node:
				continue   # the drill stands on it
			if obb_overlap(p, half, r, o["pos"], o["half"], o["rot"]):
				block_why = "That's a resource node - only drills go on it"
				return BLOCKED
			continue
		if o["kind"] == "nature":
			if not obb_overlap(p, half, r, o["pos"], o["half"], o["rot"]):
				continue
			# buildings, foundations and belts clear nature; a tree beside a tree just touches
			st = maxi(st, TOUCHING)
			if not self_nat:
				clears.append(o["rec"])
			continue
		if editing != null and o.has("belt"):
			var bl: Dictionary = o["belt"]
			var mine: bool = (bl["la"] != null and bl["la"]["id"] == editing["id"]) or (bl["lb"] != null and bl["lb"]["id"] == editing["id"])
			if mine:
				continue
		if editing != null and o.has("shaft") and (o["shaft"]["a"] == editing["id"] or o["shaft"]["b"] == editing["id"]):
			continue
		if o["kind"] == "foundation" and not is_found:
			continue
		if not obb_overlap(p, half, r, o["pos"], o["half"], o["rot"]):
			continue
		# Touching is fine (yellow). Only two solid things sitting inside each
		# other is a hard "no"; conveyors never block.
		if o["kind"] == "belt" or o["kind"] == "shaft" or is_found != (o["kind"] == "foundation"):
			st = maxi(st, TOUCHING)
			continue
		var deep := _point_in(p, o) or _point_in(o["pos"], {"pos": p, "half": half, "rot": r})
		st = maxi(st, BLOCKED if deep else TOUCHING)
	return st


# ---------------------------------------------------------------------------
# Input (routed here by the game while active)
# ---------------------------------------------------------------------------
func touch_down(screen: Vector2) -> void:
	_drag_moved = 0.0
	_rotating = false
	multi = false
	raw_at_touch = raw


## A second finger landed: this gesture is for the camera, so put the ghost back.
func second_finger() -> void:
	if not multi:
		multi = true
		raw = raw_at_touch
		_update()


func touch_drag(screen: Vector2, rel: Vector2) -> void:
	if multi:
		return
	_drag_moved += rel.length()
	if _drag_moved < 6.0:
		return
	var d: Vector3 = -game._pan_by(rel)
	raw += Vector2(d.x, d.z)
	_update()


func touch_up(screen: Vector2) -> void:
	if multi:
		return
	if _drag_moved < 8.0:
		var hit: Vector3 = game._screen_to_ground(screen)
		raw = Vector2(hit.x, hit.z)
		_update()
		if game.desktop and editing == null:
			confirm()   # on a PC the ghost follows the mouse, so a click builds it


func _process(_dt: float) -> void:
	if not active or ghost == null or _rotating:
		return
	# keep the rotate handle beside the ghost on screen
	var f: Array = FOOT[key]
	var r := maxf(f[0].x, f[0].y) * 0.5 + 0.45
	var side: Vector3 = game.cam.global_transform.basis.x.normalized()
	var p3 := Vector3(pos.x, y + 0.1, pos.y) + side * r
	if not game.cam.is_position_behind(p3):
		var sp: Vector2 = game.cam.unproject_position(p3)
		handle.position = sp - handle.size * 0.5


var _finger := Vector2.ZERO


func _handle_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		_rotating = ev.pressed
		_finger = handle.global_position + ev.position
		if not ev.pressed:
			_update()
	elif ev is InputEventScreenDrag and _rotating:
		var centre: Vector2 = game.cam.unproject_position(Vector3(pos.x, y, pos.y))
		var now: Vector2 = handle.global_position + ev.position
		var da := (_finger - centre).angle_to(now - centre)
		_finger = now
		raw_rot += da
		_update()
		handle.global_position = now - handle.size * 0.5
	handle.accept_event()


# ---------------------------------------------------------------------------
func _build_ui() -> void:
	var bp: Array = game._bar_panel()
	bar = bp[0]
	var row: HBoxContainer = bp[1]
	row.add_theme_constant_override("separation", 4)
	row.add_child(game._round_button(40, _ic_rot.bind(-1.0), rotate_step.bind(-1.0)))
	row.add_child(game._round_button(40, _ic_rot.bind(1.0), rotate_step.bind(1.0)))
	snap_btn = Button.new()
	snap_btn.text = "Grid"
	snap_btn.focus_mode = Control.FOCUS_NONE
	snap_btn.custom_minimum_size = Vector2(72, 40)
	game._btn_text(snap_btn)
	snap_btn.button_down.connect(game._tick)
	for st in ["normal", "hover", "pressed"]:
		snap_btn.add_theme_stylebox_override(st, game._soft(Color(1, 1, 1, 0.85), 22))
	snap_btn.pressed.connect(cycle_snap)
	row.add_child(snap_btn)
	remove_btn = game._round_button(40, _ic_remove, remove_selected)
	row.add_child(remove_btn)
	row.add_child(game._round_button(40, _ic_x, func(): cancel()))
	place_btn = game._round_button(48, _ic_check, confirm)
	row.add_child(place_btn)
	hint = game._t("hint")
	hint.anchor_left = 0.0
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -(game.BAR_TOP + 26)
	hint.offset_bottom = -(game.BAR_TOP + 6)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.9))
	hint.add_theme_constant_override("outline_size", 6)
	bar.visibility_changed.connect(func(): hint.visible = bar.visible)
	hint.visible = false
	game.ui.add_child(hint)
	handle = game._round_button(40, _ic_handle, func(): pass)
	handle.mouse_filter = Control.MOUSE_FILTER_STOP
	handle.gui_input.connect(_handle_input)
	handle.visible = false
	game.ui.add_child(handle)


const INK := Color("#3d6a6a")


func _ic_rot(ci: Control, c: Vector2, r: float, dir: float) -> void:
	var a0 := -PI * 0.75 if dir > 0 else -PI * 0.25
	var a1 := a0 + PI * 1.4 * dir
	ci.draw_arc(c, r * 0.75, minf(a0, a1), maxf(a0, a1), 18, INK, r * 0.22, true)
	var tip := c + Vector2(cos(a1), sin(a1)) * r * 0.75
	var tang := Vector2(-sin(a1), cos(a1)) * dir
	var nrm := Vector2(cos(a1), sin(a1))
	ci.draw_colored_polygon(PackedVector2Array([tip + tang * r * 0.42, tip + nrm * r * 0.32, tip - nrm * r * 0.32]), INK)


func _ic_check(ci: Control, c: Vector2, r: float) -> void:
	var cols := [Color("#3aa58f"), Color("#e0a92e"), Color("#b8c0c0")]
	var col: Color = cols[state]
	ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.7, 0), c + Vector2(-r * 0.15, r * 0.55), c + Vector2(r * 0.8, -r * 0.55)]), col, r * 0.3, true)


func _ic_x(ci: Control, c: Vector2, r: float) -> void:
	var col := Color("#c0605a")
	ci.draw_line(c + Vector2(-r, -r) * 0.55, c + Vector2(r, r) * 0.55, col, r * 0.26, true)
	ci.draw_line(c + Vector2(r, -r) * 0.55, c + Vector2(-r, r) * 0.55, col, r * 0.26, true)


func _ic_remove(ci: Control, c: Vector2, r: float) -> void:
	if editing != null and editing["key"] in NATURE:
		_ic_axe(ci, c, r)
	else:
		_ic_trash(ci, c, r)


func _ic_axe(ci: Control, c: Vector2, r: float) -> void:
	# a little wood axe: handle and a curved head
	var handle := Color("#9a6a40")
	var head := Color("#6f7d86")
	ci.draw_line(c + Vector2(-r * 0.55, r * 0.75), c + Vector2(r * 0.35, -r * 0.6), handle, r * 0.22, true)
	var hc := c + Vector2(r * 0.25, -r * 0.45)
	var pts := PackedVector2Array([hc + Vector2(-r * 0.15, -r * 0.35), hc + Vector2(r * 0.55, -r * 0.45),
		hc + Vector2(r * 0.7, r * 0.05), hc + Vector2(r * 0.55, r * 0.5), hc + Vector2(-r * 0.05, r * 0.25)])
	ci.draw_colored_polygon(pts, head)
	ci.draw_line(hc + Vector2(r * 0.62, -r * 0.38), hc + Vector2(r * 0.62, r * 0.42), Color("#c8d2d8"), r * 0.1, true)


func _ic_trash(ci: Control, c: Vector2, r: float) -> void:
	var col := Color("#c0605a")
	ci.draw_rect(Rect2(c + Vector2(-r * 0.5, -r * 0.35), Vector2(r, r * 1.15)), col)
	ci.draw_rect(Rect2(c + Vector2(-r * 0.7, -r * 0.6), Vector2(r * 1.4, r * 0.18)), col)
	ci.draw_rect(Rect2(c + Vector2(-r * 0.2, -r * 0.8), Vector2(r * 0.4, r * 0.2)), col)


func _ic_handle(ci: Control, c: Vector2, r: float) -> void:
	ci.draw_arc(c, r * 0.7, -PI * 0.9, PI * 0.4, 18, INK, r * 0.2, true)
	ci.draw_arc(c, r * 0.7, PI * 0.6, PI * 1.05, 8, INK, r * 0.2, true)
	var a := PI * 0.4
	var tip := c + Vector2(cos(a), sin(a)) * r * 0.7
	ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-sin(a), cos(a)) * r * 0.4, tip + Vector2(cos(a), sin(a)) * r * 0.3, tip - Vector2(cos(a), sin(a)) * r * 0.3]), INK)
