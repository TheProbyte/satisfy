extends Node
## Tidewater Style Lab v0.3 — the diorama is real 3D, rendered at low
## resolution with pixel-art toon shading. A slider on the right tilts the
## camera smoothly from top-down 3/4 through isometric to a low angle; the sun
## moves with the time of day so pixel shadows swing across the island.

const S = preload("res://src/v3/shaders.gd")
const T3 = preload("res://src/v3/terrain3d.gd")
const Pr = preload("res://src/v3/props3d.gd")
const U3 = preload("res://src/v3/ui3.gd")
const UISkin = preload("res://src/lab/skin.gd")
const Art = preload("res://src/art.gd")

const N := 24
const PAD := Rect2i(4, 4, 13, 10)
const TIMES := [["DAY", 0.42], ["SUNSET", 0.72], ["NIGHT", 0.0], ["DAWN", 0.27], ["CYCLE", -1.0]]
const WEATHERS := ["CLEAR", "RAIN", "FOG", "STORM"]

var elev := PackedFloat32Array()
var heights: Image
var sample: Callable

# scene
var svc: SubViewportContainer
var sv: SubViewport
var root3: Node3D
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var water_node: MeshInstance3D
var water_mat: ShaderMaterial
var terrain_mat: ShaderMaterial
var overlay: Node2D
var fog: Node2D

# content
var anims := []
var lights := []       # {pos, col, range, node: OmniLight3D, beacon?, always?}
var steam_src := []    # [pos, is_smoke]
var puffs := []
var puff_tex: Array
var chains := []
var drone: Dictionary
var crabs := []
var flies := []
var gulls := []
var fish := []
var item_icons: Dictionary

# state
var t := 0.0
var tod := 0.42
var time_i := 0
var weather_i := 0
var px_scale := 3
var view := 1.0       # 1 = top-down 3/4, 0.5 = isometric, 0 = low angle
var target := Vector3(10.3, 0.2, 9.6)
var night := 0.0
var rain := 0.0
var fogk := 0.0
var water := 0.46
var day_tint := Color.WHITE
var _args := {}

# input
var touches := {}
var touch_moved := {}
var pinch0 := 0.0
var pinch_px0 := 3

# ui
var ui: Control
var dial: Control
var lab_buttons := {}
var slider: VSlider
var dock_buttons := {}
var drawer: PanelContainer
var drawer_cards: HBoxContainer
var drawer_title: Label
var drawer_open := ""
var drawer_tween: Tween
var toast: Label
var toast_t := 0.0
var cogs: Control


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	item_icons = Art.item_icons()
	_make_map()
	_build_scene()
	_place_content()
	_bake_static()
	_build_ui()
	if _args.has("view"):
		view = float(_args["view"])
		slider.set_value_no_signal(view)
	if _args.has("time"):
		time_i = int(_args["time"])
		tod = TIMES[time_i][1] if TIMES[time_i][1] >= 0.0 else tod
	if _args.has("weather"):
		weather_i = int(_args["weather"])
		rain = 1.0 if weather_i == 1 or weather_i == 3 else 0.0
		fogk = 0.75 if weather_i == 2 else (0.45 if weather_i == 3 else 0.0)
	if _args.has("px"):
		px_scale = int(_args["px"])
	_layout()
	get_viewport().size_changed.connect(_layout)
	_refresh_lab_buttons()
	if _args.has("drawer"):
		_open_drawer(_args["drawer"])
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


func ground_y(x: float, z: float) -> float:
	return T3.level_y(sample.call(x, z))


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
	sv.own_world_3d = true
	sv.msaa_3d = Viewport.MSAA_DISABLED
	sv.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_NEAREST
	svc.add_child(sv)
	root3 = Node3D.new()
	sv.add_child(root3)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("#1a5f9e")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("#9fb4e8")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	we.environment = env
	root3.add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 40.0
	sun.shadow_bias = 0.02
	sun.shadow_normal_bias = 0.6
	root3.add_child(sun)
	cam = Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.near = 0.1
	cam.far = 200.0
	root3.add_child(cam)
	cam.current = true
	var tr := T3.build(root3, elev, N, heights)
	terrain_mat = tr["terrain_mat"]
	water_mat = tr["water_mat"]
	water_node = tr["water"]
	sample = tr["sample"]
	# 2D overlay inside the low-res viewport: halos, beam, rain, fog
	var ol := CanvasLayer.new()
	sv.add_child(ol)
	overlay = Node2D.new()
	overlay.draw.connect(_draw_overlay)
	ol.add_child(overlay)
	var glow_layer := Node2D.new()
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	glow_layer.material = add
	glow_layer.draw.connect(_draw_glow.bind(glow_layer))
	ol.add_child(glow_layer)
	glow_layer.set_meta("glow", true)
	fog = Node2D.new()
	var fm := ShaderMaterial.new()
	var fs := Shader.new()
	fs.code = """
shader_type canvas_item;
uniform float amount = 0.0;
uniform vec2 drift = vec2(0.0);
varying vec2 wpos;
void vertex() { wpos = VERTEX; }
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vn(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f*f*(3.0-2.0*f);
	return mix(mix(hash(i), hash(i+vec2(1,0)), f.x), mix(hash(i+vec2(0,1)), hash(i+vec2(1,1)), f.x), f.y); }
void fragment() {
	vec2 p = floor(wpos) + drift;
	float n = vn(p * 0.012 + vec2(TIME * 0.03, 0.0)) * 0.6 + vn(p * 0.03 - vec2(TIME * 0.05, TIME * 0.01)) * 0.4;
	float a = amount * smoothstep(0.25, 0.85, n);
	float d = hash(floor(wpos));
	a = floor(a * 5.0 + d * 0.9) / 5.0;
	COLOR = vec4(0.92, 0.95, 1.0, a * 0.85);
}
"""
	fm.shader = fs
	fog.material = fm
	fog.draw.connect(func(): fog.draw_rect(Rect2(Vector2.ZERO, Vector2(sv.size)), Color.WHITE))
	ol.add_child(fog)
	puff_tex = [_puff_image(5), _puff_image(7), _puff_image(9)]


