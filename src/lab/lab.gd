extends Node
## Tidewater Style Lab (v0.2): one living diorama you can flip between camera
## angles, times of day and weather, wrapped in the portrait brass/pixel UI.

const Paint = preload("res://src/lab/paint.gd")
const Ground = preload("res://src/lab/ground.gd")
const UISkin = preload("res://src/lab/skin.gd")
const Art = preload("res://src/art.gd")

const N := 24
const PAD := Rect2i(4, 4, 13, 10)   # flattened factory area (x 4..16, y 4..13)
const TIMES := [["DAY", 0.5], ["SUNSET", 0.78], ["NIGHT", 0.0], ["DAWN", 0.24], ["CYCLE", -1.0]]
const WEATHERS := ["CLEAR", "RAIN", "FOG", "STORM"]

var projs: Array
var proj_i := 0
var P: Paint.Proj
var cache := {}          # proj id -> {key: sprite record, "belts": Array}
var elev := PackedFloat32Array()
var heights: Image

# scene
var svc: SubViewportContainer
var sv: SubViewport
var world: Node2D
var ground
var belts_node: Node2D
var objects: Node2D
var life: Node2D
var shade: CanvasModulate
var glow: Node2D
var wx: Node2D
var fog: Node2D
var cam: Camera2D
var item_icons: Dictionary
var glow_tex: Texture2D

# content
var things := []   # {key, at: Vector2 (footprint anchor), node: Sprite2D, fps, phase, bob}
var chains := []   # {cells, dirs_in, dirs_out, pts, items: Array[float], item}
var drone: Sprite2D
var critters := []
var gulls := []
var fish := []

# state
var t := 0.0
var tod := 0.5
var time_i := 0
var weather_i := 0
var px_scale := 3
var night := 0.0
var rain := 0.0
var fogk := 0.0
var water := 0.46
var _args := {}

# input
var touches := {}
var pinch0 := 0.0
var pinch_px0 := 2

# ui
var ui: Control
var lab_buttons := {}
var tide_dial: Control
var drawer_cards: HBoxContainer
var tab_buttons := []
var toast: Label
var toast_t := 0.0
var drawer_tab := 1


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	get_tree().set_quit_on_go_back(true)
	projs = Paint.projections()
	if _args.has("view"):
		for i in range(projs.size()):
			if projs[i].id == _args["view"]:
				proj_i = i
	P = projs[proj_i]
	item_icons = Art.item_icons()
	glow_tex = Paint.glow_texture()
	_make_map()
	_build_scene()
	_build_ui()
	_layout()
	get_viewport().size_changed.connect(_layout)
	_place_content()
	_apply_projection()
	if _args.has("time"):
		time_i = int(_args["time"])
	if _args.has("weather"):
		weather_i = int(_args["weather"])
	if _args.has("px"):
		px_scale = int(_args["px"])
		_layout()
	_refresh_lab_buttons()
	if _args.has("shot"):
		_shot(float(_args.get("after", "2")), _args["shot"])


# ======================================================================
# Map
# ======================================================================
func _make_map() -> void:
	elev.resize(N * N)
	var noise := FastNoiseLite.new()
	noise.seed = 5
	noise.frequency = 0.17
	for y in range(N):
		for x in range(N):
			var d := Vector2((x + 0.5 - 11.0), (y + 0.5 - 10.0) / 0.92).length()
			var e := 0.80 - d * 0.042 + noise.get_noise_2d(x, y) * 0.05
			var dl := Vector2(x + 0.5 - 18.5, y + 0.5 - 16.0).length()
			if dl < 5.0:
				e = lerpf(e, 0.43 + dl * 0.008, clampf(1.4 - dl / 4.0, 0.0, 1.0))
			if PAD.has_point(Vector2i(x, y)):
				e = maxf(e, 0.68)
			elev[y * N + x] = clampf(e, 0.0, 1.0)
	heights = Image.create(N, N, false, Image.FORMAT_L8)
	for y in range(N):
		for x in range(N):
			var e := elev[y * N + x]
			heights.set_pixel(x, y, Color(e, e, e))


func e_at(g: Vector2) -> float:
	var q := g - Vector2(0.5, 0.5)
	var x0 := clampi(int(floor(q.x)), 0, N - 1)
	var y0 := clampi(int(floor(q.y)), 0, N - 1)
	var x1 := mini(x0 + 1, N - 1)
	var y1 := mini(y0 + 1, N - 1)
	var f := q - Vector2(floor(q.x), floor(q.y))
	var a := lerpf(elev[y0 * N + x0], elev[y0 * N + x1], f.x)
	var b := lerpf(elev[y1 * N + x0], elev[y1 * N + x1], f.x)
	return lerpf(a, b, f.y)


func h_at(g: Vector2) -> float:
	var e := e_at(g)
	return 0.0 if e < 0.5 else (3.0 if e < 0.565 else 6.0)


# ======================================================================
# Scene
# ======================================================================
func _build_scene() -> void:
	svc = SubViewportContainer.new()
	svc.stretch = false
	svc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	svc.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	add_child(svc)
	sv = SubViewport.new()
	sv.snap_2d_transforms_to_pixel = true
	sv.snap_2d_vertices_to_pixel = true
	sv.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	svc.add_child(sv)
	world = Node2D.new()
	sv.add_child(world)
	ground = Ground.new()
	world.add_child(ground)
	ground.setup(projs[proj_i], heights)
	belts_node = Node2D.new()
	belts_node.draw.connect(_draw_belts)
	world.add_child(belts_node)
	objects = Node2D.new()
	objects.y_sort_enabled = true
	world.add_child(objects)
	life = Node2D.new()
	life.draw.connect(_draw_life)
	world.add_child(life)
	shade = CanvasModulate.new()
	world.add_child(shade)
	cam = Camera2D.new()
	world.add_child(cam)
	cam.make_current()
	# lights (not darkened by night) and weather sit on layers that follow the camera
	var gl := CanvasLayer.new()
	gl.follow_viewport_enabled = true
	gl.layer = 1
	sv.add_child(gl)
	glow = Node2D.new()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow.material = add
	glow.draw.connect(_draw_glow)
	gl.add_child(glow)
	var wl := CanvasLayer.new()
	wl.follow_viewport_enabled = true
	wl.layer = 2
	sv.add_child(wl)
	fog = Node2D.new()
	var fm := ShaderMaterial.new()
	var fs := Shader.new()
	fs.code = """
shader_type canvas_item;
uniform float amount = 0.0;
varying vec2 wpos;
void vertex() { wpos = VERTEX; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i), hash(i+vec2(1,0)), f.x), mix(hash(i+vec2(0,1)), hash(i+vec2(1,1)), f.x), f.y); }
void fragment() {
	vec2 p = floor(wpos);
	float n = vn(p * 0.012 + vec2(TIME * 0.03, 0.0)) * 0.6 + vn(p * 0.03 - vec2(TIME * 0.05, TIME * 0.01)) * 0.4;
	float a = amount * smoothstep(0.25, 0.85, n);
	float d = fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
	a = floor(a * 5.0 + d * 0.9) / 5.0;
	COLOR = vec4(0.92, 0.95, 1.0, a * 0.85);
}
"""
	fm.shader = fs
	fog.material = fm
	fog.draw.connect(func(): fog.draw_rect(_view_rect().grow(40), Color.WHITE))
	wl.add_child(fog)
	wx = Node2D.new()
	wx.draw.connect(_draw_weather)
	wl.add_child(wx)


func _layout() -> void:
	var phys := Vector2(DisplayServer.window_get_size())
	var ui_scale: float = get_viewport().get_final_transform().get_scale().x
	if ui_scale <= 0.0:
		ui_scale = 1.0
	var sz := Vector2i(ceili(phys.x / px_scale), ceili(phys.y / px_scale))
	sv.size = sz
	svc.size = Vector2(sz)
	svc.scale = Vector2.ONE * (float(px_scale) / ui_scale)
	svc.position = Vector2.ZERO


func _view_rect() -> Rect2:
	var inv := sv.get_canvas_transform().affine_inverse()
	var a: Vector2 = inv * Vector2.ZERO
	var b: Vector2 = inv * Vector2(sv.size)
	return Rect2(a, b - a)


# ======================================================================
# Content
# ======================================================================
func _add(key: String, at: Vector2, fps: float = 0.0, z: float = -1.0) -> Dictionary:
	var s := Sprite2D.new()
	s.centered = false
	objects.add_child(s)
	var th := {"key": key, "at": at, "node": s, "fps": fps, "phase": randf() * 10.0, "z": z, "bob": 0.0}
	things.append(th)
	return th