func _puff_image(s: int) -> ImageTexture:
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var c := s / 2.0
	for y in range(s):
		for x in range(s):
			var d := Vector2(x + 0.5 - c, y + 0.5 - c).length()
			if d < c - 0.3:
				var col := Color(1, 1, 1, 1) if (x + y) % 3 != 0 or d < c * 0.5 else Color(0.86, 0.88, 0.95, 1)
				if y > c + 0.5 and d > c * 0.5:
					col = Color(0.8, 0.83, 0.92, 1)
				img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


func _layout() -> void:
	var phys := Vector2(DisplayServer.window_get_size())
	var ui_scale: float = get_viewport().get_final_transform().get_scale().x
	if ui_scale <= 0.0:
		ui_scale = 1.0
	var sz := Vector2i(ceili(phys.x / px_scale), ceili(phys.y / px_scale))
	sv.size = sz
	svc.size = Vector2(sz)
	svc.scale = Vector2.ONE * (float(px_scale) / ui_scale)
	cam.size = float(sz.y) / S.PPU


# ======================================================================
# Content
# ======================================================================
func _keep(rec: Dictionary) -> Dictionary:
	anims.append_array(rec["anim"])
	for L in rec["lights"]:
		var o := OmniLight3D.new()
		o.light_color = L["col"]
		o.omni_range = L["range"]
		o.light_energy = 0.0
		o.position = L["pos"]
		o.shadow_enabled = false
		root3.add_child(o)
		L["node"] = o
		lights.append(L)
	for p in rec["steam"]:
		steam_src.append([p, false, randf()])
	for p in rec["smoke"]:
		steam_src.append([p, true, randf()])
	return rec


func _at(x: float, z: float) -> Vector3:
	return Vector3(x, ground_y(x + 0.5, z + 0.5), z)


func _place_content() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	_keep(Pr.hub(root3, Vector3(12, T3.GRASS_Y, 5)))
	_keep(Pr.smelter(root3, Vector3(8, T3.GRASS_Y, 8)))
	_keep(Pr.constructor(root3, Vector3(8, T3.GRASS_Y, 11)))
	_keep(Pr.miner(root3, Vector3(5, T3.GRASS_Y, 8)))
	_keep(Pr.miner(root3, Vector3(5, T3.GRASS_Y, 11)))
	_keep(Pr.crystals(root3, Vector3(6, T3.GRASS_Y, 5), "iron"))
	_keep(Pr.crystals(root3, Vector3(5, T3.GRASS_Y, 13), "copper"))
	for p in [Vector2(11, 10), Vector2(7, 6), Vector2(15, 9), Vector2(14.6, 12.6)]:
		_keep(Pr.lamp(root3, Vector3(p.x, T3.GRASS_Y, p.y)))
	_keep(Pr.laundry(root3, Vector3(9, T3.GRASS_Y, 5)))
	_keep(Pr.pier(root3, Vector3(13.0, 0.0, 17.3), 5))
	_keep(Pr.boat(root3, Vector3(17.6, -0.04, 16.6)))
	_keep(Pr.harvester(root3, Vector3(19, -0.03, 14)))
	var palms := 0
	var bushes := 0
	var rocks := 0
	for y in range(N):
		for x in range(N):
			var c := Vector2i(x, y)
			if PAD.grow(1).has_point(c):
				continue
			var e := elev[y * N + x]
			var r := rng.randf()
			if e > 0.505 and e < 0.585 and r < 0.4 and palms < 14:
				_keep(Pr.palm(root3, _at(x, y), palms % 3))
				palms += 1
			elif e > 0.6 and r < 0.3 and bushes < 10:
				_keep(Pr.bush(root3, _at(x, y), bushes % 3))
				bushes += 1
			elif e > 0.6 and r < 0.38 and rocks < 5:
				_keep(Pr.rock(root3, _at(x, y), rocks % 3))
				rocks += 1
	_keep(Pr.rock(root3, _at(16.5, 3.5), 1))
	_keep(Pr.bush(root3, _at(15.5, 12.5), 2))
	drone = _keep(Pr.drone(root3))
	_chain([Vector2i(6, 8), Vector2i(7, 8)], 0, "ironsand")
	_chain([Vector2i(10, 8), Vector2i(11, 8), Vector2i(12, 8)], 3, "iron_ingot")
	_chain([Vector2i(10, 11), Vector2i(11, 11), Vector2i(12, 11), Vector2i(12, 10), Vector2i(12, 9)], 3, "iron_plate")
	_chain([Vector2i(6, 11), Vector2i(7, 11)], 0, "copper_ore")
	# wildlife (pixel billboards)
	for i in range(4):
		crabs.append({"g": _random_in(rng, 0.505, 0.56), "dir": rng.randf() * TAU, "t": rng.randf() * 3.0, "s": _billboard(_crab_tex())})
	for i in range(6):
		flies.append({"g": _random_in(rng, 0.6, 1.0), "dir": rng.randf() * TAU, "t": rng.randf() * 3.0, "s": _billboard(_fly_tex(i))})
	for i in range(4):
		gulls.append({"g": Vector2(rng.randf_range(-6, 28), rng.randf_range(-4, 26)), "v": Vector2(rng.randf_range(0.6, 1.3), rng.randf_range(-0.4, 0.4)), "ph": rng.randf() * TAU, "y": rng.randf_range(2.2, 3.4), "s": _billboard(_gull_tex(0)), "tex": [_gull_tex(0), _gull_tex(1)]})
	for i in range(3):
		fish.append({"g": _random_in(rng, 0.25, 0.42), "t": rng.randf() * 6.0, "s": _billboard(_fish_tex())})


## Merge every non-animated part into one mesh per material (and its outline
## hull), keeping each part's local coordinates in UV/UV2 for the patterns.
func _bake_static() -> void:
	var skip := {}
	for a in anims:
		skip[a["node"]] = true
	skip[drone["node"]] = true
	var total := _bake_tree(root3, skip)
	for h in skip.keys():
		total += _bake_tree(h, skip)
	print("BAKED parts=%d" % total)


## Merge static parts under `holder` (not crossing into other animated nodes).
func _bake_tree(holder: Node3D, skip: Dictionary) -> int:
	var groups := {}
	var victims := []
	var stack: Array = holder.get_children()
	var inv := holder.global_transform.affine_inverse()
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		if skip.has(nd):
			continue
		for c in nd.get_children():
			stack.append(c)
		if not (nd is MeshInstance3D):
			continue
		var mi: MeshInstance3D = nd
		var mat := mi.material_override as ShaderMaterial
		if mat == null or mat.shader != S.toon_shader():
			continue
		var xf := inv * mi.global_transform
		_bake_add(groups, S.baked_of(mat), mi.mesh, xf, 0.0)
		for h in mi.get_children():
			if h is MeshInstance3D:
				var hm := (h as MeshInstance3D).material_override as ShaderMaterial
				_bake_add(groups, S.baked_of(hm), mi.mesh, xf, 0.034)
		victims.append(mi)
	# parts that own animated children must stay; only free leaf parts
	var freed := 0
	for v in victims:
		var keeps_anim := false
		for c in v.get_children():
			if not (c is MeshInstance3D):
				keeps_anim = true
		if keeps_anim:
			v.material_override = null
			v.mesh = null
			for c in v.get_children():
				if c is MeshInstance3D:
					c.queue_free()
		else:
			v.get_parent().remove_child(v)
			v.queue_free()
		freed += 1
	for m in groups:
		var g: Dictionary = groups[m]
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = g["v"]
		arrays[Mesh.ARRAY_NORMAL] = g["n"]
		arrays[Mesh.ARRAY_TEX_UV] = g["uv"]
		arrays[Mesh.ARRAY_TEX_UV2] = g["uv2"]
		arrays[Mesh.ARRAY_INDEX] = g["i"]
		var am := ArrayMesh.new()
		am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		var out := MeshInstance3D.new()
		out.mesh = am
		out.material_override = m
		if g["hull"]:
			out.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		holder.add_child(out)
	return freed


func _bake_add(groups: Dictionary, m: ShaderMaterial, mesh: Mesh, xf: Transform3D, grow: float) -> void:
	if not groups.has(m):
		groups[m] = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(),
			"uv2": PackedVector2Array(), "i": PackedInt32Array(), "hull": grow > 0.0}
	var g: Dictionary = groups[m]
	var arr := mesh.surface_get_arrays(0)
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ids = arr[Mesh.ARRAY_INDEX]
	var base: int = g["v"].size()
	var nb := xf.basis.inverse().transposed()
	var gv: PackedVector3Array = g["v"]
	var gn: PackedVector3Array = g["n"]
	var guv: PackedVector2Array = g["uv"]
	var guv2: PackedVector2Array = g["uv2"]
	for k in range(vs.size()):
		var lv: Vector3 = vs[k]
		var pv := lv + lv.sign() * grow if grow > 0.0 else lv
		gv.append(xf * pv)
		gn.append((nb * ns[k]).normalized())
		guv.append(Vector2(lv.x, lv.y))
		guv2.append(Vector2(lv.z, 0.0))
	g["v"] = gv
	g["n"] = gn
	g["uv"] = guv
	g["uv2"] = guv2
	var gi: PackedInt32Array = g["i"]
	if ids == null or (ids is PackedInt32Array and ids.is_empty()):
		for k in range(vs.size()):
			gi.append(base + k)
	else:
		for k in ids:
			gi.append(base + k)
	g["i"] = gi


func _random_in(rng: RandomNumberGenerator, lo: float, hi: float) -> Vector2:
	for i in range(400):
		var g := Vector2(rng.randf_range(1, N - 1), rng.randf_range(1, N - 1))
		var e: float = sample.call(g.x, g.y)
		if e > lo and e < hi:
			return g
	return Vector2(N / 2.0, N / 2.0)


func _billboard(tex: Texture2D) -> Sprite3D:
	var s := Sprite3D.new()
	s.texture = tex
	s.pixel_size = 1.0 / S.PPU
	s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	s.shaded = false
	s.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST
	s.alpha_cut = SpriteBase3D.ALPHA_CUT_DISCARD
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	root3.add_child(s)
	return s


func _px_tex(rows: Array, pal: Dictionary) -> ImageTexture:
	var h := rows.size()
	var w: int = rows[0].length()
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for y in range(h):
		var row: String = rows[y]
		for x in range(w):
			if pal.has(row[x]):
				img.set_pixel(x, y, pal[row[x]])
	return ImageTexture.create_from_image(img)


func _crab_tex() -> ImageTexture:
	return _px_tex([".k...k.", "kak.kak", ".rrrrr.", "rRRRRRr", ".r.r.r."], {"k": Color("#1c1230"), "a": Color("#ff8a6a"), "r": Color("#c43a2a"), "R": Color("#e8553f")})


func _fly_tex(i: int) -> ImageTexture:
	var c: Color = [Color("#ffe06a"), Color("#ff8fb1"), Color("#ffffff")][i % 3]
	return _px_tex(["w.w", ".b.", "w.w"], {"w": c, "b": Color("#3a2a1a")})


func _gull_tex(f: int) -> ImageTexture:
	if f == 0:
		return _px_tex(["w.....w", ".w...w.", "..wyw.."], {"w": Color("#ffffff"), "y": Color("#f2c230")})
	return _px_tex([".......", "www.www", "...y..."], {"w": Color("#ffffff"), "y": Color("#f2c230")})


func _fish_tex() -> ImageTexture:
	return _px_tex([".ww.", "bwwb"], {"w": Color("#cfe8ff"), "b": Color("#6a8ab0")})


func _dir_of(v: Vector2i) -> int:
	return [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)].find(v)