func _place_content() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	# factory
	_add("hub", Vector2(12, 5), 1.0)
	_add("smelter", Vector2(8, 8), 6.0)
	_add("constructor", Vector2(8, 11), 5.0)
	_add("miner", Vector2(5, 8), 6.0)
	_add("miner", Vector2(5, 11), 6.0)
	_add("crystal_iron", Vector2(6, 5))
	_add("crystal_copper", Vector2(5, 13))
	_add("lamp", Vector2(11, 10))
	_add("lamp", Vector2(7, 6))
	_add("lamp", Vector2(15, 9))
	_add("laundry", Vector2(9, 5), 1.5)
	# water features
	_add("pier", Vector2(13.0, 17.3))
	var boat := _add("boat", Vector2(17.6, 16.6))
	boat["bob"] = 1.0
	var hv := _add("harvester", Vector2(19, 14), 4.0, 0.0)
	hv["bob"] = 0.6
	# nature: palms on the beach ring, bushes and rocks in the meadow
	var palms := 0
	var bushes := 0
	var rocks := 0
	var taken := {}
	for y in range(N):
		for x in range(N):
			var c := Vector2i(x, y)
			if PAD.grow(1).has_point(c):
				continue
			var e := elev[y * N + x]
			var r := rng.randf()
			if e > 0.505 and e < 0.585 and r < 0.4 and palms < 14:
				_add("palm%d" % (palms % 3), Vector2(x, y), 2.5)
				palms += 1
				taken[c] = true
			elif e > 0.6 and r < 0.3 and bushes < 10:
				_add("bush%d" % (bushes % 3), Vector2(x, y))
				bushes += 1
			elif e > 0.6 and r < 0.38 and rocks < 5:
				_add("rock%d" % (rocks % 3), Vector2(x, y))
				rocks += 1
	_add("rock1", Vector2(16.5, 3.5))
	_add("bush2", Vector2(15.5, 12.5))
	_add("bush0", Vector2(4.2, 4.2))
	drone = Sprite2D.new()
	drone.centered = false
	objects.add_child(drone)
	# belts (cells, exit direction) + what they carry
	_chain([Vector2i(6, 8), Vector2i(7, 8)], 0, "ironsand")
	_chain([Vector2i(10, 8), Vector2i(11, 8), Vector2i(12, 8)], 3, "iron_ingot")
	_chain([Vector2i(10, 11), Vector2i(11, 11), Vector2i(12, 11), Vector2i(12, 10), Vector2i(12, 9)], 3, "iron_plate")
	_chain([Vector2i(6, 11), Vector2i(7, 11)], 0, "copper_ore")
	# critters
	for i in range(4):
		critters.append({"kind": "crab", "g": _random_cell_in(rng, 0.505, 0.56), "dir": rng.randf() * TAU, "t": rng.randf() * 3.0})
	for i in range(5):
		critters.append({"kind": "fly", "g": _random_cell_in(rng, 0.6, 1.0), "dir": rng.randf() * TAU, "t": rng.randf() * 3.0})
	for i in range(4):
		gulls.append({"g": Vector2(rng.randf_range(-6, 28), rng.randf_range(-4, 26)), "v": Vector2(rng.randf_range(0.6, 1.3), rng.randf_range(-0.4, 0.4)), "ph": rng.randf() * TAU, "z": rng.randf_range(40, 70)})
	for i in range(3):
		fish.append({"g": _random_cell_in(rng, 0.25, 0.42), "t": rng.randf() * 6.0})


func _random_cell_in(rng: RandomNumberGenerator, lo: float, hi: float) -> Vector2:
	for i in range(400):
		var g := Vector2(rng.randf_range(1, N - 1), rng.randf_range(1, N - 1))
		var e := e_at(g)
		if e > lo and e < hi:
			return g
	return Vector2(N / 2.0, N / 2.0)


func _dir_of(v: Vector2i) -> int:
	return [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)].find(v)