func _chain(cells: Array, exit_dir: int, item: String) -> void:
	const DV := [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
	var pts := []
	var y := T3.GRASS_Y
	for i in range(cells.size()):
		var o: int = exit_dir if i == cells.size() - 1 else _dir_of(cells[i + 1] - cells[i])
		var di: int = o if i == 0 else _dir_of(cells[i] - cells[i - 1])
		Pr.belt_half(root3, cells[i], di, 0, y)
		Pr.belt_half(root3, cells[i], o, 1, y)
		if i == 0:
			pts.append(Vector2(cells[0]) + Vector2(0.5, 0.5) - DV[di] * 0.5)
		pts.append(Vector2(cells[i]) + Vector2(0.5, 0.5))
	pts.append(Vector2(cells[cells.size() - 1]) + Vector2(0.5, 0.5) + DV[exit_dir] * 0.5)
	var items := []
	var s := 0.1
	while s < float(cells.size()):
		items.append({"s": s, "spr": _billboard(item_icons[item])})
		s += 0.5
	chains.append({"pts": pts, "items": items, "len": float(cells.size()), "y": y})


# ======================================================================
# Update
# ======================================================================
func _process(dt: float) -> void:
	t += dt
	var tm: float = TIMES[time_i][1]
	if tm < 0.0:
		tod = fmod(tod + dt / 90.0, 1.0)
	elif absf(tod - tm) > 0.001:
		var diff := fposmod(tm - tod + 0.5, 1.0) - 0.5
		tod = fposmod(tod + diff * (1.0 - exp(-dt * 2.5)), 1.0)
	var w: String = WEATHERS[weather_i]
	rain = move_toward(rain, 1.0 if w == "RAIN" or w == "STORM" else 0.0, dt)
	fogk = move_toward(fogk, 0.75 if w == "FOG" else (0.45 if w == "STORM" else 0.0), dt * 0.6)
	water = 0.455 + 0.03 * sin(t * TAU / 60.0) + (0.01 if w == "STORM" else 0.0)
	_update_sky()
	_update_camera()
	S.set_rain(rain)
	terrain_mat.set_shader_parameter("water", water)
	water_mat.set_shader_parameter("water", water)
	water_node.position.y = (water - 0.5) * T3.SEA_K
	(fog.material as ShaderMaterial).set_shader_parameter("amount", fogk)
	_animate(dt)
	_update_life(dt)
	_update_puffs(dt)
	overlay.queue_redraw()
	for c in overlay.get_parent().get_children():
		if c.has_meta("glow"):
			c.queue_redraw()
	fog.queue_redraw()
	if dial:
		dial.queue_redraw()
	if cogs:
		cogs.queue_redraw()
	if toast_t > 0.0:
		toast_t -= dt
		toast.modulate.a = clampf(toast_t / 0.5, 0.0, 1.0)


func _update_sky() -> void:
	# Sun travels east -> south -> west across the day; the moon by night.
	var day := smoothstep(0.2, 0.3, tod) * (1.0 - smoothstep(0.72, 0.82, tod))
	night = 1.0 - day
	var a := clampf((tod - 0.22) / 0.56, 0.0, 1.0) * PI
	var elev_ang := deg_to_rad(10.0 + 52.0 * sin(a))
	var az := lerpf(deg_to_rad(-80.0), deg_to_rad(80.0), a / PI)
	var dir := Vector3(sin(az) * cos(elev_ang), sin(elev_ang), cos(az) * cos(elev_ang) * 0.6 + 0.4)
	if day < 0.5:
		var ma := fposmod(tod + 0.5, 1.0)
		var b := clampf((ma - 0.22) / 0.56, 0.0, 1.0) * PI
		dir = Vector3(sin(lerpf(-1.2, 1.2, b / PI)) * 0.8, 0.35 + 0.4 * sin(b), 0.5).normalized()
	sun.look_at_from_position(target + dir * 20.0, target, Vector3.UP)
	var warm := 1.0 - absf(tod - 0.5) / 0.28   # 1 at noon, 0 at sunrise/sunset
	var sun_col := Color("#ffb070").lerp(Color("#fff4e0"), clampf(warm, 0.0, 1.0))
	sun.light_color = sun_col.lerp(Color("#9fb0ff"), night)
	sun.light_energy = lerpf(0.25, 0.7, day) * (1.0 - 0.35 * rain)
	env.ambient_light_color = Color("#a8b8f0").lerp(Color("#4a5aa8"), night).lerp(Color("#ffc0a0"), (1.0 - clampf(warm, 0.0, 1.0)) * day * 0.5)
	env.ambient_light_energy = lerpf(0.36, 0.52, day) * (1.0 - 0.15 * rain)
	env.background_color = Color("#2a78b8").lerp(Color("#0b1838"), night)
	day_tint = Color(0.6, 0.66, 1.0).lerp(Color.WHITE, day) * (1.0 - 0.2 * rain)
	day_tint.a = 1.0
	S.set_glow(clampf(night * 1.4, 0.0, 1.0))
	for L in lights:
		var o: OmniLight3D = L["node"]
		var e := night * (1.6 if L.get("beacon", false) else 1.0)
		if L.get("always", false):
			e = maxf(e, 0.35 + 0.08 * sin(t * 13.0))
		o.light_energy = e


func _update_camera() -> void:
	# view 1 = top-down 3/4 (yaw 0, pitch 55), 0.5 = isometric, 0 = low angle
	var yaw: float
	var pitch: float
	if view >= 0.5:
		var k := (view - 0.5) / 0.5
		yaw = lerpf(45.0, 0.0, k)
		pitch = lerpf(33.0, 50.0, k)
	else:
		var k2 := view / 0.5
		yaw = 45.0
		pitch = lerpf(17.0, 33.0, k2)
	var yr := deg_to_rad(yaw)
	var pr := deg_to_rad(pitch)
	var back := Vector3(sin(yr) * cos(pr), sin(pr), cos(yr) * cos(pr))
	var pos := target + back * 30.0
	cam.look_at_from_position(pos, target, Vector3.UP)
	# snap to the pixel grid in camera space so pixels never shimmer
	var b := cam.global_transform.basis
	var local := b.inverse() * pos
	local.x = round(local.x * S.PPU) / S.PPU
	local.y = round(local.y * S.PPU) / S.PPU
	cam.global_position = b * local


func _animate(dt: float) -> void:
	for a in anims:
		var n: Node3D = a["node"]
		match a["kind"]:
			"spin":
				n.rotate(a["axis"], a["speed"] * dt)
			"piston":
				n.position = a["base"] + Vector3(0, -absf(sin(t * a["speed"])) * a["amp"], 0)
			"rock":
				n.basis = Basis(a["axis"], sin(t * a["speed"]) * a["amp"])
			"sway":
				n.rotation = Vector3(sin(t * a["speed"]) * a["amp"], 0, cos(t * a["speed"] * 0.8) * a["amp"])
			"bob":
				n.position = a["base"] + Vector3(0, sin(t * a["speed"]) * a["amp"], 0)
	# drone buddy: a lazy figure-eight over the factory
	var dg := Vector2(11.0, 9.0) + Vector2(cos(t * 0.35) * 4.0, sin(t * 0.7) * 2.5)
	var dn: Node3D = drone["node"]
	dn.position = Vector3(dg.x, 1.25 + sin(t * 2.2) * 0.06, dg.y)
	dn.rotation.y = -t * 0.35
	# items on belts
	for ch in chains:
		for it in ch["items"]:
			it["s"] = fmod(it["s"] + dt * 1.1, ch["len"])
			var g := _along(ch["pts"], it["s"])
			var sp: Sprite3D = it["spr"]
			sp.position = Vector3(g.x, ch["y"] + 0.2, g.y)
			sp.modulate = day_tint


func _along(pts: Array, s: float) -> Vector2:
	var rem := s
	for i in range(pts.size() - 1):
		var L: float = (pts[i + 1] - pts[i]).length()
		if rem <= L or i == pts.size() - 2:
			return pts[i].lerp(pts[i + 1], clampf(rem / maxf(L, 0.001), 0.0, 1.0))
		rem -= L
	return pts[pts.size() - 1]


func _update_life(dt: float) -> void:
	for c in crabs:
		c["t"] += dt
		if fmod(c["t"], 4.0) < 2.2:
			var ng: Vector2 = c["g"] + Vector2(cos(c["dir"]), sin(c["dir"])) * dt * 0.35
			var e: float = sample.call(ng.x, ng.y)
			if e > 0.5 and e < 0.565:
				c["g"] = ng
			else:
				c["dir"] += PI * 0.7
		var s: Sprite3D = c["s"]
		s.position = Vector3(c["g"].x, ground_y(c["g"].x, c["g"].y) + 0.08 + (0.02 if int(c["t"] * 8.0) % 2 == 0 else 0.0), c["g"].y)
		s.modulate = day_tint
	for f in flies:
		f["t"] += dt
		f["dir"] += sin(f["t"] * 1.7) * dt * 2.0
		var ng2: Vector2 = f["g"] + Vector2(cos(f["dir"]), sin(f["dir"])) * dt * 0.5
		if sample.call(ng2.x, ng2.y) > 0.58:
			f["g"] = ng2
		else:
			f["dir"] += PI
		var s2: Sprite3D = f["s"]
		s2.position = Vector3(f["g"].x, T3.GRASS_Y + 0.35 + sin(f["t"] * 3.0) * 0.1, f["g"].y)
		if night > 0.5:
			s2.modulate = Color(1.0, 0.95, 0.5, 0.5 + 0.5 * sin(f["t"] * 4.0 + f["g"].x))
			s2.scale = Vector3.ONE * 0.34
		else:
			s2.modulate = day_tint
			s2.scale = Vector3(1.0 if int(f["t"] * 10.0) % 2 == 0 else 0.4, 1.0, 1.0)
	for g in gulls:
		g["g"] += g["v"] * dt
		g["ph"] += dt * 6.0
		if g["g"].x > 30:
			g["g"].x = -8
		var s3: Sprite3D = g["s"]
		s3.position = Vector3(g["g"].x, g["y"], g["g"].y)
		s3.texture = g["tex"][int(g["ph"]) % 2]
		s3.modulate = day_tint
	for fs in fish:
		fs["t"] += dt
		var ph := fmod(fs["t"], 6.0)
		var s4: Sprite3D = fs["s"]
		s4.visible = ph < 0.9
		if s4.visible:
			var k := ph / 0.9
			s4.position = Vector3(fs["g"].x + k * 0.4, (water - 0.5) + sin(k * PI) * 0.3, fs["g"].y)
			s4.modulate = day_tint


func _update_puffs(dt: float) -> void:
	for src in steam_src:
		src[2] -= dt
		if src[2] <= 0.0:
			src[2] = randf_range(0.25, 0.5) if src[1] else randf_range(0.6, 1.4)
			var s := _billboard(puff_tex[0])
			puffs.append({"s": s, "p": src[0] + Vector3(randf_range(-0.03, 0.03), 0, randf_range(-0.03, 0.03)), "age": 0.0, "smoke": src[1]})
	var keep := []
	for p in puffs:
		p["age"] += dt
		var life := 2.6 if p["smoke"] else 1.4
		var s: Sprite3D = p["s"]
		if p["age"] > life:
			s.queue_free()
			continue
		var k: float = p["age"] / life
		p["p"] += Vector3(0.15 + 0.1 * sin(p["age"] * 2.0), 0.45 * (1.0 - k * 0.5), 0.05) * dt
		s.position = p["p"]
		s.texture = puff_tex[mini(2, int(k * 3.0))]
		var base := Color(0.55, 0.55, 0.62) if p["smoke"] else Color(1, 1, 1)
		base = base * day_tint
		base.a = 1.0
		s.modulate = base
		s.visible = fmod(k * 10.0, 1.0) < (1.0 - k) * 1.6
		keep.append(p)
	puffs = keep


# ======================================================================
# Overlay drawing (pixel space of the low-res viewport)
# ======================================================================
func _draw_glow(ci: Node2D) -> void:
	if night <= 0.02:
		return
	for L in lights:
		var p: Vector3 = L["pos"]
		if cam.is_position_behind(p):
			continue
		var sp := cam.unproject_position(p)
		var r := 10.0 + 4.0 * float(L["range"])
		var col: Color = L["col"]
		ci.draw_circle(sp.round(), r, Color(col.r, col.g, col.b, 0.08 * night))
		ci.draw_circle(sp.round(), r * 0.55, Color(col.r, col.g, col.b, 0.1 * night))
		ci.draw_circle(sp.round(), 2.0, Color(1, 0.97, 0.85, 0.9 * night))
		if L.get("beacon", false):
			var ang := t * 0.9
			var far := p + Vector3(cos(ang), -0.05, sin(ang)) * 9.0
			var side := Vector3(-sin(ang), 0, cos(ang)) * 1.2
			var a := cam.unproject_position(far + side)
			var b := cam.unproject_position(far - side)
			var c0 := Color(1.0, 0.95, 0.7, 0.35 * night)
			var c1 := Color(1.0, 0.95, 0.7, 0.0)
			ci.draw_polygon(PackedVector2Array([sp, a, b]), PackedColorArray([c0, c1, c1]))
	var dp := cam.unproject_position((drone["node"] as Node3D).position + Vector3(0, -0.02, 0.15))
	ci.draw_circle(dp.round(), 5.0, Color(0.5, 0.9, 1.0, 0.25 * night))


func _draw_overlay() -> void:
	if rain <= 0.01:
		return
	var size := Vector2(sv.size)
	var n := int(220 * rain)
	var rng := RandomNumberGenerator.new()
	rng.seed = 1
	for i in range(n):
		var x0 := rng.randf() * size.x
		var y0 := rng.randf() * size.y
		var spd := rng.randf_range(200, 300)
		var y := fposmod(y0 + t * spd, size.y)
		var x := fposmod(x0 - t * spd * 0.22, size.x)
		var p := Vector2(x, y).round()
		var len := 5 + int(rng.randf() * 4)
		# two-tone streaks read on both bright sand and dark water
		overlay.draw_line(p, p + Vector2(-1, len), Color(0.85, 0.92, 1.0, 0.65), 1.0)
		overlay.draw_line(p + Vector2(1, 1), p + Vector2(0, len + 1), Color(0.25, 0.35, 0.55, 0.35), 1.0)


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

	# --- top: goal + tide dial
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
	dial = Control.new()
	dial.custom_minimum_size = Vector2(58, 50)
	dial.draw.connect(_draw_dial)
	th.add_child(dial)
	# spinning cog ornaments on the top panel corners
	cogs = Control.new()
	cogs.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cogs.mouse_filter = Control.MOUSE_FILTER_IGNORE
	cogs.draw.connect(func():
		var w := cogs.size.x
		U3.draw_cog(cogs, Vector2(10, 70), 5.0, t * 0.8, Color("#d39a3e"))
		U3.draw_cog(cogs, Vector2(19, 74), 3.0, -t * 1.4, Color("#c8693c"))
		U3.draw_cog(cogs, Vector2(w - 10, 70), 5.0, -t * 0.8, Color("#d39a3e")))
	ui.add_child(cogs)

	# --- lab strip: time + sky
	var strip := HBoxContainer.new()
	strip.anchor_right = 1.0
	strip.offset_left = 30
	strip.offset_right = -30
	strip.offset_top = 76
	strip.offset_bottom = 96
	ui.add_child(strip)
	for k in ["time", "weather"]:
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 9)
		b.pressed.connect(_on_lab.bind(k))
		strip.add_child(b)
		lab_buttons[k] = b

	# --- right: perspective slider
	var vp := PanelContainer.new()
	vp.anchor_left = 1.0
	vp.anchor_right = 1.0
	vp.anchor_top = 0.5
	vp.anchor_bottom = 0.5
	vp.offset_left = -38
	vp.offset_right = -4
	vp.offset_top = -100
	vp.offset_bottom = 70
	ui.add_child(vp)
	var vv := VBoxContainer.new()
	vv.alignment = BoxContainer.ALIGNMENT_CENTER
	vp.add_child(vv)
	var lt := _label("TOP", 8, UISkin.GOLD)
	lt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vv.add_child(lt)
	slider = VSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.0
	slider.value = view
	slider.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slider.custom_minimum_size = Vector2(16, 0)
	slider.focus_mode = Control.FOCUS_NONE
	slider.add_theme_icon_override("grabber", U3.knob())
	slider.add_theme_icon_override("grabber_highlight", U3.knob())
	slider.add_theme_stylebox_override("slider", U3.groove())
	slider.add_theme_stylebox_override("grabber_area", StyleBoxEmpty.new())
	slider.add_theme_stylebox_override("grabber_area_highlight", StyleBoxEmpty.new())
	slider.value_changed.connect(func(v: float): view = v)
	vv.add_child(slider)
	var lb := _label("LOW", 8, UISkin.GOLD)
	lb.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	vv.add_child(lb)

	# --- toast
	toast = _label("", 10, UISkin.GOLD)
	toast.anchor_right = 1.0
	toast.anchor_top = 0.5
	toast.anchor_bottom = 0.5
	toast.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast.add_theme_color_override("font_outline_color", Color("#0b1a20"))
	toast.add_theme_constant_override("outline_size", 4)
	ui.add_child(toast)

	# --- slide-up drawer (hidden below the dock until a category is tapped)
	drawer = PanelContainer.new()
	drawer.anchor_top = 1.0
	drawer.anchor_bottom = 1.0
	drawer.anchor_right = 1.0
	drawer.offset_left = 6
	drawer.offset_right = -6
	drawer.offset_top = 10
	drawer.offset_bottom = 130
	ui.add_child(drawer)
	var dv := VBoxContainer.new()
	drawer.add_child(dv)
	var dh := HBoxContainer.new()
	dv.add_child(dh)
	drawer_title = _label("", 10, UISkin.GOLD, true)
	drawer_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	dh.add_child(drawer_title)
	dh.add_child(_label("tap outside to close", 8, UISkin.TEXT_DIM))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 80)
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	dv.add_child(scroll)
	drawer_cards = HBoxContainer.new()
	drawer_cards.add_theme_constant_override("separation", 4)
	scroll.add_child(drawer_cards)
	drawer.visible = false

	# --- dock: small round brass category buttons
	var dock := HBoxContainer.new()
	dock.anchor_top = 1.0
	dock.anchor_bottom = 1.0
	dock.anchor_right = 1.0
	dock.offset_top = -52
	dock.offset_bottom = -6
	dock.alignment = BoxContainer.ALIGNMENT_CENTER
	dock.add_theme_constant_override("separation", 8)
	ui.add_child(dock)
	for cat in ["extract", "process", "logistics", "power", "decor"]:
		var col := VBoxContainer.new()
		col.add_theme_constant_override("separation", 0)
		dock.add_child(col)
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(36, 36)
		b.icon = U3.icon(cat)
		b.expand_icon = true
		b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
		b.add_theme_constant_override("icon_max_width", 22)
		var face := U3.round_box(Color("#e7b24c"), Color("#fff0a6"), Color("#a8702a"))
		b.add_theme_stylebox_override("normal", face)
		b.add_theme_stylebox_override("hover", face)
		var on := U3.round_box(Color("#58cbc0"), Color("#b4fff0"), Color("#1b5f6a"))
		b.add_theme_stylebox_override("pressed", on)
		b.add_theme_stylebox_override("hover_pressed", on)
		b.gui_input.connect(_dock_gui.bind(cat))
		b.pressed.connect(_on_dock.bind(cat))
		col.add_child(b)
		var l := _label(cat.to_upper(), 7, UISkin.TEXT)
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.add_theme_color_override("font_outline_color", Color("#0b1a20"))
		l.add_theme_constant_override("outline_size", 3)
		col.add_child(l)
		dock_buttons[cat] = b