func _chain(cells: Array, exit_dir: int, item: String) -> void:
	const DV := [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
	var dout := []
	var din := []
	for i in range(cells.size()):
		var o: int = exit_dir if i == cells.size() - 1 else _dir_of(cells[i + 1] - cells[i])
		dout.append(o)
		din.append(o if i == 0 else _dir_of(cells[i] - cells[i - 1]))
	var pts := [Vector2(cells[0]) + Vector2(0.5, 0.5) - DV[din[0]] * 0.5]
	for c in cells:
		pts.append(Vector2(c) + Vector2(0.5, 0.5))
	pts.append(Vector2(cells[cells.size() - 1]) + Vector2(0.5, 0.5) + DV[exit_dir] * 0.5)
	var items := []
	var length := float(cells.size())
	var s := 0.1
	while s < length:
		items.append(s)
		s += 0.5
	chains.append({"cells": cells, "din": din, "dout": dout, "pts": pts, "items": items, "item": item, "len": length})


func _sprites_for(p) -> Dictionary:
	if cache.has(p.id):
		return cache[p.id]
	var d := {}
	d["hub"] = Paint.hub(p)
	d["smelter"] = Paint.smelter(p)
	d["constructor"] = Paint.constructor(p)
	d["miner"] = Paint.miner(p)
	d["harvester"] = Paint.harvester(p)
	for i in range(3):
		d["palm%d" % i] = Paint.palm(p, i)
		d["bush%d" % i] = Paint.bush(p, i)
		d["rock%d" % i] = Paint.rock(p, i)
	d["crystal_iron"] = Paint.crystals(p, "iron")
	d["crystal_copper"] = Paint.crystals(p, "copper")
	d["lamp"] = Paint.lamp(p)
	d["laundry"] = Paint.laundry(p)
	d["boat"] = Paint.boat(p)
	d["pier"] = Paint.pier(p, 5)
	d["drone"] = Paint.drone(p)
	d["belts"] = Paint.belts(p)
	cache[p.id] = d
	return d


func _apply_projection() -> void:
	P = projs[proj_i]
	var spr := _sprites_for(P)
	ground.set_projection(P)
	for th in things:
		var rec: Dictionary = spr[th["key"]]
		var s: Sprite2D = th["node"]
		var size: int = rec["size"]
		var centre: Vector2 = th["at"] + Vector2(size, size) * 0.5
		if th["key"] == "pier" or th["key"] == "boat" or th["key"] == "laundry":
			centre = th["at"] + Vector2(size, 1) * 0.5
		var z: float = th["z"] if th["z"] >= 0.0 else h_at(centre)
		th["zbase"] = z
		s.position = P.scr(centre.x, centre.y, z)
		s.offset = -rec["origin"] - P.scr(centre.x - th["at"].x, centre.y - th["at"].y, 0.0)
		s.texture = rec["frames"][0]
		th["rec"] = rec
	var drec: Dictionary = spr["drone"]
	drone.texture = drec["frames"][0]
	drone.offset = -drec["origin"] - P.scr(0.5, 0.5)
	cam.position = P.scr(10.3, 9.6, 6.0)
	ground.queue_redraw()


# ======================================================================
# Frame update
# ======================================================================
func _process(dt: float) -> void:
	t += dt
	var tm: float = TIMES[time_i][1]
	if tm < 0.0:
		tod = fmod(tod + dt / 90.0, 1.0)
	else:
		tod = lerpf(tod, tm, 1.0 - exp(-dt * 3.0)) if absf(tod - tm) < 0.5 else tm
	_update_light()
	var w: String = WEATHERS[weather_i]
	rain = move_toward(rain, 1.0 if w == "RAIN" or w == "STORM" else 0.0, dt)
	fogk = move_toward(fogk, 0.75 if w == "FOG" else (0.45 if w == "STORM" else 0.0), dt * 0.6)
	water = 0.455 + 0.03 * sin(t * TAU / 60.0) + (0.01 if w == "STORM" else 0.0)
	ground.water = water
	ground.rain = rain
	(fog.material as ShaderMaterial).set_shader_parameter("amount", fogk)
	# animate sprites
	for th in things:
		var rec: Dictionary = th["rec"]
		var frames: Array = rec["frames"]
		var s: Sprite2D = th["node"]
		if th["fps"] > 0.0 and frames.size() > 1:
			s.texture = frames[int((t + th["phase"]) * th["fps"]) % frames.size()]
		if th["bob"] > 0.0:
			var size: int = rec["size"]
			var centre: Vector2 = th["at"] + Vector2(size, 1) * 0.5 if th["key"] == "boat" else th["at"] + Vector2(size, size) * 0.5
			s.position = P.scr(centre.x, centre.y, th["zbase"] + round(sin(t * 1.6 + th["phase"]) * th["bob"] * 1.5))
	# drone buddy: lazy figure-eight over the factory
	var dg := Vector2(11.0, 9.0) + Vector2(cos(t * 0.35) * 4.0, sin(t * 0.7) * 2.5)
	var dz := 30.0 + sin(t * 2.2) * 2.0
	drone.position = P.scr(dg.x, dg.y, dz)
	drone.set_meta("g", dg)
	var drec: Dictionary = cache[P.id]["drone"]
	drone.texture = drec["frames"][int(t * 14.0) % 2]
	# items
	for ch in chains:
		var items: Array = ch["items"]
		for i in range(items.size()):
			items[i] = fmod(items[i] + dt * 1.1, ch["len"] + 0.0)
	for c in critters:
		c["t"] += dt
		if c["kind"] == "crab":
			if fmod(c["t"], 4.0) < 2.2:
				var ng: Vector2 = c["g"] + Vector2(cos(c["dir"]), sin(c["dir"])) * dt * 0.35
				var e := e_at(ng)
				if e > 0.5 and e < 0.565:
					c["g"] = ng
				else:
					c["dir"] += PI * 0.7
		else:
			c["dir"] += sin(c["t"] * 1.7) * dt * 2.0
			var ng2: Vector2 = c["g"] + Vector2(cos(c["dir"]), sin(c["dir"])) * dt * 0.5
			if e_at(ng2) > 0.58:
				c["g"] = ng2
			else:
				c["dir"] += PI
	for g in gulls:
		g["g"] += g["v"] * dt
		g["ph"] += dt * 6.0
		if g["g"].x > 30:
			g["g"].x = -8
	for f in fish:
		f["t"] += dt
	belts_node.queue_redraw()
	life.queue_redraw()
	glow.queue_redraw()
	wx.queue_redraw()
	fog.queue_redraw()
	if toast_t > 0.0:
		toast_t -= dt
		toast.modulate.a = clampf(toast_t / 0.5, 0.0, 1.0)
	if tide_dial:
		tide_dial.queue_redraw()


func _update_light() -> void:
	# keyframes over the day: (time, colour)
	var keys := [
		[0.0, Color("#5866a8")], [0.18, Color("#6a70b0")], [0.24, Color("#ffb8a8")], [0.3, Color("#fff4e8")],
		[0.5, Color("#ffffff")], [0.7, Color("#fff2dc")], [0.78, Color("#ffb070")], [0.85, Color("#a888c8")],
		[0.92, Color("#6470b0")], [1.0, Color("#5866a8")],
	]
	var c := Color.WHITE
	for i in range(keys.size() - 1):
		var a: Array = keys[i]
		var b: Array = keys[i + 1]
		if tod >= a[0] and tod <= b[0]:
			c = (a[1] as Color).lerp(b[1], (tod - a[0]) / (b[0] - a[0]))
			break
	var dark := 1.0 - 0.18 * rain - 0.08 * fogk
	shade.color = Color(c.r * dark, c.g * dark, c.b * dark * (1.0 + 0.05 * rain))
	var day := smoothstep(0.18, 0.3, tod) * (1.0 - smoothstep(0.78, 0.9, tod))
	night = clampf(1.0 - day + 0.35 * rain * (1.0 - night), 0.0, 1.0)


# ======================================================================
# Drawing
# ======================================================================
func _draw_belts() -> void:
	var tex: Array = cache[P.id]["belts"]
	var frame := int(t * 1.1 * 20.0) % 4
	for ch in chains:
		var cells: Array = ch["cells"]
		for i in range(cells.size()):
			var c: Vector2i = cells[i]
			var z := h_at(Vector2(c) + Vector2(0.5, 0.5))
			var base := P.scr(c.x, c.y, z)
			var din: int = ch["din"][i]
			var dout: int = ch["dout"][i]
			var rec_in: Texture2D = tex[din][0][frame]
			var rec_out: Texture2D = tex[dout][1][frame]
			var org := _belt_origin()
			if din == 2 or din == 3:
				belts_node.draw_texture(rec_out, (base - org).round())
				belts_node.draw_texture(rec_in, (base - org).round())
			else:
				belts_node.draw_texture(rec_in, (base - org).round())
				belts_node.draw_texture(rec_out, (base - org).round())
	for ch in chains:
		var pts: Array = ch["pts"]
		var icon: Texture2D = item_icons[ch["item"]]
		for s in ch["items"]:
			var g := _along(pts, s)
			var z := h_at(g) + 3.5
			var p := P.scr(g.x, g.y, z).round()
			belts_node.draw_rect(Rect2(p + Vector2(-3, 2), Vector2(7, 2)), Color(0.05, 0.08, 0.2, 0.3))
			belts_node.draw_texture(icon, p - Vector2(4, 5))


func _belt_origin() -> Vector2:
	# must match Paint._canvas(P, 1.0, 4.0, 2.0)
	var pts := [P.scr(0, 0, 0), P.scr(1, 0, 0), P.scr(0, 1, 0), P.scr(1, 1, 0), P.scr(0, 0, 4), P.scr(1, 0, 4), P.scr(0, 1, 4), P.scr(1, 1, 4)]
	var mn := Vector2(1e9, 1e9)
	for q in pts:
		mn = mn.min(q)
	return -mn + Vector2(2, 2)


func _along(pts: Array, s: float) -> Vector2:
	# first and last segments are half a tile, the rest one tile
	var seglens := []
	for i in range(pts.size() - 1):
		seglens.append((pts[i + 1] - pts[i]).length())
	var rem := s
	for i in range(seglens.size()):
		if rem <= seglens[i] or i == seglens.size() - 1:
			return pts[i].lerp(pts[i + 1], clampf(rem / maxf(seglens[i], 0.001), 0.0, 1.0))
		rem -= seglens[i]
	return pts[pts.size() - 1]


func _draw_life() -> void:
	# drone shadow
	var dg: Vector2 = drone.get_meta("g", Vector2.ZERO)
	var sp := P.scr(dg.x, dg.y, h_at(dg)).round()
	life.draw_rect(Rect2(sp + Vector2(-4, -1), Vector2(9, 2)), Color(0.05, 0.08, 0.2, 0.22))
	life.draw_rect(Rect2(sp + Vector2(-2, -2), Vector2(5, 4)), Color(0.05, 0.08, 0.2, 0.22))
	for c in critters:
		var g: Vector2 = c["g"]
		var p := P.scr(g.x, g.y, h_at(g)).round()
		if c["kind"] == "crab":
			var step := int(c["t"] * 8.0) % 2
			life.draw_rect(Rect2(p + Vector2(-2, -2), Vector2(5, 2)), Color("#e8553f"))
			life.draw_rect(Rect2(p + Vector2(-1, -3), Vector2(3, 1)), Color("#ff8a6a"))
			life.draw_rect(Rect2(p + Vector2(-3, -1 - step), Vector2(1, 1)), Color("#c43a2a"))
			life.draw_rect(Rect2(p + Vector2(3, -2 + step), Vector2(1, 1)), Color("#c43a2a"))
			life.draw_rect(Rect2(p + Vector2(-1, -4), Vector2(1, 1)), Color("#1c1230"))
			life.draw_rect(Rect2(p + Vector2(1, -4), Vector2(1, 1)), Color("#1c1230"))
		else:
			var hover := p + Vector2(0, -10.0 - sin(c["t"] * 3.0) * 3.0).round()
			if night > 0.5:
				var a := 0.5 + 0.5 * sin(c["t"] * 4.0 + g.x)
				life.draw_rect(Rect2(hover, Vector2(1, 1)), Color(1.0, 0.95, 0.5, a))
			else:
				var flap := int(c["t"] * 10.0) % 2
				var wc := Color("#ffe06a") if int(g.x) % 2 == 0 else Color("#ff8fb1")
				life.draw_rect(Rect2(hover + Vector2(-1 - flap, 0), Vector2(1, 1)), wc)
				life.draw_rect(Rect2(hover + Vector2(1 + flap, 0), Vector2(1, 1)), wc)
				life.draw_rect(Rect2(hover, Vector2(1, 1)), Color("#3a2a1a"))
	for f in fish:
		var ph := fmod(f["t"], 6.0)
		var g2: Vector2 = f["g"]
		var base := P.scr(g2.x, g2.y, 0.0).round()
		if ph < 0.9:
			var k := ph / 0.9
			var p2 := base + Vector2(k * 8.0 - 4.0, -sin(k * PI) * 9.0).round()
			life.draw_rect(Rect2(p2, Vector2(3, 1)), Color("#cfe8ff"))
			life.draw_rect(Rect2(p2 + Vector2(-1, 0), Vector2(1, 1)), Color("#6a8ab0"))
		elif ph < 1.6:
			var r := (ph - 0.9) / 0.7
			var rr := int(1 + r * 4.0)
			life.draw_rect(Rect2(base + Vector2(4 - rr, 0), Vector2(rr * 2, 1)), Color(1, 1, 1, 0.7 * (1.0 - r)))
	for gl in gulls:
		var g3: Vector2 = gl["g"]
		var p3 := P.scr(g3.x, g3.y, gl["z"]).round()
		var flap2 := sin(gl["ph"]) * 2.0
		var wcol := Color("#ffffff")
		life.draw_line(p3, p3 + Vector2(-4, -1 - flap2).round(), wcol, 1.0)
		life.draw_line(p3 + Vector2(1, 0), p3 + Vector2(5, -1 - flap2).round(), wcol, 1.0)
		life.draw_rect(Rect2(p3, Vector2(1, 1)), Color("#f2c230"))
		var shp := P.scr(g3.x, g3.y, h_at(g3)).round()
		life.draw_rect(Rect2(shp, Vector2(3, 1)), Color(0.05, 0.08, 0.2, 0.15))


func _draw_glow() -> void:
	if night <= 0.02:
		return
	var k := night
	for th in things:
		var rec: Dictionary = th["rec"]
		for L in rec.get("lights", []):
			var at: Vector2 = th["at"]
			var p := P.scr(at.x + L.x, at.y + L.y, th["zbase"] + L.z)
			var col := Color(1.0, 0.72, 0.36, 0.55 * k)
			var r := 18.0
			if th["key"] == "lamp":
				col = Color(1.0, 0.82, 0.45, 0.7 * k)
				r = 26.0
			glow.draw_texture_rect(glow_tex, Rect2(p - Vector2(r, r * 0.8), Vector2(r * 2, r * 1.6)), false, col)
			glow.draw_texture_rect(glow_tex, Rect2(p - Vector2(4, 4), Vector2(8, 8)), false, Color(1, 0.95, 0.8, 0.9 * k))
		if rec.has("beacon"):
			var b: Vector3 = rec["beacon"]
			var at2: Vector2 = th["at"]
			var bp := P.scr(at2.x + b.x, at2.y + b.y, th["zbase"] + b.z)
			var ang := t * 0.9
			var tip := bp + Vector2(cos(ang), sin(ang) * 0.5) * 160.0
			var side := Vector2(-sin(ang), cos(ang) * 0.5) * 22.0
			var c0 := Color(1.0, 0.95, 0.7, 0.45 * k)
			var c1 := Color(1.0, 0.95, 0.7, 0.0)
			glow.draw_polygon(PackedVector2Array([bp, tip + side, tip - side]), PackedColorArray([c0, c1, c1]))
			glow.draw_texture_rect(glow_tex, Rect2(bp - Vector2(14, 14), Vector2(28, 28)), false, Color(1, 0.95, 0.7, k))
	var dg: Vector2 = drone.get_meta("g", Vector2.ZERO)
	var dp := drone.position + P.scr(0.0, 0.12, 0.0) - Vector2(0, 5)
	glow.draw_texture_rect(glow_tex, Rect2(dp - Vector2(10, 8), Vector2(20, 16)), false, Color(0.5, 0.9, 1.0, 0.6 * k))
	var spot := P.scr(dg.x, dg.y, h_at(dg))
	glow.draw_texture_rect(glow_tex, Rect2(spot - Vector2(16, 9), Vector2(32, 18)), false, Color(0.5, 0.9, 1.0, 0.25 * k))


func _draw_weather() -> void:
	if rain <= 0.01:
		return
	var r := _view_rect()
	var n := int(140 * rain)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for i in range(n):
		var x0 := rng.randf() * r.size.x
		var y0 := rng.randf() * r.size.y
		var spd := rng.randf_range(220, 320)
		var y := fposmod(y0 + t * spd, r.size.y)
		var x := fposmod(x0 - t * spd * 0.25, r.size.x)
		var p := r.position + Vector2(x, y)
		wx.draw_line(p.round(), (p + Vector2(-2, 7)).round(), Color(0.85, 0.92, 1.0, 0.55), 1.0)


# ======================================================================
# UI
# ======================================================================
func _label(text: String, size: int = 10, col: Color = UISkin.TEXT, bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	if bold and UISkin.font_bold:
		l.add_theme_font_override("font", UISkin.font_bold)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _icon(tex: Texture2D, sz: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = sz
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.theme = UISkin.theme()
	layer.add_child(ui)

	# --- top: goal + tide
	var top := PanelContainer.new()
	top.anchor_right = 1.0
	top.offset_left = 6
	top.offset_right = -6
	top.offset_top = 6
	ui.add_child(top)
	var th := HBoxContainer.new()
	top.add_child(th)
	var gv := VBoxContainer.new()
	gv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	th.add_child(gv)
	gv.add_child(_label("TIER 1  -  FOOTHOLD", 10, UISkin.GOLD, true))
	for row in [["iron_plate", "Iron Plate", 18, 30], ["iron_rod", "Iron Rod", 7, 20]]:
		var r := HBoxContainer.new()
		r.add_child(_icon(item_icons[row[0]], Vector2(12, 11)))
		var l := _label("%s %d/%d" % [row[1], row[2], row[3]], 10)
		l.custom_minimum_size = Vector2(98, 0)
		r.add_child(l)
		var bar := ProgressBar.new()
		bar.show_percentage = false
		bar.max_value = 1.0
		bar.step = 0.0
		bar.value = float(row[2]) / row[3]
		bar.custom_minimum_size = Vector2(0, 5)
		bar.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		r.add_child(bar)
		gv.add_child(r)
	tide_dial = Control.new()
	tide_dial.custom_minimum_size = Vector2(58, 50)
	tide_dial.draw.connect(_draw_dial)
	th.add_child(tide_dial)

	# --- style lab strip
	var strip := HBoxContainer.new()
	strip.anchor_right = 1.0
	strip.offset_left = 6
	strip.offset_right = -6
	strip.offset_top = 76
	strip.offset_bottom = 98
	strip.add_theme_constant_override("separation", 3)
	ui.add_child(strip)
	for k in ["view", "time", "weather"]:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 9)
		b.pressed.connect(_on_lab.bind(k))
		strip.add_child(b)
		lab_buttons[k] = b
	var hint := _label("STYLE LAB v0.2 - drag to look around, pinch to zoom", 9, Color(1, 1, 1, 0.85))
	hint.anchor_right = 1.0
	hint.offset_top = 100
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_outline_color", Color("#0b1a20"))
	hint.add_theme_constant_override("outline_size", 3)
	ui.add_child(hint)

	# --- toast
	toast = _label("", 10, UISkin.GOLD)
	toast.anchor_right = 1.0
	toast.anchor_top = 0.5
	toast.anchor_bottom = 0.5
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_color_override("font_outline_color", Color("#0b1a20"))
	toast.add_theme_constant_override("outline_size", 4)
	ui.add_child(toast)

	# --- bottom drawer
	var drawer := PanelContainer.new()
	drawer.anchor_top = 1.0
	drawer.anchor_bottom = 1.0
	drawer.anchor_right = 1.0
	drawer.offset_left = 4
	drawer.offset_right = -4
	drawer.offset_top = -128
	drawer.offset_bottom = -4
	ui.add_child(drawer)
	var dv := VBoxContainer.new()
	drawer.add_child(dv)
	var handle := ColorRect.new()
	handle.color = Color("#d9a441")
	handle.custom_minimum_size = Vector2(36, 3)
	handle.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	handle.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dv.add_child(handle)
	var tabs := HBoxContainer.new()
	tabs.add_theme_constant_override("separation", 2)
	dv.add_child(tabs)
	var names := ["EXTRACT", "PROCESS", "LOGISTICS", "POWER"]
	for i in range(names.size()):
		var tb := Button.new()
		tb.text = names[i]
		tb.toggle_mode = true
		tb.focus_mode = Control.FOCUS_NONE
		tb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		tb.add_theme_font_size_override("font_size", 9)
		tb.pressed.connect(_on_tab.bind(i))
		tabs.add_child(tb)
		tab_buttons.append(tb)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 74)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dv.add_child(scroll)
	drawer_cards = HBoxContainer.new()
	drawer_cards.add_theme_constant_override("separation", 4)
	scroll.add_child(drawer_cards)
	_on_tab(1)


const CARDS := [
	[["miner", "Miner", "iron_ingot", 5], ["harvester", "Kelp Harvester", "iron_plate", 6]],
	[["smelter", "Smelter", "iron_ingot", 10], ["constructor", "Constructor", "iron_ingot", 20]],
	[["belt", "Belt", "iron_ingot", 1], ["lamp", "Lamp Post", "iron_rod", 2], ["pier", "Pier", "iron_rod", 4]],
	[["", "Tide Turbine", "", 0], ["", "Power Pole", "", 0]],
]


func _on_tab(i: int) -> void:
	drawer_tab = i
	for k in range(tab_buttons.size()):
		tab_buttons[k].set_pressed_no_signal(k == i)
	for c in drawer_cards.get_children():
		c.queue_free()
	var spr := _sprites_for(projs[proj_i])
	for card in CARDS[i]:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.custom_minimum_size = Vector2(80, 72)
		b.add_theme_stylebox_override("normal", UISkin.panel_box())
		b.add_theme_stylebox_override("hover", UISkin.panel_box())
		var v := VBoxContainer.new()
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.offset_top = 5
		v.offset_bottom = -4
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(v)
		var key: String = card[0]
		var tex: Texture2D = null
		if key == "belt":
			tex = spr["belts"][0][1][0]
		elif key != "":
			tex = spr[key]["frames"][0]
		if tex:
			v.add_child(_icon(tex, Vector2(76, 36)))
		else:
			var lock := _label("LOCKED", 9, UISkin.TEXT_DIM)
			lock.custom_minimum_size = Vector2(76, 36)
			lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			v.add_child(lock)
		var nm := _label(card[1], 9, UISkin.TEXT)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nm)
		if card[2] != "":
			var cr := HBoxContainer.new()
			cr.alignment = BoxContainer.ALIGNMENT_CENTER
			cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cr.add_child(_icon(item_icons[card[2]], Vector2(10, 9)))
			cr.add_child(_label(str(card[3]), 9, UISkin.GOLD))
			v.add_child(cr)
		b.pressed.connect(func(): _toast("Building arrives in the next version!"))
		drawer_cards.add_child(b)