const CATALOG := {
	"extract": [["miner", "Steam Drill", "iron_ingot", 5], ["harvester", "Kelp Harvester", "iron_plate", 6]],
	"process": [["smelter", "Boiler Smelter", "iron_ingot", 10], ["constructor", "Press Works", "iron_ingot", 20]],
	"logistics": [["belt", "Belt", "iron_ingot", 1], ["pier", "Pier", "iron_rod", 4]],
	"power": [["", "Tide Engine", "", 0], ["", "Steam Pipe", "", 0]],
	"decor": [["lamp", "Gas Lamp", "iron_rod", 2], ["laundry", "Laundry Line", "iron_rod", 1], ["palm", "Palm", "", 0]],
}


func _dock_gui(ev: InputEvent, cat: String) -> void:
	# swipe up on a dock button opens its drawer
	if ev is InputEventScreenDrag and ev.relative.y < -4.0 and drawer_open != cat:
		_open_drawer(cat)


func _on_dock(cat: String) -> void:
	if drawer_open == cat:
		_close_drawer()
	else:
		_open_drawer(cat)


func _open_drawer(cat: String) -> void:
	drawer_open = cat
	for k in dock_buttons:
		dock_buttons[k].set_pressed_no_signal(k == cat)
	drawer_title.text = cat.to_upper()
	for c in drawer_cards.get_children():
		c.queue_free()
	for card in CATALOG[cat]:
		drawer_cards.add_child(_card(card))
	drawer.visible = true
	if drawer_tween:
		drawer_tween.kill()
	drawer_tween = create_tween().set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	drawer_tween.tween_property(drawer, "offset_top", -186.0, 0.25)
	drawer_tween.parallel().tween_property(drawer, "offset_bottom", -58.0, 0.25)