func _on_lab(k: String) -> void:
	match k:
		"view":
			proj_i = (proj_i + 1) % projs.size()
			_apply_projection()
			_on_tab(drawer_tab)
		"time":
			time_i = (time_i + 1) % TIMES.size()
		"weather":
			weather_i = (weather_i + 1) % WEATHERS.size()
	_refresh_lab_buttons()


func _refresh_lab_buttons() -> void:
	lab_buttons["view"].text = "VIEW: " + projs[proj_i].label
	lab_buttons["time"].text = "TIME: " + TIMES[time_i][0]
	lab_buttons["weather"].text = "SKY: " + WEATHERS[weather_i]


func _toast(s: String) -> void:
	toast.text = s
	toast_t = 2.5


func _draw_dial() -> void:
	# round brass tide gauge with a teal water level and a sun/moon pip
	var c := Vector2(29, 24)
	var r := 21.0
	tide_dial.draw_circle(c, r + 2, UISkin.INK)
	tide_dial.draw_circle(c, r + 1, Color("#d9a441"))
	tide_dial.draw_circle(c, r - 1, Color("#081c22"))
	var lvl := clampf((water - 0.42) / 0.08, 0.0, 1.0)
	var y_top := c.y + r - 2 - lvl * (2 * r - 4)
	for yy in range(int(y_top), int(c.y + r - 1)):
		var dy := yy + 0.5 - c.y
		var half := sqrt(maxf(0.0, (r - 2) * (r - 2) - dy * dy))
		tide_dial.draw_line(Vector2(c.x - half, yy + 0.5), Vector2(c.x + half, yy + 0.5), Color("#2c9294") if yy > y_top + 1 else Color("#b4fff0"), 1.0)
	for i in range(8):
		var a := i * TAU / 8.0
		tide_dial.draw_rect(Rect2(c + Vector2(cos(a), sin(a)) * (r - 0.5) - Vector2(0.5, 0.5), Vector2(1, 1)), Color("#fff0a6"))
	var sa := tod * TAU + PI / 2.0
	var sp := c + Vector2(cos(sa), sin(sa)) * (r - 7)
	tide_dial.draw_circle(sp, 3.0, Color("#ffd86b") if night < 0.5 else Color("#e8eeff"))
	var f: Font = UISkin.font_regular if UISkin.font_regular else ThemeDB.fallback_font
	tide_dial.draw_string(f, Vector2(4, 49), "TIDE %d%%" % int(lvl * 100.0), HORIZONTAL_ALIGNMENT_CENTER, 50, 9, UISkin.TEXT)