func _close_drawer() -> void:
	drawer_open = ""
	for k in dock_buttons:
		dock_buttons[k].set_pressed_no_signal(false)
	if drawer_tween:
		drawer_tween.kill()
	drawer_tween = create_tween().set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drawer_tween.tween_property(drawer, "offset_top", 10.0, 0.18)
	drawer_tween.parallel().tween_property(drawer, "offset_bottom", 130.0, 0.18)
	drawer_tween.tween_callback(func(): drawer.visible = false)


## A catalog card with a live, slowly turning 3D model of the building.
func _card(card: Array) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(82, 80)
	b.add_theme_stylebox_override("normal", UISkin.panel_box())
	b.add_theme_stylebox_override("hover", UISkin.panel_box())
	b.add_theme_stylebox_override("pressed", UISkin.panel_box())
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 4
	v.offset_bottom = -4
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var key: String = card[0]
	if key != "":
		var c := SubViewportContainer.new()
		c.custom_minimum_size = Vector2(76, 44)
		c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		c.stretch = true
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		c.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_DISABLED
		c.add_child(vp)
		var r3 := Node3D.new()
		vp.add_child(r3)
		var we := WorldEnvironment.new()
		var e2 := Environment.new()
		e2.background_mode = Environment.BG_CLEAR_COLOR
		e2.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		e2.ambient_light_color = Color("#a8b8f0")
		e2.ambient_light_energy = 0.5
		e2.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		we.environment = e2
		r3.add_child(we)
		var l := DirectionalLight3D.new()
		l.light_energy = 0.85
		l.light_color = Color("#fff4e0")
		r3.add_child(l)
		l.look_at_from_position(Vector3(-3, 6, 4), Vector3.ZERO, Vector3.UP)
		var turn := Node3D.new()
		r3.add_child(turn)
		var size := 1.0
		var model := Node3D.new()
		turn.add_child(model)
		match key:
			"miner": Pr.miner(model, Vector3.ZERO)
			"harvester": Pr.harvester(model, Vector3.ZERO)
			"smelter":
				Pr.smelter(model, Vector3.ZERO)
				size = 2.0
			"constructor":
				Pr.constructor(model, Vector3.ZERO)
				size = 2.0
			"lamp": Pr.lamp(model, Vector3.ZERO)
			"laundry":
				Pr.laundry(model, Vector3.ZERO)
				size = 2.0
			"palm": Pr.palm(model, Vector3.ZERO, 0)
			"pier":
				Pr.pier(model, Vector3(0, 0.3, 0), 2)
				size = 2.0
			"belt":
				Pr.belt_half(model, Vector2i(0, 0), 0, 0, 0.0)
				Pr.belt_half(model, Vector2i(0, 0), 0, 1, 0.0)
				Pr.belt_half(model, Vector2i(1, 0), 0, 0, 0.0)
				Pr.belt_half(model, Vector2i(1, 0), 0, 1, 0.0)
				size = 2.0
		model.position = -Vector3(size * 0.5, 0, size * 0.5)
		var cc := Camera3D.new()
		cc.projection = Camera3D.PROJECTION_ORTHOGONAL
		cc.size = 1.5 * size + 0.4
		r3.add_child(cc)
		cc.look_at_from_position(Vector3(6, 6.5, 6), Vector3(0, 0.45 * size, 0), Vector3.UP)
		turn.set_meta("spin", true)
		var tw := create_tween().set_loops()
		tw.tween_property(turn, "rotation:y", TAU, 9.0).from(0.0)
		v.add_child(c)
	else:
		var lock := _label("LOCKED", 9, UISkin.TEXT_DIM)
		lock.custom_minimum_size = Vector2(76, 44)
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
	b.pressed.connect(func(): _toast("Placing buildings comes in the next version!"))
	return b


func _on_lab(k: String) -> void:
	match k:
		"time":
			time_i = (time_i + 1) % TIMES.size()
		"weather":
			weather_i = (weather_i + 1) % WEATHERS.size()
	_refresh_lab_buttons()


func _refresh_lab_buttons() -> void:
	lab_buttons["time"].text = "TIME: " + TIMES[time_i][0]
	lab_buttons["weather"].text = "SKY: " + WEATHERS[weather_i]


func _toast(s: String) -> void:
	toast.text = s
	toast_t = 2.5


func _draw_dial() -> void:
	var c := Vector2(29, 24)
	var r := 21.0
	U3.draw_cog(dial, c, r + 1.0, t * 0.2, Color("#d39a3e"))
	dial.draw_circle(c, r - 1, Color("#081c22"))
	var lvl := clampf((water - 0.42) / 0.08, 0.0, 1.0)
	var y_top := c.y + r - 2 - lvl * (2 * r - 4)
	for yy in range(int(y_top), int(c.y + r - 1)):
		var dy := yy + 0.5 - c.y
		var half := sqrt(maxf(0.0, (r - 2) * (r - 2) - dy * dy))
		dial.draw_line(Vector2(c.x - half, yy + 0.5), Vector2(c.x + half, yy + 0.5), Color("#2c9294") if yy > y_top + 1 else Color("#b4fff0"), 1.0)
	var sa := tod * TAU + PI / 2.0
	var sp := c + Vector2(cos(sa), sin(sa)) * (r - 7)
	dial.draw_circle(sp, 3.0, Color("#ffd86b") if night < 0.5 else Color("#e8eeff"))
	var f: Font = UISkin.font_regular if UISkin.font_regular else ThemeDB.fallback_font
	dial.draw_string(f, Vector2(4, 49), "TIDE %d%%" % int(lvl * 100.0), HORIZONTAL_ALIGNMENT_CENTER, 50, 9, UISkin.TEXT)