# ======================================================================
# Input: drag to pan, pinch to change pixel scale
# ======================================================================
func _unhandled_input(ev: InputEvent) -> void:
	var ui_scale: float = get_viewport().get_final_transform().get_scale().x
	if ev is InputEventScreenTouch:
		if ev.pressed:
			touches[ev.index] = ev.position
			if touches.size() == 2:
				var ps: Array = touches.values()
				pinch0 = (ps[0] - ps[1]).length()
				pinch_px0 = px_scale
		else:
			touches.erase(ev.index)
	elif ev is InputEventScreenDrag:
		touches[ev.index] = ev.position
		if touches.size() >= 2:
			var ps2: Array = touches.values()
			var d: float = (ps2[0] - ps2[1]).length()
			var target := pinch_px0
			if d > pinch0 * 1.4:
				target = pinch_px0 + 1
			elif d < pinch0 * 0.7:
				target = pinch_px0 - 1
			target = clampi(target, 1, 5)
			if target != px_scale:
				px_scale = target
				_layout()
		else:
			cam.position -= ev.relative * ui_scale / px_scale
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			px_scale = mini(px_scale + 1, 5)
			_layout()
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			px_scale = maxi(px_scale - 1, 1)
			_layout()


func _shot(after: float, path: String) -> void:
	await get_tree().create_timer(after).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path)
	get_tree().quit()