# ======================================================================
# Input: drag pans, pinch changes pixel scale, tap on world closes drawer
# ======================================================================
func _unhandled_input(ev: InputEvent) -> void:
	var ui_scale: float = get_viewport().get_final_transform().get_scale().x
	if ev is InputEventScreenTouch:
		if ev.pressed:
			touches[ev.index] = ev.position
			touch_moved[ev.index] = 0.0
			if touches.size() == 2:
				var ps: Array = touches.values()
				pinch0 = (ps[0] - ps[1]).length()
				pinch_px0 = px_scale
		else:
			if touches.size() == 1 and touch_moved.get(ev.index, 0.0) < 6.0 and drawer_open != "":
				_close_drawer()
			touches.erase(ev.index)
			touch_moved.erase(ev.index)
	elif ev is InputEventScreenDrag:
		touches[ev.index] = ev.position
		touch_moved[ev.index] = touch_moved.get(ev.index, 0.0) + ev.relative.length()
		if touches.size() >= 2:
			var ps2: Array = touches.values()
			var d: float = (ps2[0] - ps2[1]).length()
			var target_px := pinch_px0
			if d > pinch0 * 1.4:
				target_px = pinch_px0 + 1
			elif d < pinch0 * 0.7:
				target_px = pinch_px0 - 1
			target_px = clampi(target_px, 2, 5)
			if target_px != px_scale:
				px_scale = target_px
				_layout()
		else:
			var units: Vector2 = ev.relative * ui_scale / (px_scale * S.PPU)
			var b := cam.global_transform.basis
			var right := Vector3(b.x.x, 0, b.x.z).normalized()
			var fwd := Vector3(-b.z.x, 0, -b.z.z).normalized()
			var pitch_sin := maxf(absf(b.z.y), 0.25)
			target -= right * units.x - fwd * (units.y / pitch_sin)
			target.x = clampf(target.x, 0.0, float(N))
			target.z = clampf(target.z, 0.0, float(N))
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP:
			px_scale = mini(px_scale + 1, 5)
			_layout()
		elif ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			px_scale = maxi(px_scale - 1, 2)
			_layout()


func _shot(after: float, path: String) -> void:
	await get_tree().create_timer(after).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path, " draw_calls=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		" objects=", Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME), " fps=", Engine.get_frames_per_second())
	get_tree().quit()
