extends Node
## Tidewater: a soft, painterly 3D island you build a cozy factory on.
## Smooth camera (drag to pan, two-finger twist to rotate, pinch to zoom,
## slider to tilt), day and night, gentle weather and tides, building,
## conveyors, nature to clear, and a saved island.

const SH = preload("res://src/v4/shaders4.gd")
const W4 = preload("res://src/v4/world4.gd")
const P4 = preload("res://src/v4/props4.gd")
const Kit = preload("res://src/v4/kit.gd")
const PL = preload("res://src/v4/placer.gd")
const BeltSys = preload("res://src/v4/belts.gd")
const IL = preload("res://src/v4/island.gd")
const FX = preload("res://src/v4/factory.gd")
const ShaftSys = preload("res://src/v4/shafts.gd")

const N := IL.N
const PAD := IL.PAD
# UI layout (in UI units; the screen is 360 wide)
const EDGE := 10.0                 # gap between the floating panels and the screen edges
const BAR_H := 74.0                # bottom bar (dock / placing / conveyor tools)
const SHAFT_H := 0.34              # drive shafts ride this high above a building's base
const BAR_TOP := EDGE + BAR_H      # from the screen bottom to the top of the bar
const DRAWER_TOP := BAR_TOP + 8.0 + 128.0
const TIMES := [["Morning", 0.31], ["Noon", 0.47], ["Sunset", 0.775], ["Night", 0.0], ["Cycle", -1.0]]
const WEATHERS := ["Clear", "Rain", "Mist", "Storm"]

var elev := PackedFloat32Array()
var sample: Callable
var hmap_tex: Texture2D
var grass_mats := []
var nodes := []        # resource nodes: {type, pos, rich, obstacle}
var pad_y := 0.0

# scene
var world: Node3D
var cam: Camera3D
var sun: DirectionalLight3D
var env: Environment
var sky_mat: ProceduralSkyMaterial
var water_node: MeshInstance3D
var water_mat: ShaderMaterial
var ground_mat: ShaderMaterial

# content
var anims := []
var lights := []
var emitters := []
var puffs := []
var puff_tex: Texture2D
var chains := []
var item_meshes := {}
var crabs := []
var butterflies := []
var gulls := []
var fish := []
var fireflies := []
var raindrops: MultiMeshInstance3D
var blocked := {}

# camera rig (current values glide toward targets)
var target := Vector3(10.4, 0.2, 9.4)
var yaw := deg_to_rad(28.0)
var dist := 30.0
var view := 0.7               # slider: 1 = top-down, 0 = low
var cur_target := target
var cur_yaw := yaw
var cur_dist := dist
var cur_pitch := 0.0
var pan_vel := Vector3.ZERO

# state
var t := 0.0
var tod := 0.33
var time_i := 0
var weather_i := 0
var night := 0.0
var rain := 0.0
var mist := 0.0
var water := 0.46
var _args := {}

# input
var touches := {}
var moved := {}
var two_prev := []

# building demo

# ui
var ui: Control
var font_m: Font
var font_b: Font
var dock_buttons := {}
var drawer: Control
var drawer_row: HBoxContainer
var drawer_open := ""
var drawer_scroll: ScrollContainer
var drawer_fade: Control
var drawer_tween: Tween
var thumbs := []
var toast: Label
var toast_t := 0.0


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv: PackedStringArray = a.trim_prefix("--").split("=", true, 1)
		_args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	# a PC build started normally plays as a PC game (tests and phones never do)
	desktop = _args.has("desktop") or (OS.has_feature("pc") and _args.is_empty())
	# tests and screenshots use the old demo factory and never touch the real save
	for f in ["belttest", "placetest", "gesturetest", "drawertest", "naturetest", "factorytest", "powertest", "powershot", "paneltest", "drawshot", "moveshot", "rotshot", "buildshot", "starter", "desktoptest"]:
		if _args.has(f):
			starter = true
	no_save = starter or _args.has("shot") or _args.has("loadshot") or _args.has("nosave") or _args.has("econtest") or _args.has("openingtest") or _args.has("openingshot") or _args.has("harbortest") or _args.has("updatetest") or _args.has("skytest") or _args.has("uitest") or _args.has("edgetest") or _args.has("junctiontest") or _args.has("undotest") or _args.has("overviewtest") or _args.has("foundrytest") or _args.has("soundtest") or _args.has("ordertest") or _args.has("powerruletest")
	if _args.has("newislandtest"):
		no_save = false
		save_path = "user://test_island2.json"
	if _args.has("settingstest"):
		settings_path = "user://test_settings.cfg"
		if FileAccess.file_exists(settings_path):
			DirAccess.remove_absolute(settings_path)
	if _args.has("savetest"):
		no_save = false
		save_path = "user://test_island.json"
		if _args["savetest"] in ["1", "6"] and FileAccess.file_exists(save_path):
			DirAccess.remove_absolute(save_path)
		if _args["savetest"] == "4":
			# a save written by v0.11: no tiers, unlocks or costs yet
			var old := FileAccess.open(save_path, FileAccess.WRITE)
			old.store_string(JSON.stringify({"save": 1, "map": 1, "next_id": 9, "next_belt": 1, "inv": {"wood": 17, "stone": 5, "fiber": 3},
				"goal": 1, "cam": [33.0, 37.0, 0.5, 24.0, 0.7], "time": 0, "sky": 0, "belts": [],
				"placed": [{"id": 1, "k": "hub", "p": [33.5, 36.5], "r": 0.0, "y": 0.22, "pr": "", "v": 0},
					{"id": 2, "k": "crate", "p": [30.5, 36.5], "r": 0.0, "y": 0.22, "pr": "", "v": 0},
					{"id": 3, "k": "smelter", "p": [29.0, 40.0], "r": 0.0, "y": 0.22, "pr": "iron_ingot", "v": 0},
					{"id": 4, "k": "palm", "p": [26.0, 31.0], "r": 1.0, "y": 0.2, "pr": "", "v": 1}]}))
			old.close()
		if _args["savetest"] == "5":
			var old5 := FileAccess.open(save_path, FileAccess.WRITE)
			old5.store_string(JSON.stringify({"save": 1, "map": 1, "next_id": 3, "tier": 3, "goal": 3,
				"unlocked": ["miner", "smelter", "woodcutter", "belt", "foundation", "lamp", "constructor", "sawmill", "foundation2", "recipe:wire", "recipe:bricks"],
				"inv": {"wood": 50, "stone": 40, "plank": 40, "brick": 20, "iron_plate": 20}, "cam": [33.0, 37.0, 0.5, 24.0, 0.7], "time": 0, "sky": 0, "belts": [],
				"placed": [{"id": 1, "k": "hub", "p": [33.5, 36.5], "r": 0.0, "y": 0.22, "pr": "", "v": 0},
					{"id": 2, "k": "crate", "p": [30.5, 36.5], "r": 0.0, "y": 0.22, "pr": "", "v": 0}]}))
			old5.close()
		if _args["savetest"] == "3":
			var bad := FileAccess.open(save_path, FileAccess.WRITE)
			bad.store_string("{\"save\": 1, \"map\": 1, \"placed\": [{\"k\": \"hub\", \"p\": \"oops\"}], \"belts\": 7")
			bad.close()
	_boot_check()
	safe_mode = true    # one graphics mode: the light, smooth one
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED
	_show_loading()
	if _args.has("loadshot"):
		_shot(0.25, _args["loadshot"])
	await get_tree().process_frame
	await get_tree().process_frame
	var t0 := Time.get_ticks_msec()
	_make_map()
	_set_progress(0.05, "Shaping the island")
	await get_tree().process_frame
	_last_yield = Time.get_ticks_msec()
	print("PROFILE map_ms=%d" % (Time.get_ticks_msec() - t0))
	await _build_scene()
	print("PROFILE scene_ms=%d" % (Time.get_ticks_msec() - t0))
	_set_progress(0.2, "Filling the sea")
	factory = FX.new()
	add_child(factory)
	factory.setup(self)
	factory.free_build = starter
	await get_tree().process_frame
	await _place_content()
	print("PROFILE content_ms=%d" % (Time.get_ticks_msec() - t0))
	_register_static()
	_build_ui()
	placer = preload("res://src/v4/placer.gd").new()
	add_child(placer)
	placer.setup(self)
	belt_tool = BeltSys.new()
	add_child(belt_tool)
	belt_tool.setup(self)
	shaft_tool = preload("res://src/v4/shafts.gd").new()
	add_child(shaft_tool)
	shaft_tool.setup(self)
	for tool in [placer, belt_tool, shaft_tool]:
		_pill(tool.hint)
	machine_ui = preload("res://src/v4/machine_ui.gd").new()
	add_child(machine_ui)
	machine_ui.setup(self)
	_build_place_arrow()
	_build_undo_button()
	sound = preload("res://src/v4/sound.gd").new()
	add_child(sound)
	sound.setup(self)
	_build_island_overlay()
	_build_bubble()
	_build_info_sheet()
	_set_progress(0.95, "Warming up")
	# let every shader compile behind the loading screen
	for i in range(6):
		await get_tree().process_frame
	print("PROFILE boot_ms=%d safe=%s" % [Time.get_ticks_msec() - t0, safe_mode])
	if _args.has("view"):
		view = float(_args["view"])
		view_slider.set_value_no_signal(view)
	if _args.has("yaw"):
		yaw = deg_to_rad(float(_args["yaw"]))
	if _args.has("dist"):
		dist = float(_args["dist"])
	if _args.has("target"):
		var tv: PackedStringArray = _args["target"].split(",")
		target = Vector3(float(tv[0]), pad_y, float(tv[1]))
		cur_target = target
	auto_sky = not no_save and not starter and not _args.has("time") and not _args.has("weather")
	if auto_sky:
		tod = 0.3   # every visit starts on a fresh morning
	if _args.has("time"):
		time_i = int(_args["time"])
		if TIMES[time_i][1] >= 0.0:
			tod = TIMES[time_i][1]
	if _args.has("weather"):
		weather_i = int(_args["weather"])
		rain = 1.0 if weather_i == 1 or weather_i == 3 else 0.0
		mist = 1.0 if weather_i >= 2 else 0.0
	cur_yaw = yaw
	cur_dist = dist
	cur_pitch = _pitch_for(view)
	loaded = true
	_hide_loading()
	updater = preload("res://src/v4/updater.gd").new()
	add_child(updater)
	updater.changed.connect(_on_update_changed)
	_on_update_changed()
	if not no_save:
		get_tree().create_timer(3.0).timeout.connect(func(): updater.check())
	_load_settings()
	_detect_corner()
	if _args.has("corner"):
		var ml := CanvasLayer.new()
		ml.layer = 20
		add_child(ml)
		corner_mask = Control.new()
		corner_mask.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		corner_mask.mouse_filter = Control.MOUSE_FILTER_IGNORE
		corner_mask.draw.connect(_draw_corner_mask)
		ml.add_child(corner_mask)
	if desktop:
		_setup_desktop()
	if _power_note:
		_show_power_note.call_deferred()
	_toast(save_note if save_note != "" else ("Right-drag to turn, scroll to zoom, WASD or middle-drag to move" if desktop else "Two fingers: twist to turn, pinch to zoom"))
	get_tree().create_timer(1.0).timeout.connect(_render_icons)
	get_tree().create_timer(20.0).timeout.connect(_boot_ok)
	if _args.has("unlockall"):
		for g in GOALS:
			for k in g["unlocks"]:
				factory.unlocked[k] = true
	if _args.has("drawer"):
		_open_drawer(_args["drawer"])
	if _args.has("menu"):
		_toggle_menu()
	if _args.has("richstores"):
		# screenshot aid: stores holding a bit of everything
		var nn := 3
		for it in ITEMS:
			inv[it] = (nn * 7 + 4) * (37 if _args.has("bigstores") else 1)
			nn += 5
		_refresh_goal()
	if _args.has("stores"):
		await get_tree().process_frame
		_toggle_stores()
	if _args.has("tier"):
		goal_i = int(_args["tier"])
		_refresh_goal()
	if _args.has("fold"):
		goal_collapsed = true
		_refresh_goal()
	if _args.has("largetext"):
		text_scale = TEXT_LARGE
		_apply_text_scale()
	if _args.has("bubble"):
		var be = _first(_args["bubble"])
		if be != null:
			target = Vector3(be["pos"].x, pad_y, be["pos"].y + 1.5)
			cur_target = target
			await get_tree().process_frame
			if factory.is_machine(be) or be["key"] == "tidemill":
				machine_ui.open(be)
			else:
				_select("building", be, Vector3(be["pos"].x, be["y"] + 1.1, be["pos"].y))
	if _args.has("chopshot"):
		# select the tree nearest the view centre, as if tapped
		var best = null
		for e in placed:
			if e["key"] == _args["chopshot"] and (best == null or Vector2(target.x, target.z).distance_to(e["pos"]) < Vector2(target.x, target.z).distance_to(best["pos"])):
				best = e
		if best != null:
			target = Vector3(best["pos"].x, pad_y, best["pos"].y)
			cur_target = target
			_select("nature", best, Vector3(best["pos"].x, best["y"] + NATURE_SHAPE[best["key"]][0] * 0.85, best["pos"].y))
	if _args.has("ghost"):
		if _args.has("nosave") and not starter:
			factory.free_build = true   # screenshots of any building
		_start_placing(_args["ghost"])
		if _args.has("ghostat"):
			var gv: PackedStringArray = _args["ghostat"].split(",")
			placer.raw = Vector2(float(gv[0]), float(gv[1]))
			placer._update()
			target = Vector3(placer.raw.x, pad_y, placer.raw.y)
			cur_target = target
	if _args.has("drawertest"):
		_drawer_test()
	if _args.has("gesturetest"):
		_gesture_test()
	if _args.has("placetest"):
		_place_test()
	if _args.has("belttest"):
		_belt_test()
	if _args.has("naturetest"):
		_nature_test()
	if _args.has("savetest"):
		_save_test(_args["savetest"])
	if _args.has("newislandtest"):
		_new_island_test()
	if _args.has("settingstest"):
		_settings_test()
	if _args.has("factorytest"):
		_factory_test()
	if _args.has("updatetest"):
		_update_test()
	if _args.has("skytest"):
		_sky_test()
	if _args.has("uitest"):
		_ui_test()
	if _args.has("powertest"):
		_power_test()
	if _args.has("paneltest"):
		_panel_test()
	if _args.has("edgetest"):
		_edge_test()
	if _args.has("junctiontest"):
		_junction_test()
	if _args.has("undotest"):
		_undo_test()
	if _args.has("overviewtest"):
		_overview_test()
	if _args.has("foundrytest"):
		_foundry_test()
	if _args.has("soundtest"):
		_sound_test()
	if _args.has("ordertest"):
		_order_test()
	if _args.has("powerruletest"):
		_power_rule_test()
	if _args.has("desktoptest"):
		_desktop_test()
	if _args.has("powershot"):
		_power_shot()
	if _args.has("econtest"):
		_econ_test()
	if _args.has("openingtest"):
		_opening_test()
	if _args.has("openingshot"):
		_opening_test(false)
	if _args.has("harbortest"):
		_harbor_test()
	if _args.has("rotshot"):
		for e in placed:
			if e["key"] == "smelter":
				_move_placed(e, _o(9, 7.5), deg_to_rad(float(_args["rotshot"])), pad_y)
	if _args.has("moveshot"):
		for e in placed:
			if e["key"] == "smelter":
				_move_placed(e, _o(9, 7), 0.0, pad_y)
	if _args.has("drawshot"):
		_start_belt()
		belt_tool.draw_between(_o(16.5, 12.5), _o(15.1, 6.0))
	if _args.has("buildshot"):
		_build_shot()
	if _args.has("shot"):
		_shot(float(_args.get("after", "2")), _args["shot"])


# ======================================================================
# Boot: loading screen, frame budget, crash-safe mode
# ======================================================================
var loaded := false
var safe_mode := false
var _loading: Control
var _load_bar: Control
var _load_label: Label
var _load_frac := 0.0
var _last_yield := 0
const BOOT_FILE := "user://boot_state.txt"


## Boot states on disk:
##   "booting:<mode>"  written at start; still there next time = that boot died
##   "<mode>"          a clean run (left the app, or ran stably for a while)
## A crashed Full boot falls back to Light and stays there until you choose Full.
var gfx_note := ""


func _boot_check() -> void:
	var st := ""
	if FileAccess.file_exists(BOOT_FILE):
		st = FileAccess.get_file_as_string(BOOT_FILE).strip_edges()
	safe_mode = st == "light" or st == "booting:light" or st == "safe"
	if st == "booting:full" or st == "booting":
		safe_mode = true
		gfx_note = "Last start didn't finish, so Light graphics are on. Tap the gear to try Full."
	if _args.has("safe"):
		safe_mode = true
	if _args.has("full"):
		safe_mode = false
	_write_boot("booting:" + ("light" if safe_mode else "full"))


func _write_boot(st: String) -> void:
	var f := FileAccess.open(BOOT_FILE, FileAccess.WRITE)
	if f:
		f.store_string(st)
		f.close()


func _boot_ok() -> void:
	_write_boot("light" if safe_mode else "full")


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_WM_GO_BACK_REQUEST:
		# leaving the app (even during loading) is a quit, not a crash
		_boot_ok()
		if loaded:
			_save_game()
		elif FileAccess.file_exists(save_path + ".loading"):
			DirAccess.remove_absolute(save_path + ".loading")


## One place that applies Full or Light graphics, live.
func _apply_graphics() -> void:
	get_viewport().msaa_3d = Viewport.MSAA_DISABLED if safe_mode else Viewport.MSAA_2X
	sun.shadow_blur = 0.6 if safe_mode else 1.6


func _set_graphics(light: bool) -> void:
	safe_mode = light
	_apply_graphics()
	if light:
		_boot_ok()
		_toast("Light graphics")
	else:
		# a guarded trial: if Full can't keep running, next start falls back to Light
		_write_boot("booting:full")
		_toast("Full graphics")
		get_tree().create_timer(6.0).timeout.connect(func():
			if not safe_mode:
				_boot_ok())
	if gfx_btn:
		gfx_btn.get_meta("cap").text = "Light" if safe_mode else "Full"


var gfx_btn: Button


func _build_graphics_button() -> void:
	gfx_btn = _round_button(38, _icon_gear_small, func(): _set_graphics(not safe_mode))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.anchor_left = 1.0
	col.anchor_right = 1.0
	col.offset_left = -48
	col.offset_right = -10
	col.offset_top = 70
	col.add_child(gfx_btn)
	var cap := _label("Light" if safe_mode else "Full", 9, Color(1, 1, 1, 0.95))
	cap.add_theme_color_override("font_outline_color", Color(0.1, 0.2, 0.25, 0.5))
	cap.add_theme_constant_override("outline_size", 3)
	cap.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(cap)
	gfx_btn.set_meta("cap", cap)
	ui.add_child(col)


func _icon_gear_small(ci: Control, c: Vector2, r: float) -> void:
	var col := Color("#6a8a90")
	for i in range(8):
		var a := i * TAU / 8.0
		ci.draw_line(c + Vector2(cos(a), sin(a)) * r * 0.5, c + Vector2(cos(a), sin(a)) * r * 0.95, col, r * 0.3, true)
	ci.draw_circle(c, r * 0.62, col)
	ci.draw_circle(c, r * 0.26, Color(1, 1, 1, 0.9))


func _show_loading() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	_loading = ColorRect.new()
	(_loading as ColorRect).color = Color("#bfe3ef")
	_loading.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(_loading)
	var fm = load("res://assets/fonts/Fredoka-SemiBold.woff2")
	var title := Label.new()
	title.text = "Tidewater"
	if fm is Font:
		title.add_theme_font_override("font", fm)
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", Color("#2f6f6a"))
	title.anchor_left = 0.0
	title.anchor_right = 1.0
	title.anchor_top = 0.42
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading.add_child(title)
	_load_label = Label.new()
	if fm is Font:
		_load_label.add_theme_font_override("font", fm)
	_load_label.add_theme_font_size_override("font_size", 12)
	_load_label.add_theme_color_override("font_color", Color("#4f8f8a"))
	_load_label.anchor_right = 1.0
	_load_label.anchor_top = 0.58
	_load_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_loading.add_child(_load_label)
	_load_bar = Control.new()
	_load_bar.anchor_left = 0.25
	_load_bar.anchor_right = 0.75
	_load_bar.anchor_top = 0.53
	_load_bar.anchor_bottom = 0.53
	_load_bar.offset_bottom = 8
	_load_bar.draw.connect(func():
		var w := _load_bar.size.x
		_load_bar.draw_rect(Rect2(0, 0, w, 8), Color(1, 1, 1, 0.6))
		_load_bar.draw_rect(Rect2(0, 0, w * _load_frac, 8), Color("#5fb8ad")))
	_loading.add_child(_load_bar)


func _set_progress(f: float, msg: String = "") -> void:
	_load_frac = f
	if _load_bar:
		_load_bar.queue_redraw()
	if msg != "" and _load_label:
		_load_label.text = msg + "..."


func _hide_loading() -> void:
	# let touches through immediately; the fade is only cosmetic
	_loading.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for c in _loading.get_children():
		if c is Control:
			(c as Control).mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tw := create_tween()
	tw.tween_property(_loading, "modulate:a", 0.0, 0.5)
	tw.tween_callback(func(): _loading.get_parent().queue_free())


## Coroutine: give the phone a frame whenever we've worked ~20 ms straight.
func _budget(progress: float = -1.0) -> void:
	if progress >= 0.0:
		_set_progress(progress)
	if Time.get_ticks_msec() - _last_yield > 20:
		await get_tree().process_frame
		_last_yield = Time.get_ticks_msec()


# ======================================================================
# Map
# ======================================================================
func _make_map() -> void:
	elev = IL.elevation()
	pad_y = W4.y_of(IL.PAD_E)


func gy(x: float, z: float) -> float:
	return W4.y_of(sample.call(x, z))


# ======================================================================
# Scene
# ======================================================================
func _build_scene() -> void:
	world = Node3D.new()
	add_child(world)
	var we := WorldEnvironment.new()
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sun_angle_max = 12.0
	sky_mat.sun_curve = 0.12
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 1.05
	env.tonemap_white = 6.0
	env.fog_enabled = true
	env.fog_density = 0.0025
	env.fog_aerial_perspective = 0.15
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12
	env.adjustment_contrast = 1.04
	env.fog_sky_affect = 0.0
	env.glow_enabled = false
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	we.environment = env
	world.add_child(we)
	sun = DirectionalLight3D.new()
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = 45.0
	sun.shadow_blur = 1.6
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.2
	sun.light_angular_distance = 1.5
	sun.shadow_opacity = 0.72
	world.add_child(sun)
	cam = Camera3D.new()
	cam.fov = 32.0
	cam.near = 0.2
	cam.far = 2500.0
	world.add_child(cam)
	cam.current = true
	var w: Dictionary = await W4.build(world, elev, N, self)
	hmap_tex = w["hmap"]
	ground_mat = w["ground_mat"]
	water_mat = w["water_mat"]
	water_node = w["water"]
	sample = w["sample"]
	puff_tex = _soft_disc(32)


func _soft_disc(s: int) -> ImageTexture:
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var c := s / 2.0
	for y in range(s):
		for x in range(s):
			var d := Vector2(x + 0.5 - c, y + 0.5 - c).length() / c
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			var shade := 1.0 - clampf((y - c) / c, 0.0, 1.0) * 0.12
			img.set_pixel(x, y, Color(shade, shade, shade * 1.02, a))
	return ImageTexture.create_from_image(img)


# ======================================================================
# Content
# ======================================================================
func _glow_mat(col: Color, billboard: bool) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	m.albedo_texture = puff_tex
	m.albedo_color = Color(col.r, col.g, col.b, 0.0)
	if billboard:
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return m


## Night lights are faked with additive glow (no real lights: on this renderer
## every light re-draws the whole scene, which hurt the frame rate).
func _keep(rec: Dictionary) -> Dictionary:
	anims.append_array(rec["anim"])
	for L in rec["lights"]:
		var col: Color = L["col"]
		var sz: float = L.get("size", 1.0)
		var halo := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.5, 0.5) * sz
		halo.mesh = q
		halo.material_override = _glow_mat(col, true)
		halo.position = L["pos"]
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(halo)
		var pool := MeshInstance3D.new()
		var q2 := QuadMesh.new()
		q2.size = Vector2(1.6, 1.6) * sz
		q2.orientation = PlaneMesh.FACE_Y
		pool.mesh = q2
		pool.material_override = _glow_mat(col, false)
		var p: Vector3 = L["pos"]
		pool.position = Vector3(p.x, gy(p.x, p.z) + 0.02, p.z)
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		world.add_child(pool)
		L["halo"] = halo
		L["pool"] = pool
		lights.append(L)
	for p in rec["smoke"]:
		emitters.append([p, true, randf()])
	for p in rec["steam"]:
		emitters.append([p, false, randf()])
	return rec


func _block(c: Vector2i, s: int) -> void:
	for j in range(s):
		for i in range(s):
			blocked[c + Vector2i(i, j)] = true


func _at(x: float, z: float) -> Vector3:
	return Vector3(x, gy(x + 0.5, z + 0.5), z)


func _place_content() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	_last_yield = Time.get_ticks_msec()
	origin = Vector2(PAD.position) - Vector2(4, 4)
	_set_progress(0.25, "Finding ore")
	_build_nodes()
	_build_harbour()
	await _budget(0.3)
	var from_save := false
	if starter:
		_set_progress(0.32, "Building the workshops")
		await _build_starter()
	else:
		_set_progress(0.32, "Unpacking")
		from_save = await _load_game()
		if not from_save:
			_fresh_start()
		_refresh_new_dots()
	if not from_save:
		_set_progress(0.45, "Planting the forest")
		var tn := Time.get_ticks_msec()
		await _plant_nature(rng)
		print("PROFILE nature_ms=%d" % (Time.get_ticks_msec() - tn))
	_set_progress(0.8, "Growing grass")
	await _budget()
	grass_mats = W4.grass_field(world, hmap_tex, N, 6000, 22.0)
	_setup_occupancy()
	await _budget(0.88)
	_make_life(rng)
	_apply_graphics()


## Old-map coordinates (the v0.8 factory pad) moved onto the island's start pad.
var origin := Vector2.ZERO


func _o(x: float, y: float) -> Vector2:
	return Vector2(x, y) + origin


func _o3(x: float, y: float, z: float) -> Vector3:
	return Vector3(x + origin.x, y, z + origin.y)


## The resource nodes: fixed rocks of ore, clay and stone (drills go on them
## once production arrives). Tapping one tells you what it is.
func _build_nodes() -> void:
	nodes = IL.nodes(sample)
	for nd in nodes:
		var p: Vector2 = nd["pos"]
		var y := gy(p.x, p.y)
		_keep(P4.res_node(world, Vector3(p.x - 0.5, y, p.y - 0.5), nd["type"], nd["rich"]))
		var hs := 0.5 if nd["rich"] else 0.42
		var ob := {"pos": p, "half": Vector2(hs, hs), "rot": 0.0, "kind": "static", "top": y, "static": true, "node": nd}
		obstacles.append(ob)
		nd["obstacle"] = ob


func _node_at(screen: Vector2) -> Variant:
	var hit := _screen_to_ground(screen)
	var g := Vector2(hit.x, hit.z)
	for nd in nodes:
		if placer._point_in(g, nd["obstacle"]):
			return nd
	return null


var harbour := Vector2.ZERO


## The little harbour south of the start meadow: a pier into the sea and a boat.
func _build_harbour() -> void:
	harbour = IL.pier_spot(sample)
	var pv := Node3D.new()
	pv.position = Vector3(harbour.x + 1.0, 0.0, harbour.y)
	pv.rotation.y = -PI / 2.0
	world.add_child(pv)
	_keep(P4.pier(pv, Vector3.ZERO, 6))
	var brec := _keep(P4.boat(world, Vector3(harbour.x + 1.2, -0.02, harbour.y + 4.2)))
	for a in brec["anim"]:
		if a["kind"] == "bob":
			a["home"] = a["base"]
			boat_anim = a
	obstacles.append({"pos": harbour + Vector2(0.5, 3.0), "half": Vector2(0.5, 3.2), "rot": 0.0, "kind": "static", "top": 0.1, "static": true})


## A fresh island: just the lighthouse hub, a supply crate and a lamp.
func _fresh_start() -> void:
	for it in FX.START_STORES:
		inv[it] = FX.START_STORES[it]
	var hub_e := _build_placed("hub", _o(13.5, 6.5), 0.0, pad_y, false)
	_build_placed("crate", _o(10.5, 6.5), 0.0, pad_y, false)
	_build_placed("lamp", _o(11.0, 9.0), 0.0, pad_y, false)
	target = Vector3(hub_e["pos"].x - 1.2, pad_y, hub_e["pos"].y + 1.2)
	cur_target = target
	dist = 24.0


## The old demo factory, used by the tests (`--starter`).
func _build_starter() -> void:
	var hub_e := _build_placed("hub", _o(13.5, 6.5), 0.0, pad_y, false)
	await _budget(0.34)
	var sm_e := _build_placed("smelter", _o(9, 9), 0.0, pad_y, false)
	var co_e := _build_placed("constructor", _o(9, 12), 0.0, pad_y, false)
	await _budget(0.38)
	var m1 := _build_placed("miner", _o(5.5, 9.35), 0.0, pad_y, false, {"product": "ironsand"})
	var m2 := _build_placed("miner", _o(5.5, 12.1), 0.0, pad_y, false, {"product": "copper_ore"})
	for p in [Vector2(10.6, 9.9), Vector2(7, 6), Vector2(15, 9), Vector2(14.6, 12.6)]:
		_build_placed("lamp", _o(p.x + 0.58, p.y + 0.5), 0.0, pad_y, false)
	_build_placed("laundry", _o(10.0, 5.5), 0.0, pad_y, false)
	# the starting conveyor lines, as real belts plugged into machine ports
	_link_belt(m1, 0, sm_e, 0)
	_link_belt(sm_e, 1, hub_e, 0)
	_link_belt(m2, 0, co_e, 0)
	_link_belt(co_e, 1, hub_e, 1)
	target = Vector3(_o(10.4, 9.4).x, pad_y, _o(10.4, 9.4).y)
	cur_target = target
	await _budget(0.42)


## Trees, palms, bushes and rocks across the island, as real (movable, choppable) objects.
func _plant_nature(rng: RandomNumberGenerator) -> void:
	var avoid := []
	for nd in nodes:
		avoid.append([nd["pos"], 1.3])
	avoid.append([harbour + Vector2(0.5, 0.5), 2.2])
	for e in placed:
		avoid.append([e["pos"], (e["obstacle"]["half"] as Vector2).length() + 0.5])
	var list := IL.nature(sample, avoid)
	var count := {}
	for i in range(list.size()):
		var it: Array = list[i]
		var p: Vector2 = it[1]
		_build_placed(it[0], p, rng.randf() * TAU, gy(p.x, p.y), false, {"var": it[2]})
		count[it[0]] = count.get(it[0], 0) + 1
		await _budget(0.45 + 0.33 * i / list.size())
	print("NATURE ", count)


func _add_nature(key: String, p: Vector2, v: int, rng: RandomNumberGenerator) -> Dictionary:
	return _build_placed(key, p, rng.randf() * TAU, gy(p.x, p.y), false, {"var": v})


func _dir_of(v: Vector2i) -> int:
	return [Vector2i(1, 0), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(0, -1)].find(v)


func _tiny(build: Callable) -> MeshInstance3D:
	var k := Kit.new()
	k.base_y = -1.0
	k.ao_floor = 1.0
	build.call(k)
	return k.commit(world)


func _make_life(rng: RandomNumberGenerator) -> void:
	for i in range(4):
		var crab := _tiny(func(k: Kit):
			k.ball(Vector3(0, 0.03, 0), 0.05, Color("#e0604a"), 0, Vector3(1.3, 0.6, 1.0))
			for s in [-1.0, 1.0]:
				k.ball(Vector3(0.06 * s, 0.03, 0.05), 0.02, Color("#f07a5a"))
				k.ball(Vector3(0.02 * s, 0.06, 0.03), 0.008, Color("#201820")))
		crabs.append({"g": _random_in(rng, 0.5, 0.555), "dir": rng.randf() * TAU, "t": rng.randf() * 3.0, "node": crab})
	for i in range(6):
		var col: Color = [Color("#ffe27a"), Color("#ff9ab8"), Color("#ffffff")][i % 3]
		var bf := Node3D.new()
		world.add_child(bf)
		var wings := []
		for s in [-1.0, 1.0]:
			var wp := Node3D.new()
			bf.add_child(wp)
			var wm := MeshInstance3D.new()
			var q := QuadMesh.new()
			q.size = Vector2(0.06, 0.05)
			wm.mesh = q
			var mat := StandardMaterial3D.new()
			mat.albedo_color = col
			mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			wm.material_override = mat
			wm.position = Vector3(0.03 * s, 0, 0)
			wm.rotation.x = -PI / 2.0
			wp.add_child(wm)
			wings.append([wp, s])
		butterflies.append({"g": _random_in(rng, 0.6, 1.0), "dir": rng.randf() * TAU, "t": rng.randf() * 3.0, "node": bf, "wings": wings})
	for i in range(4):
		var gl := Node3D.new()
		world.add_child(gl)
		var body := _tiny(func(k: Kit):
			k.ball(Vector3.ZERO, 0.05, Color("#ffffff"), 0, Vector3(1.0, 0.8, 2.0))
			k.ball(Vector3(0, 0.01, 0.1), 0.012, Color("#f2b830")))
		body.reparent(gl)
		var wings2 := []
		for s in [-1.0, 1.0]:
			var wp2 := Node3D.new()
			gl.add_child(wp2)
			var wk := Kit.new()
			wk.base_y = -1.0
			wk.ao_floor = 1.0
			wk.box(Vector3(0.12 * s, -0.005, 0), Vector3(0.24, 0.01, 0.07), Color("#f4f6fa"), 0, 0.004)
			wk.commit(wp2)
			wings2.append([wp2, s])
		gulls.append({"g": Vector2(rng.randf_range(-6, N + 4), rng.randf_range(-4, N + 2)), "v": Vector2(rng.randf_range(0.5, 1.0), rng.randf_range(-0.3, 0.3)), "ph": rng.randf() * TAU, "y": rng.randf_range(2.4, 3.6), "node": gl, "wings": wings2})
	for i in range(3):
		var f := _tiny(func(k: Kit): k.ball(Vector3.ZERO, 0.05, Color("#b8d8f0"), 7, Vector3(0.6, 0.6, 1.5)))
		fish.append({"g": _random_in(rng, 0.25, 0.42), "t": rng.randf() * 6.0, "node": f})
	for i in range(14):
		var ff := _tiny(func(k: Kit): k.ball(Vector3.ZERO, 0.025, Color("#fff4a0"), 8))
		fireflies.append({"g": _random_in(rng, 0.6, 1.0), "t": rng.randf() * 10.0, "node": ff})
	# rain: one multimesh of falling streaks around the camera target
	var rm := MultiMesh.new()
	rm.transform_format = MultiMesh.TRANSFORM_3D
	var streak := BoxMesh.new()
	streak.size = Vector3(0.012, 0.32, 0.012)
	rm.mesh = streak
	rm.use_custom_data = true
	rm.instance_count = 900
	for i in range(rm.instance_count):
		rm.set_instance_transform(i, Transform3D(Basis(Vector3.FORWARD, 0.12), Vector3(rng.randf_range(-22, 22), 0, rng.randf_range(-22, 22))))
		rm.set_instance_custom_data(i, Color(rng.randf(), rng.randf_range(0.8, 1.2), 0, 0))
	raindrops = MultiMeshInstance3D.new()
	raindrops.multimesh = rm
	var rmat := ShaderMaterial.new()
	var rsh := Shader.new()
	rsh.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform float amount = 0.0;
void vertex() {
	float fall = fract(TIME * 1.4 * INSTANCE_CUSTOM.y + INSTANCE_CUSTOM.x);
	VERTEX.y += 7.0 - fall * 7.5;
}
void fragment() {
	ALBEDO = vec3(0.85, 0.92, 1.0);
	ALPHA = 0.45 * amount;
}
"""
	rmat.shader = rsh
	raindrops.material_override = rmat
	raindrops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	raindrops.visible = false
	world.add_child(raindrops)


func _random_in(rng: RandomNumberGenerator, lo: float, hi: float) -> Vector2:
	# around the start meadow, so there's always life where you begin
	var c := Vector2(PAD.position) + Vector2(PAD.size) * 0.5
	for i in range(400):
		var g := c + Vector2(rng.randf_range(-16, 16), rng.randf_range(-16, 16))
		if g.x < 1 or g.y < 1 or g.x > N - 1 or g.y > N - 1:
			continue
		var e: float = sample.call(g.x, g.y)
		if e > lo and e < hi:
			return g
	return Vector2(N / 2.0, N / 2.0)


# ======================================================================
# Update
# ======================================================================
func _process(dt: float) -> void:
	if not loaded:
		return
	t += dt
	if auto_sky:
		_advance_sky(dt)
	else:
		var tm: float = TIMES[time_i][1]
		if tm < 0.0:
			tod = fmod(tod + dt / 120.0, 1.0)
		else:
			var diff := fposmod(tm - tod + 0.5, 1.0) - 0.5
			tod = fposmod(tod + diff * (1.0 - exp(-dt * 1.8)), 1.0)
	var w: String = WEATHERS[weather_i]
	rain = move_toward(rain, 1.0 if w == "Rain" or w == "Storm" else 0.0, dt * 0.7)
	mist = move_toward(mist, 1.0 if w == "Mist" or w == "Storm" else 0.0, dt * 0.5)
	water = 0.455 + 0.025 * sin(t * TAU / 70.0) + (0.008 if w == "Storm" else 0.0)
	if tide_pin >= 0.0:
		water = tide_pin
	_update_camera(dt)
	_update_sky()
	SH.set_all("rain", rain)
	SH.set_all("water", water)
	SH.set_all("glow", clampf(night * 1.3, 0.0, 1.0))
	water_node.position = Vector3(snappedf(cur_target.x, 4.0), (water - W4.BASE_E) * W4.Y_SCALE, snappedf(cur_target.z, 4.0))
	for gm in grass_mats:
		(gm as ShaderMaterial).set_shader_parameter("centre", Vector2(cur_target.x, cur_target.z))
	_goal_cool -= dt
	if _goal_dirty and _goal_cool <= 0.0:
		_goal_dirty = false
		_goal_cool = 0.25
		_refresh_goal()
	_update_bubble()
	_update_debris(dt)
	if info_sheet != null and info_sheet.visible:
		_info_t -= dt
		if info_for == null or not placed.has(info_for):
			_close_overlays()
		elif _info_t <= 0.0:
			_info_t = 0.5
			_fill_info()
	if _save_t > 0.0:
		_save_t -= dt
		if _save_t <= 0.0:
			_save_game()
	_autosave_t += dt
	if _autosave_t > 20.0:
		_autosave_t = 0.0
		if factory != null and factory.dirty:
			factory.dirty = false
			_save_game()
	if Engine.get_process_frames() % 3 == 0:
		for e in placed:
			if e["key"] == "harvester" and (placer == null or placer.editing != e):
				var pv: Node3D = e["pivot"]
				pv.position.y = water_y() - 0.02   # kelp rafts ride the tide
	_animate(dt)
	_update_life(dt)
	_update_puffs(dt)
	_update_place_arrow(dt)
	if desktop and loaded:
		_desktop_keys(dt)
	_update_overview(dt)
	if unlock_card != null:
		_unlock_t -= dt
		if _unlock_t <= 0.0:
			_hide_unlocked()
	_update_rain()
	for th in thumbs:
		if is_instance_valid(th):
			th.rotate_y(dt * 0.7)
	if _confirm_new > 0.0:
		_confirm_new -= dt
		if _confirm_new <= 0.0 and new_btn:
			new_btn.text = "Start over"
	if toast_t > 0.0:
		toast_t -= dt
		toast.modulate.a = clampf(toast_t / 0.4, 0.0, 1.0)
	if drawer_open != "" and drawer_fade != null:
		drawer_fade.queue_redraw()
	if Engine.get_process_frames() % 15 == 0:
		if tide_btn:
			tide_btn.get_meta("icon").queue_redraw()
		for b in dock_buttons.values():
			b.get_meta("icon").queue_redraw()


# --- the sky runs by itself -------------------------------------------------------
## Days are long and nights short; the weather drifts between clear spells and
## the odd shower, mist or (rarely) a storm. Tests and screenshots pin it.
const DAY_SECONDS := 600.0      # sunrise to sunset
const NIGHT_SECONDS := 150.0
var auto_sky := true
var _weather_t := 300.0


func _advance_sky(dt: float) -> void:
	var day := tod > 0.22 and tod < 0.8
	var speed := (0.58 / DAY_SECONDS) if day else (0.42 / NIGHT_SECONDS)
	tod = fmod(tod + dt * speed, 1.0)
	_weather_t -= dt
	if _weather_t <= 0.0:
		var r := randf()
		var next := 0
		if WEATHERS[weather_i] == "Clear":
			next = 1 if r < 0.45 else (2 if r < 0.85 else 3)
		weather_i = next   # anything other than clear always clears up again
		if WEATHERS[weather_i] == "Storm":
			_weather_t = randf_range(50.0, 90.0)
		elif WEATHERS[weather_i] == "Clear":
			_weather_t = randf_range(240.0, 480.0)
		else:
			_weather_t = randf_range(90.0, 180.0)


func _pitch_for(v: float) -> float:
	return deg_to_rad(lerpf(10.0, 64.0, v))


func _update_camera(dt: float) -> void:
	if touches.is_empty() and pan_vel.length() > 0.001:
		target += pan_vel * dt
		pan_vel *= exp(-dt * 4.0)
	target.x = clampf(target.x, 0.0, float(N))
	target.z = clampf(target.z, 0.0, float(N))
	dist = clampf(dist, 6.0, MAX_DIST)
	var k := 1.0 - exp(-dt * 9.0)
	cur_target = cur_target.lerp(target, k)
	cur_yaw = lerp_angle(cur_yaw, yaw, k)
	cur_dist = lerpf(cur_dist, dist, k)
	cur_pitch = lerp_angle(cur_pitch, _pitch_for(view), k)
	var back := Vector3(sin(cur_yaw) * cos(cur_pitch), sin(cur_pitch), cos(cur_yaw) * cos(cur_pitch))
	cam.look_at_from_position(cur_target + back * cur_dist, cur_target, Vector3.UP)
	sun.directional_shadow_max_distance = (cur_dist + 18.0) * (0.7 if safe_mode else 1.0)


var _sky_key := Vector3(-1, -1, -1)


func _update_sky() -> void:
	var key := Vector3(snappedf(tod, 0.004), snappedf(rain, 0.02), snappedf(mist, 0.02))
	var sky_dirty := key != _sky_key
	_sky_key = key
	var day := smoothstep(0.2, 0.3, tod) * (1.0 - smoothstep(0.74, 0.84, tod))
	night = 1.0 - day
	var a := clampf((tod - 0.22) / 0.58, 0.0, 1.0) * PI
	var el := deg_to_rad(8.0 + 50.0 * sin(a))
	var az := lerpf(deg_to_rad(-100.0), deg_to_rad(100.0), a / PI)
	var dir := Vector3(sin(az) * cos(el), sin(el), cos(az) * cos(el))
	if day < 0.5:
		dir = Vector3(-0.4, 0.75, 0.5).normalized()
	sun.look_at_from_position(cur_target + dir * 30.0, cur_target, Vector3.UP)
	var noon := clampf(1.0 - absf(tod - 0.5) / 0.27, 0.0, 1.0)
	var golden := (1.0 - noon) * day
	sun.light_color = Color("#ffb878").lerp(Color("#fff6e8"), noon).lerp(Color("#8ea4f0"), night)
	sun.light_energy = lerpf(0.75, 1.25, day) * (1.0 - 0.45 * rain) * (1.0 - 0.25 * mist)
	var top := Color("#5ea6e6").lerp(Color("#7a8ad0"), golden * 0.6).lerp(Color("#22336a"), night)
	var hor := Color("#cfe9f6").lerp(Color("#ffb880"), golden * 1.2).lerp(Color("#3d5490"), night)
	var grey := Color("#9aa6b8").lerp(Color("#2c3650"), night)
	top = top.lerp(grey, rain * 0.75)
	hor = hor.lerp(grey.lightened(0.15), maxf(rain * 0.7, mist * 0.6))
	if sky_dirty:
		sky_mat.sky_top_color = top
		sky_mat.sky_horizon_color = hor
		# below the horizon matches the hazy far sea, so sea and sky meet softly
		sky_mat.ground_horizon_color = hor
		sky_mat.ground_bottom_color = hor
		sky_mat.sky_curve = 0.12
	env.ambient_light_energy = lerpf(0.85, 0.75, day) * (1.0 - golden * 0.25)
	env.fog_light_color = hor
	env.fog_density = 0.0025 + mist * 0.03 + rain * 0.008
	env.fog_aerial_perspective = 0.15 + mist * 0.45
	lights = lights.filter(func(L): return is_instance_valid(L["halo"]))
	for L in lights:
		var e: float = night
		if L.get("always", false):
			e = maxf(e, 0.35 + 0.08 * sin(t * 11.0))
		if L.get("beacon", false):
			e *= 0.85 + 0.15 * sin(t * 1.5)
		var hm: StandardMaterial3D = (L["halo"] as MeshInstance3D).material_override
		var pm: StandardMaterial3D = (L["pool"] as MeshInstance3D).material_override
		hm.albedo_color.a = e * 0.85
		pm.albedo_color.a = e * 0.45
		(L["halo"] as MeshInstance3D).visible = e > 0.01
		(L["pool"] as MeshInstance3D).visible = e > 0.01


func _animate(dt: float) -> void:
	for a in anims:
		if not is_instance_valid(a["node"]):
			continue
		var own = a.get("owner")
		if own != null and own.has("m") and not own["m"]["working"]:
			continue   # idle machines stand still
		if a["kind"] == "axle":
			var sh: Dictionary = a["shaft"]
			(a["node"] as Node3D).rotate_object_local(Vector3.RIGHT, 5.0 * float(sh.get("s", 0.0)) * dt)
			continue
		if own != null and own["key"] == "tidemill":
			(a["node"] as Node3D).rotate(a["axis"], a["speed"] * (0.4 + 0.6 * tide01()) * dt)
			continue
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
			"flap":
				n.rotation = Vector3(sin(t * a["speed"]) * a["amp"] * 0.6, sin(t * a["speed"] * 0.7) * a["amp"], 0)
			"bob":
				n.position = a["base"] + Vector3(0, sin(t * a["speed"]) * a["amp"], 0)
				n.rotation.z = sin(t * a["speed"] * 0.8) * 0.04
	if factory != null:
		factory.step(dt)
		factory.update_visuals()


func _along3(pts: Array, s: float) -> Vector3:
	var rem := s
	for i in range(pts.size() - 1):
		var L: float = (pts[i + 1] - pts[i]).length()
		if rem <= L or i == pts.size() - 2:
			return (pts[i] as Vector3).lerp(pts[i + 1], clampf(rem / maxf(L, 0.001), 0.0, 1.0))
		rem -= L
	return pts[pts.size() - 1]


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
			var ng: Vector2 = c["g"] + Vector2(cos(c["dir"]), sin(c["dir"])) * dt * 0.3
			var e: float = sample.call(ng.x, ng.y)
			if e > 0.49 and e < 0.56:
				c["g"] = ng
			else:
				c["dir"] += PI * 0.7
		var cn: Node3D = c["node"]
		cn.position = Vector3(c["g"].x, gy(c["g"].x, c["g"].y) + absf(sin(c["t"] * 14.0)) * 0.01, c["g"].y)
		cn.rotation.y = -c["dir"] + PI / 2.0
	for b in butterflies:
		b["t"] += dt
		b["dir"] += sin(b["t"] * 1.3) * dt * 1.8
		var ng2: Vector2 = b["g"] + Vector2(cos(b["dir"]), sin(b["dir"])) * dt * 0.45
		if sample.call(ng2.x, ng2.y) > 0.58:
			b["g"] = ng2
		else:
			b["dir"] += PI
		var bn: Node3D = b["node"]
		bn.visible = night < 0.6 and rain < 0.5
		bn.position = Vector3(b["g"].x, gy(b["g"].x, b["g"].y) + 0.35 + sin(b["t"] * 2.5) * 0.1, b["g"].y)
		bn.rotation.y = -b["dir"]
		for wg in b["wings"]:
			(wg[0] as Node3D).rotation.z = wg[1] * (0.3 + sin(b["t"] * 18.0) * 0.9)
	for g in gulls:
		g["g"] += g["v"] * dt
		g["ph"] += dt * 5.0
		if g["g"].x > N + 8:
			g["g"].x = -10
		var gn: Node3D = g["node"]
		gn.position = Vector3(g["g"].x, g["y"] + sin(g["ph"] * 0.3) * 0.2, g["g"].y)
		gn.rotation.y = -atan2(g["v"].y, g["v"].x) + PI / 2.0
		for wg in g["wings"]:
			(wg[0] as Node3D).rotation.z = wg[1] * sin(g["ph"]) * 0.5
	for f in fish:
		f["t"] += dt
		var ph := fmod(f["t"], 7.0)
		var fnode: Node3D = f["node"]
		fnode.visible = ph < 1.0
		if fnode.visible:
			var k := ph
			fnode.position = Vector3(f["g"].x + k * 0.5, (water - W4.BASE_E) - 0.05 + sin(k * PI) * 0.35, f["g"].y)
			fnode.rotation = Vector3(-cos(k * PI) * 0.9, PI / 2.0, 0)
	for ff in fireflies:
		ff["t"] += dt
		var fn: Node3D = ff["node"]
		fn.visible = night > 0.5
		if fn.visible:
			var g2: Vector2 = ff["g"] + Vector2(sin(ff["t"] * 0.4), cos(ff["t"] * 0.33)) * 0.6
			fn.position = Vector3(g2.x, gy(g2.x, g2.y) + 0.3 + sin(ff["t"] * 1.3) * 0.15, g2.y)
			fn.scale = Vector3.ONE * (0.6 + 0.4 * sin(ff["t"] * 3.0 + g2.x))


func _update_puffs(dt: float) -> void:
	emitters = emitters.filter(func(e): return typeof(e[0]) != TYPE_OBJECT or is_instance_valid(e[0]))
	for src in emitters:
		src[2] -= dt
		if src[2] <= 0.0:
			src[2] = randf_range(0.35, 0.6) if src[1] else randf_range(0.9, 1.8)
			var s := Sprite3D.new()
			s.texture = puff_tex
			s.billboard = BaseMaterial3D.BILLBOARD_ENABLED
			s.shaded = false
			s.transparent = true
			s.pixel_size = 0.006
			s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			world.add_child(s)
			var sp0: Vector3 = (src[0] as Node3D).global_position if src[0] is Node3D else src[0]
			puffs.append({"s": s, "p": sp0, "age": 0.0, "smoke": src[1], "life": 3.2 if src[1] else 1.6})
	var keep := []
	for p in puffs:
		p["age"] += dt
		var s: Sprite3D = p["s"]
		if p["age"] > p["life"]:
			s.queue_free()
			continue
		var k: float = p["age"] / p["life"]
		p["p"] += Vector3(0.12 + 0.08 * sin(p["age"] * 1.7), 0.32 * (1.0 - k * 0.4), 0.04) * dt
		s.position = p["p"]
		s.pixel_size = lerpf(0.005, 0.016, k) if p["smoke"] else lerpf(0.004, 0.011, k)
		var base := Color(0.86, 0.85, 0.88) if p["smoke"] else Color(1, 1, 1)
		var lit := lerpf(1.0, 0.45, night)
		s.modulate = Color(base.r * lit, base.g * lit, base.b * lit, (1.0 - k) * (0.75 if p["smoke"] else 0.6) * smoothstep(0.0, 0.08, k))
		keep.append(p)
	puffs = keep


func _update_rain() -> void:
	raindrops.visible = rain > 0.02
	if raindrops.visible:
		raindrops.position = Vector3(snappedf(cur_target.x, 2.0), pad_y, snappedf(cur_target.z, 2.0))
		(raindrops.material_override as ShaderMaterial).set_shader_parameter("amount", rain)


## If the frame rate dips, render the 3D a little smaller (UI stays sharp).
var _perf_t := 0.0
var _perf_low := 0


func _adapt_quality(dt: float) -> void:
	_perf_t += dt
	if _perf_t < 1.5:
		return
	_perf_t = 0.0
	var fps := Engine.get_frames_per_second()
	var vp := get_viewport()
	if fps < 50.0:
		_perf_low += 1
		if _perf_low >= 2 and vp.scaling_3d_scale > 0.62:
			vp.scaling_3d_scale = maxf(0.6, vp.scaling_3d_scale - 0.1)
			_perf_low = 0
	else:
		_perf_low = 0


# ======================================================================
# UI — minimal floating controls
# ======================================================================
func _fonts() -> void:
	var m = load("res://assets/fonts/Fredoka-Medium.woff2")
	var b = load("res://assets/fonts/Fredoka-SemiBold.woff2")
	font_m = m if m is Font else ThemeDB.fallback_font
	font_b = b if b is Font else font_m


## Make a label a soft, centred pill (for messages and hints). Labels never
## take touches, so the map keeps working underneath.
func _pill(l: Label) -> void:
	var sb := _soft(Color(1, 1, 1, 0.88), 14, 3)
	sb.content_margin_left = 12
	sb.content_margin_right = 12
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	l.add_theme_stylebox_override("normal", sb)
	l.anchor_left = 0.5
	l.anchor_right = 0.5
	l.offset_left = 0
	l.offset_right = 0
	l.grow_horizontal = Control.GROW_DIRECTION_BOTH
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	l.remove_theme_constant_override("outline_size")


func _soft(bg: Color, radius: int, shadow: int = 6) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.corner_detail = 10
	s.shadow_color = Color(0.1, 0.15, 0.2, 0.18)
	s.shadow_size = shadow
	s.shadow_offset = Vector2(0, 2)
	s.set_content_margin_all(6)
	s.anti_aliasing = true
	return s


# --- panels that follow the phone's screen corners ----------------------------
## A panel sitting in a screen corner gets that corner rounded concentric with
## the screen (radius = screen radius - gap); its other corners stay small.
var corner_r := 30.0         # screen corner radius in UI units
var corner_src := "guess"    # phone / manual / guess
var corner_px := -1          # what the phone reported, in screen pixels
var corner_manual := -1.0    # player's own value (-1 = automatic)
var corner_dbg := ""         # how far asking the phone got (shown in the Menu)
var corner_info: Label
var corner_slider: HSlider
var _corner_ui_lock := false
var _corner_boxes := []      # [StyleBoxFlat, outer corners, inner radius, panel]


## inset(m) moves the panel to sit m units from its screen edges; height > 0
## fixes the panel's short side (bars), otherwise its current size is used.
func _corner_box(bg: Color, outer: Array, inner_r: float, panel: Control, inset: Callable, height: float = 0.0, shadow: int = 6) -> StyleBoxFlat:
	var sb := _soft(bg, int(inner_r), shadow)
	sb.set_content_margin_all(10)
	_corner_boxes.append([sb, outer, inner_r, panel, inset, height])
	panel.resized.connect(_apply_corners)
	return sb


var bar_top := BAR_TOP      # where the bottom bar's top edge is now (it moves in on very round phones)


func drawer_top() -> float:
	return bar_top + 8.0 + 128.0


func top_panels_bottom() -> float:
	var b := EDGE + 70.0
	for cb in _corner_boxes:
		var pnl: Control = cb[3]
		if ("tl" in cb[1] or "tr" in cb[1]) and pnl.is_inside_tree():
			b = maxf(b, pnl.get_global_rect().end.y)
	if left_col != null:
		b = maxf(b, left_col.get_global_rect().end.y)
	return b


## Everything that sits relative to the bars and the top panels.
func _layout() -> void:
	if drawer:
		drawer.offset_bottom = -(bar_top + 8)
		drawer.offset_top = -drawer_top()
	if view_slider_box:
		view_slider_box.offset_top = -(bar_top + 230)
		view_slider_box.offset_bottom = -(bar_top + 14)
	for tool in [placer, belt_tool, shaft_tool]:
		if tool != null and tool.hint != null:
			tool.hint.offset_top = -(bar_top + 34)
			tool.hint.offset_bottom = -(bar_top + 8)
	var tb := top_panels_bottom()
	if toast:
		toast.offset_top = tb + 12.0
	if menu_panel:
		menu_panel.offset_top = tb + 8.0
	if stores_sheet:
		stores_sheet.offset_top = tb + 8.0
	if info_sheet:
		info_sheet.offset_bottom = -(bar_top + 8)
	if machine_ui:
		machine_ui.panel.offset_bottom = -(bar_top + 8)
	if desktop:
		_desktop_layout()
	_refresh_undo()


func _apply_corners() -> void:
	for cb in _corner_boxes:
		var sb: StyleBoxFlat = cb[0]
		var outer: Array = cb[1]
		var inner: float = cb[2]
		var panel: Control = cb[3]
		var short: float = cb[5] if cb[5] > 0.0 else minf(panel.size.x, panel.size.y)
		if short <= 1.0:
			short = 80.0
		# concentric: radius = screen radius - gap. If the panel is too short for
		# that radius, it moves further in from the corner (still concentric).
		var m := maxf(EDGE, corner_r - short * 0.5)
		(cb[4] as Callable).call(m)
		if cb[5] > 0.0:
			bar_top = m + BAR_H
		var r := clampf(corner_r - m, inner, maxf(inner, short * 0.5))
		var ri := int(round(r))
		var ii := int(round(inner))
		sb.corner_radius_top_left = ri if "tl" in outer else ii
		sb.corner_radius_top_right = ri if "tr" in outer else ii
		sb.corner_radius_bottom_left = ri if "bl" in outer else ii
		sb.corner_radius_bottom_right = ri if "br" in outer else ii
		sb.corner_detail = 16
		# keep the content clear of a big curve
		var extra := (r - inner) * 0.3
		var m_l := 10.0 + (extra if ("tl" in outer or "bl" in outer) else 0.0)
		var m_r := 10.0 + (extra if ("tr" in outer or "br" in outer) else 0.0)
		if absf(sb.content_margin_left - m_l) > 0.5 or absf(sb.content_margin_right - m_r) > 0.5:
			sb.content_margin_left = m_l
			sb.content_margin_right = m_r
	_layout()
	if corner_info != null:
		var src_txt: String = {"phone": "read from your phone", "manual": "set by you", "guess": "a guess (phone: %s)" % corner_dbg}[corner_src]
		var px_txt := (" (%d px)" % corner_px) if corner_px > 0 else ""
		corner_info.text = "Screen corners: %d%s, %s. Slide until the panel corners run parallel to the screen's." % [int(round(corner_r)), px_txt, src_txt]
		_corner_ui_lock = true
		corner_slider.value = corner_r
		_corner_ui_lock = false
	if corner_mask:
		corner_mask.queue_redraw()


## The bottom bar shared by the dock and the placing / conveyor tools: both
## bottom corners follow the screen. Returns [panel, row].
func _bar_panel() -> Array:
	var bar := PanelContainer.new()
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.anchor_left = 0.0
	bar.anchor_right = 1.0
	bar.offset_left = EDGE
	bar.offset_right = -EDGE
	bar.offset_top = -BAR_TOP
	bar.offset_bottom = -EDGE
	bar.add_theme_stylebox_override("panel", _corner_box(Color(1, 1, 1, 0.76), ["bl", "br"], 22.0, bar, func(m: float):
		bar.offset_bottom = -m
		bar.offset_top = -(m + BAR_H)
		if desktop and is_wide():
			return   # on a wide screen the bar is centred and capped (_desktop_layout)
		bar.offset_left = m
		bar.offset_right = -m, BAR_H, 8))
	bar.visible = false
	ui.add_child(bar)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	bar.add_child(row)
	return [bar, row]


## A round icon button without its own plate (for icons inside a panel).
func _icon_button(size: float, draw_icon: Callable, cb: Callable) -> Button:
	var b := _round_button(size, draw_icon, cb)
	var r := int(size / 2.0)
	b.add_theme_stylebox_override("normal", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("hover", StyleBoxEmpty.new())
	b.add_theme_stylebox_override("pressed", _soft(Color("#dff3ef"), r, 0))
	b.add_theme_stylebox_override("hover_pressed", _soft(Color("#dff3ef"), r, 0))
	return b


## Ask Android how round the screen corners are (Android 12+). -1 if it can't say.
## Guarded: if a previous start died during this, it is never tried again.
func _phone_corner_px() -> int:
	if OS.get_name() != "Android":
		corner_dbg = "not Android"
		return -1
	if not Engine.has_singleton("AndroidRuntime"):
		corner_dbg = "no AndroidRuntime"
		return -1
	var probe := "user://corner_probe.txt"
	if FileAccess.file_exists(probe):
		corner_dbg = "skipped (it failed before)"
		return -1
	var f := FileAccess.open(probe, FileAccess.WRITE)
	if f:
		f.store_string("probing")
		f.close()
	var best := -1
	corner_dbg = "no runtime"
	var rt = Engine.get_singleton("AndroidRuntime")
	var act = rt.getActivity() if rt != null else null
	if act != null:
		corner_dbg = "no window"
	var win = act.getWindow() if act != null else null
	if win != null:
		corner_dbg = "no view"
	var dv = win.getDecorView() if win != null else null
	if dv != null:
		corner_dbg = "no insets"
	var ins = dv.getRootWindowInsets() if dv != null else null
	if ins != null:
		corner_dbg = "no corners"
		for pos in [0, 1, 2, 3]:   # RoundedCorner.POSITION_TOP_LEFT .. BOTTOM_LEFT
			var rc = ins.getRoundedCorner(pos)
			if rc != null:
				var rad = rc.getRadius()
				if rad != null and int(rad) > best:
					best = int(rad)
					corner_dbg = "ok"
	DirAccess.remove_absolute(probe)
	return best


func _detect_corner() -> void:
	if _args.has("corner"):
		corner_r = float(_args["corner"])
		corner_src = "manual"
	elif corner_manual >= 0.0:
		corner_r = corner_manual
		corner_src = "manual"
	else:
		corner_px = _phone_corner_px()
		if corner_px > 0:
			corner_r = corner_px / _ui_scale()
			corner_src = "phone"
		else:
			corner_r = 30.0
			corner_src = "guess"
	_apply_corners()


var settings_path := "user://settings.cfg"
var corner_auto_btn: Button


func _load_settings() -> void:
	if no_save and not _args.has("settingstest"):
		return
	var cf := ConfigFile.new()
	if cf.load(settings_path) == OK:
		corner_manual = float(cf.get_value("ui", "corner", -1.0))
		haptics = bool(cf.get_value("ui", "haptics", true))
		goal_collapsed = bool(cf.get_value("ui", "goal_folded", false))
		text_scale = TEXT_LARGE if bool(cf.get_value("ui", "large_text", false)) else 1.0
		ui_size = float(cf.get_value("ui", "ui_size", 1.0))
		if sound:
			sound.sfx_vol = float(cf.get_value("sound", "effects", 0.8))
			sound.amb_vol = float(cf.get_value("sound", "ambience", 0.6))
			sound.apply_volumes()
			if sfx_slider:
				sfx_slider.set_value_no_signal(sound.sfx_vol)
				amb_slider.set_value_no_signal(sound.amb_vol)
		if text_scale != 1.0:
			_apply_text_scale()
		if text_btn:
			text_btn.set_pressed_no_signal(text_scale != 1.0)
		_refresh_goal()
		if haptics_btn:
			haptics_btn.set_pressed_no_signal(haptics)


func _save_settings() -> void:
	if no_save and not _args.has("settingstest"):
		return
	var cf := ConfigFile.new()
	cf.set_value("ui", "corner", corner_manual)
	cf.set_value("ui", "haptics", haptics)
	cf.set_value("ui", "goal_folded", goal_collapsed)
	cf.set_value("ui", "large_text", text_scale != 1.0)
	cf.set_value("ui", "ui_size", ui_size)
	if sound:
		cf.set_value("sound", "effects", sound.sfx_vol)
		cf.set_value("sound", "ambience", sound.amb_vol)
	cf.save(settings_path)


## Screenshot aid (--corner=N): blacks out what lies outside the phone's corners.
var corner_mask: Control


func _draw_corner_mask() -> void:
	var sz := corner_mask.size
	var r := corner_r
	for c in [[Vector2(r, r), PI, Vector2(0, 0)], [Vector2(sz.x - r, r), -PI / 2.0, Vector2(sz.x, 0)],
			[Vector2(sz.x - r, sz.y - r), 0.0, Vector2(sz.x, sz.y)], [Vector2(r, sz.y - r), PI / 2.0, Vector2(0, sz.y)]]:
		var pts := PackedVector2Array([c[2]])
		for i in range(13):
			var a: float = c[1] + i * (PI / 2.0) / 12.0
			pts.append(c[0] + Vector2(cos(a), sin(a)) * r)
		corner_mask.draw_colored_polygon(pts, Color.BLACK)


# --- one text style for every panel -------------------------------------------------
const TEAL := Color("#2f6f6a")
const INK_DARK := Color("#2f3d44")
const INK_BODY := Color("#3d4a52")
const INK_SOFT := Color("#5a7478")
const INK_MUTED := Color("#6f8a8c")
const RED_SOFT := Color("#c0605a")
const TS := {
	"title": [15, TEAL, true],       # the big name on a card or sheet
	"head": [13, TEAL, true],        # section headings, bubble titles
	"body": [12, INK_BODY, false],
	"strong": [12, INK_DARK, true],  # numbers and emphasis
	"small": [10, INK_SOFT, false],  # explanations
	"caption": [9, INK_MUTED, true], # labels under icons, small headings
	"card": [11, INK_DARK, true],    # names on drawer cards
	"hint": [11, TEAL, true],        # pill hints and messages
}


var sound                    # sound.gd: the sea, gulls, effects
var sfx_slider: HSlider
var amb_slider: HSlider


# ---------------------------------------------------------------------------
# On a PC: a landscape window, a floor on how small the UI gets, bars and
# panels that don't stretch across a wide screen, keys and mouse buttons.
# ---------------------------------------------------------------------------
var desktop := false
var phone_only := []         # settings that only mean something on a phone
var ui_size := 1.0           # PC: Small 0.85, Normal 1, Large 1.2 (Settings)
var ui_size_row: HBoxContainer
var controls_box: VBoxContainer
var _rclick := Vector2(-1, -1)
var _rmoved := 0.0
const WIDE_BAR := 400.0
const WIDE_CARD := 360.0


func _setup_desktop() -> void:
	var win := get_window()
	if win.size.x < win.size.y and not _args.has("desktop"):
		var scr := DisplayServer.screen_get_size()
		win.size = Vector2i(mini(1600, int(scr.x * 0.85)), mini(900, int(scr.y * 0.85)))
		win.position = (scr - win.size) / 2
	win.size_changed.connect(_desktop_scale)
	for c in phone_only:
		(c as Control).visible = false
	ui_size_row.visible = true
	controls_box.visible = true
	for b in ui_size_row.get_children():
		if b is Button:
			(b as Button).set_pressed_no_signal(absf(float(b.get_meta("val")) - ui_size) < 0.01)
	haptics = false
	corner_r = 0.0          # a monitor's corners are square
	corner_src = "manual"
	_desktop_scale()
	_apply_corners()


## Never let the UI get smaller than 1.25 screen pixels per unit.
func _desktop_scale() -> void:
	var vs := Vector2(get_window().size)
	var auto := minf(vs.x / 360.0, vs.y / 640.0)
	get_tree().root.content_scale_factor = maxf(1.0, 1.25 / maxf(auto, 0.01)) * ui_size
	_layout.call_deferred()


func is_wide() -> bool:
	if not desktop:
		return false
	var vs := get_viewport().get_visible_rect().size
	return vs.x > vs.y * 1.15


var _in_desktop_layout := false


## Set a control's horizontal anchors and offsets, only if they change (changing
## them fires resize signals that lay things out again).
func _hbox(c: Control, a0: float, a1: float, o0: float, o1: float) -> void:
	if c == null:
		return
	if c.anchor_left != a0:
		c.anchor_left = a0
	if c.anchor_right != a1:
		c.anchor_right = a1
	if absf(c.offset_left - o0) > 0.01:
		c.offset_left = o0
	if absf(c.offset_right - o1) > 0.01:
		c.offset_right = o1


func _desktop_layout() -> void:
	if _in_desktop_layout:
		return
	_in_desktop_layout = true
	var wide := is_wide()
	var bars := [dock]
	for tool in [placer, belt_tool, shaft_tool]:
		if tool != null and tool.bar != null:
			bars.append(tool.bar)
	for b in bars:
		if b == null:
			continue
		if wide:
			var w := maxf(WIDE_BAR, (b as Control).get_combined_minimum_size().x + 24.0)
			_hbox(b, 0.5, 0.5, -w * 0.5, w * 0.5)
		else:
			_hbox(b, 0.0, 1.0, EDGE, -EDGE)
	if wide:
		_hbox(drawer, 0.5, 0.5, -330.0, 330.0)
	else:
		_hbox(drawer, 0.0, 1.0, EDGE, -EDGE)
	for pnl in [machine_ui.panel if machine_ui else null, info_sheet]:
		if wide:
			_hbox(pnl, 1.0, 1.0, -(WIDE_CARD + EDGE), -EDGE)
		else:
			_hbox(pnl, 0.0, 1.0, EDGE, -EDGE)
	if stores_sheet:
		if wide:
			_hbox(stores_sheet, 0.0, 0.0, EDGE, EDGE + 420.0)
		else:
			_hbox(stores_sheet, 0.0, 1.0, EDGE, -EDGE)
	_in_desktop_layout = false


## PC wording for phone words in hints and toasts.
func say(s: String) -> String:
	if not desktop:
		return s
	return s.replace("Tap ", "Click ").replace("tap ", "click ").replace("Tap it", "Click it").replace("tap it", "click it") \
		.replace("Lift your finger", "Let go").replace("lift your finger", "let go").replace("finger", "mouse").replace("Drag to slide, tap to jump", "Drag to slide, click to jump")


## Esc (or a short right-click): cancel the tool, else close a panel, else deselect.
func escape() -> void:
	if placer != null and placer.active:
		placer.cancel()
	elif belt_tool != null and belt_tool.active:
		if belt_tool.phase != "idle":
			belt_tool._discard()
		else:
			belt_tool.end()
	elif shaft_tool != null and shaft_tool.active:
		shaft_tool.end()
	elif machine_ui != null and machine_ui.is_open():
		machine_ui.close()
	elif drawer_open != "":
		_close_drawer()
	elif (menu_panel != null and menu_panel.visible) or (stores_sheet != null and stores_sheet.visible) or (info_sheet != null and info_sheet.visible) or unlock_card != null:
		_close_overlays()
	elif sel != null:
		_deselect()


## Keys and the extra mouse buttons (true if the event was used).
func _desktop_input(ev: InputEvent) -> bool:
	if ev is InputEventKey and ev.pressed and not ev.echo:
		var k: int = ev.physical_keycode
		if k == KEY_ESCAPE:
			escape()
			return true
		if k == KEY_F11:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
			return true
		if k == KEY_Z and ev.ctrl_pressed:
			undo()
			return true
		if k == KEY_TAB:
			_toggle_stores()
			return true
		if placer != null and placer.active:
			if k == KEY_R:
				placer.rotate_step(1.0)
				return true
			if k == KEY_ENTER or k == KEY_KP_ENTER:
				placer.confirm()
				return true
		if belt_tool != null and belt_tool.active and (k == KEY_ENTER or k == KEY_KP_ENTER):
			belt_tool.build()
			return true
		if (k == KEY_DELETE or k == KEY_BACKSPACE) and sel != null and remove_btn.visible:
			remove_btn.pressed.emit()
			return true
		var cats := ["extract", "process", "logistics", "power", "decor"]
		if k >= KEY_1 and k <= KEY_5 and dock != null and dock.visible:
			_on_dock(cats[k - KEY_1])
			return true
	if ev is InputEventMouseButton and ev.button_index == MOUSE_BUTTON_RIGHT:
		if ev.pressed:
			_rclick = ev.position
			_rmoved = 0.0
		elif _rmoved < 6.0 and _rclick.x >= 0.0:
			escape()
		return false
	if ev is InputEventMouseMotion:
		if ev.button_mask == 0:
			_desktop_hover(ev.position)
		if ev.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_rmoved += ev.relative.length()
		if ev.button_mask & MOUSE_BUTTON_MASK_MIDDLE:
			target += _pan_by(ev.relative)   # pans even while placing
			return true
	return false


## Mouse over the world (no button held): the ghost follows it while placing;
## otherwise the building under it gets an outline and a little tooltip.
var hover_tip: Label
var hover_ring: MeshInstance3D
var hover_e = null


func _desktop_hover(pos: Vector2) -> void:
	if placer != null and placer.active and placer.editing == null:
		var hit := _screen_to_ground(pos)
		placer.raw = Vector2(hit.x, hit.z)
		placer._update()
		_set_hover(null, pos)
		return
	if _active_tool() != null or drawer_open != "":
		_set_hover(null, pos)
		return
	var e = _placed_at(pos)
	if e != null and e["key"] in PL.NATURE:
		e = null
	_set_hover(e, pos)


func _set_hover(e, pos: Vector2) -> void:
	if hover_tip == null:
		hover_tip = _t("strong")
		_pill(hover_tip)
		hover_tip.visible = false
		ui.add_child(hover_tip)
		hover_ring = MeshInstance3D.new()
		hover_ring.mesh = PlaneMesh.new()
		var m := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = PL.OUTLINE_SHADER
		m.shader = sh
		m.set_shader_parameter("tint", Color("#ffffff"))
		hover_ring.material_override = m
		hover_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		hover_ring.visible = false
		world.add_child(hover_ring)
	hover_e = e
	if e == null:
		hover_tip.visible = false
		hover_ring.visible = false
		return
	var txt: String = NAMES.get(e["key"], e["key"].capitalize())
	if factory.is_machine(e):
		txt += "  ·  " + {"working": "Working", "waiting": "Waiting", "full": "Full", "off": "Off"}.get(factory.state_of(e), "Idle")
	hover_tip.text = txt
	hover_tip.visible = true
	hover_tip.reset_size()
	var vs := get_viewport().get_visible_rect().size
	hover_tip.position = Vector2(clampf(pos.x + 16.0, 4.0, vs.x - hover_tip.size.x - 4.0), clampf(pos.y + 18.0, 4.0, vs.y - hover_tip.size.y - 4.0))
	var f: Array = PL.FOOT[e["key"]]
	(hover_ring.mesh as PlaneMesh).size = f[0] + Vector2(0.3, 0.3)
	(hover_ring.material_override as ShaderMaterial).set_shader_parameter("half_size", f[0] * 0.5 + Vector2(0.07, 0.07))
	hover_ring.position = Vector3(e["pos"].x, e["y"] + 0.04, e["pos"].y)
	hover_ring.rotation = Vector3(0, -e["rot"], 0)
	hover_ring.visible = true


## WASD / arrows pan, Q and E turn (held keys, each frame).
func _desktop_keys(dt: float) -> void:
	var v := Vector2.ZERO
	if Input.is_physical_key_pressed(KEY_W) or Input.is_physical_key_pressed(KEY_UP):
		v.y += 1.0
	if Input.is_physical_key_pressed(KEY_S) or Input.is_physical_key_pressed(KEY_DOWN):
		v.y -= 1.0
	if Input.is_physical_key_pressed(KEY_A) or Input.is_physical_key_pressed(KEY_LEFT):
		v.x += 1.0
	if Input.is_physical_key_pressed(KEY_D) or Input.is_physical_key_pressed(KEY_RIGHT):
		v.x -= 1.0
	if v != Vector2.ZERO:
		target += _pan_by(v.normalized() * 700.0 * dt)
	if Input.is_physical_key_pressed(KEY_Q):
		yaw += 1.6 * dt
	if Input.is_physical_key_pressed(KEY_E):
		yaw -= 1.6 * dt


## Text size (Settings): every label and button text is its base size times this.
var text_scale := 1.0
const TEXT_LARGE := 1.15
var text_btn: CheckButton


func _apply_text_scale() -> void:
	var stack: Array = [ui]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		stack.append_array(n.get_children())
		if n is Control and n.has_meta("fs0"):
			(n as Control).add_theme_font_size_override("font_size", int(round(int(n.get_meta("fs0")) * text_scale)))
	_layout()
	if goal_card:
		_refresh_goal()


func _t(style: String, text: String = "") -> Label:
	var d: Array = TS[style]
	return _label(text, d[0], d[1], d[2])


## Text on hand-styled buttons: the same font, size and colours everywhere.
func _btn_text(b: Button, col: Color = TEAL, size: int = 12) -> void:
	b.add_theme_font_override("font", font_b)
	b.set_meta("fs0", size)
	b.add_theme_font_size_override("font_size", int(round(size * text_scale)))
	for k in ["font_color", "font_pressed_color", "font_hover_color", "font_hover_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, col)


func _label(text: String, size: int = 12, col: Color = Color("#3d4a52"), bold: bool = false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_override("font", font_b if bold else font_m)
	l.set_meta("fs0", size)
	l.add_theme_font_size_override("font_size", int(round(size * text_scale)))
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _round_button(size: float, draw_icon: Callable, cb: Callable) -> Button:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(size, size)
	var r := int(size / 2.0)
	b.add_theme_stylebox_override("normal", _soft(Color(1, 1, 1, 0.82), r))
	b.add_theme_stylebox_override("hover", _soft(Color(1, 1, 1, 0.9), r))
	b.add_theme_stylebox_override("pressed", _soft(Color("#dff3ef"), r, 3))
	b.add_theme_stylebox_override("hover_pressed", _soft(Color("#dff3ef"), r, 3))
	b.add_theme_stylebox_override("focus", StyleBoxEmpty.new())
	var ic := Control.new()
	ic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.draw.connect(func(): draw_icon.call(ic, ic.size * 0.5, size * 0.3))
	b.add_child(ic)
	b.pressed.connect(cb)
	b.button_down.connect(_tick)
	b.set_meta("icon", ic)
	return b


func _build_ui() -> void:
	_fonts()
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)

	# goal card (top-left): the current goal and what's in the stores
	left_col = VBoxContainer.new()
	left_col.position = Vector2(EDGE, EDGE)
	left_col.add_theme_constant_override("separation", 6)
	left_col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ui.add_child(left_col)
	var goal := PanelContainer.new()
	goal.custom_minimum_size = Vector2(196, 0)
	goal.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal.add_theme_stylebox_override("panel", _corner_box(Color(1, 1, 1, 0.78), ["tl"], 16.0, goal, func(m: float): left_col.position = Vector2(m, m)))
	left_col.add_child(goal)
	goal_card = goal
	goal.mouse_filter = Control.MOUSE_FILTER_STOP
	goal.gui_input.connect(_goal_input)
	var groot := VBoxContainer.new()
	groot.add_theme_constant_override("separation", 6)
	groot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	goal.add_child(groot)
	goal_box = VBoxContainer.new()
	goal_box.add_theme_constant_override("separation", 4)
	goal_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	groot.add_child(goal_box)
	# the Ship button lives outside the box that rebuilds, so a tap never loses it
	ship_btn = Button.new()
	ship_btn.text = "Ship it!"
	ship_btn.focus_mode = Control.FOCUS_NONE
	_btn_text(ship_btn, Color.WHITE, 13)
	for st in ["normal", "hover"]:
		ship_btn.add_theme_stylebox_override(st, _soft(Color("#3aa58f"), 12, 3))
	ship_btn.add_theme_stylebox_override("pressed", _soft(Color("#2f8a77"), 12, 2))
	ship_btn.custom_minimum_size = Vector2(150, 34)
	ship_btn.visible = false
	ship_btn.pressed.connect(_ship)
	ship_btn.button_down.connect(_tick)
	groot.add_child(ship_btn)
	_build_stores()
	_refresh_goal()

	# settings: one small button in the top-right corner
	var pill := PanelContainer.new()
	pill.anchor_left = 1.0
	pill.anchor_right = 1.0
	pill.offset_left = -60
	pill.offset_right = -EDGE
	pill.offset_top = EDGE
	pill.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	var psb := _corner_box(Color(1, 1, 1, 0.78), ["tr"], 16.0, pill, func(m: float):
		pill.offset_right = -m
		pill.offset_left = -m - 70.0
		pill.offset_top = m)
	pill.add_theme_stylebox_override("panel", psb)
	ui.add_child(pill)
	var trow := HBoxContainer.new()
	trow.add_theme_constant_override("separation", 2)
	pill.add_child(trow)
	tide_btn = _icon_button(40, _icon_tide, _tide_tap)
	trow.add_child(tide_btn)
	menu_btn = _icon_button(40, _icon_settings, _toggle_menu)
	trow.add_child(menu_btn)
	# the little menu under the chips
	menu_panel = PanelContainer.new()
	var mps := _soft(Color(1, 1, 1, 0.92), 18)
	mps.set_content_margin_all(12)
	menu_panel.add_theme_stylebox_override("panel", mps)
	menu_panel.anchor_left = 1.0
	menu_panel.anchor_right = 1.0
	menu_panel.offset_left = -246
	menu_panel.offset_right = -EDGE
	menu_panel.offset_top = EDGE + 70
	menu_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN   # wider content grows leftwards, never off the screen
	menu_panel.visible = false
	ui.add_child(menu_panel)
	menu_scroll = ScrollContainer.new()
	menu_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	menu_panel.add_child(menu_scroll)
	var mv := VBoxContainer.new()
	mv.add_theme_constant_override("separation", 6)
	menu_scroll.add_child(mv)
	mv.add_child(_t("title", "Settings"))
	mv.add_child(_t("small", "Tidewater " + str(ProjectSettings.get_setting("application/config/version", ""))))
	new_btn = Button.new()
	new_btn.text = "Start over"
	new_btn.focus_mode = Control.FOCUS_NONE
	_btn_text(new_btn, Color("#b0564e"))
	for st in ["normal", "hover", "pressed"]:
		new_btn.add_theme_stylebox_override(st, _soft(Color("#fbf0ec"), 12, 2))
	new_btn.custom_minimum_size = Vector2(160, 38)
	new_btn.button_down.connect(_tick)
	new_btn.pressed.connect(func():
		if _confirm_new > 0.0:
			_new_island()
		else:
			_confirm_new = 3.0
			new_btn.text = "Tap again to start over")
	mv.add_child(new_btn)
	mv.add_child(_t("small", "Your island saves by itself"))
	# updates: the game asks GitHub whether a newer test build is out
	var usep := HSeparator.new()
	usep.add_theme_constant_override("separation", 6)
	mv.add_child(usep)
	mv.add_child(_t("head", "Updates"))
	update_info = _t("small")
	update_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	update_info.custom_minimum_size = Vector2(190, 0)
	mv.add_child(update_info)
	var urow := HBoxContainer.new()
	urow.add_theme_constant_override("separation", 6)
	mv.add_child(urow)
	check_btn = _menu_button("Check for updates", Color("#2f6f6a"), Color("#e8f4f1"))
	check_btn.pressed.connect(func(): updater.check())
	urow.add_child(check_btn)
	get_btn = _menu_button("Download", Color.WHITE, Color("#3aa58f"))
	get_btn.pressed.connect(func():
		updater.download()
		_toast("Downloading - then tap the file to install (your island is kept)"))
	get_btn.visible = false
	urow.add_child(get_btn)
	# corner fit: panels in the screen corners follow the phone's own curve
	var sep := HSeparator.new()
	sep.add_theme_constant_override("separation", 6)
	mv.add_child(sep)
	phone_only.append(sep)
	var cf_head: Label = _t("head", "Corner fit")
	phone_only.append(cf_head)
	mv.add_child(cf_head)
	corner_info = _t("small")
	corner_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	corner_info.custom_minimum_size = Vector2(190, 0)
	mv.add_child(corner_info)
	phone_only.append(corner_info)
	var crow := HBoxContainer.new()
	phone_only.append(crow)
	crow.add_theme_constant_override("separation", 6)
	mv.add_child(crow)
	corner_slider = HSlider.new()
	corner_slider.min_value = 0.0
	corner_slider.max_value = 70.0
	corner_slider.step = 1.0
	corner_slider.focus_mode = Control.FOCUS_NONE
	corner_slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	corner_slider.custom_minimum_size = Vector2(0, 30)
	corner_slider.value_changed.connect(func(v: float):
		if _corner_ui_lock:
			return
		corner_manual = v
		corner_r = v
		corner_src = "manual"
		_save_settings()
		_apply_corners())
	crow.add_child(corner_slider)
	var auto_btn := Button.new()
	auto_btn.text = "Auto"
	auto_btn.focus_mode = Control.FOCUS_NONE
	_btn_text(auto_btn)
	for st in ["normal", "hover", "pressed"]:
		auto_btn.add_theme_stylebox_override(st, _soft(Color("#e8f4f1"), 10, 2))
	corner_auto_btn = auto_btn
	auto_btn.button_down.connect(_tick)
	auto_btn.pressed.connect(func():
		corner_manual = -1.0
		_save_settings()
		_detect_corner())
	crow.add_child(auto_btn)
	var vsep := HSeparator.new()
	vsep.add_theme_constant_override("separation", 6)
	mv.add_child(vsep)
	haptics_btn = CheckButton.new()
	haptics_btn.text = "Vibration"
	haptics_btn.focus_mode = Control.FOCUS_NONE
	_btn_text(haptics_btn)
	haptics_btn.button_pressed = haptics
	haptics_btn.toggled.connect(func(on: bool):
		haptics = on
		_save_settings()
		if on:
			_buzz(30))
	mv.add_child(haptics_btn)
	phone_only.append(haptics_btn)
	text_btn = CheckButton.new()
	text_btn.text = "Larger text"
	text_btn.focus_mode = Control.FOCUS_NONE
	_btn_text(text_btn)
	text_btn.button_pressed = text_scale != 1.0
	text_btn.toggled.connect(func(on: bool):
		text_scale = TEXT_LARGE if on else 1.0
		_save_settings()
		_apply_text_scale())
	mv.add_child(text_btn)
	ui_size_row = HBoxContainer.new()
	ui_size_row.add_theme_constant_override("separation", 6)
	var ul: Label = _t("body", "UI size")
	ul.custom_minimum_size = Vector2(60, 0)
	ui_size_row.add_child(ul)
	for opt in [["Small", 0.85], ["Normal", 1.0], ["Large", 1.2]]:
		var ub: Button = _menu_button(opt[0], TEAL, Color("#eef3f1"))
		ub.custom_minimum_size = Vector2(0, 30)
		ub.toggle_mode = true
		ub.add_theme_stylebox_override("pressed", _soft(Color("#bfe6dc"), 12, 1))
		var val: float = opt[1]
		ub.pressed.connect(func():
			ui_size = val
			_save_settings()
			_desktop_scale()
			for b2 in ui_size_row.get_children():
				if b2 is Button:
					(b2 as Button).set_pressed_no_signal(b2 == ub))
		ub.set_meta("val", val)
		ui_size_row.add_child(ub)
	ui_size_row.visible = false
	mv.add_child(ui_size_row)
	controls_box = VBoxContainer.new()
	controls_box.add_theme_constant_override("separation", 2)
	controls_box.add_child(_t("head", "Controls"))
	for line in ["Left-drag: move the view", "Right-drag: turn  ·  Wheel: zoom", "Middle-drag or WASD: move  ·  Q / E: turn",
			"1-5: build drawers  ·  R: rotate  ·  Enter: build", "Esc or right-click: cancel / close", "Delete: remove  ·  Ctrl+Z: undo  ·  Tab: stores", "F11: full screen"]:
		var cl: Label = _t("small", line)
		controls_box.add_child(cl)
	controls_box.visible = false
	mv.add_child(controls_box)
	for pair in [["Effects", "sfx"], ["Ambience", "amb"]]:
		var vrow := HBoxContainer.new()
		vrow.add_theme_constant_override("separation", 8)
		var vl: Label = _t("body", pair[0])
		vl.custom_minimum_size = Vector2(74, 0)
		vrow.add_child(vl)
		var sl := HSlider.new()
		sl.min_value = 0.0
		sl.max_value = 1.0
		sl.step = 0.05
		sl.focus_mode = Control.FOCUS_NONE
		sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		sl.custom_minimum_size = Vector2(0, 30)
		var which: String = pair[1]
		sl.value = 0.8 if which == "sfx" else 0.6
		sl.value_changed.connect(func(v: float):
			if sound == null:
				return
			if which == "sfx":
				sound.sfx_vol = v
			else:
				sound.amb_vol = v
			sound.apply_volumes()
			_save_settings())
		vrow.add_child(sl)
		mv.add_child(vrow)
		if which == "sfx":
			sfx_slider = sl
		else:
			amb_slider = sl

	# perspective slider (lower right, above the dock)
	var sc := VBoxContainer.new()
	sc.anchor_left = 1.0
	sc.anchor_right = 1.0
	sc.anchor_top = 1.0
	sc.anchor_bottom = 1.0
	sc.offset_left = -38 - EDGE + 8
	sc.offset_right = -EDGE + 2
	sc.offset_top = -(BAR_TOP + 230)
	sc.offset_bottom = -(BAR_TOP + 14)
	sc.add_theme_constant_override("separation", 2)
	ui.add_child(sc)
	view_slider_box = sc
	var top_ic := Control.new()
	top_ic.custom_minimum_size = Vector2(30, 16)
	top_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	top_ic.draw.connect(func(): _icon_eye(top_ic, Vector2(15, 8), true))
	sc.add_child(top_ic)
	var slider := VSlider.new()
	slider.min_value = 0.0
	slider.max_value = 1.0
	slider.step = 0.0
	slider.value = view
	slider.size_flags_vertical = Control.SIZE_EXPAND_FILL
	slider.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slider.focus_mode = Control.FOCUS_NONE
	var track := StyleBoxFlat.new()
	track.bg_color = Color(1, 1, 1, 0.5)
	track.set_corner_radius_all(3)
	track.content_margin_left = 3
	track.content_margin_right = 3
	slider.add_theme_stylebox_override("slider", track)
	slider.add_theme_stylebox_override("grabber_area", StyleBoxEmpty.new())
	slider.add_theme_stylebox_override("grabber_area_highlight", StyleBoxEmpty.new())
	var knob := _knob_texture()
	slider.add_theme_icon_override("grabber", knob)
	slider.add_theme_icon_override("grabber_highlight", knob)
	slider.value_changed.connect(func(v: float): view = v)
	sc.add_child(slider)
	view_slider = slider
	var low_ic := Control.new()
	low_ic.custom_minimum_size = Vector2(30, 16)
	low_ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	low_ic.draw.connect(func(): _icon_eye(low_ic, Vector2(15, 8), false))
	sc.add_child(low_ic)

	# toast
	toast = _t("hint")
	toast.offset_top = EDGE + 104
	_pill(toast)
	toast.modulate.a = 0.0
	ui.add_child(toast)

	# drawer (floating card row)
	drawer = PanelContainer.new()
	var ds := _soft(Color(1, 1, 1, 0.8), 22, 8)
	ds.set_content_margin_all(10)
	drawer.add_theme_stylebox_override("panel", ds)
	drawer.anchor_top = 1.0
	drawer.anchor_bottom = 1.0
	drawer.anchor_left = 0.0
	drawer.anchor_right = 1.0
	drawer.offset_left = EDGE
	drawer.offset_right = -EDGE
	drawer.offset_top = -DRAWER_TOP
	drawer.offset_bottom = -(BAR_TOP + 8)
	drawer.modulate.a = 0.0
	drawer.visible = false
	ui.add_child(drawer)
	var scroll := ScrollContainer.new()
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	drawer.add_child(scroll)
	drawer_scroll = scroll
	drawer_row = HBoxContainer.new()
	drawer_row.add_theme_constant_override("separation", 10)
	scroll.add_child(drawer_row)
	# soft fades at the edges when there's more to scroll to
	drawer_fade = Control.new()
	drawer_fade.mouse_filter = Control.MOUSE_FILTER_IGNORE
	drawer_fade.draw.connect(_draw_drawer_fade)
	drawer.add_child(drawer_fade)

	# dock (bottom): floating round category buttons
	var dk: Array = _bar_panel()
	dock = dk[0]
	var dock_row: HBoxContainer = dk[1]
	dock.visible = true
	for cat in ["extract", "process", "logistics", "power", "decor"]:
		var col2 := VBoxContainer.new()
		col2.add_theme_constant_override("separation", 0)
		col2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		dock_row.add_child(col2)
		var b2 := _round_button(46, _icon_tex.bind(cat), _on_dock.bind(cat))
		b2.toggle_mode = true
		b2.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b2.gui_input.connect(_dock_gui.bind(cat))
		col2.add_child(b2)
		var dot := Control.new()
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.size = Vector2(12, 12)
		dot.position = Vector2(34, 0)
		dot.draw.connect(func():
			dot.draw_circle(Vector2(6, 6), 6.0, Color.WHITE)
			dot.draw_circle(Vector2(6, 6), 4.5, Color("#e07a4f")))
		dot.visible = false
		b2.add_child(dot)
		b2.set_meta("new_dot", dot)
		var l := _t("caption", cat.capitalize())
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		col2.add_child(l)
		dock_buttons[cat] = b2


func _knob_texture() -> ImageTexture:
	var s := 24
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var c := Vector2(s / 2.0, s / 2.0 - 0.5)
	for y in range(s):
		for x in range(s):
			var p := Vector2(x + 0.5, y + 0.5)
			var d := p.distance_to(c)
			var sh := clampf(1.0 - (p.distance_to(c + Vector2(0, 1.5)) - 8.0) / 3.0, 0.0, 1.0) * 0.25
			var col := Color(0.1, 0.2, 0.25, sh)
			if d < 9.0:
				var a := clampf(9.0 - d, 0.0, 1.0)
				var face := Color("#ffffff").lerp(Color("#5fb8ad"), 1.0 if d < 4.0 else 0.0)
				col = col.lerp(Color(face, 1.0), a)
			img.set_pixel(x, y, col)
	return ImageTexture.create_from_image(img)


# --- dock icons: little renders of in-game objects -------------------------
var icon_tex := {}


func _preview_env() -> Environment:
	var e2 := Environment.new()
	e2.background_mode = Environment.BG_CLEAR_COLOR
	var sk := Sky.new()
	var pm := ProceduralSkyMaterial.new()
	pm.sky_top_color = Color("#7ab4e8")
	pm.sky_horizon_color = Color("#e8f2f8")
	pm.ground_horizon_color = Color("#e8f2f8")
	pm.ground_bottom_color = Color("#b8c8b0")
	sk.sky_material = pm
	sk.radiance_size = Sky.RADIANCE_SIZE_32
	e2.sky = sk
	e2.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	e2.ambient_light_energy = 1.0
	e2.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	e2.tonemap_mode = Environment.TONE_MAPPER_ACES
	return e2


## Point a camera so the whole model fits snugly.
func _frame(cc: Camera3D, model: Node3D, dir: Vector3, fill: float = 1.0) -> void:
	var box := AABB()
	var first := true
	var stack: Array = [model]
	while not stack.is_empty():
		var nd: Node = stack.pop_back()
		stack.append_array(nd.get_children())
		if nd is MeshInstance3D and (nd as MeshInstance3D).mesh:
			var mi := nd as MeshInstance3D
			var bb := mi.global_transform * mi.mesh.get_aabb() if mi.is_inside_tree() else _local_xf(mi, model) * mi.mesh.get_aabb()
			box = bb if first else box.merge(bb)
			first = false
	var centre := box.get_center()
	var radius := box.size.length() * 0.5
	var d := radius / sin(deg_to_rad(cc.fov * 0.5)) * 0.92 / fill
	cc.look_at_from_position(centre + dir.normalized() * d, centre, Vector3.UP)


func _local_xf(n: Node3D, root: Node3D) -> Transform3D:
	var xf := Transform3D()
	var cur: Node = n
	while cur != null and cur != root.get_parent():
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


func _icon_tex(ci: Control, c: Vector2, r: float, cat: String) -> void:
	var tx: Texture2D = icon_tex.get(cat)
	if tx:
		var s := r * 3.0
		ci.draw_texture_rect(tx, Rect2(c - Vector2(s, s) * 0.5, Vector2(s, s)), false)


func _render_icons() -> void:
	for cat in ["extract", "process", "logistics", "power", "decor"]:
		var vp := SubViewport.new()
		vp.size = Vector2i(128, 128)
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_2X
		vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
		add_child(vp)
		var r3 := Node3D.new()
		vp.add_child(r3)
		var we := WorldEnvironment.new()
		we.environment = _preview_env()
		r3.add_child(we)
		var l := DirectionalLight3D.new()
		l.light_energy = 1.3
		r3.add_child(l)
		l.look_at_from_position(Vector3(-2, 5, 4), Vector3.ZERO, Vector3.UP)
		var k := Kit.new()
		k.base_y = -0.05
		var focus := Vector3(0, 0.3, 0)
		var span := 1.3
		match cat:
			"extract":
				k.lump(Vector3(0, 0.08, 0), 0.32, Color("#b8b2bf"), 3, Vector3(1.2, 0.6, 1.0), 0.15, 4.0, true)
				for i in range(4):
					k.box(Vector3(-0.12 + i * 0.08, 0.15, 0.05 * (i % 2)), Vector3(0.06, 0.18, 0.06), Color("#c8c4f0"), 8, 0.01, Basis(Vector3.FORWARD, (i - 1.5) * 0.25))
				k.rod(Vector3(-0.35, 0.05, 0.25), Vector3(0.3, 0.75, -0.1), 0.04, Color("#b27c4e"), 1)
				k.tube([Vector3(0.05, 0.62, 0.18), Vector3(0.3, 0.75, -0.1), Vector3(0.5, 0.68, -0.32)], [0.035, 0.05, 0.02], Color("#7c8296"), 7, 8)
			"process":
				k.lump(Vector3(0, 0.3, 0), 0.38, Color("#dcd2c1"), 3, Vector3(1, 0.85, 1), 0.05, 2.0, true)
				k.ball(Vector3(0, 0.18, 0.33), 0.15, Color("#ff9a4a"), 8, Vector3(1, 0.8, 0.3), true)
				k.cyl(Vector3(-0.22, 0.3, -0.18), 0.09, 0.75, Color("#cf7c50"), 7, 0.08, 0.0, 14)
				k.cyl(Vector3(-0.22, 1.02, -0.18), 0.12, 0.05, Color("#dcab52"), 4, -1.0, 0.01, 14)
				focus = Vector3(0, 0.45, 0)
			"logistics":
				P4.belt_straight(k, Vector2i(0, 0), 0, 0.0)
				P4.belt_straight(k, Vector2i(-1, 0), 0, 0.0)
				P4.crate(k, Vector3(0.0, 0.1, 0.5), 0.3)
				focus = Vector3(0.0, 0.12, 0.5)
				span = 1.5
			"power":
				k.wheel(Vector3(0, 0.45, 0), 0.38, 0.1, 12, Color("#e8b85a"))
				l.look_at_from_position(Vector3(5, 3, 1), Vector3.ZERO, Vector3.UP)
				k.cyl(Vector3(-0.1, 0.0, 0), 0.06, 0.45, Color("#5d6274"), 7, -1.0, 0.0, 10)
				focus = Vector3(0, 0.45, 0)
			"decor":
				k.cyl(Vector3(0, 0, 0), 0.2, 0.22, Color("#c96a4e"), 0, 0.24, 0.0, 16)
				k.lump(Vector3(0, 0.32, 0), 0.22, Color("#4f9a45"), 6, Vector3(1, 0.8, 1), 0.18, 2.0)
				var petals := [Color("#ff8fb1"), Color("#ffe27a"), Color("#ffffff"), Color("#c9a8ff"), Color("#ff8fb1")]
				for i in range(5):
					var a := i * TAU / 5.0
					k.ball(Vector3(cos(a) * 0.15, 0.45 + (i % 2) * 0.05, sin(a) * 0.15), 0.06, petals[i], 0)
				focus = Vector3(0, 0.3, 0)
		k.commit(r3)
		var cc := Camera3D.new()
		cc.fov = 30.0
		r3.add_child(cc)
		var dir := Vector3(0.9, 0.85, 1.1)
		if cat == "power":
			dir = Vector3(1.4, 0.4, 0.3)
		await get_tree().process_frame
		_frame(cc, r3, dir, 1.05)
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		icon_tex[cat] = vp.get_texture()
	for b in dock_buttons.values():
		b.get_meta("icon").queue_redraw()


# --- vector icons ---------------------------------------------------------
const INK := Color("#3d5a5e")


func _icon_pick(ci: Control, c: Vector2, r: float) -> void:
	ci.draw_line(c + Vector2(-r * 0.7, r * 0.8), c + Vector2(r * 0.5, -r * 0.4), Color("#a87448"), r * 0.28, true)
	ci.draw_arc(c + Vector2(r * 0.35, -r * 0.25), r * 0.75, PI * 1.05, PI * 1.95, 12, Color("#8a93a8"), r * 0.3, true)


func _icon_flame(ci: Control, c: Vector2, r: float) -> void:
	var pts := PackedVector2Array()
	for i in range(24):
		var a := i * TAU / 24.0
		var rr := r * (0.75 + 0.35 * maxf(0.0, -sin(a)) )
		pts.append(c + Vector2(cos(a) * rr * 0.75, sin(a) * rr - r * 0.1 - maxf(0.0, -sin(a)) * r * 0.5))
	ci.draw_colored_polygon(pts, Color("#f08a4a"))
	ci.draw_circle(c + Vector2(0, r * 0.25), r * 0.38, Color("#ffd166"))


func _icon_belt(ci: Control, c: Vector2, r: float) -> void:
	ci.draw_rect(Rect2(c + Vector2(-r, r * 0.25), Vector2(r * 2.0, r * 0.45)), Color("#a87448"))
	for i in range(3):
		ci.draw_circle(c + Vector2(-r * 0.66 + i * r * 0.66, r * 0.47), r * 0.14, Color("#dcaa50"))
	ci.draw_line(c + Vector2(-r * 0.8, -r * 0.35), c + Vector2(r * 0.6, -r * 0.35), INK, r * 0.2, true)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.95, -r * 0.35), c + Vector2(r * 0.45, -r * 0.75), c + Vector2(r * 0.45, r * 0.05)]), INK)


func _icon_gear(ci: Control, c: Vector2, r: float) -> void:
	for i in range(8):
		var a := i * TAU / 8.0 + t * 0.3
		ci.draw_line(c + Vector2(cos(a), sin(a)) * r * 0.55, c + Vector2(cos(a), sin(a)) * r * 1.0, Color("#dcaa50"), r * 0.32, true)
	ci.draw_circle(c, r * 0.68, Color("#dcaa50"))
	ci.draw_circle(c, r * 0.3, Color(1, 1, 1, 0.9))


func _icon_flower(ci: Control, c: Vector2, r: float) -> void:
	ci.draw_line(c + Vector2(0, r * 0.2), c + Vector2(0, r * 1.0), Color("#5ea64c"), r * 0.18, true)
	for i in range(5):
		var a := i * TAU / 5.0 - PI / 2.0
		ci.draw_circle(c + Vector2(cos(a), sin(a)) * r * 0.42 - Vector2(0, r * 0.15), r * 0.3, Color("#ff9ab8"))
	ci.draw_circle(c - Vector2(0, r * 0.15), r * 0.22, Color("#ffd166"))


func _icon_time(ci: Control, c: Vector2, r: float) -> void:
	if night > 0.5:
		ci.draw_circle(c, r, Color("#f2f0ff"))
		ci.draw_circle(c + Vector2(r * 0.45, -r * 0.3), r * 0.85, Color(1, 1, 1, 0.82).lerp(Color("#dff3ef"), 0.0))
	else:
		for i in range(8):
			var a := i * TAU / 8.0
			ci.draw_line(c + Vector2(cos(a), sin(a)) * r * 0.8, c + Vector2(cos(a), sin(a)) * r * 1.15, Color("#f2b84a"), r * 0.2, true)
		ci.draw_circle(c, r * 0.62, Color("#ffcf5a"))


func _icon_sky(ci: Control, c: Vector2, r: float) -> void:
	var cloud := Color("#9fb4c8")
	ci.draw_circle(c + Vector2(-r * 0.35, 0), r * 0.45, cloud)
	ci.draw_circle(c + Vector2(r * 0.25, -r * 0.15), r * 0.58, cloud)
	ci.draw_rect(Rect2(c + Vector2(-r * 0.8, 0), Vector2(r * 1.6, r * 0.45)), cloud)
	var w: String = WEATHERS[weather_i]
	if w == "Rain" or w == "Storm":
		for i in range(3):
			ci.draw_line(c + Vector2(-r * 0.5 + i * r * 0.5, r * 0.65), c + Vector2(-r * 0.6 + i * r * 0.5, r * 1.0), Color("#5fa8e6"), r * 0.14, true)
	elif w == "Clear":
		ci.draw_circle(c + Vector2(r * 0.55, -r * 0.55), r * 0.35, Color("#ffcf5a"))


func _icon_eye(ci: Control, c: Vector2, top: bool) -> void:
	var col := Color(1, 1, 1, 0.9)
	if top:
		ci.draw_rect(Rect2(c - Vector2(6, 4), Vector2(12, 8)), col, false, 1.5)
		ci.draw_rect(Rect2(c - Vector2(2, 1), Vector2(4, 3)), col)
	else:
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-7, 4), c + Vector2(7, 4), c + Vector2(4, -1), c + Vector2(-4, -1)]), col)
		ci.draw_rect(Rect2(c + Vector2(-2, -5), Vector2(4, 4)), col)


# --- goals: shipments to the mainland, and the stores ---------------------------
## Each tier is a shipment: gather the goods in the lighthouse's stores, then
## ship them to unlock new buildings and recipes.
const GOALS := [
	{"name": "Landfall", "ship": {"iron_ingot": 15}, "unlocks": ["constructor", "sawmill", "foundation2"], "ores": ["ironsand"],
		"hint": "A Wood Burner powers a Stone Kiln through a drive shaft; dig ironsand by hand, smelt it, then build Pump Drills", "say": "Press Works, Sawmill, Big Foundation"},
	{"name": "Foothold", "ship": {"iron_plate": 20, "iron_rod": 10, "plank": 20}, "unlocks": ["recipe:wire", "recipe:bricks"], "ores": ["ironsand"],
		"hint": "Press Works makes plates or rods (tap it to switch); the Sawmill makes planks", "say": "copper wire and bricks"},
	{"name": "Harbor", "ship": {"wire": 30, "brick": 20, "iron_plate": 30}, "unlocks": ["tidemill"], "ores": ["copper", "clay"],
		"hint": "Copper ingots into the Press make wire; clay into the Kiln makes bricks", "say": "the Tide Mill: free power from the tide, no wood needed"},
	{"name": "Lantern", "ship": {"iron_plate": 60, "wire": 60, "brick": 40, "plank": 40}, "unlocks": ["assembler", "foundry"], "ores": ["ironsand", "copper", "clay"],
		"hint": "Put a Tide Mill on the shore and run drive shafts to your machines: powered, they work up to twice as fast", "say": "the Assembler and the Foundry"},
	{"name": "Breakwater", "ship": {"frame": 20, "steel": 20}, "unlocks": ["flag"], "ores": ["ironsand", "stone"],
		"hint": "The Assembler makes frames from plates and rods (belt one into each side). The Foundry makes steel from iron and stone, and only runs on power", "say": "flags to put up"},
	{"name": "Beacon", "ship": {"motor": 20, "glass": 30, "steel": 40}, "unlocks": ["bench", "planter", "bunting", "fountain"], "ores": ["ironsand", "copper", "stone"],
		"hint": "A motor is a frame and 4 copper wire in the Assembler; glass is stone fired in the Foundry", "say": "boat orders, and decor to buy with the shells they pay"},
]
var goal_i := 0
var goal_card: Control
var goal_box: VBoxContainer
var ship_btn: Button
var boat_anim = null


# ---------------------------------------------------------------------------
# Boat orders: once every shipment is done, passing boats ask for things you
# make and pay in shells; shells buy decor. Each order is the same every time
# for its number (so a save shows the same one), and you can ask for another.
# ---------------------------------------------------------------------------
var order_i := 0
var _order_skip := 0         # orders passed on (only changes which one shows)
const BOATS := ["The Puffin", "Little Heron", "Sea Biscuit", "The Kittiwake", "Mussel Shoals", "Tern Again", "Saltwater Sue", "The Gannet"]
## What each thing is worth to a boat, in shells per 10.
const ORDER_VALUE := {"iron_plate": 2, "iron_rod": 2, "wire": 1, "brick": 2, "plank": 1, "iron_ingot": 1, "copper_ingot": 1,
	"frame": 6, "steel": 5, "glass": 4, "motor": 12}


func current_order() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7919 * (order_i + 1) + 104729 * _order_skip
	var pool := []
	for it in ORDER_VALUE:
		var maker_ok := true
		if it in ["frame", "motor"]:
			maker_ok = factory.is_unlocked("assembler")
		elif it in ["steel", "glass"]:
			maker_ok = factory.is_unlocked("foundry")
		elif it == "wire":
			maker_ok = factory.unlocked.has("recipe:wire")
		elif it == "brick":
			maker_ok = factory.unlocked.has("recipe:bricks")
		if maker_ok:
			pool.append(it)
	var want := {}
	var kinds := 2 if order_i < 3 else 3
	var grow := 1.0 + minf(order_i, 20) * 0.08
	for k in range(kinds):
		if pool.is_empty():
			break
		var it2: String = pool[rng.randi() % pool.size()]
		pool.erase(it2)
		var big := 8 if int(ORDER_VALUE[it2]) >= 5 else 20
		want[it2] = int(round(rng.randi_range(big, big * 2) * grow / 5.0)) * 5
	var reward := 0
	for it3 in want:
		reward += int(ceil(int(want[it3]) * int(ORDER_VALUE[it3]) / 10.0))
	return {"name": BOATS[(order_i + _order_skip) % BOATS.size()], "ship": want, "reward": maxi(reward, 3)}


func _ship_order() -> void:
	var o := current_order()
	if not _goal_met(o):
		return
	for it in o["ship"]:
		inv[it] = int(inv[it]) - int(o["ship"][it])
	_add_inv("shells", int(o["reward"]))
	order_i += 1
	_order_skip = 0
	_toast("%s sails off happy: +%d shells" % [o["name"], o["reward"]])
	_buzz(40)
	_sail_boat()
	if sound:
		sound.play("horn", -2.0, 0.0)
	_goal_dirty = true
	_changed()


## Pass on this order: another boat asks for something else.
func skip_order() -> void:
	_order_skip += 1
	_toast("Another boat, another order")
	_goal_dirty = true
	_refresh_goal()


var _power_note := false     # a save from before machines needed power


## Once, for an island built before machines needed power: what changed, and
## the wood and stone for two Wood Burners.
func _show_power_note() -> void:
	var any := false
	for e in placed:
		any = any or factory.needs_power(e)
	_power_note = false
	if not any:
		return
	_add_inv("wood", 12)
	_add_inv("stone", 12)
	_show_unlocked({"name": "Machines need power now", "unlocks": ["burner"]})
	if unlock_card != null:
		unlock_card.get_child(0).get_child(0).get_child(0).text = "Machines need power now"
		var note: Label = _t("small", "Drills, kilns and the rest stop without it. Build a Wood Burner, give it wood and run drive shafts to your machines (a Tide Mill needs no wood). Here's wood and stone for two burners.")
		note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		note.custom_minimum_size = Vector2(260, 0)
		unlock_card.get_child(0).add_child(note)
		_unlock_t = 30.0


## Landfall's hint is the next thing to do; the others say how.
func _goal_hint(g: Dictionary) -> String:
	if g.get("name", "") != "Landfall":
		return g["hint"]
	var bu = _first("burner")
	var kl = _first("smelter")
	if bu == null:
		return "Build a Wood Burner (Power): it makes power from wood"
	if kl == null:
		return "Build a Stone Kiln (Process) near the Burner"
	if not factory._net_of.has(kl["id"]):
		return "Drag a Drive Shaft (Power) from the Burner's brass knob to the Kiln's"
	if not factory.burner_fueled(bu):
		return "Give the Burner wood: tap it, then its wood slot"
	if _first("miner") == null:
		if int(inv.get("iron_ingot", 0)) < 3:
			return "Tap an ironsand node twice to dig some, then tap the Kiln and its input to put it in"
		return "Build a Pump Drill on ironsand (Extract) and shaft it to the Burner too"
	return "Conveyors from the Kiln's output to the lighthouse ship the ingots"


func _goal_met(g: Dictionary) -> bool:
	for it in g["ship"]:
		if int(inv.get(it, 0)) < int(g["ship"][it]):
			return false
	return true


func _ship() -> void:
	if goal_i >= GOALS.size():
		_ship_order()
		return
	var g: Dictionary = GOALS[goal_i]
	if not _goal_met(g):
		return
	for it in g["ship"]:
		inv[it] = int(inv[it]) - int(g["ship"][it])
	for k in g["unlocks"]:
		factory.unlocked[k] = true
	if "shaft" in g["unlocks"]:
		for e in placed:
			if PL.SOCKETS.has(e["key"]) and not (e["key"] in ["tidemill", "gearbox"]):
				var f: Array = PL.FOOT[e["key"]]
				P4.socket_knobs(e["inner"], [PL.SOCKETS[e["key"]][0]], f[1], SHAFT_H)
	goal_i += 1
	for k in g["unlocks"]:
		if not str(k).begins_with("recipe:"):
			new_keys[k] = true
	_refresh_new_dots()
	_show_unlocked(g)
	_buzz(40)
	_sail_boat()
	if sound:
		sound.play("horn", -2.0, 0.0)
		get_tree().create_timer(1.6).timeout.connect(func(): sound.play("unlock", -4.0, 0.0))
	_goal_dirty = true
	_changed()


## The boat sails off with the shipment and comes back.
func _sail_boat() -> void:
	if boat_anim == null:
		return
	var a: Dictionary = boat_anim
	var home: Vector3 = a["home"]
	var tw := create_tween()
	tw.tween_method(func(v: float): a["base"] = home + Vector3(0, 0, v), 0.0, 14.0, 3.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tw.tween_method(func(v: float): a["base"] = home + Vector3(0, 0, v), 14.0, 0.0, 3.5).set_delay(1.0).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)


## Tap the goal card to fold it into a small progress pill (and back).
var goal_collapsed := false
var _goal_down := Vector2.ZERO


func _goal_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_goal_down = ev.position
		elif ev.position.distance_to(_goal_down) < 12.0:
			# a tap on an item's row marks where it comes from; anywhere else folds the card
			var row_item := ""
			for r in _goal_rows:
				if is_instance_valid(r[0]) and (r[0] as Control).get_global_rect().grow(3.0).has_point(goal_card.get_global_transform() * ev.position):
					row_item = r[1]
			_tick()
			if row_item != "":
				show_item_source(row_item)
			else:
				goal_collapsed = not goal_collapsed
				_save_settings()
				_refresh_goal()
		goal_card.accept_event()


func _chevron(up: bool) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(12, 10)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(func():
		var m := Vector2(6, 5)
		var d := -1.0 if up else 1.0
		c.draw_polyline(PackedVector2Array([m + Vector2(-4, -2 * d), m + Vector2(0, 2 * d), m + Vector2(4, -2 * d)]), INK_MUTED, 1.8, true))
	return c


func _goal_progress(g: Dictionary) -> float:
	var have := 0.0
	var need := 0.0
	for it in g["ship"]:
		need += float(g["ship"][it])
		have += minf(float(inv.get(it, 0)), float(g["ship"][it]))
	return have / maxf(need, 1.0)


func _refresh_goal() -> void:
	if goal_box == null:
		return
	for c in goal_box.get_children():
		goal_box.remove_child(c)
		c.queue_free()
	_goal_rows.clear()
	if goal_collapsed:
		var gc: Dictionary = GOALS[goal_i] if goal_i < GOALS.size() else current_order()
		var top := HBoxContainer.new()
		top.add_theme_constant_override("separation", 6)
		top.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var nm0 := _t("head", gc["name"])
		nm0.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		top.add_child(nm0)
		var pc := _goal_progress(gc)
		top.add_child(_t("strong", "%d%%" % int(pc * 100.0)))
		top.add_child(_chevron(false))
		goal_box.add_child(top)
		var pbar := Control.new()
		pbar.custom_minimum_size = Vector2(0, 5)
		pbar.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pbar.draw.connect(func():
			pbar.draw_rect(Rect2(Vector2.ZERO, pbar.size), Color(0.2, 0.3, 0.35, 0.12))
			pbar.draw_rect(Rect2(Vector2.ZERO, Vector2(pbar.size.x * pc, pbar.size.y)), Color("#5fb8ad")))
		goal_box.add_child(pbar)
		ship_btn.visible = _goal_met(gc)
		goal_card.custom_minimum_size = Vector2(150, 52)
		goal_card.reset_size()
		_refresh_stores()
		return
	goal_card.custom_minimum_size = Vector2(196, 0)
	if true:
		var orders := goal_i >= GOALS.size()
		var g: Dictionary = current_order() if orders else GOALS[goal_i]
		var cap := HBoxContainer.new()
		cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var capl := _t("caption", "BOAT ORDER" if orders else "NEXT SHIPMENT")
		capl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cap.add_child(capl)
		cap.add_child(_chevron(true))
		goal_box.add_child(cap)
		goal_box.add_child(_t("title", g["name"]))
		for it in g["ship"]:
			var need := int(g["ship"][it])
			var have := mini(int(inv.get(it, 0)), need)
			var hb := HBoxContainer.new()
			hb.add_theme_constant_override("separation", 6)
			hb.mouse_filter = Control.MOUSE_FILTER_IGNORE
			hb.add_child(_item_icon(it, 18))
			var nm := _t("body", ITEMS[it][0])
			nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			hb.add_child(nm)
			var cnt := _t("strong", "%d/%d" % [have, need])
			if have >= need:
				cnt.add_theme_color_override("font_color", TEAL)
			hb.add_child(cnt)
			goal_box.add_child(hb)
			_goal_rows.append([hb, it])
			var bar := Control.new()
			bar.custom_minimum_size = Vector2(0, 5)
			bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var frac := float(have) / float(need)
			bar.draw.connect(func():
				var rr := Rect2(Vector2.ZERO, bar.size)
				bar.draw_rect(rr, Color(0.2, 0.3, 0.35, 0.12))
				bar.draw_rect(Rect2(Vector2.ZERO, Vector2(bar.size.x * frac, bar.size.y)), Color("#5fb8ad")))
			goal_box.add_child(bar)
		var met := _goal_met(g)
		if orders:
			var pay := HBoxContainer.new()
			pay.add_theme_constant_override("separation", 6)
			pay.mouse_filter = Control.MOUSE_FILTER_IGNORE
			pay.add_child(_item_icon("shells", 16))
			pay.add_child(_t("small", "Pays %d shells (buy decor with them)" % g["reward"]))
			goal_box.add_child(pay)
			if not met:
				var sk: Button = _menu_button("Ask for another", TEAL, Color("#eef3f1"))
				sk.custom_minimum_size = Vector2(0, 30)
				sk.button_down.connect(skip_order)   # on press: the card may be redrawn before release
				goal_box.add_child(sk)
		elif not met:
			var h := _t("small", _goal_hint(g))
			h.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			h.custom_minimum_size = Vector2(176, 0)
			goal_box.add_child(h)
		ship_btn.visible = met
	goal_card.reset_size()
	_refresh_stores()


# --- the stores: a button with the everyday materials, a grid with everything ---
const STORE_QUICK := ["wood", "stone", "plank"]
var left_col: VBoxContainer
var stores_btn: Button
var stores_row: HBoxContainer
var stores_sheet: PanelContainer
var stores_grid: GridContainer
var stores_scroll: ScrollContainer
var _store_tiles := {}      # item -> [tile, count label]


func _build_stores() -> void:
	stores_btn = Button.new()
	stores_btn.focus_mode = Control.FOCUS_NONE
	stores_btn.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	stores_btn.custom_minimum_size = Vector2(0, 36)
	for st in ["normal", "hover"]:
		var sb := _soft(Color(1, 1, 1, 0.78), 18, 4)
		sb.content_margin_left = 10
		sb.content_margin_right = 10
		stores_btn.add_theme_stylebox_override(st, sb)
	var sbp := _soft(Color("#e6f4f0"), 18, 2)
	sbp.content_margin_left = 10
	sbp.content_margin_right = 10
	stores_btn.add_theme_stylebox_override("pressed", sbp)
	stores_btn.pressed.connect(_toggle_stores)
	stores_btn.button_down.connect(_tick)
	left_col.add_child(stores_btn)
	stores_row = HBoxContainer.new()
	stores_row.add_theme_constant_override("separation", 8)
	stores_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	stores_row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	stores_row.offset_left = 10
	stores_row.offset_right = -10
	stores_row.alignment = BoxContainer.ALIGNMENT_BEGIN
	stores_btn.add_child(stores_row)
	# the full stores: a grid under the top panels
	stores_sheet = PanelContainer.new()
	var ss := _soft(Color(1, 1, 1, 0.94), 20, 8)
	ss.set_content_margin_all(12)
	stores_sheet.add_theme_stylebox_override("panel", ss)
	stores_sheet.anchor_right = 1.0
	stores_sheet.offset_left = EDGE
	stores_sheet.offset_right = -EDGE
	stores_sheet.visible = false
	ui.add_child(stores_sheet)
	var sv := VBoxContainer.new()
	sv.add_theme_constant_override("separation", 8)
	stores_sheet.add_child(sv)
	sv.add_child(_t("title", "Stores"))
	stores_scroll = ScrollContainer.new()
	stores_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sv.add_child(stores_scroll)
	var sc_box := VBoxContainer.new()
	sc_box.add_theme_constant_override("separation", 10)
	stores_scroll.add_child(sc_box)
	stores_grid = GridContainer.new()
	stores_grid.columns = 4
	stores_grid.add_theme_constant_override("h_separation", 6)
	stores_grid.add_theme_constant_override("v_separation", 6)
	sc_box.add_child(stores_grid)
	stores_prod = VBoxContainer.new()
	stores_prod.add_theme_constant_override("separation", 4)
	sc_box.add_child(stores_prod)


func _toggle_stores() -> void:
	_deselect()
	var was: bool = stores_sheet.visible
	_close_overlays("stores")
	stores_sheet.visible = not was
	if stores_sheet.visible:
		stores_sheet.move_to_front()   # above the view-tilt slider
		stores_sheet.offset_top = top_panels_bottom() + 8.0
		_refresh_stores()


## Update the Stores button (and the grid if it's open) in place.
func _refresh_stores() -> void:
	if stores_btn == null:
		return
	# the button: the everyday building materials, then how many more kinds there are
	for c in stores_row.get_children():
		stores_row.remove_child(c)
		c.queue_free()
	store_icons.clear()
	var summary := []
	var extra := 0
	for it in ITEMS:
		var n := int(inv.get(it, 0))
		if it in STORE_QUICK:
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 4)
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var ic := _item_icon(it, 16)
			store_icons[it] = ic
			cell.add_child(ic)
			cell.add_child(_t("strong", str(n)))
			stores_row.add_child(cell)
			summary.append("%s %d" % [it, n])
		elif n > 0:
			extra += 1
	var more := _t("caption", ("+%d more" % extra) if extra > 0 else "")
	stores_row.add_child(more)
	stores_btn.custom_minimum_size.x = stores_row.get_combined_minimum_size().x + 22.0
	stores_btn.set_meta("summary", " ".join(summary))
	if drawer_open != "" and drawer_row != null:
		for card_b in drawer_row.get_children():
			_update_card_costs(card_b)
	if not stores_sheet.visible:
		return
	# the grid: a tile per item you have (kept, and just updated, while it's open)
	for it in ITEMS:
		var n2 := int(inv.get(it, 0))
		if n2 <= 0 and not _store_tiles.has(it):
			continue
		if not _store_tiles.has(it):
			var tile := PanelContainer.new()
			var ts := _soft(Color("#f6f2e8"), 12, 0)
			ts.set_content_margin_all(6)
			tile.add_theme_stylebox_override("panel", ts)
			tile.custom_minimum_size = Vector2(76, 70)
			tile.mouse_filter = Control.MOUSE_FILTER_IGNORE
			var tv := VBoxContainer.new()
			tv.add_theme_constant_override("separation", 1)
			tv.alignment = BoxContainer.ALIGNMENT_CENTER
			tile.add_child(tv)
			var ic2 := _item_icon(it, 26)
			ic2.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
			tv.add_child(ic2)
			var cl := _t("strong")
			cl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			tv.add_child(cl)
			var nl := _t("caption", ITEMS[it][0])
			nl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			nl.clip_text = true
			tv.add_child(nl)
			stores_grid.add_child(tile)
			_store_tiles[it] = [tile, cl, ic2]
		(_store_tiles[it][1] as Label).text = str(n2)
	_fill_production()
	# fit between the top panels and the bottom bar (scrolls when it can't)
	var vs := get_viewport().get_visible_rect().size
	var room := vs.y - (top_panels_bottom() + 8.0) - bar_top - 16.0 - 60.0
	var want := (stores_grid.get_parent() as Control).get_combined_minimum_size()
	stores_scroll.custom_minimum_size = Vector2(want.x, clampf(want.y, 80.0, maxf(80.0, room)))


# ---------------------------------------------------------------------------
# Seeing the island: zoomed out, pins mark the free ore nodes; tap an item on the
# goal card to mark where it comes from; dots over machines that are stuck.
# ---------------------------------------------------------------------------
const MAX_DIST := 90.0
const PIN_DIST := 34.0       # zoomed out past this, every free node gets a pin
const PIN_COLS := {"ironsand": Color("#8f86c8"), "copper": Color("#e8955c"), "clay": Color("#d08a64"), "stone": Color("#b8b2a4")}
## Which node an item's chain starts from.
const ITEM_NODE := {"ironsand": "ironsand", "iron_ingot": "ironsand", "iron_plate": "ironsand", "iron_rod": "ironsand",
	"copper_ore": "copper", "copper_ingot": "copper", "wire": "copper", "clay": "clay", "brick": "clay", "stone": "stone"}
var island_overlay: Control
var _pin_type := ""          # a node type marked from the goal card, for a while
var _pin_t := 0.0
var pins_drawn := 0          # tests: what the overlay drew last frame
var dots_drawn := 0
var _goal_rows := []         # [row Control, item] on the goal card
var stores_prod: VBoxContainer
var _prod_hist := []         # [factory clock, produced, delivered] every few seconds
var _prod_t := 0.0


func _build_island_overlay() -> void:
	island_overlay = Control.new()
	island_overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	island_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	island_overlay.draw.connect(_draw_island_overlay)
	ui.add_child(island_overlay)
	ui.move_child(island_overlay, 0)   # under every panel


func _update_overview(dt: float) -> void:
	if _pin_t > 0.0:
		_pin_t -= dt
		if _pin_t <= 0.0:
			_pin_type = ""
	_prod_t -= dt
	if _prod_t <= 0.0:
		_prod_t = 5.0
		sample_production()
	if island_overlay:
		island_overlay.queue_redraw()


func _draw_island_overlay() -> void:
	pins_drawn = 0
	dots_drawn = 0
	var vs := get_viewport().get_visible_rect().size
	var all := cur_dist > PIN_DIST
	if all or _pin_type != "":
		var pulse := 0.5 + 0.5 * sin(t * 5.0)
		for nd in nodes:
			var marked: bool = _pin_type != "" and nd["type"] == _pin_type
			if not (all or marked) or _node_drilled(nd):
				continue
			var p3 := Vector3(nd["pos"].x, gy(nd["pos"].x, nd["pos"].y) + 0.3, nd["pos"].y)
			if cam.is_position_behind(p3):
				continue
			var sp := cam.unproject_position(p3)
			if sp.x < -20 or sp.y < -20 or sp.x > vs.x + 20 or sp.y > vs.y + 20:
				continue
			var col: Color = PIN_COLS.get(nd["type"], Color.WHITE)
			var r := 7.5 if nd["rich"] else 5.5
			var tip := sp
			var head := sp - Vector2(0, r + 9.0)
			if marked:
				island_overlay.draw_arc(head, r + 6.0 + 4.0 * pulse, 0.0, TAU, 28, Color(col, 0.75 - 0.4 * pulse), 2.5, true)
			island_overlay.draw_colored_polygon(PackedVector2Array([tip, head + Vector2(-r * 0.6, r * 0.5), head + Vector2(r * 0.6, r * 0.5)]), Color(1, 1, 1, 0.95))
			island_overlay.draw_circle(head, r + 2.0, Color(1, 1, 1, 0.95))
			island_overlay.draw_circle(head, r, col)
			if nd["rich"]:
				island_overlay.draw_circle(head, r * 0.38, Color(1, 1, 1, 0.9))
			pins_drawn += 1
	# machines that aren't working: a small coloured dot above them
	for e in placed:
		if not factory.is_machine(e):
			continue
		var st: String = factory.state_of(e)
		if not (st in ["waiting", "full", "off"]):
			continue
		var f: Array = PL.FOOT[e["key"]]
		var q3 := Vector3(e["pos"].x, e["y"] + 1.0 + maxf(f[0].x, f[0].y) * 0.55, e["pos"].y)
		if cam.is_position_behind(q3):
			continue
		var q := cam.unproject_position(q3)
		if q.x < 0 or q.y < 0 or q.x > vs.x or q.y > vs.y:
			continue
		var rr := clampf(70.0 / maxf(cur_dist, 1.0), 3.0, 6.0)
		island_overlay.draw_circle(q, rr + 1.8, Color(1, 1, 1, 0.95))
		island_overlay.draw_circle(q, rr, STATE_COLS.get(st, Color("#b8c0c0")))
		dots_drawn += 1


## Tap an item on the goal card: mark the nodes it comes from (or say where it does).
func show_item_source(item: String) -> void:
	var tp: String = ITEM_NODE.get(item, "")
	if tp == "":
		match item:
			"wood", "plank":
				_toast("Wood comes from trees: chop them, or let a Woodcutter's Hut gather it")
			"fiber":
				_toast("Fiber comes from flower bushes")
			_:
				_toast(ITEMS[item][0] + " is made in your machines")
		return
	_pin_type = tp
	_pin_t = 10.0
	var free := 0
	var best = null
	var here := Vector2(cur_target.x, cur_target.z)
	for nd in nodes:
		if nd["type"] == tp and not _node_drilled(nd):
			free += 1
			if best == null or here.distance_to(nd["pos"]) < here.distance_to(best["pos"]):
				best = nd
	var nm: String = IL.NODE_NAMES[tp]
	if free == 0:
		_toast("Every %s node is drilled already" % nm.to_lower())
		return
	var where := ""
	if best != null and not placer.on_screen(best["pos"]):
		var b: Basis = cam.global_transform.basis
		var rel: Vector2 = (best["pos"] as Vector2) - here
		var x := rel.dot(Vector2(b.x.x, b.x.z).normalized())
		var y := rel.dot(Vector2(-b.z.x, -b.z.z).normalized())
		where = ". The nearest is off to the " + (("right" if x > 0 else "left") if absf(x) > absf(y) else ("top" if y > 0 else "bottom"))
	_toast("%s nodes are marked (%d free)%s" % [nm, free, where])


func sample_production() -> void:
	_prod_hist.append([factory.clock, factory.produced.duplicate(), factory.delivered.duplicate()])
	while _prod_hist.size() > 25:
		_prod_hist.pop_front()


## Per item over the last two minutes or so: [made a minute, shipped a minute].
func production_rates() -> Dictionary:
	var out := {}
	if _prod_hist.size() < 2:
		return out
	var a: Array = _prod_hist[0]
	var b: Array = _prod_hist[_prod_hist.size() - 1]
	var span: float = float(b[0]) - float(a[0])
	if span < 4.0:
		return out
	for it in ITEMS:
		var made := (int(b[1].get(it, 0)) - int(a[1].get(it, 0))) / span * 60.0
		var ship := (int(b[2].get(it, 0)) - int(a[2].get(it, 0))) / span * 60.0
		if made > 0.05 or ship > 0.05:
			out[it] = [made, ship]
	return out


func _fill_production() -> void:
	if stores_prod == null:
		return
	for c in stores_prod.get_children():
		stores_prod.remove_child(c)
		c.queue_free()
	stores_prod.add_child(_t("caption", "MAKING NOW (PER MINUTE)"))
	var rates := production_rates()
	if rates.is_empty():
		stores_prod.add_child(_t("small", "Nothing's being made yet" if _prod_hist.size() >= 2 else "Counting..."))
		return
	for it in rates:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 6)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		row.add_child(_item_icon(it, 16))
		var nm := _t("body", ITEMS[it][0])
		nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(nm)
		var r: Array = rates[it]
		var txt := ""
		if r[0] > 0.05:
			txt = "%s made" % _per_min(r[0])
		if r[1] > 0.05:
			txt += (", " if txt != "" else "") + "%s shipped" % _per_min(r[1])
		row.add_child(_t("strong", txt))
		stores_prod.add_child(row)


func _per_min(v: float) -> String:
	return ("%d" % int(roundf(v))) if absf(v - roundf(v)) < 0.05 or v >= 10.0 else ("%.1f" % v)


## Little drawn icons for stored items.
func _item_icon(item: String, s: float) -> Control:
	var c := Control.new()
	c.custom_minimum_size = Vector2(s, s)
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	c.draw.connect(_draw_item.bind(c, item, s))
	return c


func _draw_item(c: Control, item: String, s: float) -> void:
	var col: Color = ITEMS[item][1]
	var m := Vector2(s, s) * 0.5
	var r := s * 0.45
	if item == "wood":
		c.draw_circle(m, r, col.darkened(0.15))
		c.draw_circle(m, r * 0.72, Color("#e2b98a"))
		c.draw_arc(m, r * 0.42, 0.0, TAU, 14, col, maxf(1.0, r * 0.14), true)
		c.draw_circle(m, r * 0.12, col)
	elif item == "stone":
		c.draw_circle(m + Vector2(-r * 0.25, r * 0.15), r * 0.7, col.darkened(0.1))
		c.draw_circle(m + Vector2(r * 0.3, -r * 0.1), r * 0.62, col.lightened(0.12))
	elif item == "fiber":
		var pts := PackedVector2Array()
		for i in range(12):
			var a := i * TAU / 12.0
			pts.append(m + Vector2(cos(a) * r * 0.55, sin(a) * r).rotated(0.6))
		c.draw_colored_polygon(pts, col)
		c.draw_line(m + Vector2(-r * 0.5, r * 0.7), m + Vector2(r * 0.45, -r * 0.65), col.darkened(0.3), maxf(1.0, r * 0.12), true)
	elif item.ends_with("_ingot"):
		c.draw_colored_polygon(PackedVector2Array([m + Vector2(-r, r * 0.45), m + Vector2(r, r * 0.45), m + Vector2(r * 0.65, -r * 0.4), m + Vector2(-r * 0.65, -r * 0.4)]), col.darkened(0.12))
		c.draw_colored_polygon(PackedVector2Array([m + Vector2(-r * 0.55, -r * 0.3), m + Vector2(r * 0.55, -r * 0.3), m + Vector2(r * 0.42, -r * 0.5), m + Vector2(-r * 0.42, -r * 0.5)]), col.lightened(0.25))
	elif item == "iron_plate":
		c.draw_rect(Rect2(m - Vector2(r, r) * 0.85, Vector2(r, r) * 1.7), col.darkened(0.1))
		c.draw_rect(Rect2(m - Vector2(r, r) * 0.6, Vector2(r, r) * 1.2), col.lightened(0.15))
	elif item == "iron_rod":
		for k in [-0.35, 0.35]:
			c.draw_line(m + Vector2(-r * 0.9, r * (k + 0.3)), m + Vector2(r * 0.9, r * (k - 0.3)), col, maxf(1.5, r * 0.32), true)
	elif item == "wire":
		c.draw_arc(m, r * 0.85, 0.0, TAU, 16, col, maxf(1.2, r * 0.22), true)
		c.draw_arc(m, r * 0.5, 0.0, TAU, 12, col.darkened(0.15), maxf(1.2, r * 0.22), true)
	elif item == "brick":
		c.draw_rect(Rect2(m - Vector2(r, r * 0.55), Vector2(r * 2.0, r * 1.1)), col)
		c.draw_line(m + Vector2(-r, 0), m + Vector2(r, 0), col.lightened(0.3), maxf(1.0, r * 0.1))
	elif item == "plank":
		c.draw_rect(Rect2(m - Vector2(r, r * 0.35), Vector2(r * 2.0, r * 0.7)), col)
		c.draw_line(m + Vector2(-r * 0.8, 0), m + Vector2(r * 0.8, 0), col.darkened(0.2), maxf(1.0, r * 0.08))
	elif item == "shells":
		var fan := PackedVector2Array([m + Vector2(0, r * 0.75)])
		for i in range(9):
			var a := PI + i * PI / 8.0
			fan.append(m + Vector2(cos(a) * r, sin(a) * r * 0.95 + r * 0.25))
		c.draw_colored_polygon(fan, col)
		for i2 in range(1, 5):
			var a2 := PI + i2 * PI / 5.0
			c.draw_line(m + Vector2(0, r * 0.7), m + Vector2(cos(a2) * r * 0.85, sin(a2) * r * 0.8 + r * 0.25), col.darkened(0.2), maxf(1.0, r * 0.09), true)
	elif item == "steel":
		c.draw_colored_polygon(PackedVector2Array([m + Vector2(-r, r * 0.45), m + Vector2(r, r * 0.45), m + Vector2(r * 0.65, -r * 0.4), m + Vector2(-r * 0.65, -r * 0.4)]), col)
		c.draw_line(m + Vector2(-r * 0.5, -r * 0.1), m + Vector2(r * 0.5, -r * 0.1), col.lightened(0.35), maxf(1.0, r * 0.12))
	elif item == "glass":
		c.draw_colored_polygon(PackedVector2Array([m + Vector2(0, -r), m + Vector2(r * 0.8, 0), m + Vector2(0, r), m + Vector2(-r * 0.8, 0)]), col)
		c.draw_line(m + Vector2(-r * 0.2, -r * 0.5), m + Vector2(r * 0.25, -r * 0.1), Color(1, 1, 1, 0.8), maxf(1.0, r * 0.14))
	elif item == "frame":
		c.draw_rect(Rect2(m - Vector2(r, r) * 0.8, Vector2(r, r) * 1.6), col, false, maxf(1.5, r * 0.28))
	elif item == "motor":
		c.draw_circle(m, r * 0.8, col)
		c.draw_circle(m, r * 0.35, Color("#e3a15f"))
	elif item in ["ironsand", "copper_ore", "clay"]:
		c.draw_circle(m + Vector2(-r * 0.3, r * 0.2), r * 0.55, col.darkened(0.1))
		c.draw_circle(m + Vector2(r * 0.35, r * 0.25), r * 0.45, col)
		c.draw_circle(m + Vector2(0, -r * 0.3), r * 0.48, col.lightened(0.15))
	else:
		c.draw_circle(m, r, col)




var menu_btn: Button
var menu_panel: Control
var menu_scroll: ScrollContainer
var haptics := true
var tide_btn: Button
var _last_tick := 0
var haptics_btn: CheckButton
var updater
var update_info: Label
var check_btn: Button
var get_btn: Button
var _update_dot := false


func _menu_button(text: String, fg: Color, bg: Color) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	_btn_text(b, fg)
	b.add_theme_color_override("font_disabled_color", Color(fg, 0.35))
	b.button_down.connect(_tick)
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb := _soft(bg if st != "disabled" else Color(bg, bg.a * 0.5), 12, 2 if st != "disabled" else 0)
		sb.content_margin_left = 12
		sb.content_margin_right = 12
		b.add_theme_stylebox_override(st, sb)
	b.custom_minimum_size = Vector2(0, 36)
	return b


func _on_update_changed() -> void:
	update_info.text = updater.summary()
	get_btn.visible = updater.state == "newer"
	check_btn.disabled = updater.state == "checking"
	var had := _update_dot
	_update_dot = updater.state == "newer"
	menu_btn.get_meta("icon").queue_redraw()
	if _update_dot and not had and loaded:
		_toast("A new build is ready - open the Menu to get it")
var new_btn: Button
var _confirm_new := 0.0


func _toggle_menu() -> void:
	_deselect()
	var was: bool = menu_panel.visible
	_close_overlays("menu")
	menu_panel.visible = not was
	if menu_panel.visible:
		menu_panel.move_to_front()   # above the view-tilt slider
		# fit between the top panels and the bottom bar (scrolls on short screens)
		var vs := get_viewport().get_visible_rect().size
		var room := vs.y - (top_panels_bottom() + 8.0) - bar_top - 16.0
		var want: float = (menu_scroll.get_child(0) as Control).get_combined_minimum_size().y
		menu_scroll.custom_minimum_size = Vector2(220, minf(want, room))
	_confirm_new = 0.0
	new_btn.text = "Start over"


## The tide gauge: a little glass of sea, and an arrow for rising or falling.
func _icon_tide(ci: Control, c: Vector2, r: float) -> void:
	var w := r * 1.1
	var h := r * 1.6
	var box := Rect2(c + Vector2(-w * 0.8, -h * 0.5), Vector2(w, h))
	var lvl := tide01()
	var top_y := box.end.y - h * (0.15 + 0.75 * lvl)
	ci.draw_rect(Rect2(Vector2(box.position.x, top_y), Vector2(w, box.end.y - top_y)), Color("#6ac3d8"))
	var wave := PackedVector2Array()
	for i in range(9):
		var x := box.position.x + w * i / 8.0
		wave.append(Vector2(x, top_y + sin(i * 1.6 + t * 2.0) * 1.2))
	ci.draw_polyline(wave, Color("#e8f8fc"), 1.4, true)
	ci.draw_rect(box, INK, false, r * 0.12)
	var rising := cos(t * TAU / 70.0) > 0.0
	var ax := c.x + w * 0.55
	var d := -1.0 if rising else 1.0
	ci.draw_colored_polygon(PackedVector2Array([Vector2(ax, c.y + d * r * 0.55), Vector2(ax - r * 0.3, c.y), Vector2(ax + r * 0.3, c.y)]), INK)
	ci.draw_line(Vector2(ax, c.y), Vector2(ax, c.y - d * r * 0.45), INK, r * 0.14, true)


func _tide_tap() -> void:
	var ph := fposmod(t, 70.0)
	var to_high := fposmod(17.5 - ph, 70.0)
	var to_low := fposmod(52.5 - ph, 70.0)
	var rising := cos(t * TAU / 70.0) > 0.0
	if rising:
		_toast("Tide rising - high tide in %d s (Tide Mills give the most then)" % int(to_high))
	else:
		_toast("Tide falling - low tide in %d s" % int(to_low))


## A soft gear (settings), with a red dot when an update is waiting.
func _icon_settings(ci: Control, c: Vector2, r: float) -> void:
	for i in range(8):
		var a := i * TAU / 8.0
		var d := Vector2(cos(a), sin(a))
		ci.draw_line(c + d * r * 0.5, c + d * r * 0.92, INK, r * 0.32, true)
	ci.draw_circle(c, r * 0.64, INK)
	ci.draw_circle(c, r * 0.28, Color(1, 1, 1, 0.95))
	if _update_dot:
		ci.draw_circle(c + Vector2(r * 0.95, -r * 0.85), r * 0.34, Color("#e0604a"))


const CATALOG := {
	"extract": [["miner", "Pump Drill", 5], ["woodcutter", "Woodcutter", 4], ["", "Kelp Raft", 0]],
	"process": [["smelter", "Stone Kiln", 10], ["sawmill", "Sawmill", 8], ["constructor", "Press Works", 20], ["assembler", "Assembler", 22], ["foundry", "Foundry", 24]],
	"logistics": [["belt", "Conveyor", 1], ["foundation", "Foundation", 2], ["foundation2", "Big Foundation", 6], ["lamp", "Lamp Post", 2]],
	"power": [["burner", "Wood Burner", 3], ["shaft", "Drive Shaft", 1], ["gearbox", "Gearbox", 2], ["tidemill", "Tide Mill", 8], ["", "Spring Tower", 0]],
	"decor": [["tree", "Tree", 0], ["palm", "Palm", 0], ["bush", "Flower Bush", 0], ["rock", "Boulder", 0], ["laundry", "Washing Line", 1], ["flag", "Flag", 1],
		["bench", "Bench", 1], ["planter", "Planter", 1], ["bunting", "Bunting", 2], ["fountain", "Fountain", 4]],
}


func _dock_gui(ev: InputEvent, cat: String) -> void:
	if ev is InputEventScreenDrag and ev.relative.y < -4.0 and drawer_open != cat:
		_open_drawer(cat)


func _on_dock(cat: String) -> void:
	if drawer_open == cat:
		_close_drawer()
	else:
		_open_drawer(cat)


func _open_drawer(cat: String) -> void:
	_deselect()
	_close_overlays("drawer")
	drawer_open = cat
	for k in dock_buttons:
		dock_buttons[k].set_pressed_no_signal(k == cat)
	for c in drawer_row.get_children():
		c.queue_free()
	thumbs.clear()
	for card in CATALOG[cat]:
		drawer_row.add_child(_card(card))
	drawer.visible = true
	if drawer_tween and drawer_tween.is_valid():
		drawer_tween.kill()
	drawer.offset_top = -drawer_top() + 22.0
	drawer.offset_bottom = -(bar_top + 8) + 22.0
	view_slider_box.visible = false   # the slider would sit behind the drawer
	drawer_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	drawer_tween.tween_property(drawer, "offset_top", -drawer_top(), 0.28)
	drawer_tween.tween_property(drawer, "offset_bottom", -(bar_top + 8), 0.28)
	drawer_tween.tween_property(drawer, "modulate:a", 1.0, 0.18)


func _draw_drawer_fade() -> void:
	if drawer_scroll == null:
		return
	var h := drawer_scroll.get_h_scroll_bar()
	var w := drawer_fade.size.x
	var hh := drawer_fade.size.y
	var col := Color(1, 1, 1, 0.92)
	if h.value > 2.0:
		for i in range(10):
			drawer_fade.draw_rect(Rect2(i * 2.0, 0, 2.0, hh), Color(col, col.a * (1.0 - i / 10.0)))
	if h.value < h.max_value - h.page - 2.0:
		for i in range(10):
			drawer_fade.draw_rect(Rect2(w - (i + 1) * 2.0, 0, 2.0, hh), Color(col, col.a * (1.0 - i / 10.0)))


func _close_drawer() -> void:
	drawer_open = ""
	for k in dock_buttons:
		dock_buttons[k].set_pressed_no_signal(false)
	if drawer_tween and drawer_tween.is_valid():
		drawer_tween.kill()
	drawer_tween = create_tween().set_parallel(true).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	drawer_tween.tween_property(drawer, "offset_top", -drawer_top() + 22.0, 0.16)
	drawer_tween.tween_property(drawer, "offset_bottom", -(bar_top + 8) + 22.0, 0.16)
	drawer_tween.tween_property(drawer, "modulate:a", 0.0, 0.16)
	drawer_tween.chain().tween_callback(func():
		drawer.visible = false
		view_slider_box.visible = dock.visible)


func _build_prop(key: String, parent: Node3D, v: int = -1) -> Dictionary:
	if v < 0:
		v = randi() % 3
	match key:
		"miner": return P4.miner(parent, Vector3.ZERO)
		"harvester": return P4.harvester(parent, Vector3.ZERO)
		"smelter": return P4.smelter(parent, Vector3.ZERO)
		"constructor": return P4.constructor(parent, Vector3.ZERO)
		"lamp": return P4.lamp(parent, Vector3.ZERO)
		"laundry": return P4.laundry(parent, Vector3.ZERO)
		"palm": return P4.palm(parent, Vector3.ZERO, v)
		"tree": return P4.tree(parent, Vector3.ZERO, v)
		"bush": return P4.bush(parent, Vector3.ZERO, v)
		"rock": return P4.rock(parent, Vector3.ZERO, v)
		"hub": return P4.hub(parent, Vector3.ZERO)
		"crate": return P4.supply(parent, Vector3.ZERO)
		"woodcutter": return P4.woodcutter(parent, Vector3.ZERO)
		"tidemill": return P4.tidemill(parent, Vector3.ZERO)
		"gearbox": return P4.gearbox(parent, Vector3.ZERO)
		"burner": return P4.burner(parent, Vector3.ZERO)
		"assembler": return P4.assembler(parent, Vector3.ZERO)
		"foundry": return P4.foundry(parent, Vector3.ZERO)
		"flag": return P4.flag(parent, Vector3.ZERO)
		"bench": return P4.bench(parent, Vector3.ZERO)
		"planter": return P4.planter(parent, Vector3.ZERO)
		"bunting": return P4.bunting(parent, Vector3.ZERO)
		"fountain": return P4.fountain(parent, Vector3.ZERO)
		"splitter": return P4.junction(parent, Vector3.ZERO, false)
		"merger": return P4.junction(parent, Vector3.ZERO, true)
		"sawmill": return P4.sawmill(parent, Vector3.ZERO)
		"foundation": return P4.foundation(parent, Vector3.ZERO, 1)
		"foundation2": return P4.foundation(parent, Vector3.ZERO, 2)
	return {}


## The building plus its conveyor hoods (used for real objects, ghosts and previews).
func _build_prop_full(key: String, parent: Node3D, v: int = -1) -> Dictionary:
	var rec := _build_prop(key, parent, v)
	if PL.PORTS.has(key) and not (key in FX.JUNCTIONS):
		var f: Array = PL.FOOT[key]
		parent.set_meta("hoods", P4.port_hoods(parent, PL.PORTS[key], f[1]))
	if PL.SOCKETS.has(key) and key != "gearbox" and (factory == null or factory.is_unlocked("shaft")):
		var f2: Array = PL.FOOT[key]
		P4.socket_knobs(parent, [PL.SOCKETS[key][0]], f2[1], SHAFT_H)
	return rec


## Trees, bushes and rocks share one baked mesh per kind and variant: each
## copy is just new nodes pointing at the same meshes (cheap to boot and draw).
var _protos := {}
var _proto_root: Node3D


func _nature_copy(key: String, v: int, parent: Node3D) -> Dictionary:
	var ck := "%s:%d" % [key, v]
	if not _protos.has(ck):
		if _proto_root == null:
			_proto_root = Node3D.new()
			_proto_root.visible = false   # templates live in the tree (so they free cleanly) but never draw
			add_child(_proto_root)
		var holder := Node3D.new()
		_proto_root.add_child(holder)
		var rec := _build_prop(key, holder, v)
		var paths := []
		for a in rec["anim"]:
			paths.append([_index_path(rec["node"], a["node"]), a])
		_protos[ck] = [rec["node"], paths, holder]
	var pr: Array = _protos[ck]
	var root: Node3D = (pr[0] as Node3D).duplicate()
	parent.add_child(root)
	var out := {"node": root, "anim": [], "lights": [], "smoke": [], "steam": []}
	for pa in pr[1]:
		var a2: Dictionary = (pa[1] as Dictionary).duplicate()
		var nd: Node = root
		for i in pa[0]:
			nd = nd.get_child(i)
		a2["node"] = nd
		out["anim"].append(a2)
	return out


func _index_path(root: Node, n: Node) -> Array:
	var path := []
	while n != root and n != null:
		path.push_front(n.get_index())
		n = n.get_parent()
	return path


func _size_of(key: String) -> int:
	return 2 if key in ["smelter", "constructor", "laundry", "foundation2", "sawmill"] else 1


func _card(card: Array) -> Control:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(100, 100)
	b.button_down.connect(_tick)
	b.add_theme_stylebox_override("normal", _soft(Color("#fbf6ec"), 12, 3))
	b.add_theme_stylebox_override("hover", _soft(Color("#fffaf0"), 12, 3))
	b.add_theme_stylebox_override("pressed", _soft(Color("#e6f4f0"), 12, 2))
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.offset_top = 4
	v.offset_bottom = -4
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var key: String = card[0]
	if key != "":
		var c := SubViewportContainer.new()
		c.custom_minimum_size = Vector2(84, 52)
		c.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		c.stretch = true
		c.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var vp := SubViewport.new()
		vp.own_world_3d = true
		vp.transparent_bg = true
		vp.msaa_3d = Viewport.MSAA_2X
		vp.render_target_update_mode = SubViewport.UPDATE_ONCE
		c.add_child(vp)
		var r3 := Node3D.new()
		vp.add_child(r3)
		var we := WorldEnvironment.new()
		we.environment = _preview_env()
		r3.add_child(we)
		var l := DirectionalLight3D.new()
		l.light_energy = 1.2
		l.light_color = Color("#fff4e4")
		r3.add_child(l)
		l.look_at_from_position(Vector3(-3, 6, 4), Vector3.ZERO, Vector3.UP)
		var turn := Node3D.new()
		r3.add_child(turn)
		var model := Node3D.new()
		turn.add_child(model)
		if key == "shaft":
			_shaft_mesh(model, [Vector3(0, 0.3, 0.5), Vector3(1.2, 0.3, 0.5), Vector3(1.2, 0.3, 1.5)], null, 0.0)
		elif key == "belt":
			var bp := [Vector3(0, 0, 1.0), Vector3(0.9, 0, 1.0)]
			for i in range(1, 9):
				var ang := PI / 2.0 - i * PI / 16.0
				bp.append(Vector3(0.9 + cos(ang + PI) * -0.0 + 0.45 * sin(i * PI / 16.0), 0, 1.0 - 0.45 * (1.0 - cos(i * PI / 16.0))))
			bp.append(Vector3(1.35, 0, 0.0))
			BeltSys.build_mesh(model, bp, 0.0)
		else:
			_build_prop_full(key, model)
		var s := float(_size_of(key))
		model.position = -Vector3(s * 0.5, 0, s * 0.5)
		var cc := Camera3D.new()
		cc.fov = 30.0
		r3.add_child(cc)
		_frame(cc, model, Vector3(1, 0.75, 1), 1.1)
		turn.rotation.y = 0.5
		v.add_child(c)
	else:
		var lock := _t("small", "Coming soon")
		lock.custom_minimum_size = Vector2(84, 52)
		lock.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lock.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		v.add_child(lock)
	var nm := _t("card", card[1])
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(nm)
	if key != "" and not factory.is_unlocked(key):
		# locked: say which shipment brings it
		var from := ""
		for g in GOALS:
			if key in g["unlocks"]:
				from = g["name"]
		var lk := Control.new()
		lk.custom_minimum_size = Vector2(0, 14)
		lk.mouse_filter = Control.MOUSE_FILTER_IGNORE
		lk.draw.connect(func():
			var c := Vector2(lk.size.x * 0.5, 8)
			lk.draw_arc(c + Vector2(0, -2), 3.5, PI, TAU, 10, INK_MUTED, 1.6, true)
			lk.draw_rect(Rect2(c + Vector2(-5, -1), Vector2(10, 7)), INK_MUTED))
		v.add_child(lk)
		var ll := _t("caption", "Ships with " + from if from != "" else "Locked")
		ll.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(ll)
		b.modulate = Color(1, 1, 1, 0.6)
		b.pressed.connect(func(): _toast("%s comes with the %s shipment" % [card[1], from]))
		return b
	# what it costs: little icons and numbers (red when the stores are short)
	var cost: Dictionary = factory.belt_cost(2.0) if key == "belt" else (factory.cost_of_shaft(2.0) if key == "shaft" else factory.cost_of(key, 0))
	if not cost.is_empty():
		# each cost: an icon and the amount; short ones turn red and show what you have
		var cr := HFlowContainer.new()
		cr.alignment = FlowContainer.ALIGNMENT_CENTER
		cr.add_theme_constant_override("h_separation", 6)
		cr.add_theme_constant_override("v_separation", 0)
		cr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var labels := []
		for it in cost:
			var cell := HBoxContainer.new()
			cell.add_theme_constant_override("separation", 2)
			cell.mouse_filter = Control.MOUSE_FILTER_IGNORE
			cell.add_child(_item_icon(it, 12))
			var cl := _t("caption")
			cell.add_child(cl)
			cr.add_child(cell)
			labels.append([it, int(cost[it]), cl])
		if key in ["belt", "shaft"]:
			cr.add_child(_t("caption", "per 2 tiles"))
		v.add_child(cr)
		b.set_meta("costs", labels)
		_update_card_costs(b)
	if new_keys.has(key):
		var badge: Label = _t("caption", "NEW")
		badge.add_theme_color_override("font_color", Color.WHITE)
		var bsb := _soft(Color("#e07a4f"), 7, 0)
		bsb.content_margin_left = 5
		bsb.content_margin_right = 5
		bsb.content_margin_top = 1
		bsb.content_margin_bottom = 1
		badge.add_theme_stylebox_override("normal", bsb)
		badge.position = Vector2(60, 4)
		badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(badge)
		b.pressed.connect(func():
			new_keys.erase(key)
			_refresh_new_dots()
			_changed())
	if key == "belt":
		b.pressed.connect(_start_belt)
	elif key == "shaft":
		b.pressed.connect(_start_shaft)
	elif key != "":
		b.pressed.connect(_start_placing.bind(key))
	return b


# ---------------------------------------------------------------------------
# What a shipment unlocked: a card under the top panels, and NEW on the drawers
# ---------------------------------------------------------------------------
var new_keys := {}         # buildings unlocked but not picked from a drawer yet
var unlock_card: PanelContainer
var _unlock_t := 0.0


func _refresh_new_dots() -> void:
	for cat in dock_buttons:
		var any := false
		for card in CATALOG[cat]:
			any = any or new_keys.has(card[0])
		var dot = dock_buttons[cat].get_meta("new_dot", null)
		if dot != null:
			dot.visible = any


func _show_unlocked(g: Dictionary) -> void:
	if unlock_card != null:
		unlock_card.queue_free()
	unlock_card = PanelContainer.new()
	var sb := _soft(Color(1, 1, 1, 0.97), 18, 8)
	sb.set_content_margin_all(14)
	unlock_card.add_theme_stylebox_override("panel", sb)
	unlock_card.anchor_left = 0.5
	unlock_card.anchor_right = 0.5
	unlock_card.offset_left = -150
	unlock_card.offset_right = 150
	unlock_card.offset_top = top_panels_bottom() + 10.0
	unlock_card.grow_horizontal = Control.GROW_DIRECTION_BOTH
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 6)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	unlock_card.add_child(v)
	var head := HBoxContainer.new()
	head.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var tl: Label = _t("title", "%s shipped!" % g["name"])
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(tl)
	head.add_child(_round_button(30, placer._ic_x, _hide_unlocked))
	v.add_child(head)
	v.add_child(_t("caption", "NEW TO BUILD" if not g["unlocks"].is_empty() else "THANK YOU"))
	for k in g["unlocks"]:
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		row.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var dot := Control.new()
		dot.custom_minimum_size = Vector2(8, 8)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		dot.draw.connect(func(): dot.draw_circle(Vector2(4, 4), 4.0, Color("#5fb8ad")))
		row.add_child(dot)
		var where := ""
		var nm := ""
		match str(k):
			"recipe:wire":
				nm = "Copper wire"
				where = "the Press Works makes it from copper ingots"
			"recipe:bricks":
				nm = "Bricks"
				where = "the Stone Kiln fires them from clay"
			_:
				nm = NAMES.get(k, {"shaft": "Drive Shaft", "belt": "Conveyor"}.get(k, str(k).capitalize()))
				for cat in CATALOG:
					for card in CATALOG[cat]:
						if card[0] == k:
							where = "in " + cat.capitalize()
		var t: Label = _t("body", nm)
		row.add_child(t)
		var w: Label = _t("small", where)
		w.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		w.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		row.add_child(w)
		v.add_child(row)
	if g["unlocks"].is_empty():
		v.add_child(_t("small", "More is on its way in the next update."))
	unlock_card.gui_input.connect(func(ev):
		if ev is InputEventScreenTouch and not ev.pressed:
			_hide_unlocked())
	ui.add_child(unlock_card)
	_unlock_t = 9.0


func _hide_unlocked() -> void:
	if unlock_card != null:
		unlock_card.queue_free()
		unlock_card = null


func _update_card_costs(b: Control) -> void:
	for c in b.get_meta("costs", []):
		var have := int(inv.get(c[0], 0))
		var l: Label = c[2]
		if have < int(c[1]):
			l.text = "%d/%d" % [have, c[1]]
			l.add_theme_color_override("font_color", RED_SOFT)
		else:
			l.text = str(c[1])
			l.add_theme_color_override("font_color", INK_SOFT)


func _toast(s: String) -> void:
	toast.text = say(s)
	toast_t = 2.4


# ======================================================================
# Placed buildings (move / rotate / remove) and the obstacle map
# ======================================================================
var placer
var belt_tool
var shaft_tool
var machine_ui
var factory
var shafts := []      # drive shafts: {id, a, b (entry ids), flip, pts, nodes, obs, paid, s}
var _next_shaft_id := 1
var tide_pin := -1.0  # tests pin the sea level
var obstacles := []   # {pos: Vector2, half: Vector2, rot, kind, top, rec?, static?}
var placed := []      # {key, pos, rot, y, pivot, obstacle}
var dock: Control
var view_slider: VSlider
var view_slider_box: Control


func set_ground_grid(on: bool, step: float, centre: Vector2) -> void:
	ground_mat.set_shader_parameter("grid_on", on)
	ground_mat.set_shader_parameter("grid_step", step)
	ground_mat.set_shader_parameter("grid_centre", centre)


func _register_static() -> void:
	_refresh_occupancy()


var _next_id := 1


func _build_placed(key: String, pos: Vector2, rot: float, y: float, pop: bool, extra: Dictionary = {}) -> Dictionary:
	var f: Array = PL.FOOT[key]
	var pivot := Node3D.new()
	pivot.position = Vector3(pos.x, y, pos.y)
	pivot.rotation.y = -rot
	world.add_child(pivot)
	var inner := Node3D.new()
	inner.position = -Vector3(f[1].x, 0, f[1].y)
	pivot.add_child(inner)
	var nat: bool = key in PL.NATURE
	var v: int = int(extra.get("var", randi() % 3))
	var rec := _nature_copy(key, v, inner) if nat else _build_prop_full(key, inner, v)
	if not rec.is_empty():
		_keep_local(rec)
	var is_found := key.begins_with("foundation")
	var entry := {"inner": inner, "id": int(extra.get("id", _next_id)), "key": key, "pos": pos, "rot": rot, "y": y, "pivot": pivot,
		"product": extra.get("product", _default_product(key)), "var": v}
	_next_id = maxi(_next_id, entry["id"]) + 1
	for a in rec.get("anim", []):
		a["owner"] = entry
	var kind := "foundation" if is_found else ("nature" if nat else "building")
	var ob := {"pos": pos, "half": f[0] * 0.5, "rot": rot, "kind": kind,
		"top": y + P4.FOUND_TOP, "rec": entry}
	entry["obstacle"] = ob
	obstacles.append(ob)
	placed.append(entry)
	_by_id[entry["id"]] = entry
	if pop:
		_pop(pivot, maxf(f[0].x, f[0].y))
	if occ_img and not nat:
		_refresh_occupancy()
	return entry


func _default_product(key: String) -> String:
	match key:
		"smelter": return "iron_ingot"
		"constructor": return "iron_plate"
		"miner": return "ironsand"
		"harvester": return "kelp"
	return ""


## Move an existing object in place (same identity), then re-route its belts.
func _move_placed(entry: Dictionary, pos: Vector2, rot: float, y: float) -> void:
	var pv: Node3D = entry["pivot"]
	pv.visible = true
	pv.position = Vector3(pos.x, y, pos.y)
	pv.rotation.y = -rot
	entry["pos"] = pos
	entry["rot"] = rot
	entry["y"] = y
	var ob: Dictionary = entry["obstacle"]
	ob["pos"] = pos
	ob["rot"] = rot
	ob["top"] = y + P4.FOUND_TOP
	for L in lights:
		if is_instance_valid(L.get("pool")) and pv.is_ancestor_of(L["pool"]):
			var g: Vector3 = (L["pool"] as Node3D).global_position
			(L["pool"] as Node3D).global_position = Vector3(g.x, gy(g.x, g.z) + 0.03, g.z)
	for bl in belts.duplicate():
		if (bl["la"] != null and bl["la"]["id"] == entry["id"]) or (bl["lb"] != null and bl["lb"]["id"] == entry["id"]):
			_reroute_belt(bl)
	for sh in _shafts_of(entry):
		_shaft_geometry(sh)
	_refresh_occupancy()
	var f: Array = PL.FOOT[entry["key"]]
	_pop(pv, maxf(f[0].x, f[0].y))


func _remove_placed(entry: Dictionary, puff: bool) -> void:
	if factory.is_junction(entry):
		_heal_junction(entry)
	obstacles.erase(entry["obstacle"])
	placed.erase(entry)
	_by_id.erase(entry["id"])
	# its drive shafts come down too (and are refunded)
	for sh in _shafts_of(entry):
		_remove_shaft(sh)
	factory.power_dirty = true
	# taking something down gives back what it cost and anything it was holding
	var held: Dictionary = factory.contents(entry)
	for it in held:
		_add_inv(it, held[it])
	factory.refund(entry.get("paid", {}))
	# belts plugged into it stay where they are, just unplugged
	for bl in belts:
		if bl["la"] != null and bl["la"]["id"] == entry["id"]:
			bl["la"] = null
		if bl["lb"] != null and bl["lb"]["id"] == entry["id"]:
			bl["lb"] = null
	var pv: Node3D = entry["pivot"]
	_forget_anims(pv)
	if puff:
		if sound:
			sound.play("remove", -4.0)
		_dust(pv.position, 0.6)
		var tw := create_tween()
		tw.tween_property(pv, "scale", Vector3(1.1, 0.02, 1.1), 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw.tween_callback(pv.queue_free)
	else:
		pv.queue_free()
	_refresh_occupancy()


## Stop animating nodes under a pivot that is about to be freed.
func _forget_anims(pv: Node3D) -> void:
	anims = anims.filter(func(a): return is_instance_valid(a["node"]) and a["node"] != pv and not pv.is_ancestor_of(a["node"]))


# --- nature: chop for resources ------------------------------------------------
const ITEMS := FX.ITEMS
const PLURAL := {"palm": "palms", "tree": "trees", "bush": "bushes", "rock": "rocks"}
var inv := {}


func _nature_yield(e: Dictionary) -> Dictionary:
	var v: int = e.get("var", 0)
	match e["key"]:
		"palm": return {"wood": 2, "fiber": 1}
		"tree": return {"wood": [3, 4, 3][v]}
		"bush": return {"fiber": 2}
		"rock": return {"stone": [3, 2, 4][v]}
	return {}


func _yield_text(gain: Dictionary) -> String:
	var parts := []
	for it in gain:
		parts.append("+%d %s" % [gain[it], ITEMS[it][0]])
	return ", ".join(parts)


func _clear_summary(list: Array) -> String:
	var counts := {}
	var total := {}
	for e in list:
		counts[e["key"]] = counts.get(e["key"], 0) + 1
		var g := _nature_yield(e)
		for it in g:
			total[it] = total.get(it, 0) + g[it]
	var parts := []
	for k in counts:
		parts.append("%d %s" % [counts[k], k if counts[k] == 1 else PLURAL[k]])
	return "%s (%s)" % [", ".join(parts), _yield_text(total)]


func _add_inv(item: String, n: int) -> void:
	inv[item] = int(inv.get(item, 0)) + n
	_goal_dirty = true   # the card rebuilds once per frame, however many things were chopped


## Chop / dig up a tree, bush or rock: it topples or crumbles and its wood,
## fiber or stone goes into the stores.
func _clear_nature(e: Dictionary, anim: bool = true) -> void:
	if not placed.has(e):
		return
	var gain := _nature_yield(e)
	obstacles.erase(e["obstacle"])
	placed.erase(e)
	_by_id.erase(e["id"])
	var pv: Node3D = e["pivot"]
	_forget_anims(pv)
	for it in gain:
		_add_inv(it, gain[it])
	var tall: bool = e["key"] in ["palm", "tree"]
	_float_text(pv.position + Vector3(0, 1.1 if tall else 0.55, 0), _yield_text(gain))
	if not anim:
		pv.queue_free()
		return
	if tall:
		var fall := Vector2.from_angle(randf() * TAU)
		var axis := Vector3(fall.y, 0, -fall.x)
		var b0 := pv.basis
		var tw := create_tween()
		# a quick shudder from the axe, then it goes over
		tw.tween_method(func(a: float): pv.basis = Basis(Vector3(axis.z, 0, -axis.x), sin(a * TAU * 2.0) * 0.1 * (1.0 - a)) * b0, 0.0, 1.0, 0.2)
		tw.tween_method(func(a: float): pv.basis = Basis(axis, a) * b0, 0.0, 1.5, 0.5).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
		tw.tween_callback(func(): _dust(pv.position + Vector3(-fall.x, 0, -fall.y) * 0.6, 0.5))
		tw.tween_property(pv, "scale", Vector3(0.02, 0.02, 0.02), 0.3).set_delay(0.15)
		tw.tween_callback(pv.queue_free)
	else:
		_dust(pv.position, 0.3)
		var tw2 := create_tween()
		tw2.tween_property(pv, "scale", Vector3(1.15, 1.18, 1.15), 0.07)
		tw2.tween_property(pv, "scale", Vector3(1.25, 0.05, 1.25), 0.2).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_IN)
		tw2.tween_callback(pv.queue_free)


func _clear_many(list: Array) -> void:
	for e in list:
		_clear_nature(e)


func _float_text(at: Vector3, txt: String) -> void:
	var l := Label3D.new()
	l.text = txt
	l.font = font_b
	l.font_size = 44
	l.pixel_size = 0.004
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.modulate = Color("#3f6b45")
	l.outline_size = 12
	l.outline_modulate = Color(1, 1, 1, 0.95)
	l.position = at
	world.add_child(l)
	var tw := create_tween().set_parallel(true)
	tw.tween_property(l, "position", at + Vector3(0, 0.8, 0), 1.4).set_ease(Tween.EASE_OUT)
	tw.tween_property(l, "modulate:a", 0.0, 0.6).set_delay(0.8)
	tw.chain().tween_callback(l.queue_free)


## Something on the island changed: save a moment later (bursts of edits save once).
func _changed() -> void:
	if loaded and not no_save:
		_save_t = 1.2


# --- saving -------------------------------------------------------------------
## The island itself is the same every time (it comes from a fixed seed), so a
## save holds what the player changed: every placed thing (nature included),
## every belt, the stores, the goal and the view. A save from another map or
## save version is ignored (fresh start), never a crash.
const SAVE_VERSION := 1
var save_path := "user://island.json"
var save_note := ""
var starter := false
var no_save := false
var _save_t := -1.0
var _autosave_t := 0.0
var _loaded_items := -1      # items on belts right after loading (for the save test)


func _clean_cost(c) -> Dictionary:
	var out := {}
	if typeof(c) == TYPE_DICTIONARY:
		for it in c:
			if ITEMS.has(it):
				out[it] = int(c[it])
	return out


func _v2a(v: Vector2) -> Array:
	return [snappedf(v.x, 0.0001), snappedf(v.y, 0.0001)]


func _a2v(a) -> Vector2:
	if a is Array and a.size() == 2:
		return Vector2(float(a[0]), float(a[1]))
	return Vector2.ZERO


func _link_a(l) -> Variant:
	return null if l == null else [int(l["id"]), int(l["port"])]


func _a_link(a) -> Variant:
	return {"id": int(a[0]), "port": int(a[1])} if a is Array and a.size() == 2 else null


func _save_game() -> void:
	if no_save or not loaded:
		return
	_save_t = -1.0
	var d := {"save": SAVE_VERSION, "map": IL.MAP_VERSION, "next_id": _next_id, "next_belt": _next_belt_id,
		"power": 2, "inv": inv, "goal": goal_i, "tier": goal_i, "unlocked": factory.unlocked.keys(), "new": new_keys.keys(), "order": order_i, "order_skip": _order_skip,
		"cam": [target.x, target.z, yaw, dist, view], "time": time_i, "sky": weather_i,
		"placed": [], "belts": [], "next_shaft": _next_shaft_id,
		"shafts": shafts.map(func(sh): return {"id": sh["id"], "a": sh["a"], "b": sh["b"], "f": sh["flip"], "paid": sh.get("paid", {})})}
	for e in placed:
		var pe := {"id": e["id"], "k": e["key"], "p": _v2a(e["pos"]), "r": snappedf(e["rot"], 0.0001),
			"y": snappedf(e["y"], 0.0001), "pr": e["product"], "v": e.get("var", 0)}
		if e.has("paid") and not (e["paid"] as Dictionary).is_empty():
			pe["paid"] = e["paid"]
		if e["key"] == "constructor":
			pe["set"] = factory.state(e)["set"]
		if e.has("m") and str(e["m"].get("pick", "")) != "":
			pe["pick"] = e["m"]["pick"]
		if e.has("m"):
			# what the machine is holding (a craft in progress counts as its inputs)
			var held := {}
			for it in e["m"]["in"]:
				held[it] = int(e["m"]["in"][it])
			if e["m"]["busy"] != null:
				for it in e["m"]["busy"]["in"]:
					held[it] = int(held.get(it, 0)) + int(e["m"]["busy"]["in"][it])
			pe["min"] = held
			pe["mout"] = e["m"]["out"]
			if str(e["m"].get("last", "")) != "":
				pe["ml"] = e["m"]["last"]   # what it made last (its panel shows that when idle)
		if e.has("j") and not (e["j"]["buf"] as Array).is_empty():
			pe["jb"] = e["j"]["buf"]
		d["placed"].append(pe)
	for bl in belts:
		d["belts"].append({"id": bl["id"], "a": _v2a(bl["a"]), "da": _v2a(bl["da"]), "ya": bl["ya"], "la": _link_a(bl["la"]),
			"b": _v2a(bl["b"]), "db": _v2a(bl["db"]), "yb": bl["yb"], "lb": _link_a(bl["lb"]), "from": bl.get("from", -1),
			"carry": bl.get("carry", ""), "sq": bl.get("square", true), "paid": bl.get("paid", {}),
			"items": bl.get("flow", []).map(func(it): return [it["it"], snappedf(it["s"], 0.001)])})
	var tmp := save_path + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(d))
	f.close()
	DirAccess.rename_absolute(tmp, save_path)


## Rebuild the island from the save. False (and nothing built) if there's no
## usable save.
func _load_game() -> bool:
	if no_save or not FileAccess.file_exists(save_path):
		return false
	# a load that never finished last time (a crash): set that save aside
	var lf := save_path + ".loading"
	if FileAccess.file_exists(lf):
		DirAccess.remove_absolute(lf)
		DirAccess.rename_absolute(save_path, save_path + ".bak")
		save_note = "Last time the island didn't finish loading, so this one is fresh (the old save is kept aside)."
		return false
	var mark := FileAccess.open(lf, FileAccess.WRITE)
	if mark:
		mark.store_string("loading")
		mark.close()
	var ok := await _load_game_inner()
	DirAccess.remove_absolute(lf)
	return ok


func _load_game_inner() -> bool:
	var d = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if typeof(d) != TYPE_DICTIONARY or int(d.get("save", 0)) != SAVE_VERSION or int(d.get("map", 0)) != IL.MAP_VERSION:
		save_note = "This version has a new island, so you start fresh."
		return false
	if typeof(d.get("placed")) != TYPE_ARRAY or typeof(d.get("belts")) != TYPE_ARRAY:
		return false
	# what's been shipped stays unlocked (applied first, so buildings get their shaft knobs)
	if typeof(d.get("unlocked")) == TYPE_ARRAY:
		for k in d["unlocked"]:
			factory.unlocked[str(k)] = true
	order_i = maxi(0, int(d.get("order", 0)))
	_power_note = int(d.get("power", 0)) < 2
	_order_skip = maxi(0, int(d.get("order_skip", 0)))
	if typeof(d.get("new")) == TYPE_ARRAY:
		for k in d["new"]:
			if PL.FOOT.has(str(k)) or str(k) in ["belt", "shaft"]:
				new_keys[str(k)] = true
	var known: Array = d.get("unlocked", []) if typeof(d.get("unlocked")) == TYPE_ARRAY else []
	for gi in range(clampi(int(d.get("tier", 0)), 0, GOALS.size())):
		for k in GOALS[gi]["unlocks"]:
			factory.unlocked[k] = true
			if not known.is_empty() and not (k in known) and not str(k).begins_with("recipe:"):
				new_keys[k] = true   # e.g. Lantern was shipped before it unlocked the Assembler
	var n := 0
	for pe in d["placed"]:
		if typeof(pe) != TYPE_DICTIONARY or not PL.FOOT.has(str(pe.get("k", ""))):
			continue
		var le := _build_placed(str(pe["k"]), _a2v(pe.get("p")), float(pe.get("r", 0.0)), float(pe.get("y", pad_y)), false,
			{"id": int(pe.get("id", 0)), "product": str(pe.get("pr", "")), "var": int(pe.get("v", 0))})
		le["paid"] = _clean_cost(pe.get("paid"))   # things built before costs existed refund nothing
		if pe.has("set"):
			le["set"] = str(pe["set"])
		if ITEMS.has(str(pe.get("pick", ""))):
			le["pick"] = str(pe["pick"])
			factory.state(le)["pick"] = le["pick"]
		if factory.is_junction(le) and typeof(pe.get("jb")) == TYPE_ARRAY:
			for it in pe["jb"]:
				if ITEMS.has(str(it)):
					factory.jstate(le)["buf"].append(str(it))
		if le["key"] == "burner" and pe.has("min"):
			factory.state(le)["in"] = _clean_cost(pe.get("min"))
		if factory.is_machine(le) and (pe.has("min") or pe.has("mout")):
			var ms: Dictionary = factory.state(le)
			if ITEMS.has(str(pe.get("ml", ""))):
				ms["last"] = str(pe["ml"])
			ms["in"] = _clean_cost(pe.get("min"))
			if typeof(pe.get("mout")) == TYPE_ARRAY:
				for it in pe["mout"]:
					if ITEMS.has(str(it)):
						ms["out"].append(str(it))
		n += 1
		if n % 8 == 0:
			await _budget(0.32 + 0.4 * n / maxf(1.0, d["placed"].size()))
	for be in d["belts"]:
		if typeof(be) != TYPE_DICTIONARY:
			continue
		var la = _a_link(be.get("la"))
		var lb = _a_link(be.get("lb"))
		if la != null and _entry_by_id(la["id"]) == null:
			la = null
		if lb != null and _entry_by_id(lb["id"]) == null:
			lb = null
		var a := _a2v(be.get("a"))
		var b := _a2v(be.get("b"))
		var da := _a2v(be.get("da"))
		var db := _a2v(be.get("db"))
		if da.length() < 0.1 or db.length() < 0.1 or a.distance_to(b) < 0.1:
			continue
		var sq: bool = be.get("sq", true)
		var r := BeltSys.route(self, a, da, float(be.get("ya", pad_y)), b, db, float(be.get("yb", pad_y)), sq, true)
		var bl := _build_belt(a, da, float(be.get("ya", pad_y)), la, b, db, float(be.get("yb", pad_y)), lb, r["pts"], str(be.get("carry", "")), sq)
		bl["id"] = int(be.get("id", bl["id"]))
		bl["from"] = int(be.get("from", -1))
		bl["paid"] = _clean_cost(be.get("paid"))
		# the items that were riding it
		if typeof(be.get("items")) == TYPE_ARRAY:
			var lim: float = bl["len"]
			for pair in be["items"]:
				if pair is Array and pair.size() == 2 and ITEMS.has(str(pair[0])):
					factory._push(bl, str(pair[0]))
					var sv := minf(float(pair[1]), lim)
					bl["flow"][bl["flow"].size() - 1]["s"] = sv
					lim = maxf(sv - FX.SPACING, 0.0)
		_next_belt_id = maxi(_next_belt_id, bl["id"] + 1)
	if typeof(d.get("shafts")) == TYPE_ARRAY:
		for se in d["shafts"]:
			if typeof(se) != TYPE_DICTIONARY:
				continue
			var sa = _entry_by_id(int(se.get("a", -1)))
			var sb = _entry_by_id(int(se.get("b", -1)))
			if sa == null or sb == null or not PL.SOCKETS.has(sa["key"]) or not PL.SOCKETS.has(sb["key"]):
				continue
			var shl := _build_shaft(sa, sb, bool(se.get("f", false)), _clean_cost(se.get("paid")))
			shl["id"] = int(se.get("id", shl["id"]))
			_next_shaft_id = maxi(_next_shaft_id, shl["id"] + 1)
		_next_shaft_id = maxi(_next_shaft_id, int(d.get("next_shaft", 1)))
	_next_id = maxi(_next_id, int(d.get("next_id", 1)))
	_next_belt_id = maxi(_next_belt_id, int(d.get("next_belt", 1)))
	if typeof(d.get("inv")) == TYPE_DICTIONARY:
		for it in d["inv"]:
			if ITEMS.has(it):
				inv[it] = int(d["inv"][it])
	# saves from before shipments start at the first one
	goal_i = clampi(int(d.get("tier", 0)), 0, GOALS.size())
	var cm = d.get("cam")
	if cm is Array and cm.size() == 5:
		target = Vector3(float(cm[0]), pad_y, float(cm[1]))
		cur_target = target
		yaw = float(cm[2])
		dist = float(cm[3])
		view = clampf(float(cm[4]), 0.0, 1.0)
	# (time of day and weather run by themselves now, so old saved choices are ignored)
	_loaded_items = factory.items_on_belts()
	return true


## Throw the island away and start a new one.
func _new_island() -> void:
	_save_t = -1.0
	no_save = true
	if FileAccess.file_exists(save_path):
		DirAccess.remove_absolute(save_path)
	get_tree().reload_current_scene()


var _by_id := {}


func _entry_by_id(id: int) -> Variant:
	var e = _by_id.get(id)
	return e if e != null and placed.has(e) else null


## World-space ports of a placed machine: [{pos, dir (outward), y, kind}]
func ports_of(entry: Dictionary) -> Array:
	var out := []
	for pd in PL.PORTS.get(entry["key"], []):
		var r: float = entry["rot"]
		out.append({"pos": entry["pos"] + PL._rot2(pd["p"], r), "dir": PL._rot2(pd["d"], r), "y": entry["y"], "kind": pd["k"]})
	return out


func port_taken(entry: Dictionary, i: int) -> bool:
	for bl in belts:
		for k in ["la", "lb"]:
			var l = bl[k]
			if l != null and l["id"] == entry["id"] and l["port"] == i:
				return true
	return false


# --- belts ----------------------------------------------------------------
var belts := []   # {id, a, da, ya, la, b, db, yb, lb, from, pts, mesh, items, len, obs}
var selected_belt = null
var _next_belt_id := 1


func _link_belt(ea: Dictionary, pa: int, eb: Dictionary, pb: int) -> void:
	var A: Dictionary = ports_of(ea)[pa]
	var B: Dictionary = ports_of(eb)[pb]
	var r := BeltSys.route(self, A["pos"], A["dir"], A["y"], B["pos"], -(B["dir"] as Vector2), B["y"], true, true)
	_build_belt(A["pos"], A["dir"], A["y"], {"id": ea["id"], "port": pa}, B["pos"], -(B["dir"] as Vector2), B["y"], {"id": eb["id"], "port": pb}, r["pts"], "", true)


func _build_belt(a: Vector2, da: Vector2, ya: float, la, b: Vector2, db: Vector2, yb: float, lb, pts: Array, carry: String = "", square: bool = true) -> Dictionary:
	var bl := {"id": _next_belt_id, "a": a, "da": da, "ya": ya, "la": la, "b": b, "db": db, "yb": yb, "lb": lb,
		"from": -1, "flow": [], "carry": carry, "square": square}
	_next_belt_id += 1
	belts.append(bl)
	_belt_geometry(bl, pts)
	return bl


func _belt_geometry(bl: Dictionary, pts: Array) -> void:
	if bl.has("mesh") and is_instance_valid(bl["mesh"]):
		bl["mesh"].queue_free()
	for o in bl.get("obs", []):
		obstacles.erase(o)
	bl["pts"] = pts
	bl["len"] = BeltSys.length_of(pts)
	bl["mesh"] = BeltSys.build_mesh(world, pts, minf(bl["ya"], bl["yb"]))
	bl["obs"] = BeltSys.obstacles_for(pts)
	for o in bl["obs"]:
		o["belt"] = bl
		obstacles.append(o)
	factory.on_belt_geometry(bl)   # items already riding it stay on
	if occ_img:
		_refresh_occupancy()


func belt_item(bl: Dictionary) -> String:
	if bl["la"] != null:
		var src = _entry_by_id(bl["la"]["id"])
		if src != null:
			return src["product"]
	return bl.get("carry", "")


## 0 at low water, 1 at high water (the sea's everyday swing, 0.43 to 0.48).
const TIDE_TOP := 0.48


func tide01() -> float:
	return clampf((water - IL.LOW_WATER) / (TIDE_TOP - IL.LOW_WATER), 0.0, 1.0)


func tide_word() -> String:
	var tv := tide01()
	var rising := cos(t * TAU / 70.0) > 0.0
	if tv > 0.8:
		return "high tide"
	if tv < 0.2:
		return "low tide"
	return "tide rising" if rising else "tide falling"


func water_y() -> float:
	return (water - W4.BASE_E) * W4.Y_SCALE


# --- belt snapshots: re-routing and undo ---------------------------------------
func belt_snapshot(bl: Dictionary) -> Dictionary:
	var items := []
	for it in bl.get("flow", []):
		items.append([it["it"], float(it["s"])])
	return {"id": bl["id"], "a": bl["a"], "da": bl["da"], "ya": bl["ya"], "la": bl["la"], "b": bl["b"], "db": bl["db"],
		"yb": bl["yb"], "lb": bl["lb"], "from": bl.get("from", -1), "pts": (bl["pts"] as Array).duplicate(),
		"paid": bl.get("paid", {}).duplicate(), "carry": bl.get("carry", ""), "square": bl.get("square", true), "items": items}


## Take a belt out of the world without refunding anything (its items go back
## onto it if it's restored). Belts chained from it keep pointing at its id.
func lift_belt(bl: Dictionary) -> Dictionary:
	var snap := belt_snapshot(bl)
	belts.erase(bl)
	for o in bl["obs"]:
		obstacles.erase(o)
	for it in bl.get("flow", []):
		factory._release(it)
	bl["flow"] = []
	(bl["mesh"] as Node3D).queue_free()
	_refresh_occupancy()
	return snap


## Put a lifted belt back exactly as it was (same id, shape, links, items).
func restore_belt(snap: Dictionary, with_items: bool = true) -> Dictionary:
	var bl := _build_belt(snap["a"], snap["da"], snap["ya"], snap["la"], snap["b"], snap["db"], snap["yb"], snap["lb"], snap["pts"], snap["carry"], snap["square"])
	bl["id"] = snap["id"]
	bl["from"] = snap["from"]
	bl["paid"] = snap["paid"].duplicate()
	if with_items:
		for i in range((snap["items"] as Array).size() - 1, -1, -1):
			var pr: Array = snap["items"][i]
			factory._push(bl, pr[0])
			bl["flow"][bl["flow"].size() - 1]["s"] = pr[1]
		# _push appends at the back; items were saved front first
		(bl["flow"] as Array).sort_custom(func(x, y): return float(x["s"]) > float(y["s"]))
	return bl


# --- undo ------------------------------------------------------------------------
var undo_stack := []        # what the player did, newest last (not saved)
var undo_btn: Button
const UNDO_MAX := 30


func remember(act: Dictionary) -> void:
	undo_stack.append(act)
	if undo_stack.size() > UNDO_MAX:
		undo_stack.pop_front()
	_refresh_undo()


## A building about to be taken down: what it was and which belts were plugged in.
func remember_unbuild(e: Dictionary) -> void:
	if factory.is_junction(e):
		return   # taking a junction down heals its belt; to branch again, drag a new one
	var links := []
	for bl in belts:
		for k in ["la", "lb"]:
			if bl[k] != null and bl[k]["id"] == e["id"]:
				links.append([bl["id"], k, int(bl[k]["port"])])
	var shafts_of := []
	for sh in _shafts_of(e):
		shafts_of.append({"a": sh["a"], "b": sh["b"], "flip": sh["flip"], "paid": sh.get("paid", {})})
	remember({"t": "unbuild", "key": e["key"], "id": e["id"], "pos": e["pos"], "rot": e["rot"], "y": e["y"],
		"product": e.get("product", ""), "var": e.get("var", 0), "set": factory.state(e)["set"] if factory.is_machine(e) else "",
		"paid": e.get("paid", {}).duplicate(), "links": links, "shafts": shafts_of, "what": NAMES.get(e["key"], e["key"])})


func _belt_by_id(id: int) -> Variant:
	for bl in belts:
		if bl["id"] == id:
			return bl
	return null


func _build_undo_button() -> void:
	undo_btn = _round_button(42, _icon_undo, undo)
	undo_btn.anchor_top = 1.0
	undo_btn.anchor_bottom = 1.0
	undo_btn.offset_left = EDGE + 4.0
	undo_btn.offset_right = EDGE + 46.0
	undo_btn.visible = false
	ui.add_child(undo_btn)


func _icon_undo(ci: Control, c: Vector2, r: float) -> void:
	var col := Color("#3d6a6a")
	ci.draw_arc(c + Vector2(r * 0.15, r * 0.1), r * 0.72, PI * 1.05, PI * 2.35, 18, col, 2.4, true)
	var tip := c + Vector2(r * 0.15, r * 0.1) + Vector2.from_angle(PI * 1.05) * r * 0.72
	ci.draw_colored_polygon(PackedVector2Array([tip + Vector2(-r * 0.42, -r * 0.05), tip + Vector2(r * 0.28, -r * 0.3), tip + Vector2(r * 0.12, r * 0.42)]), col)


func _refresh_undo() -> void:
	if undo_btn == null:
		return
	undo_btn.offset_top = -(bar_top + 14.0 + 42.0)
	undo_btn.offset_bottom = -(bar_top + 14.0)
	undo_btn.visible = not undo_stack.is_empty() and drawer_open == "" and not (machine_ui != null and machine_ui.is_open())
	undo_btn.move_to_front()


## Undo the newest thing the player did (paying again for what comes back).
func undo() -> void:
	if undo_stack.is_empty():
		return
	var act: Dictionary = undo_stack[undo_stack.size() - 1]
	var done := false
	match str(act["t"]):
		"build":
			var e = _entry_by_id(int(act["id"]))
			if e != null:
				_remove_placed(e, true)
			done = true
		"move":
			var e2 = _entry_by_id(int(act["id"]))
			if e2 != null:
				_move_placed(e2, act["pos"], act["rot"], act["y"])
			done = true
		"belt":
			var bl = _belt_by_id(int(act["id"]))
			if bl != null:
				_remove_belt(bl)
			for jid in act.get("junctions", []):
				var je = _entry_by_id(int(jid))
				if je != null:
					_remove_placed(je, true)
			done = true
		"shaft":
			for sh in shafts.duplicate():
				if sh["id"] == int(act["id"]):
					_remove_shaft(sh)
			done = true
		"unbelt":
			var snap: Dictionary = act["snap"]
			if factory.pay(snap["paid"]):
				restore_belt(snap, false)
				done = true
			else:
				_toast(short_text(factory.missing(snap["paid"])) + " to undo that")
		"unshaft":
			var ea = _entry_by_id(int(act["a"]))
			var eb = _entry_by_id(int(act["b"]))
			if ea != null and eb != null and factory.pay(act["paid"]):
				_build_shaft(ea, eb, act["flip"], act["paid"])
				done = true
			elif ea == null or eb == null:
				done = true
			else:
				_toast(short_text(factory.missing(act["paid"])) + " to undo that")
		"unbuild":
			if factory.pay(act["paid"]):
				var ne := _build_placed(act["key"], act["pos"], act["rot"], act["y"], true, {"id": int(act["id"]), "product": act["product"], "var": act["var"]})
				ne["paid"] = act["paid"]
				if act["set"] != "":
					ne["set"] = act["set"]
				for ln in act["links"]:
					var b2 = _belt_by_id(int(ln[0]))
					if b2 != null and b2[ln[1]] == null:
						b2[ln[1]] = {"id": ne["id"], "port": ln[2]}
						_reroute_belt(b2)
				for sd in act["shafts"]:
					var other = _entry_by_id(int(sd["b"] if int(sd["a"]) == ne["id"] else sd["a"]))
					if other != null and factory.pay(sd["paid"]):
						var a_e = ne if int(sd["a"]) == ne["id"] else other
						var b_e = other if a_e == ne else ne
						_build_shaft(a_e, b_e, sd["flip"], sd["paid"])
				done = true
			else:
				_toast(short_text(factory.missing(act["paid"])) + " to undo that")
		"reroute":
			var nb = _belt_by_id(int(act["id"]))
			var old: Dictionary = act["before"]
			if nb != null:
				var now := lift_belt(nb)
				factory.refund(now["paid"])
				for it in now["items"]:
					_add_inv(it[0], 1)
			if factory.pay(old["paid"]):
				restore_belt(old, false)
			done = true
	if done:
		undo_stack.pop_back()
		_toast("Undone: " + str(act.get("what", "that")))
		_changed()
	_refresh_undo()


# --- junctions: branching off and joining belts --------------------------------
const JHALF := 0.35


## The point and heading `s` tiles along a belt.
func _belt_point(bl: Dictionary, s: float) -> Vector3:
	var pts: Array = bl["pts"]
	var cum: PackedFloat32Array = bl["cum"]
	s = clampf(s, 0.0, float(bl["len"]))
	var i := 0
	while i < pts.size() - 2 and cum[i + 1] < s:
		i += 1
	var seg: float = cum[i + 1] - cum[i]
	var k := (s - cum[i]) / seg if seg > 1e-4 else 0.0
	return (pts[i] as Vector3).lerp(pts[i + 1], k)


func _belt_dir(bl: Dictionary, s: float) -> Vector2:
	var p0 := _belt_point(bl, maxf(s - 0.1, 0.0))
	var p1 := _belt_point(bl, minf(s + 0.1, float(bl["len"])))
	return Vector2(p1.x - p0.x, p1.z - p0.z).normalized()


## The spot on a belt's middle nearest `p` where a junction fits:
## {bl, s, c, y, dir}; {why} if it's too near an end or a bend; {} if no belt is close.
func belt_spot(p: Vector2, radius: float, exclude = null) -> Dictionary:
	var best := radius
	var hit := {}
	for bl in belts:
		if bl == exclude or not bl.has("cum"):
			continue
		var pts: Array = bl["pts"]
		var cum: PackedFloat32Array = bl["cum"]
		for i in range(pts.size() - 1):
			var a2 := Vector2(pts[i].x, pts[i].z)
			var b2 := Vector2(pts[i + 1].x, pts[i + 1].z)
			var ab := b2 - a2
			var l2 := ab.length_squared()
			if l2 < 1e-8:
				continue
			var t := clampf((p - a2).dot(ab) / l2, 0.0, 1.0)
			var d := (a2 + ab * t).distance_to(p)
			if d < best:
				best = d
				hit = {"bl": bl, "s": cum[i] + t * sqrt(l2)}
	if hit.is_empty():
		return hit
	var bl2: Dictionary = hit["bl"]
	var s2: float = hit["s"]
	if s2 < JHALF + 0.3 or s2 > float(bl2["len"]) - JHALF - 0.3:
		return {"why": "Too near the belt's end"}
	if absf(_belt_dir(bl2, s2 - JHALF).angle_to(_belt_dir(bl2, s2 + JHALF))) > 0.2:
		return {"why": "Branch from a straight stretch"}
	var c3 := _belt_point(bl2, s2)
	hit["c"] = Vector2(c3.x, c3.z)
	hit["y"] = c3.y
	hit["dir"] = _belt_dir(bl2, s2)
	return hit


## Cut a belt around a spot and put a junction there: the belt keeps its id and
## now ends in the junction's back; a new belt carries on from its front to
## wherever the old one went. Items, costs and chained belts follow. Returns the
## junction, or null.
func _cut_belt(spot: Dictionary, jk: String) -> Variant:
	var bl: Dictionary = spot["bl"]
	if not belts.has(bl):
		return null
	var s: float = spot["s"]
	var dir: Vector2 = spot["dir"]
	var y: float = spot["y"]
	var je := _build_placed(jk, spot["c"], dir.angle(), y, true)
	var ports := ports_of(je)
	var in_i := 0 if jk == "splitter" else 1
	var out_i := 1 if jk == "splitter" else 0
	var p_in: Vector2 = ports[in_i]["pos"]
	var p_out: Vector2 = ports[out_i]["pos"]
	var s0 := s - JHALF
	var s1 := s + JHALF
	var pts: Array = bl["pts"]
	var cum: PackedFloat32Array = bl["cum"]
	var up := []
	var dn := []
	for i in range(pts.size()):
		if cum[i] < s0 - 0.03:
			up.append(pts[i])
		elif cum[i] > s1 + 0.03:
			dn.append(pts[i])
	up.append(Vector3(p_in.x, y, p_in.y))
	dn.push_front(Vector3(p_out.x, y, p_out.y))
	# what it cost splits by length (so the two halves still refund the whole)
	var L: float = bl["len"]
	var paid: Dictionary = bl.get("paid", {})
	var pu := {}
	var pd := {}
	for it in paid:
		var v := int(paid[it])
		var u := int(floor(v * s0 / maxf(L, 0.01)))
		if u > 0:
			pu[it] = u
		if v - u > 0:
			pd[it] = v - u
	var nb := _build_belt(p_out, dir, y, {"id": je["id"], "port": out_i}, bl["b"], bl["db"], bl["yb"], bl["lb"], dn, "", bl.get("square", true))
	nb["paid"] = pd
	for o in belts:
		if o != nb and o.get("from", -1) == bl["id"]:
			o["from"] = nb["id"]
	# items: before the cut stay on, after it move to the new belt, under the junction go in it
	var keep := []
	var moved := []
	var js: Dictionary = factory.jstate(je)
	for it in bl.get("flow", []):
		var fs: float = it["s"]
		if fs <= s0:
			keep.append(it)
		elif fs >= s1:
			it["s"] = fs - s1
			it["c"] = 0
			moved.append(it)
		else:
			if js["buf"].size() < FX.JUNCTION_BUF:
				js["buf"].append(it["it"])
			else:
				_add_inv(it["it"], 1)
			factory._release(it)
	nb["flow"] = moved
	bl["flow"] = keep
	bl["b"] = p_in
	bl["db"] = dir
	bl["yb"] = y
	bl["lb"] = {"id": je["id"], "port": in_i}
	bl["paid"] = pu
	_belt_geometry(bl, up)
	return je


## Undo a cut: a junction left with just its straight-through pair (back in,
## front out) becomes one belt again. True if it did.
func _heal_junction(je: Dictionary) -> bool:
	var ins := []
	var outs := []
	for bl in belts:
		if bl["lb"] != null and bl["lb"]["id"] == je["id"]:
			ins.append(bl)
		if bl["la"] != null and bl["la"]["id"] == je["id"]:
			outs.append(bl)
	var in_i := 0 if je["key"] == "splitter" else 1
	var out_i := 1 if je["key"] == "splitter" else 0
	if ins.size() != 1 or outs.size() != 1 or int(ins[0]["lb"]["port"]) != in_i or int(outs[0]["la"]["port"]) != out_i:
		return false
	var bi: Dictionary = ins[0]
	var bo: Dictionary = outs[0]
	var pts: Array = (bi["pts"] as Array).duplicate()
	pts.append_array(bo["pts"])
	var off: float = float(bi["len"]) + Vector3(bi["pts"][bi["pts"].size() - 1]).distance_to(bo["pts"][0])
	var flow := []
	for it in bo.get("flow", []):
		it["s"] = float(it["s"]) + off
		it["c"] = 0
		flow.append(it)
	for it2 in bi.get("flow", []):
		flow.append(it2)
	var paid: Dictionary = bi.get("paid", {}).duplicate()
	for it3 in bo.get("paid", {}):
		paid[it3] = int(paid.get(it3, 0)) + int(bo["paid"][it3])
	bi["b"] = bo["b"]
	bi["db"] = bo["db"]
	bi["yb"] = bo["yb"]
	bi["lb"] = bo["lb"]
	bi["paid"] = paid
	bi["flow"] = flow
	for o in belts:
		if o.get("from", -1) == bo["id"]:
			o["from"] = bi["id"]
	belts.erase(bo)
	for o2 in bo["obs"]:
		obstacles.erase(o2)
	(bo["mesh"] as Node3D).queue_free()
	_belt_geometry(bi, pts)
	return true


## Re-plug a belt to wherever its machines' ports are now.
func _reroute_belt(bl: Dictionary) -> void:
	if bl["la"] != null:
		var ea = _entry_by_id(bl["la"]["id"])
		if ea != null:
			var A: Dictionary = ports_of(ea)[bl["la"]["port"]]
			bl["a"] = A["pos"]
			bl["da"] = A["dir"]
			bl["ya"] = A["y"]
	if bl["lb"] != null:
		var eb = _entry_by_id(bl["lb"]["id"])
		if eb != null:
			var B: Dictionary = ports_of(eb)[bl["lb"]["port"]]
			bl["b"] = B["pos"]
			bl["db"] = -(B["dir"] as Vector2)
			bl["yb"] = B["y"]
	# a loose end keeps the heading it was built with (so belts chained from it stay smooth)
	var r := BeltSys.route(self, bl["a"], bl["da"], bl["ya"], bl["b"], bl["db"], bl["yb"], bl.get("square", true), true)
	bl["db"] = r["db"]
	_belt_geometry(bl, r["pts"])


func _remove_belt(bl: Dictionary) -> void:
	belts.erase(bl)
	for o in belts:
		if o.get("from", -1) == bl["id"]:
			o["from"] = -1
	for o in bl["obs"]:
		obstacles.erase(o)
	# whatever was riding it goes back into the stores, and so does what it cost
	var back: Dictionary = factory.clear_belt(bl)
	for it in back:
		_add_inv(it, back[it])
	factory.refund(bl.get("paid", {}))
	var m: Node3D = bl["mesh"]
	if sound:
		sound.play("remove", -6.0)
	_dust(m.global_position + Vector3(bl["pts"][bl["pts"].size() / 2]), 0.3)
	m.queue_free()
	_refresh_occupancy()


# --- drive shafts ---------------------------------------------------------------
## Where a building's brass knob is, in the world.
func socket_of(e: Dictionary) -> Vector3:
	var sk: Array = PL.SOCKETS[e["key"]]
	var p: Vector2 = e["pos"] + PL._rot2(sk[0], e["rot"])
	return Vector3(p.x, e["y"] + SHAFT_H, p.y)


func socket_room(e: Dictionary) -> bool:
	if not PL.SOCKETS.has(e["key"]):
		return false
	var n := 0
	for sh in shafts:
		if sh["a"] == e["id"] or sh["b"] == e["id"]:
			n += 1
	return n < int(PL.SOCKETS[e["key"]][1])


func _build_shaft(ea: Dictionary, eb: Dictionary, flip: bool, paid: Dictionary = {}) -> Dictionary:
	var sh := {"id": _next_shaft_id, "a": ea["id"], "b": eb["id"], "flip": flip, "paid": paid, "s": 0.0, "nodes": [], "obs": []}
	_next_shaft_id += 1
	shafts.append(sh)
	_shaft_geometry(sh)
	factory.power_dirty = true
	return sh


func _shaft_geometry(sh: Dictionary) -> void:
	for n in sh["nodes"]:
		if is_instance_valid(n):
			n.queue_free()
	for o in sh["obs"]:
		obstacles.erase(o)
	anims = anims.filter(func(a): return a.get("shaft") != sh)
	var ea = _entry_by_id(sh["a"])
	var eb = _entry_by_id(sh["b"])
	if ea == null or eb == null:
		sh["pts"] = []
		sh["nodes"] = []
		sh["obs"] = []
		return
	sh["pts"] = ShaftSys.route(socket_of(ea), socket_of(eb), sh["flip"])
	var holder := Node3D.new()
	world.add_child(holder)
	sh["nodes"] = [holder]
	_shaft_mesh(holder, sh["pts"], sh)
	sh["obs"] = ShaftSys.obstacles_for(sh["pts"])
	for o in sh["obs"]:
		o["shaft"] = sh
		obstacles.append(o)


## Axles (one spinning node per straight run), posts down to the ground and a
## gearbox at each corner.
func _shaft_mesh(parent: Node3D, pts: Array, sh, flat_ground: float = -100.0) -> void:
	var k := Kit.new()
	k.base_y = (pts[0] as Vector3).y - 0.5
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var L := a.distance_to(b)
		var dir := (b - a).normalized()
		var axle := Node3D.new()
		axle.position = (a + b) * 0.5
		axle.basis = Basis(dir, Vector3.UP, dir.cross(Vector3.UP).normalized())
		parent.add_child(axle)
		var ak := Kit.new()
		ak.base_y = -0.6
		ak.ao_floor = 0.9
		ak.rod(Vector3(-L * 0.5, 0, 0), Vector3(L * 0.5, 0, 0), 0.042, Color("#a47a50"), P4.PLANKS, 8)
		# brass collars and a painted key so you can see it turn
		var x := -L * 0.5 + 0.25
		while x < L * 0.5 - 0.1:
			ak.rod(Vector3(x - 0.03, 0, 0), Vector3(x + 0.03, 0, 0), 0.055, P4.BRASS, P4.BRASSY, 10)
			ak.box(Vector3(x + 0.12, 0.032, 0), Vector3(0.12, 0.022, 0.03), Color("#d9605a"), P4.PLAIN, 0.005)
			x += 0.6
		ak.commit(axle)
		if sh != null:
			anims.append({"kind": "axle", "node": axle, "shaft": sh})
		# posts
		var along := 0.45
		while along < L - 0.2:
			var pp := a + dir * along
			var g := gy(pp.x, pp.z) if flat_ground < -50.0 else flat_ground
			k.box(Vector3(pp.x, g, pp.z), Vector3(0.07, maxf(0.05, pp.y - g - 0.03), 0.07), P4.WOOD_D, P4.PLANKS, 0.01)
			along += 1.1
	for i in range(1, pts.size() - 1):
		var c: Vector3 = pts[i]
		k.box(c - Vector3(0, 0.1, 0), Vector3(0.2, 0.2, 0.2), P4.BRASS, P4.BRASSY, 0.03)
		var g2 := gy(c.x, c.z) if flat_ground < -50.0 else flat_ground
		k.box(Vector3(c.x, g2, c.z), Vector3(0.09, maxf(0.05, c.y - g2 - 0.1), 0.09), P4.WOOD_D, P4.PLANKS, 0.01)
	k.commit(parent)


func _remove_shaft(sh: Dictionary, refund: bool = true) -> void:
	shafts.erase(sh)
	for n in sh["nodes"]:
		if is_instance_valid(n):
			n.queue_free()
	for o in sh["obs"]:
		obstacles.erase(o)
	anims = anims.filter(func(a): return a.get("shaft") != sh)
	if refund:
		factory.refund(sh.get("paid", {}))
	if not sh["pts"].is_empty():
		var mid: Vector3 = sh["pts"][sh["pts"].size() / 2]
		_dust(mid, 0.25)
	factory.power_dirty = true


func _shafts_of(e: Dictionary) -> Array:
	return shafts.filter(func(sh): return sh["a"] == e["id"] or sh["b"] == e["id"])


## Shafts ride above the ground, so they're picked by where they look on screen.
func _shaft_at(screen: Vector2) -> Variant:
	var best = null
	var best_d := 18.0
	for sh in shafts:
		var p: Array = sh["pts"]
		for i in range(1, p.size()):
			var a: Vector3 = p[i - 1]
			var b: Vector3 = p[i]
			if cam.is_position_behind(a) or cam.is_position_behind(b):
				continue
			var d := Geometry2D.get_closest_point_to_segment(screen, cam.unproject_position(a), cam.unproject_position(b)).distance_to(screen)
			if d < best_d:
				best_d = d
				best = sh
	return best


func _start_shaft() -> void:
	if not factory.is_unlocked("shaft"):
		_toast("Drive shafts come with the Harbor shipment")
		return
	_close_drawer()
	_placing_changed(true)
	shaft_tool.begin()


func _belt_at(screen: Vector2) -> Variant:
	var hit := _screen_to_ground(screen)
	var g := Vector2(hit.x, hit.z)
	for bl in belts:
		for o in bl["obs"]:
			if placer._point_in(g, {"pos": o["pos"], "half": o["half"] + Vector2(0.05, 0.08), "rot": o["rot"]}):
				return bl
	return null


func _close_belt_bar() -> void:
	if sel != null and sel["kind"] == "belt":
		_deselect()


# --- selection bubble: tap something, act on it right where it is ----------
const NAMES := {"miner": "Pump Drill", "harvester": "Kelp Raft", "smelter": "Stone Kiln", "constructor": "Press Works",
	"lamp": "Lamp Post", "laundry": "Washing Line", "foundation": "Foundation", "foundation2": "Big Foundation",
	"hub": "Lighthouse", "crate": "Supply Crate", "woodcutter": "Woodcutter's Hut", "sawmill": "Sawmill", "tidemill": "Tide Mill", "gearbox": "Gearbox", "splitter": "Splitter", "merger": "Merger", "burner": "Wood Burner", "assembler": "Assembler", "foundry": "Foundry", "flag": "Flag", "bench": "Bench", "planter": "Planter", "bunting": "Bunting", "fountain": "Fountain", "tree": "Tree", "palm": "Palm", "bush": "Flower Bush", "rock": "Boulder"}
var sel = null             # {kind: nature|building|belt|node, obj, at: Vector3}
var bubble: PanelContainer
var bubble_tail: Control
var bubble_title: Label
var bubble_sub: Label
var axe_btn: Button
var move_btn: Button
var remove_btn: Button
var set_btn: Button
var info_btn: Button
var status_dot: Control
var power_row: HBoxContainer
var bubble_power: Label
var _axe_down := false
var _axe_moved := 0.0
var _axe_swiped := false
var swiping := false
var _swipe_last := Vector2.ZERO
var _swipe_count := 0
var _swipe_gain := {}
var swipe_cursor: Control
var _swipe_taught := false


func _build_bubble() -> void:
	bubble = PanelContainer.new()
	var bs := _soft(Color(1, 1, 1, 0.94), 18, 6)
	bs.set_content_margin_all(8)
	bubble.add_theme_stylebox_override("panel", bs)
	bubble.visible = false
	ui.add_child(bubble)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 4)
	bubble.add_child(v)
	bubble_title = _t("head")
	bubble_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(bubble_title)
	# status: a coloured dot (working / waiting / full / off) and what it's doing
	var srow := HBoxContainer.new()
	srow.alignment = BoxContainer.ALIGNMENT_CENTER
	srow.add_theme_constant_override("separation", 5)
	srow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(srow)
	status_dot = Control.new()
	status_dot.custom_minimum_size = Vector2(10, 10)
	status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_dot.draw.connect(func():
		status_dot.draw_circle(Vector2(5, 5), 5.0, status_dot.get_meta("col", Color("#b8c0c0")))
		status_dot.draw_circle(Vector2(3.6, 3.6), 1.6, Color(1, 1, 1, 0.5)))
	srow.add_child(status_dot)
	bubble_sub = _t("small")
	bubble_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	srow.add_child(bubble_sub)
	# power: a little bolt and the speed it gives
	power_row = HBoxContainer.new()
	power_row.alignment = BoxContainer.ALIGNMENT_CENTER
	power_row.add_theme_constant_override("separation", 5)
	power_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(power_row)
	var bolt := Control.new()
	bolt.custom_minimum_size = Vector2(12, 14)
	bolt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bolt.draw.connect(func(): _draw_bolt(bolt, Vector2(6, 7), 6.0))
	power_row.add_child(bolt)
	bubble_power = _t("small")
	power_row.add_child(bubble_power)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 8)
	v.add_child(row)
	axe_btn = _round_button(52, placer._ic_axe, _on_axe_pressed)
	axe_btn.gui_input.connect(_axe_input)
	row.add_child(axe_btn)
	move_btn = _round_button(42, _icon_move, func():
		if sel != null and sel["kind"] == "belt":
			var bl: Dictionary = sel["obj"]
			_deselect()
			_placing_changed(true)
			belt_tool.reroute(bl)
		elif sel != null and sel["kind"] in ["nature", "building"]:
			var e: Dictionary = sel["obj"]
			_placing_changed(true)
			placer.begin(e["key"], e))
	row.add_child(move_btn)
	remove_btn = _round_button(42, placer._ic_trash, func():
		if sel == null:
			return
		if sel["kind"] == "belt":
			remember({"t": "unbelt", "snap": belt_snapshot(sel["obj"]), "what": "Conveyor"})
			_remove_belt(sel["obj"])
		elif sel["kind"] == "shaft":
			remember({"t": "unshaft", "a": sel["obj"]["a"], "b": sel["obj"]["b"], "flip": sel["obj"]["flip"], "paid": sel["obj"].get("paid", {}), "what": "Drive Shaft"})
			_remove_shaft(sel["obj"])
		elif sel["kind"] == "building":
			remember_unbuild(sel["obj"])
			_remove_placed(sel["obj"], true)
		_deselect()
		_changed())
	row.add_child(remove_btn)
	# the Press Works makes plates or rods: one tap switches
	set_btn = Button.new()
	set_btn.focus_mode = Control.FOCUS_NONE
	_btn_text(set_btn)
	for st in ["normal", "hover", "pressed"]:
		set_btn.add_theme_stylebox_override(st, _soft(Color("#e8f4f1"), 12, 2))
	set_btn.custom_minimum_size = Vector2(0, 40)
	set_btn.button_down.connect(_tick)
	set_btn.pressed.connect(func():
		if sel != null and sel["kind"] == "building":
			factory.cycle_setting(sel["obj"])
			_select_text())
	row.add_child(set_btn)
	info_btn = _round_button(42, _icon_info, func():
		if sel != null and sel["kind"] == "building":
			_open_info(sel["obj"]))
	row.add_child(info_btn)
	bubble_tail = Control.new()
	bubble_tail.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bubble_tail.custom_minimum_size = Vector2(18, 10)
	bubble_tail.size = Vector2(18, 10)
	bubble_tail.draw.connect(func():
		bubble_tail.draw_colored_polygon(PackedVector2Array([Vector2(0, 0), Vector2(18, 0), Vector2(9, 10)]), Color(1, 1, 1, 0.94)))
	bubble_tail.visible = false
	ui.add_child(bubble_tail)
	swipe_cursor = Control.new()
	swipe_cursor.mouse_filter = Control.MOUSE_FILTER_IGNORE
	swipe_cursor.size = Vector2(56, 56)
	swipe_cursor.pivot_offset = Vector2(28, 28)
	swipe_cursor.draw.connect(func():
		swipe_cursor.draw_circle(Vector2(28, 28), 26, Color(1, 1, 1, 0.85))
		placer._ic_axe(swipe_cursor, Vector2(28, 28), 17.0)
		if _swipe_count > 1:
			swipe_cursor.draw_string(font_b, Vector2(40, 12), "x%d" % _swipe_count, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color("#2f6f6a")))
	swipe_cursor.visible = false
	ui.add_child(swipe_cursor)


func _icon_move(ci: Control, c: Vector2, r: float) -> void:
	# four little arrows: pick it up and put it somewhere else
	var col := INK
	for d in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		var tip: Vector2 = c + d * r * 0.85
		var n := Vector2(-d.y, d.x)
		ci.draw_line(c + d * r * 0.2, tip - d * r * 0.2, col, r * 0.16, true)
		ci.draw_colored_polygon(PackedVector2Array([tip, tip - d * r * 0.32 + n * r * 0.22, tip - d * r * 0.32 - n * r * 0.22]), col)


func _tap_select(screen: Vector2) -> void:
	# a building under the finger wins over a drive shaft running over or into it
	var e = _placed_at(screen)
	var sh0 = _shaft_at(screen) if e == null or e["key"] in PL.NATURE else null
	if sh0 != null:
		var hp := _screen_to_ground(screen)
		_select("shaft", sh0, Vector3(hp.x, (sh0["pts"][0] as Vector3).y + 0.15, hp.z))
		return
	if e != null:
		if e["key"] in PL.NATURE:
			if sel != null and sel["obj"] == e:
				_chop(e)   # tapping the selected tree again chops it
				_deselect()
				return
			_select("nature", e, Vector3(e["pos"].x, e["y"] + NATURE_SHAPE[e["key"]][0] * 0.85, e["pos"].y))
		elif factory.is_machine(e) or e["key"] in ["tidemill", "burner"]:
			machine_ui.open(e)   # machines: straight to their panel
		else:
			var f: Array = PL.FOOT[e["key"]]
			_select("building", e, Vector3(e["pos"].x, e["y"] + 0.4 + maxf(f[0].x, f[0].y) * 0.35, e["pos"].y))
		return
	var bl = _belt_at(screen)
	if bl != null:
		var hit := _screen_to_ground(screen)
		_select("belt", bl, hit + Vector3(0, 0.25, 0))
		return
	var nd = _node_at(screen)
	if nd != null:
		if sel != null and sel["kind"] == "node" and sel["obj"] == nd:
			dig(nd)   # tapping the selected node again digs a little ore by hand
			return
		_select("node", nd, Vector3(nd["pos"].x, gy(nd["pos"].x, nd["pos"].y) + 0.45, nd["pos"].y))
		return
	_deselect()
	if machine_ui != null:
		machine_ui.close()


func _select(kind: String, obj, at: Vector3) -> void:
	if machine_ui != null:
		machine_ui.close()
	sel = {"kind": kind, "obj": obj, "at": at}
	selected_belt = obj if kind == "belt" else null
	axe_btn.visible = kind == "nature"
	move_btn.visible = kind == "nature" or kind == "belt" or (kind == "building" and not (obj["key"] in FX.JUNCTIONS))
	remove_btn.visible = kind == "belt" or kind == "shaft" or (kind == "building" and not (obj["key"] in PL.KEEP))
	set_btn.visible = false
	info_btn.visible = false
	# machine bubbles keep one width, so their changing status doesn't make them jump
	var wide: bool = kind == "building" and (factory.is_machine(obj) or obj["key"] in ["tidemill", "hub", "gearbox"])
	bubble.custom_minimum_size.x = 240.0 if wide else 0.0
	bubble_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART if wide else TextServer.AUTOWRAP_OFF
	bubble_sub.custom_minimum_size.x = 196.0 if wide else 0.0
	bubble_power.autowrap_mode = bubble_sub.autowrap_mode
	bubble_power.custom_minimum_size.x = bubble_sub.custom_minimum_size.x
	_select_text()
	bubble.reset_size()
	bubble.call_deferred("reset_size")
	bubble.visible = true
	bubble_tail.visible = true
	_update_bubble()


## The bubble's words (machines' status changes as they work, so this re-runs).
func _select_text() -> void:
	if sel == null:
		return
	var kind: String = sel["kind"]
	var obj = sel["obj"]
	if kind != "building":
		power_row.visible = false
		status_dot.visible = false
	match kind:
		"nature":
			bubble_title.text = "%s  %s" % [NAMES[obj["key"]], _yield_text(_nature_yield(obj))]
			bubble_sub.text = "Tap it again to chop" if _swipe_taught else "Tap again to chop - or drag the axe across trees"
		"building":
			bubble_title.text = NAMES.get(obj["key"], obj["key"].capitalize())
			var st: String = factory.status_of(obj)
			if obj["key"] == "hub":
				st = "Everything delivered here goes into the stores"
			elif obj["key"] == "tidemill":
				st = factory.mill_text(obj)
			elif obj["key"] == "gearbox":
				st = "Branches and turns drive shafts"
			elif obj["key"] == "splitter":
				st = "Shares a belt between its outputs, in turn (holding %d)" % factory.jstate(obj)["buf"].size()
			elif obj["key"] == "merger":
				st = "Joins belts into one, taking each in turn (holding %d)" % factory.jstate(obj)["buf"].size()
			bubble_sub.text = st if st != "" else ("Move it, or take it down" if remove_btn.visible else "Move it anywhere")
			var pw: String = factory.power_text(obj)
			bubble_power.text = pw
			power_row.visible = pw != ""
			status_dot.visible = factory.is_machine(obj)
			status_dot.set_meta("col", STATE_COLS.get(factory.state_of(obj), Color("#b8c0c0")))
			status_dot.queue_redraw()
			if set_btn.visible:
				set_btn.text = "  Iron into: %s  " % ("plates" if factory.state(obj)["set"] == "plates" else "rods")
		"belt":
			bubble_title.text = "Conveyor"
			var fl: Array = obj.get("flow", [])
			bubble_sub.text = ("Carrying %d %s" % [fl.size(), ITEMS[fl[0]["it"]][0].to_lower()]) if not fl.is_empty() else "Empty for now"
			var stuck: String = factory.stuck_why(obj)
			if stuck != "":
				bubble_sub.text = stuck + ". Tap Move to re-route it, or remove it."
		"shaft":
			bubble_title.text = "Drive Shaft"
			var spd := float(obj.get("s", 0.0))
			bubble_sub.text = ("Turning (%.0f%% power)" % (spd * 100.0)) if spd > 0.01 else "Still - no Tide Mill on this line"
		"node":
			var nm: String = IL.NODE_NAMES[obj["type"]]
			bubble_title.text = ("Rich " + nm.to_lower()) if obj["rich"] else nm
			var drilled := false
			for e in placed:
				if e["key"] == "miner" and (e["pos"] as Vector2).distance_to(obj["pos"]) < 0.3:
					drilled = true
			var it_nm: String = ITEMS[FX.NODE_ITEM[obj["type"]]][0].to_lower()
			bubble_sub.text = "Being drilled" if drilled else "Tap again to dig %d %s by hand, or put a Pump Drill on it" % [3 if obj["rich"] else 2, it_nm]


# --- one thing open at a time ---------------------------------------------------------
## Opening a panel (or starting a tool) closes the others: the drawer, the
## settings sheet, the stores grid and the info sheet.
func _close_overlays(keep: String = "") -> void:
	if keep != "unlock":
		_hide_unlocked()
	if keep != "drawer" and drawer_open != "":
		_close_drawer()
	if keep != "menu" and menu_panel != null:
		menu_panel.visible = false
	if keep != "stores" and stores_sheet != null:
		stores_sheet.visible = false
	if keep != "info" and info_sheet != null:
		info_sheet.visible = false
		info_for = null
	if keep != "machine" and machine_ui != null:
		machine_ui.close()


# --- the info sheet: everything about one machine --------------------------------
var info_sheet: PanelContainer
var info_box: VBoxContainer
var info_for = null
var _info_t := 0.0
var info_title: Label
var info_close: Button


func _build_info_sheet() -> void:
	info_sheet = PanelContainer.new()
	var ss := _soft(Color(1, 1, 1, 0.95), 20, 8)
	ss.set_content_margin_all(12)
	info_sheet.add_theme_stylebox_override("panel", ss)
	info_sheet.anchor_top = 1.0
	info_sheet.anchor_bottom = 1.0
	info_sheet.anchor_right = 1.0
	info_sheet.offset_left = EDGE
	info_sheet.offset_right = -EDGE
	info_sheet.offset_bottom = -(bar_top + 8)
	info_sheet.grow_vertical = Control.GROW_DIRECTION_BEGIN
	info_sheet.visible = false
	ui.add_child(info_sheet)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 6)
	info_sheet.add_child(iv)
	# the title row and its close button are built once (a refill never eats a tap)
	var head := _info_row()
	info_title = _t("title")
	info_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(info_title)
	info_close = _round_button(34, placer._ic_x, func(): _close_overlays())
	head.add_child(info_close)
	iv.add_child(head)
	info_box = VBoxContainer.new()
	info_box.add_theme_constant_override("separation", 6)
	iv.add_child(info_box)


func _open_info(e: Dictionary) -> void:
	_close_overlays("info")
	info_for = e
	_fill_info()
	info_sheet.visible = true


func _info_row() -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


## Icons for a set of items with how many: [icon 2] [icon 1]
func _items_row(h: HBoxContainer, items: Dictionary, dim: bool = false) -> void:
	for it in items:
		var ic := _item_icon(it, 18)
		if dim:
			ic.modulate.a = 0.45
		h.add_child(ic)
		var l := _t("strong", "%s %s" % [str(items[it]), ITEMS[it][0].to_lower()])
		if dim:
			l.modulate.a = 0.45
		h.add_child(l)


func _fill_info() -> void:
	var e: Dictionary = info_for
	for c in info_box.get_children():
		info_box.remove_child(c)
		c.queue_free()
	info_title.text = NAMES.get(e["key"], e["key"].capitalize())
	if factory.is_machine(e):
		var srow := _info_row()
		var dot := Control.new()
		dot.custom_minimum_size = Vector2(12, 12)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		var dcol: Color = STATE_COLS.get(factory.state_of(e), Color("#b8c0c0"))
		dot.draw.connect(func(): dot.draw_circle(Vector2(6, 6), 6.0, dcol))
		srow.add_child(dot)
		var st := _t("body", factory.status_of(e))
		st.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		st.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		srow.add_child(st)
		info_box.add_child(srow)
	# what it makes
	info_box.add_child(_t("caption", "MAKES"))
	match e["key"]:
		"miner":
			var nd = factory.node_under(e)
			var r1 := _info_row()
			if nd == null:
				r1.add_child(_t("body", "Nothing - it isn't on a node"))
			else:
				r1.add_child(_t("body", ("Rich " if nd["rich"] else "") + IL.NODE_NAMES[nd["type"]].to_lower() + "  ->"))
				_items_row(r1, {FX.NODE_ITEM[nd["type"]]: 1})
				r1.add_child(_t("small", "every %.1f s" % ((FX.RICH_TIME if nd["rich"] else FX.DRILL_TIME) / factory.shown_speed(e))))
			info_box.add_child(r1)
		"woodcutter":
			var r2 := _info_row()
			var n: int = factory.trees_near(e)
			r2.add_child(_t("body", "%d trees nearby  ->" % n))
			_items_row(r2, {"wood": 1})
			if n > 0:
				r2.add_child(_t("small", "every %.1f s" % (FX.WOODCUT_TIME / minf(1.0, n / 4.0) / factory.shown_speed(e))))
			info_box.add_child(r2)
		"tidemill":
			info_box.add_child(_t("body", factory.mill_text(e)))
			info_box.add_child(_t("small", "More power the higher the tide: full at high water, 40% at low."))
		_:
			if not FX.RECIPES.has(e["key"]):
				info_box.add_child(_t("small", "Nothing - it's not a machine"))
			for ri in (factory.recipes_info(e) if FX.RECIPES.has(e["key"]) else []):
				var rr: Dictionary = ri["r"]
				var row := _info_row()
				_items_row(row, rr["in"], not ri["ok"])
				var arrow := _t("strong", "->")
				arrow.modulate.a = 1.0 if ri["ok"] else 0.45
				row.add_child(arrow)
				_items_row(row, rr["out"], not ri["ok"])
				row.add_child(_t("small", ri["why"] if ri["why"] != "" else "%.1f s" % (float(rr["time"]) / factory.shown_speed(e))))
				if ri["active"]:
					var hl := PanelContainer.new()
					var hs := _soft(Color("#e6f4f0"), 10, 0)
					hs.set_content_margin_all(4)
					hl.add_theme_stylebox_override("panel", hs)
					hl.mouse_filter = Control.MOUSE_FILTER_IGNORE
					hl.add_child(row)
					info_box.add_child(hl)
				else:
					info_box.add_child(row)
	# rate and power
	var rates: Dictionary = factory.rate_per_min(e) if factory.is_machine(e) else {}
	for it in rates:
		var rrow := _info_row()
		rrow.add_child(_item_icon(it, 16))
		rrow.add_child(_t("strong", "%s: up to %d a minute" % [ITEMS[it][0], int(round(rates[it]))]))
		info_box.add_child(rrow)
	var pw: String = factory.power_text(e)
	if pw != "":
		var prow := _info_row()
		var bolt := Control.new()
		bolt.custom_minimum_size = Vector2(12, 14)
		bolt.draw.connect(func(): _draw_bolt(bolt, Vector2(6, 7), 6.0))
		prow.add_child(bolt)
		prow.add_child(_t("small", pw))
		info_box.add_child(prow)
	# what it's holding
	var held: Dictionary = factory.contents(e) if factory.is_machine(e) else {}
	if not held.is_empty():
		info_box.add_child(_t("caption", "HOLDING"))
		var hrow := _info_row()
		_items_row(hrow, held)
		info_box.add_child(hrow)


const STATE_COLS := {"working": Color("#3fbf8f"), "waiting": Color("#f0b429"), "full": Color("#e07a4f"), "off": Color("#b8c0c0"), "idle": Color("#b8c0c0")}


func _draw_bolt(ci: Control, c: Vector2, r: float) -> void:
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.2, -r), c + Vector2(-r * 0.6, r * 0.15), c + Vector2(-r * 0.05, r * 0.15),
		c + Vector2(-r * 0.25, r), c + Vector2(r * 0.6, -r * 0.2), c + Vector2(r * 0.05, -r * 0.2)]), Color("#e0a92e"))


func _icon_info(ci: Control, c: Vector2, r: float) -> void:
	ci.draw_arc(c, r * 0.8, 0.0, TAU, 24, INK, r * 0.14, true)
	ci.draw_circle(c + Vector2(0, -r * 0.38), r * 0.13, INK)
	ci.draw_line(c + Vector2(0, -r * 0.1), c + Vector2(0, r * 0.45), INK, r * 0.2, true)


func _deselect() -> void:
	sel = null
	selected_belt = null
	if info_sheet != null and info_sheet.visible:
		info_sheet.visible = false
		info_for = null
	if bubble:
		bubble.visible = false
		bubble_tail.visible = false


## Keep the bubble just above what it points at (it follows the camera).
func _update_bubble() -> void:
	if sel == null or bubble == null:
		return
	var alive := true
	match sel["kind"]:
		"nature", "building":
			alive = placed.has(sel["obj"])
		"belt":
			alive = belts.has(sel["obj"])
		"shaft":
			alive = shafts.has(sel["obj"])
	if not alive:
		_deselect()
		return
	var top: Vector3 = sel["at"]
	if cam.is_position_behind(top) or swiping:
		bubble.visible = false
		bubble_tail.visible = false
		return
	bubble.visible = true
	bubble_tail.visible = true
	if sel["kind"] != "nature" and Engine.get_process_frames() % 10 == 0:
		_select_text()
	if Engine.get_process_frames() % 10 == 1:
		bubble.reset_size()
	var sp := cam.unproject_position(top)
	var vs := get_viewport().get_visible_rect().size
	var bs := bubble.size
	var pos := sp - Vector2(bs.x * 0.5, bs.y + 14.0)
	pos.x = clampf(pos.x, EDGE, vs.x - EDGE - bs.x)
	pos.y = clampf(pos.y, top_panels_bottom() + 6.0, vs.y - bar_top - bs.y - 24.0)
	bubble.position = pos
	bubble_tail.position = Vector2(clampf(sp.x - 9.0, pos.x + 14.0, pos.x + bs.x - 32.0), pos.y + bs.y - 1.0)


func _on_axe_pressed() -> void:
	if _axe_swiped:
		_axe_swiped = false
		return
	if sel != null and sel["kind"] == "nature":
		_chop(sel["obj"])
	_deselect()


## Drag from the axe: every tree, bush or rock the finger passes over is chopped.
func _axe_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		if ev.pressed:
			_axe_down = true
			_axe_moved = 0.0
			_axe_swiped = false
		else:
			_axe_down = false
			if swiping:
				_end_swipe()
		axe_btn.accept_event()
	elif ev is InputEventScreenDrag and _axe_down:
		var p: Vector2 = axe_btn.global_position + ev.position
		_axe_moved += ev.relative.length()
		if not swiping and _axe_moved > 14.0:
			_start_swipe(p)
		if swiping:
			_swipe_to(p)
		axe_btn.accept_event()


func _start_swipe(p: Vector2) -> void:
	swiping = true
	_axe_swiped = true
	_swipe_taught = true
	_swipe_count = 0
	_swipe_gain = {}
	_swipe_last = p
	if sel != null and sel["kind"] == "nature":
		_chop(sel["obj"])
	swipe_cursor.visible = true
	swipe_cursor.position = p - swipe_cursor.size * 0.5


func _swipe_to(p: Vector2) -> void:
	# step along the finger's path so a quick swipe doesn't skip trees
	var n := int(_swipe_last.distance_to(p) / 10.0) + 1
	for i in range(1, n + 1):
		var q := _swipe_last.lerp(p, float(i) / n)
		var e = _nature_at(q, 4.0)
		if e != null:
			_chop(e)
	_swipe_last = p
	swipe_cursor.position = p - swipe_cursor.size * 0.5 + Vector2(18, -30)
	swipe_cursor.rotation = sin(t * 18.0) * 0.25
	swipe_cursor.queue_redraw()


func _end_swipe() -> void:
	swiping = false
	_axe_down = false   # the same finger can't start a new swipe until it lifts
	swipe_cursor.visible = false
	if _swipe_count > 1:
		_toast("Chopped %d!  %s" % [_swipe_count, _yield_text(_swipe_gain)])
	_deselect()


# --- chopping, with a bit of joy ------------------------------------------------
var debris := []
var store_icons := {}
var _chip_mesh: BoxMesh
var _chip_mats := {}
var _last_buzz := 0
var _goal_dirty := false
var _goal_cool := 0.0


func _chop(e: Dictionary) -> void:
	if not placed.has(e):
		return
	var gain := _nature_yield(e)
	var top := Vector3(e["pos"].x, e["y"] + NATURE_SHAPE[e["key"]][0] * 0.6, e["pos"].y)
	var from := cam.unproject_position(top) if not cam.is_position_behind(top) else get_viewport().get_visible_rect().size * 0.5
	_burst(e)
	if sound:
		sound.play({"rock": "rock", "bush": "rustle"}.get(e["key"], "chop"))
	_clear_nature(e)
	_fly_items(gain, from)
	_buzz()
	if swiping:
		_swipe_count += 1
		for it in gain:
			_swipe_gain[it] = _swipe_gain.get(it, 0) + gain[it]
	_changed()


var ticks := 0          # how many ticks were asked for (tests read this)
var strong_ticks := 0


func _tick() -> void:
	ticks += 1
	if sound:
		sound.play("click", -8.0, 0.04)
	if haptics and OS.get_name() == "Android" and Time.get_ticks_msec() - _last_tick > 40:
		_last_tick = Time.get_ticks_msec()
		Input.vibrate_handheld(8)


## A firmer tick: a conveyor or shaft end clicking onto a port or knob.
func _tick_strong() -> void:
	strong_ticks += 1
	ticks += 1
	if haptics and OS.get_name() == "Android" and Time.get_ticks_msec() - _last_tick > 30:
		_last_tick = Time.get_ticks_msec()
		Input.vibrate_handheld(18)


func _buzz(ms: int = 22) -> void:
	if haptics and OS.get_name() == "Android" and Time.get_ticks_msec() - _last_buzz > 60:
		_last_buzz = Time.get_ticks_msec()
		Input.vibrate_handheld(ms)


## Wood chips and leaves, splinters of stone, petals: little bits that fly and bounce.
func _burst(e: Dictionary) -> void:
	if _chip_mesh == null:
		_chip_mesh = BoxMesh.new()
		_chip_mesh.size = Vector3(0.07, 0.035, 0.05)
	var at := Vector3(e["pos"].x, e["y"], e["pos"].y)
	var cols: Array = []
	var leaves: Array = []
	match e["key"]:
		"tree", "palm":
			cols = [Color("#d4a56c"), Color("#b98552"), Color("#8a6446")]
			leaves = [Color("#6cb54e"), Color("#4f9440"), Color("#9fbf4e")]
		"bush":
			cols = [Color("#5ea64a"), Color("#82c45a")]
			leaves = [Color("#ff9ab8"), Color("#ffe27a"), Color("#ffffff")]
		_:
			cols = [Color("#bcb7c4"), Color("#a3a0b2"), Color("#d6d0c6")]
	var h: float = NATURE_SHAPE[e["key"]][0]
	for i in range(9):
		var c: Color = cols[i % cols.size()]
		if not _chip_mats.has(c):
			var m := StandardMaterial3D.new()
			m.albedo_color = c
			m.roughness = 0.9
			_chip_mats[c] = m
		var mi := MeshInstance3D.new()
		mi.mesh = _chip_mesh
		mi.material_override = _chip_mats[c]
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.position = at + Vector3(randf_range(-0.1, 0.1), 0.15 + randf() * 0.2, randf_range(-0.1, 0.1))
		world.add_child(mi)
		debris.append({"n": mi, "v": Vector3(randf_range(-1.7, 1.7), randf_range(1.6, 3.0), randf_range(-1.7, 1.7)),
			"t": 0.0, "life": randf_range(0.7, 1.0), "spin": Vector3(randf_range(-9, 9), randf_range(-9, 9), randf_range(-9, 9)), "leaf": false})
	for i in range(leaves.size() * 3):
		var sp := Sprite3D.new()
		sp.texture = puff_tex
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.shaded = false
		sp.transparent = true
		sp.pixel_size = 0.0045
		sp.modulate = leaves[i % leaves.size()]
		sp.position = at + Vector3(randf_range(-0.3, 0.3), h * randf_range(0.5, 1.0), randf_range(-0.3, 0.3))
		world.add_child(sp)
		debris.append({"n": sp, "v": Vector3(randf_range(-0.8, 0.8), randf_range(0.2, 1.0), randf_range(-0.8, 0.8)),
			"t": 0.0, "life": randf_range(1.0, 1.5), "spin": Vector3.ZERO, "leaf": true})


func _update_debris(dt: float) -> void:
	if debris.is_empty():
		return
	var keep := []
	for d in debris:
		var n: Node3D = d["n"]
		if not is_instance_valid(n):
			continue
		d["t"] += dt
		var v: Vector3 = d["v"]
		if d["leaf"]:
			v.y = maxf(v.y - dt * 2.0, -0.6)   # leaves drift down
			v.x += sin(d["t"] * 5.0) * dt * 1.5
		else:
			v.y -= 9.0 * dt
		n.position += v * dt
		var ground := gy(n.position.x, n.position.z) + 0.02
		if n.position.y < ground:
			n.position.y = ground
			v = Vector3(v.x * 0.45, absf(v.y) * 0.3, v.z * 0.45)
		d["v"] = v
		if not d["leaf"]:
			n.rotation += (d["spin"] as Vector3) * dt
		var k := 1.0 - smoothstep(d["life"] * 0.6, d["life"], d["t"])
		n.scale = Vector3.ONE * maxf(k, 0.01)
		if d["t"] >= d["life"]:
			n.queue_free()
		else:
			keep.append(d)
	debris = keep


## The gathered wood / fiber / stone flies up into the stores row.
func _fly_items(gain: Dictionary, from: Vector2) -> void:
	await get_tree().process_frame
	await get_tree().process_frame   # let the stores row lay itself out first
	var k := 0
	for it in gain:
		var to := _store_target(it)
		for j in range(mini(int(gain[it]), 4)):
			var ic := _item_icon(it, 20)
			ic.size = Vector2(20, 20)
			ic.position = from + Vector2(randf_range(-16, 16), randf_range(-12, 12)) - Vector2(10, 10)
			ui.add_child(ic)
			var mid := ic.position + Vector2(randf_range(-36, 36), -randf_range(26, 60))
			var tw := create_tween()
			tw.tween_property(ic, "position", mid, 0.22).set_delay(k * 0.05).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
			tw.tween_property(ic, "position", to - Vector2(10, 10), 0.42).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_QUAD)
			tw.parallel().tween_property(ic, "scale", Vector2(0.7, 0.7), 0.42)
			tw.tween_callback(func():
				ic.queue_free()
				_pulse_store(it))
			k += 1


## Where a gathered item flies to: its tile when the stores are open, else its
## icon on the Stores button, else the button itself.
func _store_target(it: String) -> Vector2:
	if stores_sheet != null and stores_sheet.visible and _store_tiles.has(it):
		var ic: Control = _store_tiles[it][2]
		return ic.global_position + ic.size * 0.5
	var tc = store_icons.get(it)
	if tc != null and is_instance_valid(tc):
		return (tc as Control).global_position + (tc as Control).size * 0.5
	return stores_btn.global_position + stores_btn.size * 0.5


func _pulse_store(it: String) -> void:
	var tc = store_icons.get(it)
	if tc == null or not is_instance_valid(tc):
		tc = stores_btn
	var c: Control = tc
	c.pivot_offset = c.size * 0.5
	var tw := create_tween()
	tw.tween_property(c, "scale", Vector2(1.5, 1.5), 0.08)
	tw.tween_property(c, "scale", Vector2.ONE, 0.16).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)


# --- grass occupancy -------------------------------------------------------
var occ_img: Image
var occ_tex: ImageTexture
const OCC_RES := 8   # pixels per tile


func _setup_occupancy() -> void:
	occ_img = Image.create(N * OCC_RES, N * OCC_RES, false, Image.FORMAT_L8)
	occ_tex = ImageTexture.create_from_image(occ_img)
	for c in world.get_children():
		if c.has_meta("grass"):
			var m: ShaderMaterial = (c as GeometryInstance3D).material_override
			m.set_shader_parameter("occ", occ_tex)
			m.set_shader_parameter("occ_n", float(N))
			m.set_shader_parameter("use_occ", true)
	_refresh_occupancy()


## Paint every footprint (buildings, foundations, belts) into the grass mask.
func _refresh_occupancy() -> void:
	if occ_img == null:
		return
	occ_img.fill(Color.BLACK)
	var px := 1.0 / OCC_RES
	for o in obstacles:
		if o["kind"] == "nature" or o["kind"] == "shaft":
			continue   # grass grows right up to trees and rocks, and under shafts
		var h: Vector2 = o["half"] + Vector2(0.04, 0.04)
		var r: float = o["rot"]
		var ext := absf(h.x * cos(r)) + absf(h.y * sin(r))
		var eyt := absf(h.x * sin(r)) + absf(h.y * cos(r))
		var p: Vector2 = o["pos"]
		var x0 := maxi(0, int((p.x - ext) * OCC_RES))
		var x1 := mini(N * OCC_RES - 1, int((p.x + ext) * OCC_RES) + 1)
		var y0 := maxi(0, int((p.y - eyt) * OCC_RES))
		var y1 := mini(N * OCC_RES - 1, int((p.y + eyt) * OCC_RES) + 1)
		var c := cos(-r)
		var sn := sin(-r)
		for yy in range(y0, y1 + 1):
			for xx in range(x0, x1 + 1):
				var d := Vector2((xx + 0.5) * px, (yy + 0.5) * px) - p
				var l := Vector2(d.x * c - d.y * sn, d.x * sn + d.y * c)
				if absf(l.x) <= h.x and absf(l.y) <= h.y:
					occ_img.set_pixel(xx, yy, Color.WHITE)
	occ_tex.update(occ_img)


func _keep_local(rec: Dictionary) -> void:
	var root: Node3D = rec["node"]
	anims.append_array(rec["anim"])
	for L in rec["lights"]:
		var col: Color = L["col"]
		var sz: float = L.get("size", 1.0)
		var halo := MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = Vector2(0.5, 0.5) * sz
		halo.mesh = q
		halo.material_override = _glow_mat(col, true)
		halo.position = L["pos"]
		halo.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(halo)
		var pool := MeshInstance3D.new()
		var q2 := QuadMesh.new()
		q2.size = Vector2(1.6, 1.6) * sz
		q2.orientation = PlaneMesh.FACE_Y
		pool.mesh = q2
		pool.material_override = _glow_mat(col, false)
		var lp: Vector3 = L["pos"]
		pool.position = Vector3(lp.x, 0.03, lp.z)
		pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		root.add_child(pool)
		L["halo"] = halo
		L["pool"] = pool
		lights.append(L)
	for key in ["smoke", "steam"]:
		for p in rec[key]:
			var m := Node3D.new()
			m.position = p
			root.add_child(m)
			emitters.append([m, key == "smoke", randf()])


func _pop(pivot: Node3D, s: float) -> void:
	pivot.scale = Vector3(0.5, 0.02, 0.5)
	var tw := create_tween()
	tw.tween_property(pivot, "scale", Vector3(1.08, 1.2, 1.08), 0.2).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(pivot, "scale", Vector3(0.96, 0.92, 0.96), 0.12).set_trans(Tween.TRANS_SINE)
	tw.tween_property(pivot, "scale", Vector3.ONE, 0.18).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_dust(pivot.position, s * 0.45)


func _dust(at: Vector3, r: float) -> void:
	for i in range(10):
		var a := i * TAU / 10.0
		var sp := Sprite3D.new()
		sp.texture = puff_tex
		sp.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		sp.shaded = false
		sp.transparent = true
		sp.pixel_size = 0.007
		sp.modulate = Color(0.95, 0.92, 0.85, 0.8)
		sp.position = at + Vector3(cos(a) * r, 0.05, sin(a) * r)
		world.add_child(sp)
		var dt2 := create_tween().set_parallel(true)
		dt2.tween_property(sp, "position", sp.position + Vector3(cos(a), 0.25, sin(a)) * 0.5, 0.6).set_ease(Tween.EASE_OUT)
		dt2.tween_property(sp, "modulate:a", 0.0, 0.6)
		dt2.tween_property(sp, "pixel_size", 0.013, 0.6)
		dt2.chain().tween_callback(sp.queue_free)


func _start_belt() -> void:
	_close_drawer()
	_close_belt_bar()
	_placing_changed(true)
	belt_tool.begin()


func _active_tool():
	if placer != null and placer.active:
		return placer
	if belt_tool != null and belt_tool.active:
		return belt_tool
	if shaft_tool != null and shaft_tool.active:
		return shaft_tool
	return null


func _start_placing(key: String) -> void:
	if not factory.is_unlocked(key):
		_toast("That comes with a later shipment")
		return
	_close_drawer()
	_placing_changed(true)
	placer.begin(key)
	# the view never moves by itself: the ghost goes to the right spot only if it's
	# on screen; otherwise an arrow at the edge points the way (tap it to go there)
	place_spot = null
	var centre: Vector2 = placer.raw
	if key == "tidemill":
		var spot = _shore_spot(Vector2(target.x, target.z))
		if spot != null:
			place_spot = spot
			if placer.on_screen(spot[0]):
				placer.raw = spot[0]
				placer.raw_rot = spot[1]
			else:
				placer.raw = centre
				placer.raw_rot = 0.0
			placer._update()
	if key == "miner":
		var best = _nearest_free_node(Vector2(target.x, target.z))
		if best != null:
			place_spot = [best["pos"], 0.0]
			if placer.on_screen(best["pos"]):
				placer.raw = best["pos"]
				placer._update()
	_arrow_t = 0.0


var dug := 0                 # ore dug by hand (tests)


## Dig a little ore out of a node by hand (2, or 3 from a rich one): slow, but
## it's how you get going before there are drills.
func dig(nd: Dictionary) -> void:
	if _node_drilled(nd):
		_toast("A Pump Drill is working this one")
		return
	var now := Time.get_ticks_msec()
	if now - int(nd.get("dug_at", -1000)) < 220:
		return
	nd["dug_at"] = now
	var item: String = FX.NODE_ITEM[nd["type"]]
	var n := 3 if nd["rich"] else 2
	_add_inv(item, n)
	dug += n
	var top := Vector3(nd["pos"].x, gy(nd["pos"].x, nd["pos"].y) + 0.35, nd["pos"].y)
	var from := cam.unproject_position(top) if not cam.is_position_behind(top) else get_viewport().get_visible_rect().size * 0.5
	_fly_items({item: n}, from)
	_dust(top, 0.25)
	if sound:
		sound.play("rock", -2.0)
	_buzz()
	_changed()


## The nearest undrilled node: first ones the current shipment needs, then any.
func _nearest_free_node(here: Vector2) -> Variant:
	var wanted: Array = GOALS[goal_i].get("ores", []) if goal_i < GOALS.size() else []
	var best = null
	for pass_i in range(2):
		for nd in nodes:
			if _node_drilled(nd) or (pass_i == 0 and not (nd["type"] in wanted)):
				continue
			if best == null or here.distance_to(nd["pos"]) < here.distance_to(best["pos"]):
				best = nd
		if best != null:
			break
	return best


# ---------------------------------------------------------------------------
# The edge arrow: while placing a drill or Tide Mill whose spot is off screen
# ---------------------------------------------------------------------------
var place_arrow: Button
var place_arrow_lbl: Label
var place_spot = null      # [Vector2 pos, rot] the arrow points at, or null
var _arrow_t := 0.0
var _arrow_ang := 0.0


func _build_place_arrow() -> void:
	place_arrow = Button.new()
	place_arrow.focus_mode = Control.FOCUS_NONE
	for st in ["normal", "hover", "pressed"]:
		var sb := _soft(Color(1, 1, 1, 0.94) if st != "pressed" else Color("#dff3ef"), 18, 4)
		sb.content_margin_left = 8
		sb.content_margin_right = 12
		sb.content_margin_top = 5
		sb.content_margin_bottom = 5
		place_arrow.add_theme_stylebox_override(st, sb)
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", 5)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.position = Vector2(7, 5)
	place_arrow.add_child(h)
	place_arrow.set_meta("row", h)
	var ic := Control.new()
	ic.custom_minimum_size = Vector2(22, 22)
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.draw.connect(func():
		var c := Vector2(11, 11)
		ic.draw_circle(c, 11.0, Color("#5fb8ad"))
		var d := Vector2.from_angle(_arrow_ang)
		var n := Vector2(-d.y, d.x)
		ic.draw_colored_polygon(PackedVector2Array([c + d * 7.0, c - d * 4.0 + n * 5.0, c - d * 1.5, c - d * 4.0 - n * 5.0]), Color.WHITE))
	h.add_child(ic)
	place_arrow_lbl = _t("strong")
	h.add_child(place_arrow_lbl)
	place_arrow.set_meta("icon", ic)
	place_arrow.button_down.connect(_tick)
	place_arrow.pressed.connect(_go_to_spot)
	place_arrow.visible = false
	ui.add_child(place_arrow)


## Tapping the arrow: glide there and put the ghost on the spot (you asked to go).
func _go_to_spot() -> void:
	if place_spot == null or not placer.active:
		return
	var p: Vector2 = place_spot[0]
	target = Vector3(p.x, pad_y, p.y)
	placer.raw = p
	if placer.key == "tidemill":
		placer.raw_rot = place_spot[1]
	placer._update()
	place_arrow.visible = false


func _update_place_arrow(dt: float) -> void:
	if place_arrow == null:
		return
	var want: bool = placer.active and placer.editing == null and placer.key in ["miner", "tidemill"]
	if not want:
		place_arrow.visible = false
		return
	_arrow_t -= dt
	if _arrow_t <= 0.0 and placer.key == "miner":
		_arrow_t = 0.4
		var best = _nearest_free_node(Vector2(cur_target.x, cur_target.z))
		place_spot = [best["pos"], 0.0] if best != null else null
	var done: bool = placer.geo_ok and (placer.key != "miner" or placer.drill_node != null)
	if place_spot == null or done or placer.on_screen(place_spot[0]):
		place_arrow.visible = false
		return
	var p: Vector2 = place_spot[0]
	var vs := get_viewport().get_visible_rect().size
	var top := top_panels_bottom() + 16.0
	var bottom := vs.y - bar_top - 80.0
	var c := Vector2(vs.x * 0.5, (top + bottom) * 0.5)
	var p3 := Vector3(p.x, gy(p.x, p.y), p.y)
	var d: Vector2
	if not cam.is_position_behind(p3):
		d = cam.unproject_position(p3) - c
	else:
		var b: Basis = cam.global_transform.basis
		var rel := Vector2(p.x - cur_target.x, p.y - cur_target.z)
		d = Vector2(rel.dot(Vector2(b.x.x, b.x.z).normalized()), -rel.dot(Vector2(-b.z.x, -b.z.z).normalized()))
	if d.length() < 1.0:
		place_arrow.visible = false
		return
	d = d.normalized()
	_arrow_ang = d.angle()
	place_arrow_lbl.text = (IL.NODE_NAMES[_node_type_at(p)] if placer.key == "miner" else "Shore")
	place_arrow.visible = true
	# a Button doesn't grow to fit its children: size it from the row inside
	var row: HBoxContainer = place_arrow.get_meta("row")
	place_arrow.custom_minimum_size = row.get_combined_minimum_size() + Vector2(19, 10)
	place_arrow.reset_size()
	var half := place_arrow.custom_minimum_size * 0.5
	var hw := vs.x * 0.5 - 16.0 - half.x
	var hh := (bottom - top) * 0.5 - half.y
	var k := minf(hw / maxf(absf(d.x), 0.001), hh / maxf(absf(d.y), 0.001))
	place_arrow.position = c + d * k - half
	(place_arrow.get_meta("icon") as Control).queue_redraw()


func _node_type_at(p: Vector2) -> String:
	for nd in nodes:
		if (nd["pos"] as Vector2).distance_to(p) < 0.3:
			return nd["type"]
	return "ironsand"


## "Needs ... more", and where to find it: in your machines, or (stone) a drill.
func short_text(miss: Dictionary) -> String:
	var t: String = "Needs " + factory.cost_text(miss) + " more"
	var held := []
	for it in miss:
		var n: int = factory.held_in_machines(it)
		if n > 0:
			held.append("%d %s" % [n, ITEMS[it][0].to_lower()])
	if not held.is_empty():
		t += ". Your machines hold " + ", ".join(held) + ": tap one to take"
	elif miss.has("stone"):
		t += ". A Pump Drill on a stone node digs it for good"
	return t


## Items in `cost` that building would take from the current shipment's needs.
func shipment_eats(cost: Dictionary) -> Array:
	var out := []
	if goal_i >= GOALS.size():
		return out
	var ship: Dictionary = GOALS[goal_i]["ship"]
	for it in cost:
		if ship.has(it) and int(inv.get(it, 0)) - int(cost[it]) < int(ship[it]):
			out.append(it)
	return out


func goal_name() -> String:
	return GOALS[goal_i]["name"] if goal_i < GOALS.size() else ""


## The nearest shore spot (and turn) where a Tide Mill fits: [pos, rot] or null.
## A cheap terrain check first, then the real placement rules.
func _shore_spot(from: Vector2) -> Variant:
	var cands := []
	for y in range(2, N - 2):
		for x in range(2, N - 2):
			var p := Vector2(x + 0.5, y + 0.5)
			if p.distance_to(from) > 22.0:
				continue
			if sample.call(p.x, p.y) < IL.HIGH_WATER + 0.02:
				continue
			for k in range(4):
				var r := k * PI / 2.0
				var w: Vector2 = p + PL._rot2(Vector2(2.4, 0), r)
				if sample.call(w.x, w.y) < PL.WHEEL_WATER - 0.005:
					cands.append([p, r, p.distance_to(from)])
	cands.sort_custom(func(a, b): return a[2] < b[2])
	var mine: bool = not (placer.active and placer.key == "tidemill")
	if mine:
		placer.begin("tidemill")
	var found = null
	var tried := 0
	for c in cands:
		tried += 1
		if tried > 60:
			break
		placer.raw = c[0]
		placer.raw_rot = c[1]
		placer._update()
		if placer.geo_ok:
			found = [placer.pos, placer.rot]
			break
	if mine:
		placer.cancel(false)
	return found


func _node_drilled(nd: Dictionary) -> bool:
	for e in placed:
		if e["key"] == "miner" and (e["pos"] as Vector2).distance_to(nd["pos"]) < 0.3:
			return true
	return false


func _placing_changed(on: bool) -> void:
	if dock:
		dock.visible = not on
	if on:
		_deselect()
		_close_overlays()


## Ray from the screen to the ground (refined twice against real terrain height).
func _screen_to_ground(p: Vector2) -> Vector3:
	var o := cam.project_ray_origin(p)
	var d := cam.project_ray_normal(p)
	if absf(d.y) < 1e-4:
		return Vector3(cur_target.x, pad_y, cur_target.z)
	var h := pad_y
	var hit := o
	for i in range(3):
		var k := (h - o.y) / d.y
		hit = o + d * k
		h = gy(hit.x, hit.z)
	return hit


# how tall each kind of nature is and how wide it looks (tiles), for tapping it on screen
const NATURE_SHAPE := {"palm": [1.7, 0.5], "tree": [1.25, 0.45], "bush": [0.35, 0.32], "rock": [0.3, 0.32]}


func _placed_at(screen: Vector2) -> Variant:
	var hit := _screen_to_ground(screen)
	var g := Vector2(hit.x, hit.z)
	for i in range(placed.size() - 1, -1, -1):
		var e: Dictionary = placed[i]
		if e["key"] in PL.NATURE:
			continue
		var ob: Dictionary = e["obstacle"]
		if placer._point_in(g, ob):
			return e
	return _nature_at(screen)


## Trees and bushes are picked by how they look on screen (trunk to crown),
## so tapping a canopy works; where two overlap, the one in front wins.
func _nature_at(screen: Vector2, slop: float = 10.0) -> Variant:
	var hit := _screen_to_ground(screen)
	var g := Vector2(hit.x, hit.z)
	var right: Vector3 = cam.global_transform.basis.x.normalized()
	var best = null
	var best_depth := INF
	for e in placed:
		if not (e["key"] in PL.NATURE):
			continue
		if (e["pos"] as Vector2).distance_to(g) > 8.0:
			continue
		var shape: Array = NATURE_SHAPE[e["key"]]
		var base := Vector3(e["pos"].x, e["y"] + 0.05, e["pos"].y)
		var top := base + Vector3(0, shape[0], 0)
		if cam.is_position_behind(base) or cam.is_position_behind(top):
			continue
		var sb := cam.unproject_position(base)
		var st := cam.unproject_position(top)
		var ppt := cam.unproject_position(top + right).distance_to(st)   # pixels per tile there
		var d := Geometry2D.get_closest_point_to_segment(screen, sb, st).distance_to(screen)
		if d > float(shape[1]) * ppt + slop:
			continue
		var depth := cam.global_position.distance_to(base)
		if depth < best_depth:
			best_depth = depth
			best = e
	return best


# ======================================================================
# Input
# ======================================================================
func _ui_scale() -> float:
	return get_viewport().get_final_transform().get_scale().x


func _world_per_px() -> float:
	var h := get_viewport().get_visible_rect().size.y
	return 2.0 * cur_dist * tan(deg_to_rad(cam.fov * 0.5)) / h


func _pan_by(screen_delta: Vector2) -> Vector3:
	var b := cam.global_transform.basis
	var right := Vector3(b.x.x, 0, b.x.z).normalized()
	var fwd := Vector3(-b.z.x, 0, -b.z.z).normalized()
	var k := _world_per_px()
	var tilt := maxf(sin(cur_pitch), 0.3)
	return -(right * screen_delta.x * k) + fwd * (screen_delta.y * k / tilt)


func _unhandled_input(ev: InputEvent) -> void:
	if not loaded:
		return
	if desktop and _desktop_input(ev):
		return
	var tool = _active_tool()
	if ev is InputEventScreenTouch:
		if ev.pressed:
			if swiping:
				_end_swipe()   # a second finger ends a swipe-chop
			touches[ev.index] = ev.position
			moved[ev.index] = 0.0
			pan_vel = Vector3.ZERO
			two_prev = []
			if tool != null:
				if touches.size() == 1:
					tool.touch_down(ev.position)
				else:
					tool.second_finger()
		else:
			var was_single := touches.size() == 1
			var tap: bool = was_single and moved.get(ev.index, 0.0) < 8.0
			touches.erase(ev.index)
			moved.erase(ev.index)
			two_prev = []
			if tool != null:
				if was_single:
					tool.touch_up(ev.position)
			elif tap and drawer_open != "":
				_close_drawer()
			elif tap and menu_panel != null and menu_panel.visible:
				menu_panel.visible = false
			elif tap and stores_sheet != null and stores_sheet.visible:
				stores_sheet.visible = false
			elif tap:
				_tap_select(ev.position)
	elif ev is InputEventScreenDrag:
		var prev: Vector2 = touches.get(ev.index, ev.position)
		touches[ev.index] = ev.position
		moved[ev.index] = moved.get(ev.index, 0.0) + ev.relative.length()
		if touches.size() >= 2:
			if tool != null:
				tool.second_finger()
			# two fingers: twist turns, pinch zooms, moving together pans
			var ps: Array = touches.values()
			var a: Vector2 = ps[0]
			var b2: Vector2 = ps[1]
			if two_prev.size() == 2:
				var pa: Vector2 = two_prev[0]
				var pb: Vector2 = two_prev[1]
				var v0 := pb - pa
				var v1 := b2 - a
				if v0.length() > 4.0 and v1.length() > 4.0:
					yaw += v0.angle_to(v1)
					dist *= v0.length() / v1.length()
				target += _pan_by((a + b2) * 0.5 - (pa + pb) * 0.5)
			two_prev = [a, b2]
		elif tool != null:
			tool.touch_drag(ev.position, ev.position - prev)
		else:
			var d := _pan_by(ev.position - prev)
			target += d
			pan_vel = pan_vel.lerp(d / maxf(get_process_delta_time(), 0.008), 0.35)
	elif ev is InputEventMouseButton and ev.pressed:
		if ev.button_index == MOUSE_BUTTON_WHEEL_UP or ev.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			var f := 0.9 if ev.button_index == MOUSE_BUTTON_WHEEL_UP else 1.1
			var d0 := dist
			dist = clampf(dist * f, 6.0, MAX_DIST)
			if desktop and absf(dist - d0) > 0.001:
				var hp := _screen_to_ground(ev.position)
				var k := 1.0 - dist / d0
				target += Vector3(hp.x - target.x, 0.0, hp.z - target.z) * k
	elif ev is InputEventMouseMotion and (ev.button_mask & MOUSE_BUTTON_MASK_RIGHT):
		yaw -= ev.relative.x * 0.01


## A screenshot mid-test (--snaps=DIR), without quitting.
func _snap(name: String) -> void:
	if not _args.has("snaps"):
		return
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(_args["snaps"] + "/" + name + ".png")


func _shot(after: float, path: String) -> void:
	await get_tree().create_timer(after).timeout
	await RenderingServer.frame_post_draw
	get_viewport().get_texture().get_image().save_png(path)
	print("SHOT ", path, " draw_calls=", Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME))
	get_tree().quit()


func _drawer_test() -> void:
	# open/close every category several times; the old build froze on the 2nd open
	var start := Engine.get_process_frames()
	for round_i in range(3):
		for cat in CATALOG.keys():
			_open_drawer(cat)
			for i in range(8):
				await get_tree().process_frame
			_close_drawer()
			for i in range(8):
				await get_tree().process_frame
	var frames := Engine.get_process_frames() - start
	print("DRAWERTEST frames=%d thumbs_alive=%d %s" % [frames, thumbs.size(), "PASS" if frames >= 230 else "FAIL"])
	get_tree().quit()


func _touch_ev(i: int, p: Vector2, down: bool) -> void:
	var e := InputEventScreenTouch.new()
	e.index = i
	e.position = get_viewport().get_final_transform() * p
	e.pressed = down
	Input.parse_input_event(e)
	await get_tree().process_frame


## Tap a button with a real touch at its centre.
func _press(b: Control) -> void:
	for i in range(3):
		await get_tree().process_frame
	var c := b.global_position + b.size * 0.5
	await _touch_ev(0, c, true)
	await _touch_ev(0, c, false)


func _drag_ev(pairs: Array) -> void:
	# pairs: [[index, from, to], ...] moved together over several frames
	var xf := get_viewport().get_final_transform()
	for step in range(1, 9):
		for pr in pairs:
			var a: Vector2 = pr[1]
			var b: Vector2 = pr[2]
			var e := InputEventScreenDrag.new()
			e.index = pr[0]
			e.position = xf * a.lerp(b, step / 8.0)
			e.relative = xf.basis_xform((b - a) / 8.0)
			Input.parse_input_event(e)
		await get_tree().process_frame


func _gesture_test() -> void:
	await get_tree().process_frame
	var res := {}
	var c := Vector2(180, 330)
	# two fingers sliding together pan the camera and never change the tilt
	var v0 := view
	var tp0 := target
	await _touch_ev(0, c + Vector2(-40, 0), true)
	await _touch_ev(1, c + Vector2(40, 0), true)
	await _drag_ev([[0, c + Vector2(-40, 0), c + Vector2(-40, 60)], [1, c + Vector2(40, 0), c + Vector2(40, 60)]])
	await _touch_ev(1, c + Vector2(40, 60), false)
	await _touch_ev(0, c + Vector2(-40, 60), false)
	res["two_finger_pan_no_tilt"] = absf(view - v0) < 0.001 and target.distance_to(tp0) > 0.3
	# the slider is what tilts now
	view_slider.value = 0.1
	res["slider_tilts"] = absf(view - 0.1) < 0.001
	# twist
	var y0 := yaw
	await _touch_ev(0, c + Vector2(-50, 0), true)
	await _touch_ev(1, c + Vector2(50, 0), true)
	await _drag_ev([[0, c + Vector2(-50, 0), c + Vector2(-35, 35)], [1, c + Vector2(50, 0), c + Vector2(35, -35)]])
	await _touch_ev(1, c, false)
	await _touch_ev(0, c, false)
	res["twist"] = absf(yaw - y0) > 0.3
	# pinch out -> zoom in
	var d0 := dist
	await _touch_ev(0, c + Vector2(-30, 0), true)
	await _touch_ev(1, c + Vector2(30, 0), true)
	await _drag_ev([[0, c + Vector2(-30, 0), c + Vector2(-90, 0)], [1, c + Vector2(30, 0), c + Vector2(90, 0)]])
	await _touch_ev(1, c, false)
	await _touch_ev(0, c, false)
	res["pinch"] = dist < d0 * 0.7
	# one finger pan
	var t0 := target
	await _touch_ev(0, c, true)
	await _drag_ev([[0, c, c + Vector2(80, 40)]])
	await _touch_ev(0, c + Vector2(80, 40), false)
	res["pan"] = target.distance_to(t0) > 0.5
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("GESTURETEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


func _find_free(size: Vector2) -> Vector2:
	for j in range(4, 20):
		for i in range(4, 20):
			var p := _o(i + size.x * 0.5, j + size.y * 0.5)
			placer.raw = p
			placer._update()
			if placer.state == placer.OK and placer.pos.distance_to(p) < 0.01:
				return p
	return Vector2(-1, -1)


func _place_test() -> void:
	await get_tree().process_frame
	var res := {}
	var base := placed.size()
	# 1) a foundation somewhere free
	_start_placing("foundation")
	var spot := _find_free(Vector2(3, 1))
	res["found_spot"] = spot.x > 0
	placer.raw = spot
	placer._update()
	var f1: Vector2 = placer.pos
	placer.confirm()
	res["placed_1"] = placed.size() == base + 1
	# 2) second foundation dropped near the first's east edge clicks into the slot
	_start_placing("foundation")
	placer.raw = f1 + Vector2(1.15, 0.2)
	placer._update()
	res["edge_snap"] = placer.pos.distance_to(f1 + Vector2(1, 0)) < 0.01
	placer.confirm()
	res["placed_2"] = placed.size() == base + 2
	# 3) a lamp on the first foundation sits on its top and uses its grid
	_start_placing("lamp")
	placer.raw = f1 + Vector2(0.1, 0.05)
	placer._update()
	res["on_foundation"] = placer.on_foundation != null and absf(placer.y - (placed[base]["y"] + P4.FOUND_TOP)) < 0.001
	placer.rotate_step(1.0)
	res["rot90_on_foundation"] = absf(placer.rot - PI / 2.0) < 0.01
	placer.confirm()
	# 4) blocked over the lighthouse
	_start_placing("smelter")
	placer.raw = _o(13.5, 6.5)
	placer._update()
	res["blocked_on_hub"] = not placer.valid
	placer.cancel()
	# 5) fine snap = quarter tiles, 15 degree steps on open ground
	_start_placing("palm")
	var open_spot := Vector2(-1, -1)
	for j in range(2, 22):
		for i in range(2, 22):
			var q := _o(i + 0.37, j + 0.11)
			var clear := true
			for o in obstacles:
				if (o["pos"] as Vector2).distance_to(q) < 2.2:
					clear = false
					break
			if clear and sample.call(q.x, q.y) > water + 0.03 and open_spot.x < 0:
				open_spot = q
	placer.raw = open_spot
	placer._update()
	var fr: Vector2 = placer.pos - Vector2(0.175, 0.175)
	res["grid_quarter_tiles"] = absf(fr.x * 4.0 - round(fr.x * 4.0)) < 0.01 and absf(fr.y * 4.0 - round(fr.y * 4.0)) < 0.01
	var r_before: float = placer.rot
	placer.rotate_step(1.0)
	res["rot15"] = absf(rad_to_deg(placer.rot - r_before) - 15.0) < 0.1
	placer.cancel()
	# 6) conveyors: a lamp just beside one is green; overlapping it is yellow but allowed
	_start_placing("lamp")
	placer.snap_i = 1   # Free
	var bp: Array = belts[0]["pts"]
	var bm: Vector3 = bp[bp.size() / 2]
	var tg: Vector3 = (bp[bp.size() / 2 + 1] - bp[bp.size() / 2 - 1]).normalized()
	var nrm := Vector2(-tg.z, tg.x)
	placer.raw = Vector2(bm.x, bm.z) + nrm * (0.31 + 0.11 + 0.08)
	placer._update()
	res["lamp_beside_belt_green"] = placer.state == placer.OK
	placer.raw = Vector2(bm.x, bm.z) + nrm * 0.2
	placer._update()
	res["lamp_on_belt_yellow_ok"] = placer.state == placer.TOUCHING and placer.valid
	placer.cancel()
	# 7) deep inside another building is red
	_start_placing("lamp")
	placer.raw = _o(13.5, 6.5)
	placer._update()
	res["inside_building_red"] = placer.state == placer.BLOCKED
	placer.cancel()
	# 8) magnet: a palm dropped 0.15 off the foundation's edge pulls flush against it
	_start_placing("palm")
	var fo: Dictionary = placed[base]["obstacle"]
	var fp: Vector2 = fo["pos"]
	placer.raw_rot = 0.0
	placer.raw = fp + Vector2(0.0, 0.5 + 0.175 + 0.15)
	placer._update()
	res["magnet_flush"] = absf(placer.pos.y - (fp.y + 0.5 + 0.175)) < 0.01
	placer.cancel()
	placer.snap_i = 0
	# 9) pinch-zoom while placing must not move the ghost
	_start_placing("lamp")
	placer.raw = spot + Vector2(0, 3)
	placer._update()
	var before: Vector2 = placer.pos
	placer.handle.visible = false
	var c := Vector2(150, 190)
	await _touch_ev(0, c, true)
	await _drag_ev([[0, c, c + Vector2(12, 0)]])
	await _touch_ev(1, c + Vector2(60, 0), true)
	await _drag_ev([[0, c + Vector2(12, 0), c + Vector2(-40, 0)], [1, c + Vector2(60, 0), c + Vector2(120, 0)]])
	await _touch_ev(1, c + Vector2(120, 0), false)
	await _touch_ev(0, c + Vector2(-40, 0), false)
	res["pinch_keeps_ghost"] = placer.pos.distance_to(before) < 0.01
	if not res["pinch_keeps_ghost"]:
		print("pinch debug before=", before, " after=", placer.pos, " multi=", placer.multi)
	placer.cancel()
	# 10) tap the second foundation through the real input path -> edit -> remove
	await get_tree().process_frame
	var target_p: Vector2 = placed[base + 1]["pos"]
	cur_target = Vector3(target_p.x, pad_y, target_p.y)
	target = cur_target
	for i in range(30):
		await get_tree().process_frame
	var sp := cam.unproject_position(Vector3(target_p.x, placed[base + 1]["y"] + 0.1, target_p.y))
	await _touch_ev(0, sp, true)
	await _touch_ev(0, sp, false)
	res["tap_selects"] = sel != null and sel["obj"] == placed[base + 1] and bubble.visible and not placer.active
	if sel != null:
		await _press(remove_btn)
	res["removed"] = placed.size() == base + 2   # foundation 1 + lamp remain
	# 11) the tide: ground that's dry now but floods at high tide refuses buildings,
	# and kelp rafts need water that stays deep at low tide
	var flat := Vector2(-1, -1)
	var shoal := Vector2(-1, -1)
	for j in range(2, N - 2):
		for i in range(2, N - 2):
			var q2 := Vector2(i + 0.5, j + 0.5)
			var e2: float = sample.call(q2.x, q2.y)
			if e2 > 0.465 and e2 < 0.485 and flat.x < 0:
				flat = q2
			if e2 > IL.LOW_WATER + 0.003 and e2 < 0.455 and shoal.x < 0:
				shoal = q2
	placer.snap_i = 1
	_start_placing("lamp")
	placer.raw = flat
	placer._update()
	res["tidal_flat_refused"] = flat.x > 0 and placer.state == placer.BLOCKED
	placer.cancel()
	_start_placing("harvester")
	placer.raw = shoal
	placer._update()
	res["shallows_refuse_raft"] = shoal.x > 0 and placer.state == placer.BLOCKED
	placer.cancel()
	placer.snap_i = 0
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("PLACETEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


func _build_shot() -> void:
	await get_tree().process_frame
	_start_placing("constructor")
	var spot := Vector2(-1, -1)
	for j in range(4, 18):
		for i in range(4, 18):
			var ok := true
			for q in [_o(i, j), _o(i + 2, j)]:
				placer.raw = q + Vector2(1, 1)
				placer._update()
				ok = ok and placer.valid and placer.pos.distance_to(q + Vector2(1, 1)) < 0.01
			if ok and spot.x < 0:
				spot = _o(i + 2, j + 1)
	placer.cancel()
	_build_placed("foundation2", spot + Vector2(-1, 0), 0.0, gy(spot.x, spot.y), false)
	_build_placed("foundation2", spot + Vector2(1, 0), 0.0, gy(spot.x, spot.y), false)
	_build_placed("lamp", spot + Vector2(1.6, 0.7), 0.0, placed[0]["y"] + P4.FOUND_TOP, false)
	_start_placing("constructor")
	placer.raw = spot + Vector2(-0.9, 0.1)
	placer._update()
	target = Vector3(spot.x, pad_y, spot.y)
	cur_target = target
	dist = 15.0
	cur_dist = dist


func _tap_world(p3: Vector3) -> void:
	cur_target = Vector3(p3.x, pad_y, p3.z)
	target = cur_target
	for i in range(30):
		await get_tree().process_frame
	var sp := cam.unproject_position(p3)
	await _touch_ev(0, sp, true)
	await _touch_ev(0, sp, false)


func _belt_test() -> void:
	await get_tree().process_frame
	for i in range(40):
		await get_tree().process_frame
	var res := {}
	var sm = null
	for e in placed:
		if e["key"] == "smelter":
			sm = e
	# 1) ports land exactly where the old conveyor ends were
	res["smelter_out_port"] = (ports_of(sm)[1]["pos"] as Vector2).distance_to(_o(10, 9.25)) < 0.001
	res["four_start_belts"] = belts.size() == 4
	res["belt1_ends"] = (belts[0]["a"] as Vector2).distance_to(_o(6, 9.15)) < 0.001 and (belts[0]["b"] as Vector2).distance_to(_o(8, 9.15)) < 0.001
	# all starting belts are right-angled and buildable
	var all_square := true
	for bl in belts:
		var ok_b: bool = _is_square(bl) and BeltSys.max_turn(bl["pts"]) <= BeltSys.MAX_TURN
		if not ok_b:
			print("not square: ", bl["a"], " -> ", bl["b"])
		all_square = all_square and ok_b
	res["start_belts_square"] = all_square
	# hoods sit exactly on the ports, even after a 90 degree turn
	res["hoods_on_ports"] = _hoods_match(sm)
	for i in range(80):
		factory.step(0.1)   # let the drills fill the first belt
	factory.update_visuals()
	res["items_on_belt"] = belts[0]["flow"].size() > 0
	# 2) move the smelter through the real tap path; belts follow its ports
	await _tap_world(_o3(9, pad_y + 0.3, 9))
	res["tap_opens_panel"] = machine_ui.is_open() and machine_ui.entry == sm and sel == null and not bubble.visible
	await _press(machine_ui.move_btn)
	res["tap_selects_smelter"] = placer.active and placer.editing == sm
	res["own_belts_not_yellow"] = placer.state == placer.OK
	placer.raw = _o(9, 7)
	placer._update()
	res["new_spot_ok"] = placer.state != placer.BLOCKED
	var want: Vector2 = placer.pos   # where the placer (grid + magnet) put it
	placer.confirm()
	print("moved smelter to ", sm["pos"], " (asked for (9, 7))")
	res["same_object_moved"] = placed.has(sm) and (sm["pos"] as Vector2).distance_to(want) < 0.001 and (sm["pos"] as Vector2).distance_to(_o(9, 9)) > 1.5
	var pin: Vector2 = ports_of(sm)[0]["pos"]
	var pout: Vector2 = ports_of(sm)[1]["pos"]
	var into_ok := false
	var out_ok := false
	for bl in belts:
		if bl["lb"] != null and bl["lb"]["id"] == sm["id"]:
			into_ok = (bl["b"] as Vector2).distance_to(pin) < 0.001 and (bl["pts"][bl["pts"].size() - 1] as Vector3).distance_to(Vector3(pin.x, bl["yb"], pin.y)) < 0.01
		if bl["la"] != null and bl["la"]["id"] == sm["id"]:
			out_ok = (bl["a"] as Vector2).distance_to(pout) < 0.001
	res["belts_follow"] = into_ok and out_ok
	var still_square := true
	for bl in belts:
		if (bl["la"] != null and bl["la"]["id"] == sm["id"]) or (bl["lb"] != null and bl["lb"]["id"] == sm["id"]):
			still_square = still_square and _is_square(bl)
	res["moved_belts_still_square"] = still_square
	# turn it 90 degrees: hoods still on ports
	_move_placed(sm, sm["pos"], PI / 2.0, sm["y"])
	res["hoods_after_90"] = _hoods_match(sm)
	# 15 degrees off the grid: belts fall back to smooth curves without kinks
	_move_placed(sm, sm["pos"], deg_to_rad(15.0), sm["y"])
	res["15deg_smooth"] = _sm_belts_ok(sm, BeltSys.MAX_TURN)
	# facing away (105 degrees): still builds (it has to loop), no sharp kink
	_move_placed(sm, sm["pos"], PI / 2.0 + deg_to_rad(15.0), sm["y"])
	res["facing_away_builds"] = _sm_belts_ok(sm, BeltSys.MAX_TURN * 1.6)
	_move_placed(sm, sm["pos"], 0.0, sm["y"])
	# 3) the old spot is free again (and grass grows back there)
	_start_placing("smelter")
	placer.raw = _o(9, 9)
	placer._update()
	res["old_spot_not_blocked"] = placer.state != placer.BLOCKED
	print("old spot state=", placer.state)
	placer.cancel()
	res["grass_back_old"] = occ_img.get_pixel(int(_o(9, 9).x * OCC_RES), int(_o(9, 9.6).y * OCC_RES)).r < 0.5
	res["no_grass_new"] = occ_img.get_pixel(int(_o(9, 7).x * OCC_RES), int(_o(9, 7).y * OCC_RES)).r > 0.5
	# 4) the conveyor tool: rings only on ports a new belt can use
	_start_belt()
	var free_ports := 0
	for e in placed:
		for i in range(ports_of(e).size()):
			if not port_taken(e, i):
				free_ports += 1
	res["rings_only_free_ports"] = belt_tool.port_markers.size() == free_ports and free_ports == 3
	belt_tool.end()
	# 5) a drill and a kiln of our own on open ground, joined by a finger drag
	var spot := _free_pair()
	res["pair_spot"] = spot.x > 0
	var mi := _build_placed("miner", spot, 0.0, gy(spot.x, spot.y), false)
	var ks := spot + Vector2(3.5, 0.5)
	var ki := _build_placed("smelter", ks, 0.0, gy(ks.x, ks.y), false)
	var p_out: Dictionary = ports_of(mi)[0]
	var p_in: Dictionary = ports_of(ki)[0]
	var mid2: Vector2 = (spot + ks) * 0.5
	target = Vector3(mid2.x, pad_y, mid2.y)
	dist = 18.0
	for i in range(45):
		await get_tree().process_frame
	_start_belt()
	var nb0 := belts.size()
	var s_out := cam.unproject_position(Vector3(p_out["pos"].x, p_out["y"], p_out["pos"].y))
	var s_in := cam.unproject_position(Vector3(p_in["pos"].x, p_in["y"], p_in["pos"].y))
	await _touch_ev(0, s_out, true)
	await _drag_ev([[0, s_out, s_in]])
	res["drag_shows_live"] = belt_tool.phase == "drawing" and belt_tool.b_link != null and belt_tool.preview.visible
	await _touch_ev(0, s_in, false)
	res["lift_leaves_preview"] = belt_tool.phase == "edit" and belts.size() == nb0 and belt_tool.a_link != null and belt_tool.b_link != null
	res["port_to_port_square"] = belt_tool.route_mode == "square" and belt_tool.state != 2
	if not res["lift_leaves_preview"]:
		print("drag debug phase=", belt_tool.phase, " a=", belt_tool.a, " b=", belt_tool.b, " la=", belt_tool.a_link, " lb=", belt_tool.b_link, " out=", p_out["pos"], " in=", p_in["pos"])
	# drag the end handle away: it lets go of the input; drag it back: it latches again
	var hb = belt_tool._end_screen("b")
	var off: Vector2 = hb + Vector2(0, 60)
	await _touch_ev(0, hb, true)
	await _drag_ev([[0, hb, off]])
	await _touch_ev(0, off, false)
	res["handle_moves_end"] = belt_tool.phase == "edit" and belt_tool.b_link == null and belt_tool.b.distance_to(p_in["pos"]) > 0.5
	var hb2 = belt_tool._end_screen("b")
	await _touch_ev(0, hb2, true)
	await _drag_ev([[0, hb2, s_in]])
	await _touch_ev(0, s_in, false)
	res["handle_relatches"] = belt_tool.b_link != null and belt_tool.b.distance_to(p_in["pos"]) < 0.001
	# grabbing an end and then adding a second finger (to zoom) puts the end back
	var hb3 = belt_tool._end_screen("b")
	await _touch_ev(0, hb3, true)
	await _drag_ev([[0, hb3, hb3 + Vector2(-50, 30)]])
	await _touch_ev(1, hb3 + Vector2(60, -40), true)
	await _drag_ev([[0, hb3 + Vector2(-50, 30), hb3 + Vector2(-70, 40)], [1, hb3 + Vector2(60, -40), hb3 + Vector2(90, -60)]])
	await _touch_ev(1, hb3 + Vector2(90, -60), false)
	await _touch_ev(0, hb3 + Vector2(-70, 40), false)
	res["pinch_keeps_belt_end"] = belt_tool.phase == "edit" and belt_tool.b_link != null and belt_tool.b.distance_to(p_in["pos"]) < 0.001
	# a near-miss just outside a plugged-in end pans the view; it never throws the preview away
	dist = 14.0
	for i in range(40):
		await get_tree().process_frame
	var hb4 = belt_tool._end_screen("b")
	var miss: Vector2 = hb4 + Vector2(-(BeltSys.HANDLE_PX + 6.0), 0)
	await _touch_ev(0, miss, true)
	await _drag_ev([[0, miss, miss + Vector2(-40, -30)]])
	await _touch_ev(0, miss + Vector2(-40, -30), false)
	res["near_miss_keeps_preview"] = belt_tool.phase == "edit" and belt_tool.a_link != null and belt_tool.a.distance_to(p_out["pos"]) < 0.001 and belt_tool.b_link != null and belt_tool.b.distance_to(p_in["pos"]) < 0.001
	# the check builds it, plugged in at both ends
	belt_tool.build()
	var built: Dictionary = belts[belts.size() - 1]
	res["check_builds_linked"] = belts.size() == nb0 + 1 and built["la"] != null and built["la"]["id"] == mi["id"] and built["lb"] != null and built["lb"]["id"] == ki["id"]
	res["check_ends_tool"] = not belt_tool.active and dock.visible
	_start_belt()   # (the check ends the tool; pick Conveyor again to carry on)
	# a second finger mid-draw drops the half-drawn belt (that gesture is for the camera)
	var p_out2: Dictionary = ports_of(ki)[1]
	var s_o2 := cam.unproject_position(Vector3(p_out2["pos"].x, p_out2["y"], p_out2["pos"].y))
	await _touch_ev(0, s_o2, true)
	await _drag_ev([[0, s_o2, s_o2 + Vector2(50, 10)]])
	res["drawing_started"] = belt_tool.phase == "drawing"
	await _touch_ev(1, s_o2 + Vector2(90, 40), true)
	await _drag_ev([[0, s_o2 + Vector2(50, 10), s_o2 + Vector2(20, 10)], [1, s_o2 + Vector2(90, 40), s_o2 + Vector2(130, 40)]])
	await _touch_ev(1, s_o2 + Vector2(130, 40), false)
	await _touch_ev(0, s_o2 + Vector2(20, 10), false)
	res["pinch_cancels_draw"] = belt_tool.phase == "idle" and belts.size() == nb0 + 1 and not belt_tool.preview.visible
	# with a preview waiting, a drag that starts on a free port draws a new belt from there
	for i in range(40):
		await get_tree().process_frame
	belt_tool.draw_between(_o(14.0, 11.0), _o(15.5, 11.0))
	var s_o3 := cam.unproject_position(Vector3(p_out2["pos"].x, p_out2["y"], p_out2["pos"].y))
	await _touch_ev(0, s_o3, true)
	await _drag_ev([[0, s_o3, s_o3 + Vector2(60, 0)]])
	res["redraw_from_port"] = belt_tool.phase == "drawing" and belt_tool.a_link != null and belt_tool.a_link["id"] == ki["id"]
	await _touch_ev(0, s_o3 + Vector2(60, 0), false)
	belt_tool._discard()
	# dragging from an input draws backwards: the input stays, the finger is the start
	var hub_e = null
	for e in placed:
		if e["key"] == "hub":
			hub_e = e
	var hp: Dictionary = ports_of(hub_e)[4]
	belt_tool.draw_between(hp["pos"], hp["pos"] + Vector2(0, -2.0))
	res["drag_from_input"] = belt_tool.phase == "edit" and belt_tool.b_link != null and belt_tool.b_link["id"] == hub_e["id"] and belt_tool.a.distance_to(hp["pos"] + Vector2(0, -2.0)) < 0.2
	belt_tool._discard()
	# 6) a free belt to a diagonal target: an L (first and last legs on the grid, 90 degrees apart)
	# (starting on a belt now branches off it, so these start on open ground)
	var fg := _off_belts(_o(14.0, 11.0))
	belt_tool.draw_between(fg, fg + Vector2(1.5, 1.5))
	var tp: Array = belt_tool.pts
	var f0 := Vector2(tp[1].x - tp[0].x, tp[1].z - tp[0].z).normalized()
	var f1 := Vector2(tp[tp.size() - 1].x - tp[tp.size() - 2].x, tp[tp.size() - 1].z - tp[tp.size() - 2].z).normalized()
	var axis_ok := (absf(f0.x) > 0.99 or absf(f0.y) > 0.99) and (absf(f1.x) > 0.99 or absf(f1.y) > 0.99)
	res["diagonal_is_L"] = belt_tool.state != 2 and axis_ok and absf(f0.dot(f1)) < 0.02
	# flipping swaps which way the corner goes
	belt_tool.flip_corner()
	var tq: Array = belt_tool.pts
	var g0 := Vector2(tq[1].x - tq[0].x, tq[1].z - tq[0].z).normalized()
	res["flip_changes_corner"] = belt_tool.options.size() == 2 and absf(g0.dot(f0)) < 0.02 and belt_tool.state != 2
	# tapping the belt itself flips it back
	var mid_pt: Vector3 = tq[tq.size() / 2]
	var s_mid := cam.unproject_position(mid_pt + Vector3(0, 0.1, 0))
	target = Vector3(mid_pt.x, pad_y, mid_pt.z)
	for i in range(30):
		await get_tree().process_frame
	s_mid = cam.unproject_position(mid_pt + Vector3(0, 0.1, 0))
	await _touch_ev(0, s_mid, true)
	await _touch_ev(0, s_mid, false)
	var tr: Array = belt_tool.pts
	var h0 := Vector2(tr[1].x - tr[0].x, tr[1].z - tr[0].z).normalized()
	res["tap_flips"] = h0.dot(f0) > 0.99
	belt_tool._discard()
	# free starts work in every direction and leave toward the end
	var dirs_ok := true
	for d in [Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(1, 0)]:
		belt_tool.draw_between(fg, fg + d * 1.75)
		var good: bool = belt_tool.pts.size() > 1
		if good:
			var p0: Vector3 = belt_tool.pts[0]
			var p1: Vector3 = belt_tool.pts[1]
			var first := Vector2(p1.x - p0.x, p1.z - p0.z).normalized()
			good = belt_tool.state != 2 and first.dot(d) > 0.9
			if not good:
				print("dir fail ", d, " state=", belt_tool.state, " why=", belt_tool.why, " first=", first)
		dirs_ok = dirs_ok and good
		belt_tool._discard()
	res["free_start_any_direction"] = dirs_ok
	# 7) a free belt, then keep going from its loose end
	var before := belts.size()
	var fg2 := _off_belts(_o(13.75, 10.5))
	belt_tool.draw_between(fg2, fg2 + Vector2(2.0, 0.0))
	res["draw_valid"] = belt_tool.phase == "edit" and belt_tool.state != 2
	belt_tool.build()
	res["belt_built"] = belts.size() == before + 1
	var first_bl: Dictionary = belts[belts.size() - 1]
	_start_belt()   # the check ended the tool; picking Conveyor again rings the loose end
	var ringed := false
	for m in belt_tool.port_markers:
		if Vector2(m.position.x, m.position.z).distance_to(first_bl["b"]) < 0.01:
			ringed = true
	res["loose_end_ringed"] = ringed
	belt_tool.draw_between(first_bl["b"] + Vector2(0.1, 0.05), fg2 + Vector2(3.0, 1.25))
	res["continues_from_end"] = belt_tool.a_from == first_bl and belt_tool.a.distance_to(first_bl["b"]) < 0.001
	belt_tool.build()
	var second_bl: Dictionary = belts[belts.size() - 1]
	res["chained"] = belts.size() == before + 2 and second_bl["from"] == first_bl["id"]
	belt_tool.end()
	# 8) tap a belt and remove it
	var nb: Dictionary = second_bl
	var mid: Vector3 = nb["pts"][nb["pts"].size() / 2]
	await _tap_world(mid + Vector3(0, 0.1, 0))
	res["tap_selects_belt"] = selected_belt == nb and remove_btn.visible
	if selected_belt != null:
		await _press(remove_btn)
	res["belt_removed"] = belts.size() == before + 1 and first_bl["id"] not in belts.map(func(x): return x["from"])
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("BELTTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


func _first(key: String) -> Variant:
	for e in placed:
		if e["key"] == key:
			return e
	return null


## Dry, empty ground (nothing at all within `r` tiles) for a test object.
func _clear_spot(r: float) -> Vector2:
	var y0 := r + 1.0
	while y0 < N - r - 1.0:
		var x0 := r + 1.0
		while x0 < N - r - 1.0:
			var p := Vector2(x0, y0)
			var ok := true
			for d in [Vector2(-r, -r), Vector2(r, -r), Vector2(-r, r), Vector2(r, r), Vector2.ZERO]:
				if sample.call(p.x + d.x, p.y + d.y) < water + 0.035:
					ok = false
			if ok:
				for o in obstacles:
					if (o["pos"] as Vector2).distance_to(p) < r + (o["half"] as Vector2).length():
						ok = false
						break
			if ok:
				return p
			x0 += 0.5
		y0 += 0.5
	return Vector2(-1, -1)


func _nature_test() -> void:
	await get_tree().process_frame
	for i in range(20):
		await get_tree().process_frame
	var res := {}
	var palm = _first("palm")
	res["palm_is_object"] = palm != null and palm["obstacle"]["kind"] == "nature"
	# tap it through the real input path: it opens for moving, with an axe to chop it
	await _tap_world(Vector3(palm["pos"].x, palm["y"], palm["pos"].y))
	res["tap_opens_bubble"] = sel != null and sel["obj"] == palm and axe_btn.visible and not placer.active
	var wood0 := int(inv.get("wood", 0))
	var fib0 := int(inv.get("fiber", 0))
	var n_anims := anims.size()
	await _press(axe_btn)
	res["chop_gives_wood"] = int(inv.get("wood", 0)) == wood0 + 2 and int(inv.get("fiber", 0)) == fib0 + 1
	res["chop_removes"] = not placed.has(palm) and not obstacles.has(palm["obstacle"])
	res["chop_drops_anim"] = anims.size() == n_anims - 1
	res["bubble_gone_after_chop"] = sel == null and not bubble.visible
	for i in range(60):
		await get_tree().process_frame
	res["palm_freed"] = not is_instance_valid(palm["pivot"])
	var trng := RandomNumberGenerator.new()
	# tap a tree, then tap it again: chopped
	var tsp := _clear_spot(1.6)
	var tt := _add_nature("tree", tsp, 2, trng)
	await _tap_world(Vector3(tsp.x, tt["y"], tsp.y))
	var got_sel: bool = sel != null and sel["obj"] == tt
	var w1 := int(inv.get("wood", 0))
	await _tap_world(Vector3(tsp.x, tt["y"], tsp.y))
	res["tap_again_chops"] = got_sel and not placed.has(tt) and int(inv.get("wood", 0)) == w1 + 3
	# swipe the axe across three trees: all three come down
	var row_c := _clear_spot(3.2)
	res["swipe_spot"] = row_c.x > 0
	if row_c.x > 0:
		var rt: Vector3 = cam.global_transform.basis.x
		var side := Vector2(rt.x, rt.z).normalized()
		var trio := []
		for k in [-1, 0, 1]:
			trio.append(_add_nature("tree", row_c + side * 1.1 * k, 1, trng))
		target = Vector3(row_c.x, pad_y, row_c.y)
		for i in range(30):
			await get_tree().process_frame
		_select("nature", trio[0], Vector3(trio[0]["pos"].x, trio[0]["y"] + 1.05, trio[0]["pos"].y))
		for i in range(3):
			await get_tree().process_frame
		var w2 := int(inv.get("wood", 0))
		var start_p := axe_btn.global_position + axe_btn.size * 0.5
		var stops := [start_p]
		for tr2 in trio:
			stops.append(cam.unproject_position(Vector3(tr2["pos"].x, tr2["y"] + 0.9, tr2["pos"].y)))
		await _touch_ev(0, start_p, true)
		for k in range(stops.size() - 1):
			await _drag_ev([[0, stops[k], stops[k + 1]]])
		await _touch_ev(0, stops[stops.size() - 1], false)
		var left := 0
		for tr3 in trio:
			if placed.has(tr3):
				left += 1
		res["swipe_chops_three"] = left == 0 and int(inv.get("wood", 0)) == w2 + 12 and not swiping
		if left > 0:
			print("swipe left=", left, " wood+", int(inv.get("wood", 0)) - w2, " swiping=", swiping)
	# a second finger mid-swipe stops it: nothing more falls
	var r2 := _clear_spot(3.2)
	if r2.x > 0:
		var rt2: Vector3 = cam.global_transform.basis.x
		var side2 := Vector2(rt2.x, rt2.z).normalized()
		var duo := [_add_nature("tree", r2 - side2 * 0.9, 1, trng), _add_nature("tree", r2 + side2 * 0.9, 1, trng)]
		target = Vector3(r2.x, pad_y, r2.y)
		for i in range(30):
			await get_tree().process_frame
		_select("nature", duo[0], Vector3(duo[0]["pos"].x, duo[0]["y"] + 1.05, duo[0]["pos"].y))
		for i in range(3):
			await get_tree().process_frame
		var sp0 := axe_btn.global_position + axe_btn.size * 0.5
		var away := sp0 + Vector2(0, 80)
		await _touch_ev(0, sp0, true)
		await _drag_ev([[0, sp0, away]])
		var was_swiping := swiping
		await _touch_ev(1, Vector2(40, 300), true)
		var p2s := cam.unproject_position(Vector3(duo[1]["pos"].x, duo[1]["y"] + 0.9, duo[1]["pos"].y))
		await _drag_ev([[0, away, p2s]])
		await _touch_ev(1, Vector2(40, 300), false)
		await _touch_ev(0, p2s, false)
		res["second_finger_stops_swipe"] = was_swiping and not swiping and placed.has(duo[1])
	# a selected tree chopped some other way closes its bubble
	var lsp := _clear_spot(1.6)
	var lone := _add_nature("tree", lsp, 0, trng)
	_select("nature", lone, Vector3(lsp.x, lone["y"] + 1.0, lsp.y))
	_chop(lone)
	await get_tree().process_frame
	await get_tree().process_frame
	res["bubble_follows_chop"] = sel == null and not bubble.visible
	# move a bush: same object, new spot
	var bspot := _clear_spot(1.6)
	var bush = _add_nature("bush", bspot, 0, trng) if bspot.x > 0 else null
	res["found_bush"] = bush != null
	if bush != null:
		placer.begin("bush", bush)
		var dest := Vector2(-1, -1)
		for d in [Vector2(1.25, 0), Vector2(-1.25, 0), Vector2(0, 1.25), Vector2(0, -1.25)]:
			placer.raw = (bush["pos"] as Vector2) + d
			placer._update()
			if placer.state == placer.OK and dest.x < 0:
				dest = placer.raw
		placer.raw = dest
		placer._update()
		var want: Vector2 = placer.pos
		placer.confirm()
		res["bush_moved"] = dest.x > 0 and placed.has(bush) and (bush["pos"] as Vector2).distance_to(want) < 0.001 and is_instance_valid(bush["pivot"])
	# a building over a rock clears it and banks the stone
	var rspot := _clear_spot(1.8)
	var rock = _add_nature("rock", rspot, 0, trng) if rspot.x > 0 else null
	res["found_rock"] = rock != null
	if rock != null:
		_start_placing("smelter")
		placer.raw = rock["pos"]
		placer._update()
		res["over_rock_yellow"] = placer.state == placer.TOUCHING and placer.clears.has(rock)
		var st0 := int(inv.get("stone", 0))
		var gain: int = _nature_yield(rock)["stone"]
		placer.confirm()
		res["rock_cleared"] = not placed.has(rock) and int(inv.get("stone", 0)) == st0 + gain
		res["smelter_built"] = placed[placed.size() - 1]["key"] == "smelter"
	# a belt straight through a bush clears it too
	var b2spot := _clear_spot(1.6)
	var b2 = _add_nature("bush", ((b2spot / 0.25).round() * 0.25), 1, trng) if b2spot.x > 0 else null
	res["found_bush2"] = b2 != null
	if b2 != null:
		_start_belt()
		var bp: Vector2 = ((b2["pos"] as Vector2) / 0.25).round() * 0.25
		belt_tool.draw_between(bp - Vector2(1.25, 0), bp + Vector2(1.25, 0))
		res["belt_over_bush_clears"] = belt_tool.phase == "edit" and belt_tool.clears.has(b2)
		var f0 := int(inv.get("fiber", 0))
		belt_tool.build()
		belt_tool.end()
		res["belt_cleared_bush"] = not placed.has(b2) and int(inv.get("fiber", 0)) == f0 + 2
	# decor beside a tree only touches; it never clears it
	var tspot := _clear_spot(1.0)
	var tr = _add_nature("tree", tspot, 0, trng) if tspot.x > 0 else null
	res["found_tree"] = tr != null
	if tr != null:
		placer.snap_i = 1
		_start_placing("palm")
		placer.raw = (tr["pos"] as Vector2) + Vector2(0.2, 0)
		placer._update()
		res["decor_never_clears"] = placer.clears.is_empty() and placer.state == placer.TOUCHING
		placer.cancel()
		placer.snap_i = 0
	# tapping a tree's canopy picks that tree, even with another tree right behind it
	var c1 := _clear_spot(2.6)
	res["canopy_spot"] = c1.x > 0
	if c1.x > 0:
		var t1 := _add_nature("tree", c1, 1, trng)
		var back: Vector3 = cam.global_transform.basis.z
		var behind := c1 - Vector2(back.x, back.z).normalized() * 1.3
		var t2 := _add_nature("tree", behind, 0, trng)
		target = Vector3(c1.x, pad_y, c1.y)
		for i in range(30):
			await get_tree().process_frame
		var canopy := cam.unproject_position(Vector3(c1.x, t1["y"] + 0.95, c1.y))
		var picked = _placed_at(canopy)
		res["canopy_tap_picks_front"] = picked == t1
		if picked != t1:
			print("canopy pick: got ", picked["key"] if picked else "nothing", " t2=", picked == t2)
	# the stores row shows what was gathered
	res["stores_shown"] = int(inv.get("wood", 0)) > 0 and str(stores_btn.get_meta("summary", "")).contains("wood %d" % int(inv.get("wood", 0)))
	for i in range(30):
		await get_tree().process_frame
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("NATURETEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


func _ff(seconds: float) -> void:
	# fast-forward the factory
	var n := int(seconds / 0.1)
	for i in range(n):
		factory.step(0.1)
	factory.update_visuals()


func _belt_from(e: Dictionary) -> Variant:
	for bl in belts:
		if bl["la"] != null and bl["la"]["id"] == e["id"]:
			return bl
	return null


## Items really flow: drills fill belts, kilns smelt, the lighthouse collects,
## nothing is lost or duplicated when a line backs up.
func _factory_test() -> void:
	for i in range(5):
		await get_tree().process_frame
	var res := {}
	# 1) the demo line: ironsand -> kiln -> lighthouse
	var ing0 := int(inv.get("iron_ingot", 0))
	_ff(60.0)
	res["ingots_reach_stores"] = int(inv.get("iron_ingot", 0)) > ing0 + 5
	res["items_visible"] = factory.items_on_belts() > 0
	# 2) a drill feeding a kiln whose output goes nowhere: everything backs up, nothing is lost
	var spot := _free_pair()
	var dr := _build_placed("miner", spot, 0.0, gy(spot.x, spot.y), false, {"product": "ironsand"})
	var kp := spot + Vector2(3.5, 0.5)
	var kl := _build_placed("smelter", kp, 0.0, gy(kp.x, kp.y), false)
	_start_belt()
	belt_tool.draw_between(ports_of(dr)[0]["pos"], ports_of(kl)[0]["pos"])
	belt_tool.build()
	belt_tool.end()
	var bl: Dictionary = belts[belts.size() - 1]
	_ff(150.0)
	var dm: Dictionary = factory.state(dr)
	var km: Dictionary = factory.state(kl)
	var busy_n := 1 if km["busy"] != null else 0
	var accounted: int = dm["out"].size() + bl["flow"].size() + int(km["in"].get("ironsand", 0)) + busy_n + int(km["made"])
	res["nothing_lost_when_backed_up"] = int(dm["made"]) == accounted and km["out"].size() == FX.OUT_MAX
	if not res["nothing_lost_when_backed_up"]:
		print("conservation made=", dm["made"], " accounted=", accounted, " belt=", bl["flow"].size(), " kin=", km["in"], " kout=", km["out"].size())
	res["backed_up_status"] = factory.status_of(kl).begins_with("Output full")
	# 3) moving the kiln re-routes the belt and keeps every item on it
	var before: int = bl["flow"].size()
	_move_placed(kl, kl["pos"] + Vector2(0, 1.5), 0.0, kl["y"])
	res["move_keeps_items"] = bl["flow"].size() == before and before > 0
	_ff(1.0)
	# 4) taking the belt down puts its items in the stores
	var sand0 := int(inv.get("ironsand", 0))
	var on_belt: int = bl["flow"].size()
	_remove_belt(bl)
	res["belt_items_to_stores"] = int(inv.get("ironsand", 0)) == sand0 + on_belt
	# 5) a long run stays healthy
	var ing1 := int(inv.get("iron_ingot", 0))
	_ff(600.0)
	res["long_run_keeps_delivering"] = int(inv.get("iron_ingot", 0)) > ing1 + 100
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("FACTORYTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


func _nearest_node(type: String, from: Vector2) -> Variant:
	var best = null
	for nd in nodes:
		if nd["type"] == type and (best == null or (nd["pos"] as Vector2).distance_to(from) < (best["pos"] as Vector2).distance_to(from)):
			best = nd
	return best


## Costs, refunds, drills on nodes, locks and shipments on a fresh island.
func _econ_test() -> void:
	for i in range(5):
		await get_tree().process_frame
	var res := {}
	var hub = _first("hub")
	res["start_stores"] = int(inv.get("wood", 0)) == 12 and int(inv.get("stone", 0)) == 8
	# locked things can't be placed
	_start_placing("constructor")
	res["locked_refused"] = not placer.active
	# a drill off a node is refused
	_start_placing("miner")
	placer.raw = (hub["pos"] as Vector2) + Vector2(0, 4)
	placer._update()
	res["off_node_refused"] = placer.state == placer.BLOCKED and placer.block_why.contains("nodes")
	# on a node it clicks on and can be built (and paid for)
	var nd = _nearest_node("ironsand", hub["pos"])
	placer.raw = (nd["pos"] as Vector2) + Vector2(0.4, 0.3)
	placer._update()
	res["drill_needs_ingots"] = placer.state == placer.BLOCKED and placer.block_why.begins_with("Needs") and placer.block_why.contains("iron ingot")
	inv["iron_ingot"] = 3   # as if dug by hand and smelted
	placer._update()
	res["snaps_onto_node"] = placer.pos.distance_to(nd["pos"]) < 0.001 and placer.state != placer.BLOCKED
	placer.confirm()
	var drill = placed[placed.size() - 1]
	res["drill_paid"] = drill["key"] == "miner" and int(inv.get("wood", 0)) == 8 and int(inv.get("stone", 0)) == 6 and int(inv.get("iron_ingot", 0)) == 0
	# a belt leaving the drill is never yellow because of the node it stands on
	for e in placed.duplicate():
		if e["key"] in PL.NATURE and (e["pos"] as Vector2).distance_to(drill["pos"]) < 4.0:
			_clear_nature(e, false)
	var dp: Dictionary = ports_of(drill)[0]
	_start_belt()
	belt_tool.draw_between(dp["pos"], (dp["pos"] as Vector2) + (dp["dir"] as Vector2) * 2.0)
	res["drill_belt_not_yellow"] = belt_tool.phase == "edit" and belt_tool.state == 0
	if not res["drill_belt_not_yellow"]:
		print("drill belt state=", belt_tool.state, " why=", belt_tool.why)
	belt_tool._discard()
	belt_tool.end()
	inv["wood"] = 8
	inv["stone"] = 6
	inv.erase("fiber")
	# one drill per node
	_start_placing("miner")
	placer.raw = nd["pos"]
	placer._update()
	res["one_drill_per_node"] = placer.state == placer.BLOCKED and placer.block_why.contains("already")
	placer.cancel()
	# can't afford a kiln (8 stone) with 4 stone
	_start_placing("smelter")
	placer.raw = (hub["pos"] as Vector2) + Vector2(-4, 4)
	placer._update()
	res["unaffordable_refused"] = placer.state == placer.BLOCKED and placer.block_why.begins_with("Needs")
	placer.cancel()
	# taking the drill down refunds it
	machine_ui.open(drill)
	await _press(machine_ui.remove_btn)
	res["remove_refunds"] = not placed.has(drill) and int(inv.get("wood", 0)) == 12 and int(inv.get("stone", 0)) == 8 and int(inv.get("iron_ingot", 0)) == 3
	inv.erase("iron_ingot")
	# planting a tree then chopping it gives back exactly what it cost
	var w0 := int(inv.get("wood", 0))
	_start_placing("tree")
	var tspot := _clear_spot(1.2)
	placer.raw = tspot
	placer._update()
	placer.confirm()
	var tree = placed[placed.size() - 1]
	var after_plant := int(inv.get("wood", 0))
	_chop(tree)
	res["plant_chop_no_profit"] = after_plant < w0 and int(inv.get("wood", 0)) == w0
	# a shipment takes the goods and unlocks the next buildings
	inv["iron_ingot"] = 15
	_refresh_goal()
	await _press(ship_btn)
	res["ship_takes_goods"] = int(inv.get("iron_ingot", 0)) == 0 and goal_i == 1
	res["ship_unlocks"] = factory.is_unlocked("constructor") and factory.is_unlocked("sawmill")
	# every node has room for a drill with its output facing open ground
	inv["wood"] = 999
	inv["stone"] = 999
	inv["iron_ingot"] = 999
	var all_ok := true
	for n2 in nodes:
		var fits := false
		for rdeg in [0, 90, 180, 270]:
			_start_placing("miner")
			placer.raw_rot = deg_to_rad(rdeg)
			placer.raw = n2["pos"]
			placer._update()
			if placer.state != placer.BLOCKED:
				var pd: Dictionary = PL.PORTS["miner"][0]
				var tip: Vector2 = placer.pos + PL._rot2(pd["p"] + pd["d"] * 1.2, placer.rot)
				if sample.call(tip.x, tip.y) > IL.HIGH_WATER + 0.01:
					fits = true
			placer.cancel()
		if not fits:
			print("node without room: ", n2["type"], " ", n2["pos"])
		all_ok = all_ok and fits
	res["every_node_fits_a_drill"] = all_ok
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("ECONTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## The opening, played from a fresh island with real costs: chop, drill, kiln,
## conveyors, wait, ship. Proves the first shipment can be reached.
func _opening_test(finish: bool = true) -> void:
	for i in range(5):
		await get_tree().process_frame
	var res := {}
	var hub = _first("hub")
	var nd = _nearest_node("ironsand", hub["pos"])
	# gather: chop trees and break rocks nearest the start until there's enough
	var guard := 0
	while (int(inv.get("wood", 0)) < 50 or int(inv.get("stone", 0)) < 18) and guard < 120:
		guard += 1
		var want := "rock" if int(inv.get("stone", 0)) < 18 else "tree"
		var best = null
		for e in placed:
			if e["key"] == want or (want == "tree" and e["key"] == "palm"):
				if best == null or (e["pos"] as Vector2).distance_to(hub["pos"]) < (best["pos"] as Vector2).distance_to(hub["pos"]):
					best = e
		if best == null:
			break
		_chop(best)
	res["gathered"] = int(inv.get("wood", 0)) >= 50 and int(inv.get("stone", 0)) >= 18
	# a Wood Burner and a Kiln near the ironsand, joined by a (paid) drive shaft
	var burner = _place_near("burner", (nd["pos"] as Vector2) + Vector2(-2.5, 3.0))
	var kiln = null
	var offs := []
	for rr in [3.0, 4.0, 5.0]:
		for k in range(12):
			offs.append(Vector2.from_angle(k * TAU / 12.0) * rr)
	for off in offs:
		_start_placing("smelter")
		placer.raw = (nd["pos"] as Vector2) + off
		placer._update()
		if placer.state != placer.BLOCKED:
			placer.confirm()
			kiln = placed[placed.size() - 1]
			break
		placer.cancel()
	var w_sh := int(inv.get("wood", 0))
	var shafted: bool = burner != null and kiln != null and _shaft_paid(burner, kiln)
	res["burner_kiln_shaft"] = shafted and int(inv.get("wood", 0)) < w_sh
	# fuel it, dig ironsand by hand, smelt it: enough for the first drill
	factory.fill_from_stores(burner, "wood")
	var digs := 0
	while int(inv.get("ironsand", 0)) < 4 and digs < 10:
		nd["dug_at"] = -100000
		dig(nd)
		digs += 1
	res["few_digs"] = digs <= 3
	factory.fill_from_stores(kiln, "ironsand")
	_ff(12.0)
	factory.take_out(kiln)
	res["smelted_by_hand"] = int(inv.get("iron_ingot", 0)) >= 3
	print("OPENING %d digs, %d ingots" % [digs, int(inv.get("iron_ingot", 0))])
	# the first drill, on the ironsand, on the burner's shaft
	_start_placing("miner")
	placer.raw = nd["pos"]
	placer._update()
	placer.confirm()
	var drill = placed[placed.size() - 1]
	res["drill_built"] = drill["key"] == "miner"
	res["drill_powered"] = _shaft_paid(burner, drill)
	res["kiln_built"] = kiln != null and kiln["key"] == "smelter"
	if kiln != null:
		_start_belt()
		belt_tool.draw_between(ports_of(drill)[0]["pos"], ports_of(kiln)[0]["pos"])
		var b1_ok: bool = belt_tool.state != 2
		belt_tool.build()
		# then from the kiln to the nearest lighthouse input that takes a valid belt
		var hp := ports_of(hub)
		var order := range(hp.size())
		order.sort_custom(func(x, y): return (hp[x]["pos"] as Vector2).distance_to(ports_of(kiln)[1]["pos"]) < (hp[y]["pos"] as Vector2).distance_to(ports_of(kiln)[1]["pos"]))
		var b2_ok := false
		for i in order:
			belt_tool.draw_between(ports_of(kiln)[1]["pos"], hp[i]["pos"])
			if belt_tool.phase == "edit" and belt_tool.state != 2 and belt_tool.b_link != null:
				belt_tool.build()
				b2_ok = true
				break
			belt_tool._discard()
		belt_tool.end()
		res["belts_built"] = b1_ok and b2_ok
		# wait for the ingots (keeping the burner in wood, as a player would), then ship
		var waited := 0.0
		while int(inv.get("iron_ingot", 0)) < 15 and waited < 400.0:
			_keep_burners_fed()
			_ff(10.0)
			waited += 10.0
		res["fifteen_ingots"] = int(inv.get("iron_ingot", 0)) >= 15
		print("OPENING first shipment ready after %d s of factory time" % int(waited))
		_refresh_goal()
		if not finish:
			# screenshot mode: look at the working line instead of shipping
			var mid: Vector2 = ((drill["pos"] as Vector2) + (kiln["pos"] as Vector2)) * 0.5
			target = Vector3(mid.x, pad_y, mid.y)
			dist = 13.0
			return
		await _press(ship_btn)
		res["shipped"] = goal_i == 1 and factory.is_unlocked("constructor")
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("OPENINGTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## A paid drive shaft between two buildings (with the real shaft tool).
func _shaft_paid(a: Dictionary, b: Dictionary) -> bool:
	var n0 := shafts.size()
	_start_shaft()
	shaft_tool.draw_between(a, b)
	if shaft_tool.state == 2:
		shaft_tool.flip_corner()
	if shaft_tool.state != 2:
		shaft_tool.build()
	shaft_tool.end()
	factory.power_dirty = true
	return shafts.size() == n0 + 1


## Top up every Wood Burner from the stores (chopping a tree if there's no wood).
func _keep_burners_fed() -> void:
	for e in placed:
		if e["key"] == "burner":
			if int(inv.get("wood", 0)) < 4:
				for t2 in placed:
					if t2["key"] in ["tree", "palm"]:
						_chop(t2)
						break
			factory.fill_from_stores(e, "wood")


var _auto_power := false     # tests: every machine placed gets a burner and a shaft beside it


## Place something with the real placer (paying for it) at or around p.
func _place_near(key: String, p: Vector2, rot_deg: float = 0.0) -> Variant:
	var e = _place_near0(key, p, rot_deg)
	if e != null and _auto_power and factory.needs_power(e):
		if key == "miner":
			pass
		var bu = _place_near0("burner", (e["pos"] as Vector2) + Vector2(-1.5, 2.8))
		if bu == null or not _shaft_paid(bu, e):
			print("could not power ", key)
		else:
			factory.fill_from_stores(bu, "wood")
	return e


func _place_near0(key: String, p: Vector2, rot_deg: float = 0.0) -> Variant:
	var cands := [p]
	for rr in [1.5, 2.5, 3.5, 4.5]:
		for k in range(12):
			cands.append(p + Vector2.from_angle(k * TAU / 12.0) * rr)
	for c in cands:
		_start_placing(key)
		placer.raw_rot = deg_to_rad(rot_deg)
		placer.raw = c
		placer._update()
		if placer.state != placer.BLOCKED and (key != "miner" or placer.pos.distance_to(p) < 0.01):
			placer.confirm()
			return placed[placed.size() - 1]
		placer.cancel()
	print("could not place ", key, " near ", p)
	return null


## A paid conveyor from one machine's output to another's (nearest free) input.
func _connect(from_e: Dictionary, to_e: Dictionary) -> bool:
	var fp := ports_of(from_e)
	var tp := ports_of(to_e)
	var outs := []
	var ins := []
	for i in range(fp.size()):
		if fp[i]["kind"] == "out" and not port_taken(from_e, i):
			outs.append(i)
	for i in range(tp.size()):
		if tp[i]["kind"] == "in" and not port_taken(to_e, i):
			ins.append(i)
	if outs.is_empty():
		return false
	var o0: Vector2 = fp[outs[0]]["pos"]
	ins.sort_custom(func(x, y): return (tp[x]["pos"] as Vector2).distance_to(o0) < (tp[y]["pos"] as Vector2).distance_to(o0))
	_start_belt()
	for oi in outs:
		for ii in ins:
			belt_tool.draw_between(fp[oi]["pos"], tp[ii]["pos"])
			if belt_tool.phase == "edit" and belt_tool.state != 2 and belt_tool.b_link != null and belt_tool.b_link["id"] == to_e["id"]:
				belt_tool.build()
				belt_tool.end()
				return true
			belt_tool._discard()
	belt_tool.end()
	print("could not connect ", from_e["key"], " -> ", to_e["key"])
	return false


func _run_until(need: Dictionary, limit: float) -> float:
	var waited := 0.0
	while waited < limit:
		_keep_burners_fed()
		var done := true
		for it in need:
			done = done and int(inv.get(it, 0)) >= int(need[it])
		if done:
			break
		_ff(10.0)
		waited += 10.0
	return waited


## The whole tech tree so far on a fresh island with real costs: every machine,
## the plates/rods switch through a real tap, wire and bricks after Foothold,
## and all three shipments. (Raw wood and stone are handed over in bulk, as if
## chopped: the opening test proves that part.)
func _harbor_test() -> void:
	for i in range(5):
		await get_tree().process_frame
	var res := {}
	inv["wood"] = 600
	inv["stone"] = 400
	_auto_power = true
	var hub = _first("hub")
	# Landfall: rich ironsand -> kiln -> lighthouse (and enough spare ingots to build with)
	var n_iron = _nearest_node("ironsand", hub["pos"])
	_add_inv("iron_ingot", 3)
	var d1 = _place_near("miner", n_iron["pos"])
	var k1 = _place_near("smelter", (n_iron["pos"] as Vector2) + Vector2(-3.5, 0.5))
	res["iron_line"] = d1 != null and k1 != null and _connect(d1, k1) and _connect(k1, hub)
	var t1 := _run_until({"iron_ingot": 45}, 600.0)
	await _press(ship_btn)
	res["landfall"] = goal_i == 1
	print("HARBOR landfall after %d s" % int(t1))
	# Foothold: plates (rewire the kiln through a Press), a rods line, planks from a woodcutter
	for bl in belts.duplicate():
		if bl["la"] != null and bl["la"]["id"] == k1["id"]:
			_remove_belt(bl)
	var mid: Vector2 = ((k1["pos"] as Vector2) + (hub["pos"] as Vector2)) * 0.5
	var p1 = _place_near("constructor", mid)
	res["plates_line"] = p1 != null and _connect(k1, p1) and _connect(p1, hub)
	var n_iron2 = null
	for nd in nodes:
		if nd["type"] == "ironsand" and not _node_drilled(nd) and (n_iron2 == null or (nd["pos"] as Vector2).distance_to(hub["pos"]) < (n_iron2["pos"] as Vector2).distance_to(hub["pos"])):
			n_iron2 = nd
	_add_inv("iron_ingot", 3)
	var d2 = _place_near("miner", n_iron2["pos"])
	var k2 = _place_near("smelter", (n_iron2["pos"] as Vector2) + Vector2(3.5, 0.5))
	var p2 = _place_near("constructor", (n_iron2["pos"] as Vector2) + Vector2(7.0, 0.5))
	if p2 != null:
		machine_ui.open(p2)
		await _press(machine_ui.set_rods)   # a real tap on the switch: iron into rods
		machine_ui.close()
	res["press_switched_to_rods"] = p2 != null and factory.state(p2)["set"] == "rods"
	res["rods_line"] = d2 != null and k2 != null and p2 != null and _connect(d2, k2) and _connect(k2, p2) and _connect(p2, hub)
	# a woodcutter's hut among trees near the start, a sawmill, planks to the lighthouse
	var hut = null
	var trees_sorted := placed.filter(func(e): return e["key"] == "tree")
	trees_sorted.sort_custom(func(x, y): return (x["pos"] as Vector2).distance_to(hub["pos"]) < (y["pos"] as Vector2).distance_to(hub["pos"]))
	for tr in trees_sorted.slice(0, 25):
		var cnt := 0
		for o in placed:
			if o["key"] in ["tree", "palm"] and (o["pos"] as Vector2).distance_to(tr["pos"]) < 3.0:
				cnt += 1
		if cnt >= 5:
			hut = _place_near("woodcutter", (tr["pos"] as Vector2) + Vector2(1.2, 0))
			if hut != null and factory.trees_near(hut) >= 3:
				break
	var saw = _place_near("sawmill", (hut["pos"] as Vector2) + Vector2(3.5, 0.5)) if hut != null else null
	res["wood_line"] = hut != null and saw != null and _connect(hut, saw) and _connect(saw, hub)
	var t2 := _run_until({"iron_plate": 20, "iron_rod": 10, "plank": 20}, 900.0)
	print("HARBOR foothold goods after %d s: %s" % [int(t2), {"plates": inv.get("iron_plate", 0), "rods": inv.get("iron_rod", 0), "planks": inv.get("plank", 0)}])
	await _press(ship_btn)
	res["foothold"] = goal_i == 2 and factory.unlocked.has("recipe:wire") and factory.unlocked.has("recipe:bricks")
	# Harbor: copper into wire, clay into bricks, and more plates
	var n_cu = _nearest_node("copper", hub["pos"])
	_add_inv("iron_ingot", 3)
	var d3 = _place_near("miner", n_cu["pos"])
	var k3 = _place_near("smelter", (n_cu["pos"] as Vector2) + Vector2(-3.5, 0.5))
	var p3 = _place_near("constructor", (n_cu["pos"] as Vector2) + Vector2(-3.5, 4.0))
	res["wire_line"] = d3 != null and k3 != null and p3 != null and _connect(d3, k3) and _connect(k3, p3) and _connect(p3, hub)
	var n_clay = _nearest_node("clay", hub["pos"])
	_add_inv("iron_ingot", 3)
	var d4 = _place_near("miner", n_clay["pos"])
	var k4 = _place_near("smelter", (n_clay["pos"] as Vector2) + Vector2(-3.5, 0.5))
	res["brick_line"] = d4 != null and k4 != null and _connect(d4, k4) and _connect(k4, hub)
	var t3 := _run_until({"wire": 30, "brick": 20, "iron_plate": 30}, 1200.0)
	print("HARBOR harbor goods after %d s: %s" % [int(t3), {"wire": inv.get("wire", 0), "bricks": inv.get("brick", 0), "plates": inv.get("iron_plate", 0)}])
	await _press(ship_btn)
	res["harbor"] = goal_i == 3
	res["power_unlocked"] = factory.is_unlocked("tidemill") and factory.is_unlocked("shaft") and factory.is_unlocked("gearbox")
	# Lantern: a Tide Mill on the shore (paid for), shafts to the slow brick line and a Press
	_run_until({"brick": 10, "plank": 40, "iron_plate": 10}, 600.0)
	var mspot = _shore_spot(hub["pos"])
	var mill = null
	if mspot != null:
		_start_placing("tidemill")
		placer.raw = mspot[0]
		placer.raw_rot = mspot[1]
		placer._update()
		if placer.state != placer.BLOCKED:
			placer.confirm()
			mill = placed[placed.size() - 1]
		else:
			print("mill refused: ", placer.block_why)
			placer.cancel()
	res["mill_built_paid"] = mill != null and mill["key"] == "tidemill"
	var powered := 0
	if mill != null:
		_start_shaft()
		for tgt in [k4, d4, p1, k1]:
			if tgt == null or not socket_room(mill):
				continue
			for fl in [false, true]:
				shaft_tool.draw_between(mill, tgt)
				if fl:
					shaft_tool.flip_corner()
				if shaft_tool.state != 2:
					shaft_tool.build()
					powered += 1
					break
				shaft_tool._discard()
		shaft_tool.end()
	res["shafts_built_paid"] = powered >= 2
	print("HARBOR powered %d machines; mill %s" % [powered, factory.mill_text(mill) if mill != null else "-"])
	var t4 := _run_until({"iron_plate": 60, "wire": 60, "brick": 40, "plank": 40}, 1500.0)
	print("HARBOR lantern goods after %d s: %s" % [int(t4), {"plates": inv.get("iron_plate", 0), "wire": inv.get("wire", 0), "bricks": inv.get("brick", 0), "planks": inv.get("plank", 0)}])
	await _press(ship_btn)
	res["lantern"] = goal_i == 4
	# every kind of machine's info sheet, opened with a real tap, refilled a couple of times
	var kinds_ok := true
	for ek in ["miner", "woodcutter", "smelter", "constructor", "sawmill", "tidemill"]:
		var ee = _first(ek)
		if ee == null:
			kinds_ok = false
			continue
		_close_overlays()
		await _tap_world(Vector3(ee["pos"].x, ee["y"], ee["pos"].y))
		var opened: bool = machine_ui.is_open() and machine_ui.entry == ee
		for i in range(40):
			await get_tree().process_frame
		kinds_ok = kinds_ok and opened and machine_ui.is_open()
		if not opened:
			print("machine panel did not open for ", ek, " (got ", machine_ui.entry["key"] if machine_ui.entry != null else "nothing", ")")
		machine_ui.close()
	res["panel_every_machine"] = kinds_ok
	var mill_e = _first("tidemill")
	res["mill_not_a_machine"] = mill_e != null and not mill_e.has("m")
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("HARBORTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## Round-two UI: one panel at a time, the folding goal card, live card costs, the tide gauge's range.
func _ui_test() -> void:
	for i in range(8):
		await get_tree().process_frame
	var res := {}
	# opening a tool closes the stores grid; the drawer closes the info sheet
	_toggle_stores()
	_start_placing("lamp")
	res["tool_closes_stores"] = not stores_sheet.visible and placer.active
	placer.cancel()
	var hub = _first("hub")
	var kz := _build_placed("smelter", (hub["pos"] as Vector2) + Vector2(-5, 5), 0.0, pad_y, false)
	machine_ui.open(kz)
	res["panel_opens"] = machine_ui.is_open()
	var x_before: Button = machine_ui.close_btn
	var slot_before = machine_ui.slots.get("in:ironsand", [null])[0]
	for i in range(45):
		await get_tree().process_frame   # several refreshes
	res["buttons_survive_refresh"] = x_before == machine_ui.close_btn and machine_ui.slots.get("in:ironsand", [null])[0] == slot_before and slot_before != null
	await _press(machine_ui.close_btn)
	res["close_works"] = not machine_ui.is_open()
	machine_ui.open(kz)
	_open_drawer("extract")
	res["drawer_closes_panel"] = not machine_ui.is_open()
	_close_drawer()
	for i in range(20):
		await get_tree().process_frame
	# a real tap on its heading folds the goal card (once), another unfolds it
	# (a tap on an item's row marks where it comes from instead)
	var gc := goal_card.global_position + Vector2(goal_card.size.x * 0.5, 14.0)
	await _touch_ev(0, gc, true)
	await _touch_ev(0, gc, false)
	res["tap_folds_card"] = goal_collapsed
	for i in range(3):
		await get_tree().process_frame
	gc = goal_card.global_position + goal_card.size * 0.5   # the folded pill is smaller
	await _touch_ev(0, gc, true)
	await _touch_ev(0, gc, false)
	res["tap_unfolds_card"] = not goal_collapsed
	# card costs show what's missing and update while the drawer is open
	_open_drawer("extract")
	await get_tree().process_frame
	var card: Control = drawer_row.get_child(0)
	var lbl: Label = null
	var need_w := 0
	for c in card.get_meta("costs"):
		if c[0] == "wood":
			lbl = c[2]
			need_w = int(c[1])
	inv["wood"] = 0
	_refresh_stores()
	var short_txt := lbl.text if lbl != null else ""
	inv["wood"] = 99
	_refresh_stores()
	res["card_costs_live"] = lbl != null and short_txt.begins_with("0/") and lbl.text == str(need_w)
	_close_drawer()
	# the gauge fills at the sea's real high water
	water = 0.48
	res["gauge_full_at_high_water"] = absf(tide01() - 1.0) < 0.001
	water = 0.43
	res["gauge_empty_at_low_water"] = tide01() < 0.001
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("UITEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## The sky runs by itself: long days, short nights, weather that always clears up.
func _sky_test() -> void:
	for i in range(5):
		await get_tree().process_frame
	var res := {}
	tod = 0.3
	weather_i = 0
	var day_s := 0.0
	var night_s := 0.0
	var seen := {}
	var cleared_after_rain := false
	var was_wet := false
	for i in range(int(3.0 * (DAY_SECONDS + NIGHT_SECONDS))):   # three whole days, a second at a time
		_advance_sky(1.0)
		if tod > 0.22 and tod < 0.8:
			day_s += 1.0
		else:
			night_s += 1.0
		seen[WEATHERS[weather_i]] = true
		if WEATHERS[weather_i] != "Clear":
			was_wet = true
		elif was_wet:
			cleared_after_rain = true
	res["long_days_short_nights"] = day_s > night_s * 3.0
	res["full_day_about_right"] = absf((day_s + night_s) / 3.0 - (DAY_SECONDS + NIGHT_SECONDS)) < 20.0
	res["weather_changes"] = seen.size() >= 2 and seen.has("Clear")
	res["always_clears_up"] = cleared_after_rain
	res["tests_pinned"] = not auto_sky
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("SKYTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## Update check: reading releases, comparing builds, and what the Menu shows.
## (No real network here: the replies are made up.)
func _update_test() -> void:
	for i in range(5):
		await get_tree().process_frame
	var U = preload("res://src/v4/updater.gd")
	var rel := {"name": "Tidewater test build #57 (a1b2c3d)", "tag_name": "latest-apk",
		"body": "Automatic build from `x` @ a1b2c3d. build=57 version=0.13.0"}
	var res := {}
	var p1: Dictionary = U.parse(JSON.stringify(rel))
	res["parses_build"] = p1["ok"] and p1["build"] == 57 and p1["version"] == "0.13.0" and p1["sha"] == "a1b2c3d"
	res["newer"] = U.compare(56, p1) == "newer"
	res["same"] = U.compare(57, p1) == "same"
	res["older"] = U.compare(60, p1) == "older"
	res["not_found_fails"] = not U.parse("{\"message\": \"Not Found\"}")["ok"]
	res["garbage_fails"] = not U.parse("<html>oops")["ok"]
	res["no_number_fails"] = not U.parse(JSON.stringify({"name": "Tidewater test build (abc1234)", "body": "hi"}))["ok"]
	var old_style: Dictionary = U.parse(JSON.stringify({"name": "Tidewater test build #12 (abc1234)", "body": "no build line"}))
	res["title_number_works"] = old_style["ok"] and old_style["build"] == 12
	# the Menu: an update shows a Download button and a dot on the Menu icon
	res["dev_never_checks"] = updater.is_dev()
	updater.handle(JSON.stringify(rel))
	res["menu_offers_download"] = get_btn.visible and update_info.text.contains("#57") and _update_dot
	updater.handle("{\"message\": \"API rate limit exceeded\"}")
	res["menu_says_why"] = not get_btn.visible and update_info.text.contains("rate limit") and not _update_dot
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("UPDATETEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## The machine panel by touch: open on tap, take outputs, fill inputs, Take all
## mid-craft, rates; and the ticks you feel while dragging a conveyor.
func _panel_test() -> void:
	for i in range(5):
		await get_tree().process_frame
	var res := {}
	var spot := _free_pair()
	var dr := _build_placed("miner", spot, 0.0, gy(spot.x, spot.y), false, {"product": "ironsand"})
	var kp := spot + Vector2(3.5, 0.5)
	var kl := _build_placed("smelter", kp, 0.0, gy(kp.x, kp.y), false)
	# a real tap on the kiln opens its panel (no bubble)
	target = Vector3(kp.x, pad_y, kp.y + 1.5)
	dist = 16.0
	for it0 in ["ironsand", "copper_ore", "clay"]:
		inv[it0] = 0
	await _tap_world(Vector3(kp.x, kl["y"] + 0.2, kp.y))
	res["tap_opens_panel"] = machine_ui.is_open() and machine_ui.entry == kl and sel == null and not bubble.visible
	# a machine low on the screen, where the panel opens over it: tapping it
	# still leaves the view where it was (no gliding to the machine)
	var panel_top: float = machine_ui.panel.get_global_rect().position.y
	machine_ui.close()
	var cb: Basis = cam.global_transform.basis
	var fwd := Vector3(-cb.z.x, 0, -cb.z.z).normalized()
	var k3 := Vector3(kp.x, kl["y"] + 0.2, kp.y)
	var sp_low := Vector2.ZERO
	for step in range(1, 12):
		target = Vector3(kp.x, pad_y, kp.y) + fwd * (1.0 * step)
		cur_target = target
		for i in range(6):
			await get_tree().process_frame
		sp_low = cam.unproject_position(k3)
		if sp_low.y > panel_top + 30.0:
			break
	var tg0 := target
	await _touch_ev(0, sp_low, true)
	await _touch_ev(0, sp_low, false)
	for i in range(30):
		await get_tree().process_frame
	res["camera_stays_put"] = machine_ui.entry == kl and sp_low.y > panel_top and target.distance_to(tg0) < 0.001
	if not res["camera_stays_put"]:
		print("camera: tap y=", sp_low.y, " panel top=", panel_top, " moved=", target.distance_to(tg0), " open=", machine_ui.entry == kl)
	# a new kiln shows the iron recipe only: no copper, no clay
	var ks: Array = machine_ui.slots.keys()
	ks.sort()
	res["only_its_recipe"] = ks == ["in:ironsand", "out:iron_ingot"]
	if not res["only_its_recipe"]:
		print("slots: ", ks)
	# take finished items by touching their slot
	var m: Dictionary = factory.state(kl)
	m["out"] = ["iron_ingot", "iron_ingot", "iron_ingot"]
	machine_ui.refresh(false)
	var ing0 := int(inv.get("iron_ingot", 0))
	await _press(machine_ui.slots["out:iron_ingot"][0])
	# (its output belt may carry some off first under load: the tap takes whatever is waiting)
	res["slot_takes_to_stores"] = int(inv.get("iron_ingot", 0)) > ing0 and int(inv.get("iron_ingot", 0)) <= ing0 + 3 and m["out"].is_empty()
	# fill an input from the stores, up to what it holds
	inv["ironsand"] = 20
	machine_ui.refresh(false)
	var plus_before: bool = machine_ui.slots["in:ironsand"][4].visible
	await _press(machine_ui.slots["in:ironsand"][0])
	res["slot_fills_from_stores"] = int(m["in"].get("ironsand", 0)) == FX.IN_MAX and int(inv["ironsand"]) == 20 - FX.IN_MAX
	machine_ui.refresh(false)
	res["plus_when_you_can_add"] = plus_before and not machine_ui.slots["in:ironsand"][4].visible
	# it shows its rates
	res["rates_shown"] = machine_ui.slots["out:iron_ingot"][2].text == "30/min" and machine_ui.slots["in:ironsand"][2].text == "30/min"
	# Take all mid-craft: what's waiting comes back, the running craft just finishes
	for i in range(5):
		factory.step(0.1)
	var made0: int = m["made"]
	var sand0 := int(inv.get("ironsand", 0))
	var waiting := int(m["in"].get("ironsand", 0))
	await _press(machine_ui.take_all_btn)
	res["take_all_returns_waiting"] = int(inv.get("ironsand", 0)) == sand0 + waiting and int(m["in"].get("ironsand", 0)) == 0
	for i in range(100):
		factory.step(0.1)
	res["take_all_no_free_items"] = int(m["made"]) - made0 <= 1
	# touches on the panel stay on the panel: nothing behind it gets selected
	res["panel_stays_open"] = machine_ui.is_open() and machine_ui.entry == kl and sel == null
	machine_ui.refresh(false)
	res["progress_and_status"] = machine_ui.status.text != "" and machine_ui.time_lbl.text == "2.0 s"
	# a mixed feed (ironsand and copper ore): both show, and the tiles stay put while it works through them
	m["in"] = {"ironsand": 3, "copper_ore": 3}
	m["out"] = []
	machine_ui.refresh(false)
	var rb0: int = machine_ui.rebuilds
	var both: bool = machine_ui.slots.has("in:ironsand") and machine_ui.slots.has("in:copper_ore")
	for i in range(120):
		factory.step(0.1)
		m["out"] = []   # as if a conveyor carried them off
		machine_ui.refresh(false)
	both = both and machine_ui.slots.has("in:ironsand") and machine_ui.slots.has("in:copper_ore")
	res["mixed_feed_steady"] = both and machine_ui.rebuilds - rb0 <= 1
	if not res["mixed_feed_steady"]:
		print("mixed: rebuilds=", machine_ui.rebuilds - rb0, " slots=", machine_ui.slots.keys())
	# idle and empty a while later: it shows what it made last (copper), nothing else
	for i in range(200):
		factory.step(0.1)
	machine_ui.refresh(false)
	var ks2: Array = machine_ui.slots.keys()
	ks2.sort()
	res["idle_shows_last_recipe"] = ks2 == ["in:copper_ore", "out:copper_ingot"] and machine_ui.status.text == "Waiting"
	res["short_hint"] = machine_ui.hint.visible and machine_ui.hint.text.begins_with("Needs copper ore")
	if not res["idle_shows_last_recipe"] or not res["short_hint"]:
		print("idle: ", ks2, " ", machine_ui.status.text, " / ", machine_ui.hint.text)
	# tapping open ground closes it
	await _tap_world(Vector3(kp.x - 6.0, pad_y, kp.y + 5.0))
	res["tap_away_closes"] = not machine_ui.is_open()
	# drag ticks: a drag from the drill's output to the kiln's input ticks, with a firm
	# one as it clicks onto the port; a finger held still doesn't
	target = Vector3((spot.x + kp.x) * 0.5, pad_y, kp.y)
	dist = 18.0
	for i in range(40):
		await get_tree().process_frame
	_start_belt()
	var s_out := cam.unproject_position(Vector3(ports_of(dr)[0]["pos"].x, dr["y"], ports_of(dr)[0]["pos"].y))
	var s_in := cam.unproject_position(Vector3(ports_of(kl)[0]["pos"].x, kl["y"], ports_of(kl)[0]["pos"].y))
	var t0 := ticks
	var st0 := strong_ticks
	await _touch_ev(0, s_out, true)
	await _drag_ev([[0, s_out, s_in]])
	await _touch_ev(0, s_in, false)
	res["drag_ticks"] = ticks - t0 >= 2 and strong_ticks - st0 >= 1
	print("PANEL drag ticks=", ticks - t0, " strong=", strong_ticks - st0)
	belt_tool._discard()
	var t1 := ticks
	await _touch_ev(0, s_out, true)
	for i in range(20):
		await get_tree().process_frame
	await _touch_ev(0, s_out, false)
	res["still_finger_no_ticks"] = ticks == t1
	belt_tool.end()
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("PANELTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


func _key(k: int, down: bool = true, ctrl: bool = false) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = k
	e.keycode = k
	e.pressed = down
	e.ctrl_pressed = ctrl
	Input.parse_input_event(e)
	await get_tree().process_frame
	await get_tree().process_frame


## D1 (run at 1600x900 with --desktop): a wide layout with capped bars and a
## side card, the phone-only settings hidden, a UI scale floor, and the keys
## and mouse buttons (Esc, right-click, middle-drag, WASD, 1-5, R, Enter, Ctrl+Z).
func _desktop_test() -> void:
	for i in range(12):
		await get_tree().process_frame
	var res := {}
	var vs := get_viewport().get_visible_rect().size
	res["desktop_wide"] = desktop and is_wide()
	res["phone_settings_hidden"] = not haptics_btn.visible and not corner_info.visible and not corner_slider.get_parent().visible
	res["scale_floor"] = get_tree().root.content_scale_factor >= 1.0
	var dr := dock.get_global_rect()
	res["dock_capped"] = dr.size.x <= WIDE_BAR + 60.0 and absf(dr.get_center().x - vs.x * 0.5) < 2.0
	await _snap("desktop_dock")
	# the machine panel is a card at the right
	var kl = _first("smelter")
	machine_ui.open(kl)
	for i in range(4):
		await get_tree().process_frame
	var pr: Rect2 = machine_ui.panel.get_global_rect()
	res["panel_card_right"] = pr.size.x <= WIDE_CARD + 1.0 and pr.end.x >= vs.x - EDGE - 1.0
	await _snap("desktop_panel")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE, false)
	res["esc_closes_panel"] = not machine_ui.is_open()
	# 2 opens the Process drawer; Esc closes it
	await _key(KEY_2)
	await _key(KEY_2, false)
	res["key_opens_drawer"] = drawer_open == "process"
	await _snap("desktop_drawer")
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE, false)
	res["esc_closes_drawer"] = drawer_open == ""
	# a short right-click deselects
	_select("building", kl, Vector3(kl["pos"].x, kl["y"] + 1.0, kl["pos"].y))
	var c := vs * 0.5
	var rb := InputEventMouseButton.new()
	rb.button_index = MOUSE_BUTTON_RIGHT
	rb.position = c
	rb.pressed = true
	Input.parse_input_event(rb)
	await get_tree().process_frame
	var rb2 := rb.duplicate()
	rb2.pressed = false
	Input.parse_input_event(rb2)
	await get_tree().process_frame
	res["right_click_deselects"] = sel == null
	# middle-drag pans, even while placing
	_start_placing("smelter")
	var t0 := target
	var mm := InputEventMouseMotion.new()
	mm.position = c
	mm.relative = Vector2(60, 0)
	mm.button_mask = MOUSE_BUTTON_MASK_MIDDLE
	Input.parse_input_event(mm)
	await get_tree().process_frame
	res["middle_drag_pans"] = target.distance_to(t0) > 0.2 and placer.active
	# R turns the ghost; Enter builds it; Ctrl+Z takes it back
	var r0: float = placer.rot
	await _key(KEY_R)
	await _key(KEY_R, false)
	res["r_rotates"] = absf(placer.rot - r0) > 0.1
	placer.raw = placer.find_free_near(Vector2(target.x, target.z))
	placer._update()
	var n0 := placed.size()
	await _key(KEY_ENTER)
	await _key(KEY_ENTER, false)
	res["enter_builds"] = placed.size() == n0 + 1
	await _key(KEY_Z, true, true)
	await _key(KEY_Z, false, true)
	res["ctrl_z_undoes"] = placed.size() == n0
	await _key(KEY_ESCAPE)
	await _key(KEY_ESCAPE, false)
	res["esc_ends_placing"] = not placer.active
	# W pans the view while held
	var t1 := target
	await _key(KEY_W)
	for i in range(10):
		await get_tree().process_frame
	await _key(KEY_W, false)
	res["w_pans"] = target.distance_to(t1) > 0.3
	# the mouse over a building: an outline and a tooltip (events are in window pixels)
	target = Vector3(kl["pos"].x, pad_y, kl["pos"].y)
	cur_target = target
	for i in range(40):
		await get_tree().process_frame
	var xf := get_viewport().get_final_transform()
	var sp_k := cam.unproject_position(Vector3(kl["pos"].x, kl["y"] + 0.4, kl["pos"].y))
	var hv := InputEventMouseMotion.new()
	hv.position = xf * sp_k
	hv.button_mask = 0
	Input.parse_input_event(hv)
	await get_tree().process_frame
	res["hover_tip"] = hover_tip != null and hover_tip.visible and hover_tip.text.begins_with("Stone Kiln") and hover_ring.visible
	await _snap("desktop_hover")
	# placing: the ghost follows the mouse, and a click builds it
	_start_placing("lamp")
	var spot2: Vector2 = placer.find_free_near(Vector2(target.x, target.z) + Vector2(2.0, 1.0))
	var s2 := cam.unproject_position(Vector3(spot2.x, gy(spot2.x, spot2.y), spot2.y))
	var hv2 := InputEventMouseMotion.new()
	hv2.position = xf * s2
	hv2.button_mask = 0
	Input.parse_input_event(hv2)
	await get_tree().process_frame
	res["ghost_follows_mouse"] = placer.raw.distance_to(spot2) < 0.3
	var n1 := placed.size()
	await _touch_ev(0, s2, true)
	await _touch_ev(0, s2, false)
	res["click_builds"] = placed.size() == n1 + 1
	placer.cancel()
	# the wheel zooms toward the mouse: the point under it stays put
	var off := vs * Vector2(0.3, 0.6)
	var g0 := _screen_to_ground(off)
	var wh := InputEventMouseButton.new()
	wh.button_index = MOUSE_BUTTON_WHEEL_UP
	wh.position = xf * off
	wh.pressed = true
	Input.parse_input_event(wh)
	for i in range(60):
		await get_tree().process_frame
	var g1 := _screen_to_ground(off)
	res["zoom_to_cursor"] = Vector2(g0.x, g0.z).distance_to(Vector2(g1.x, g1.z)) < 0.6
	# UI size: Large scales the UI up
	var f0 := get_tree().root.content_scale_factor
	ui_size = 1.2
	_desktop_scale()
	res["ui_size_large"] = get_tree().root.content_scale_factor > f0 * 1.1
	ui_size = 1.0
	_desktop_scale()
	res["controls_listed"] = controls_box.visible and ui_size_row.visible
	# PC wording
	res["says_click"] = say("Tap it again to chop") == "Click it again to chop" and say("Lift your finger to check it") == "Let go to check it"
	# a narrow window goes back to the phone layout
	get_window().size = Vector2i(700, 900)
	for i in range(8):
		await get_tree().process_frame
	var dr2 := dock.get_global_rect()
	var vs2 := get_viewport().get_visible_rect().size
	res["narrow_full_width"] = not is_wide() and dr2.size.x > vs2.x - 4.0 * EDGE
	var ok := true
	for kk in res:
		ok = ok and res[kk]
	print("DESKTOPTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## v0.27 (real rules): machines need power; a Wood Burner makes it from wood,
## starts idle machines by itself, burns only while something works, stops
## them when it runs out and starts them again when refuelled; the Woodcutter
## needs none; ore can be dug by hand; at low tide a mill still runs a line at
## full speed; the start is affordable from the first stores.
func _power_rule_test() -> void:
	for i in range(8):
		await get_tree().process_frame
	var res := {}
	var hub = _first("hub")
	res["start_affordable"] = int(FX.COSTS["burner"]["wood"]) + int(FX.COSTS["smelter"]["wood"]) + 2 <= int(FX.START_STORES["wood"])
	res["shafts_from_start"] = factory.is_unlocked("shaft") and factory.is_unlocked("burner") and factory.cost_of_shaft(4.0).has("wood")
	res["drill_costs_ingots"] = FX.COSTS["miner"].has("iron_ingot")
	var o: Vector2 = (hub["pos"] as Vector2) + Vector2(2.0, 9.0)
	for e in placed.duplicate():
		if e["key"] in PL.NATURE and (e["pos"] as Vector2).distance_to(o) < 8.0:
			_clear_nature(e, false)
	# 1. a kiln with ironsand but no power doesn't run
	var kl := _build_placed("smelter", o + Vector2(3.0, 0.0), 0.0, gy(o.x + 3.0, o.y), false)
	var km: Dictionary = factory.state(kl)
	km["in"]["ironsand"] = 6
	for i in range(60):
		factory.step(0.1)
	res["unpowered_off"] = int(km["made"]) == 0 and factory.state_of(kl) == "off" and factory.status_of(kl).contains("power")
	# 2. a burner on its shaft, but empty: still no power
	var bu := _build_placed("burner", o, 0.0, gy(o.x, o.y), false)
	_build_shaft(bu, kl, false)
	factory.power_dirty = true
	for i in range(30):
		factory.step(0.1)
	res["empty_burner_no_power"] = int(km["made"]) == 0 and factory.state_of(bu) == "off"
	# 3. wood in: the kiln starts by itself (nothing was working to ask for power)
	var bm: Dictionary = factory.state(bu)
	bm["in"]["wood"] = 3
	for i in range(45):
		factory.step(0.1)
	res["fueled_starts_it"] = int(km["made"]) >= 1 and factory.state_of(bu) == "working"
	if _args.has("snaps"):
		target = Vector3(o.x + 1.5, pad_y, o.y)
		cur_target = target
		dist = 9.0
		for i in range(50):
			await get_tree().process_frame
		await _snap("burner_scene")
		machine_ui.open(bu)
		for i in range(10):
			await get_tree().process_frame
		await _snap("burner_panel")
		machine_ui.close()
	# 4. a backed-up kiln (full output) doesn't burn wood for nothing
	for i in range(200):
		factory.step(0.1)
	var full: bool = factory.state_of(kl) == "full"
	var w0 := int(bm["in"].get("wood", 0))
	var b0 := float(bm.get("burn", 0.0))
	for i in range(200):
		factory.step(0.1)
	res["no_waste_when_full"] = full and int(bm["in"].get("wood", 0)) == w0 and absf(float(bm.get("burn", 0.0)) - b0) < 0.01
	# 5. out of wood, the kiln stops; a log more and it carries on
	km["out"].clear()
	var safety := 0
	while factory.burner_fueled(bu) and safety < 3000:
		km["in"]["ironsand"] = 6
		km["out"].clear()
		factory.step(0.1)
		safety += 1
	for i in range(10):
		km["out"].clear()
		factory.step(0.1)
	var made_out := int(km["made"])
	for i in range(40):
		km["out"].clear()
		factory.step(0.1)
	res["stops_without_wood"] = int(km["made"]) == made_out and factory.state_of(kl) == "off"
	bm["in"]["wood"] = 1
	for i in range(40):
		km["out"].clear()
		factory.step(0.1)
	res["refuel_restarts"] = int(km["made"]) > made_out
	# 7. digging by hand: tap a free ironsand node twice; each more tap digs again
	var nd = _nearest_free_node(o)
	for n2 in nodes:
		if n2["type"] == "ironsand" and not _node_drilled(n2) and (nd == null or o.distance_to(n2["pos"]) < o.distance_to(nd["pos"])):
			nd = n2
	var sand0 := int(inv.get("ironsand", 0))
	var p3 := Vector3(nd["pos"].x, gy(nd["pos"].x, nd["pos"].y) + 0.1, nd["pos"].y)
	await _tap_world(p3)
	var sp := cam.unproject_position(p3)
	for k in range(3):
		await get_tree().create_timer(0.3).timeout
		await _touch_ev(0, sp, true)
		await _touch_ev(0, sp, false)
	var per := 3 if nd["rich"] else 2
	res["dig_by_hand"] = int(inv.get("ironsand", 0)) == sand0 + per * 3 and sel != null and sel["obj"] == nd
	if not res["dig_by_hand"]:
		print("dig: got ", int(inv.get("ironsand", 0)) - sand0, " per ", per, " sel ", sel["kind"] if sel != null else "none", " on_building ", _placed_at(sp) != null)
	# 6. the Woodcutter's Hut needs no power
	var wc := _build_placed("woodcutter", o + Vector2(4.0, 5.0), 0.0, gy(o.x + 4.0, o.y + 5.0), false)
	res["woodcutter_free"] = not factory.needs_power(wc) and factory.mult_of(wc) == 1.0
	res["three_taps_buy_a_drill"] = per * 2 >= int(FX.COSTS["miner"]["iron_ingot"])
	# 8. at low tide a Tide Mill still runs a drill and a kiln at full speed
	tide_pin = IL.LOW_WATER
	water = IL.LOW_WATER
	var spot = _shore_spot(o)
	var full_low := false
	if spot != null:
		var mill := _build_placed("tidemill", spot[0], spot[1], gy(spot[0].x, spot[0].y), false)
		var k2 := _build_placed("smelter", (spot[0] as Vector2) + PL._rot2(Vector2(-4.0, 0.0), spot[1]), spot[1], gy(spot[0].x, spot[0].y), false)
		var d2 := _build_placed("miner", (spot[0] as Vector2) + PL._rot2(Vector2(-4.0, 3.0), spot[1]), spot[1], gy(spot[0].x, spot[0].y), false, {"product": "ironsand"})
		_build_shaft(mill, k2, false)
		_build_shaft(mill, d2, false)
		factory.power_dirty = true
		factory.state(k2)["in"]["ironsand"] = 6
		for i in range(30):
			factory.step(0.1)
		var net = factory._net_of.get(k2["id"])
		full_low = net != null and float(net["s"]) >= 0.99 and factory.mill_output() >= 3.0
	res["low_tide_full_speed"] = full_low
	# 9. the Landfall card says what to do next
	goal_i = 0
	var hint := _goal_hint(GOALS[0])
	res["hint_next_step"] = hint != "" and hint != GOALS[0]["hint"]
	var ok := true
	for kk in res:
		ok = ok and res[kk]
	print("POWERRULETEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## v0.23: after Beacon, boats order things and pay shells; the same order shows
## for the same number; another can be asked for; shells buy the new decor.
func _order_test() -> void:
	for i in range(8):
		await get_tree().process_frame
	var res := {}
	goal_i = 5
	for it in GOALS[5]["ship"]:
		inv[it] = int(GOALS[5]["ship"][it])
	factory.unlocked["recipe:wire"] = true
	factory.unlocked["recipe:bricks"] = true
	for k in ["assembler", "foundry", "tidemill"]:
		factory.unlocked[k] = true
	_ship()
	res["beacon_unlocks_decor"] = factory.is_unlocked("fountain") and factory.is_unlocked("bench")
	var o := current_order()
	res["order_has_items"] = goal_i == GOALS.size() and (o["ship"] as Dictionary).size() >= 2 and int(o["reward"]) > 0
	res["same_order_again"] = current_order() == o
	_refresh_goal()
	await get_tree().process_frame
	var shown := false
	for l in goal_box.find_children("*", "Label", true, false):
		if (l as Label).text == "BOAT ORDER":
			shown = true
	res["card_shows_order"] = shown
	await _snap("order_card")
	# fill it and ship: shells come in, the next order is a new one
	for it in o["ship"]:
		inv[it] = int(o["ship"][it]) + 1
	var sh0 := int(inv.get("shells", 0))
	_ship()
	res["order_pays"] = int(inv.get("shells", 0)) == sh0 + int(o["reward"]) and order_i == 1
	for it in o["ship"]:
		res["order_takes_" + it] = int(inv.get(it, 0)) == 1
	var o2 := current_order()
	res["next_order_differs"] = o2 != o
	# ask for another (a real tap on the card's button): a different order, nothing lost
	var inv_sig := _stores_sig()
	_refresh_goal()
	await get_tree().process_frame
	await get_tree().process_frame
	var ask: Button = null
	for b in goal_box.find_children("*", "Button", true, false):
		if (b as Button).text == "Ask for another":
			ask = b
	var asked := ask != null
	if asked:
		# a press acts at once (the card is redrawn as things arrive, so it doesn't wait for release)
		var ac := ask.get_global_rect().get_center()
		await _touch_ev(0, ac, true)
		await _touch_ev(0, ac, false)
	res["skip_changes_order"] = asked and current_order() != o2 and _stores_sig() == inv_sig and order_i == 1
	res["skip_saved"] = _order_skip == 1
	# shells buy decor
	inv["shells"] = 30
	_start_placing("fountain")
	res["fountain_costs_shells"] = placer.cost.has("shells") or placer.block_why != ""
	var hub = _first("hub")
	placer.raw = placer.find_free_near((hub["pos"] as Vector2) + Vector2(4.0, 6.0))
	placer._update()
	placer.confirm()
	placer.cancel()
	res["bought_fountain"] = int(inv["shells"]) == 30 - int(FX.COSTS["fountain"]["shells"]) and _first("fountain") != null
	target = Vector3(hub["pos"].x + 4.0, pad_y, hub["pos"].y + 6.0)
	cur_target = target
	dist = 12.0
	for k2 in ["bench", "planter", "bunting"]:
		var pp: Vector2 = placer.find_free_near((hub["pos"] as Vector2) + Vector2(4.0, 6.0))
		_build_placed(k2, pp, 0.0, gy(pp.x, pp.y), false)
	for i in range(40):
		await get_tree().process_frame
	await _snap("order_decor")
	var ok := true
	for kk in res:
		ok = ok and res[kk]
	print("ORDERTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## v0.22: every sound loads; chopping, building, belts, taking, removing and
## shipping each make their sound; the sea loops; the workshop hum rises with
## working machines on screen; the Effects/Ambience sliders mute their buses.
func _sound_test() -> void:
	for i in range(8):
		await get_tree().process_frame
	var res := {}
	res["all_load"] = sound.streams.size() == sound.NAMES.size()
	res["sea_loops"] = sound.sea.playing and (sound.streams["sea"] as AudioStreamWAV).loop_mode == AudioStreamWAV.LOOP_FORWARD
	var hub = _first("hub")
	var p0: Dictionary = sound.played.duplicate()
	var near_tree = null
	var near_rock = null
	for e in placed:
		if e["key"] == "tree" and near_tree == null:
			near_tree = e
		if e["key"] == "rock" and near_rock == null:
			near_rock = e
	_chop(near_tree)
	_chop(near_rock)
	res["chop_sounds"] = int(sound.played.get("chop", 0)) > int(p0.get("chop", 0)) and int(sound.played.get("rock", 0)) > int(p0.get("rock", 0))
	for it in ["wood", "stone", "iron_ingot"]:
		inv[it] = 200
	target = Vector3(hub["pos"].x + 3.0, pad_y, hub["pos"].y + 9.0)
	cur_target = target
	dist = 16.0
	for e in placed.duplicate():
		if e["key"] in PL.NATURE and Vector2(target.x, target.z).distance_to(e["pos"]) < 8.0:
			_clear_nature(e, false)
	for i in range(20):
		await get_tree().process_frame
	_start_placing("smelter")
	placer.raw = placer.find_free_near(Vector2(target.x, target.z))
	placer._update()
	placer.confirm()
	placer.cancel()
	res["place_sound"] = int(sound.played.get("place", 0)) > int(p0.get("place", 0))
	_start_belt()
	var fp := _off_belts(Vector2(target.x, target.z) + Vector2(0, -3))
	belt_tool.draw_between(fp, fp + Vector2(3, 0))
	if belt_tool.state == 2:
		print("belt blocked: ", belt_tool.why)
	belt_tool.build()
	belt_tool.end()
	res["belt_sound"] = int(sound.played.get("belt", 0)) > int(p0.get("belt", 0))
	var kl: Dictionary = placed[placed.size() - 1]
	factory.state(kl)["out"] = ["iron_ingot"]
	machine_ui.open(kl)
	await get_tree().process_frame
	await _press(machine_ui.slots["out:iron_ingot"][0])
	res["take_sound"] = int(sound.played.get("take", 0)) > int(p0.get("take", 0))
	await _press(machine_ui.remove_btn)
	res["remove_sound"] = int(sound.played.get("remove", 0)) > int(p0.get("remove", 0))
	res["click_on_tap"] = int(sound.played.get("click", 0)) > int(p0.get("click", 0))
	goal_i = 0
	inv["iron_ingot"] = 30
	_ship()
	res["ship_horn"] = int(sound.played.get("horn", 0)) > int(p0.get("horn", 0))
	# the hum rises with working machines on screen
	factory.free_build = true
	var o: Vector2 = Vector2(target.x, target.z)
	var ks := []
	for i in range(4):
		var k := _build_placed("smelter", o + Vector2(-3.0 + 2.5 * i, 2.5), 0.0, gy(o.x, o.y), false)
		ks.append(k)
	var quiet: float = sound.hum.volume_db
	for i in range(150):
		for k in ks:
			factory.state(k)["in"]["ironsand"] = 6   # keep them busy
			factory.state(k)["out"].clear()
		await get_tree().process_frame
	res["hum_rises"] = sound.hum.volume_db > quiet + 20.0 and sound.hum.volume_db > -30.0
	if not res["hum_rises"]:
		var wk := 0
		for e in placed:
			if e.has("m") and e["m"]["working"]:
				wk += 1
		print("hum ", sound.hum.volume_db, " quiet ", quiet, " working ", wk, " loaded ", loaded)
	# the sliders: off mutes the bus, on unmutes
	_toggle_menu()
	await get_tree().process_frame
	sfx_slider.value = 0.0
	var fx_bus := AudioServer.get_bus_index("Effects")
	res["effects_mute"] = AudioServer.is_bus_mute(fx_bus)
	sfx_slider.value = 0.8
	res["effects_back"] = not AudioServer.is_bus_mute(fx_bus) and absf(AudioServer.get_bus_volume_db(fx_bus) - linear_to_db(0.8)) < 0.01
	amb_slider.value = 0.0
	res["ambience_mute"] = AudioServer.is_bus_mute(AudioServer.get_bus_index("Ambience"))
	amb_slider.value = 0.6
	_toggle_menu()
	var ok := true
	for kk in res:
		ok = ok and res[kk]
	print("SOUNDTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## v0.21: Lantern unlocks the Assembler and Foundry; the Assembler takes two
## inputs (one belt each side) and makes frames; the Foundry only runs on power;
## machines can be set to one recipe from their panel; two more shipments.
func _foundry_test() -> void:
	for i in range(8):
		await get_tree().process_frame
	var res := {}
	var hub = _first("hub")
	# Lantern unlocks them
	goal_i = 3
	for it in GOALS[3]["ship"]:
		inv[it] = int(GOALS[3]["ship"][it])
	_ship()
	res["lantern_unlocks"] = factory.is_unlocked("assembler") and factory.is_unlocked("foundry") and goal_name() == "Breakwater"
	res["two_more_shipments"] = GOALS.size() == 6 and GOALS[4]["name"] == "Breakwater" and GOALS[5]["name"] == "Beacon"
	factory.free_build = true
	var o: Vector2 = (hub["pos"] as Vector2) + Vector2(3.0, 8.0)
	for e in placed.duplicate():
		if e["key"] in PL.NATURE and (e["pos"] as Vector2).distance_to(o + Vector2(3, 0)) < 10.0:
			_clear_nature(e, false)
	# the Assembler: two belts in, one into each side, and frames come out
	var asm := _build_placed("assembler", o + Vector2(5.0, 0.0), 0.0, gy(o.x + 5.0, o.y), false)
	var ins := 0
	for pd in ports_of(asm):
		ins += 1 if pd["kind"] == "in" else 0
	res["assembler_two_inputs"] = ins == 2
	var dp := _build_placed("miner", o + Vector2(0.0, -2.0), 0.0, gy(o.x, o.y - 2.0), false, {"product": "iron_plate"})
	var dr := _build_placed("miner", o + Vector2(0.0, 2.0), 0.0, gy(o.x, o.y + 2.0), false, {"product": "iron_rod"})
	_link_belt(dp, 0, asm, 0)
	_link_belt(dr, 0, asm, 1)
	var ma: Dictionary = factory.state(asm)
	for i in range(900):
		factory.step(0.1)
		ma["out"].clear()
	res["frames_made"] = int(ma["made"]) >= 3
	print("FOUNDRY frames made ", ma["made"])
	# the Foundry: no power, no steel
	var fo := _build_placed("foundry", o + Vector2(5.0, 5.0), 0.0, gy(o.x + 5.0, o.y + 5.0), false)
	var mf: Dictionary = factory.state(fo)
	mf["in"] = {"iron_ingot": 6, "stone": 3}
	factory.free_build = false
	for i in range(100):
		factory.step(0.1)
	res["foundry_needs_power"] = int(mf["made"]) == 0 and factory.state_of(fo) == "off" and factory.status_of(fo).contains("power")
	factory.free_build = true
	# a Tide Mill and a shaft: now it makes steel
	var spot = _shore_spot(fo["pos"])
	if spot != null:
		var mill := _build_placed("tidemill", spot[0], spot[1], gy(spot[0].x, spot[0].y), false)
		_build_shaft(mill, fo, false)
		factory.power_dirty = true
	for i in range(200):
		factory.step(0.1)
		mf["out"].clear()
	res["powered_makes_steel"] = spot != null and int(mf["made"]) >= 2
	print("FOUNDRY steel made ", mf["made"], " power ", factory.power_text(fo))
	# a kiln set to bricks takes clay and turns ironsand away; Auto takes both
	var kl := _build_placed("smelter", o + Vector2(10.0, 0.0), 0.0, gy(o.x + 10.0, o.y), false)
	factory.set_pick(kl, "brick")
	res["pick_limits"] = factory.accepts(kl, "clay") and not factory.accepts(kl, "ironsand")
	factory.set_pick(kl, "")
	res["auto_takes_all"] = factory.accepts(kl, "clay") and factory.accepts(kl, "ironsand")
	# the panel offers the picks, and a tap sets one
	machine_ui.open(kl)
	await get_tree().process_frame
	res["panel_picks"] = machine_ui.pick_row.visible and machine_ui.pick_btns.has("") and machine_ui.pick_btns.has("iron_ingot") and machine_ui.pick_btns.has("brick")
	if machine_ui.pick_btns.has("copper_ingot"):
		await _press(machine_ui.pick_btns["copper_ingot"])
	res["chip_sets_pick"] = str(factory.state(kl)["pick"]) == "copper_ingot" and machine_ui.slots.has("in:copper_ore") and not machine_ui.slots.has("in:ironsand")
	await _snap("foundry_panel")
	machine_ui.close()
	# the Press keeps its own switch, no picks
	var pr := _build_placed("constructor", o + Vector2(10.0, 4.0), 0.0, gy(o.x + 10.0, o.y + 4.0), false)
	machine_ui.open(pr)
	await get_tree().process_frame
	res["press_keeps_switch"] = machine_ui.set_row.visible and not machine_ui.pick_row.visible
	machine_ui.close()
	target = Vector3(o.x + 5.0, pad_y, o.y + 2.5)
	cur_target = target
	dist = 15.0
	for i in range(60):
		await get_tree().process_frame
	await _snap("foundry_scene")
	# shipping the last one: all shipped
	goal_i = 5
	for it in GOALS[5]["ship"]:
		inv[it] = int(GOALS[5]["ship"][it])
	_ship()
	res["beacon_last"] = goal_i == GOALS.size()
	var ok := true
	for kk in res:
		ok = ok and res[kk]
	print("FOUNDRYTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## v0.20: zoom out further, pins on free nodes when zoomed out, a goal item's
## row marks its nodes, dots over stuck machines, production in the Stores.
func _overview_test() -> void:
	for i in range(8):
		await get_tree().process_frame
	var res := {}
	var hub = _first("hub")
	# zoomed in: no pins
	dist = 16.0
	for i in range(40):
		await get_tree().process_frame
	res["no_pins_close"] = pins_drawn == 0
	# zoom right out: further than before, and the free nodes get pins
	dist = 200.0
	for i in range(80):
		await get_tree().process_frame
	res["zooms_further"] = cur_dist > 80.0 and dist <= MAX_DIST
	res["pins_far"] = pins_drawn >= 3
	await _snap("overview_far")
	# back in; tap the Iron ingot row on the goal card: ironsand nodes are marked, the card stays open
	dist = 16.0
	for i in range(60):
		await get_tree().process_frame
	var row: Control = null
	for r in _goal_rows:
		if r[1] == "iron_ingot":
			row = r[0]
	var folded0 := goal_collapsed
	if row != null:
		var c := row.get_global_rect().get_center()
		await _touch_ev(0, c, true)
		await _touch_ev(0, c, false)
	res["row_marks_nodes"] = row != null and _pin_type == "ironsand" and goal_collapsed == folded0 and toast.text.contains("marked")
	# tapping the card elsewhere still folds it
	var hc: Vector2 = goal_card.get_global_rect().position + Vector2(goal_card.size.x * 0.5, 12.0)
	await _touch_ev(0, hc, true)
	await _touch_ev(0, hc, false)
	res["card_still_folds"] = goal_collapsed != folded0
	goal_collapsed = folded0
	_refresh_goal()
	# wood has no node: it says where it comes from instead
	show_item_source("wood")
	res["wood_explained"] = toast.text.contains("trees")
	# a kiln with nothing coming in gets a waiting dot
	factory.free_build = true
	var kp: Vector2 = (hub["pos"] as Vector2) + Vector2(5.0, 6.0)
	var kl := _build_placed("smelter", kp, 0.0, gy(kp.x, kp.y), false)
	target = Vector3(kp.x, pad_y, kp.y)
	cur_target = target
	_pin_type = ""
	for i in range(40):
		await get_tree().process_frame
	res["stuck_dot"] = factory.state_of(kl) == "waiting" and dots_drawn >= 1
	await _snap("overview_dot")
	# production: a drill into the lighthouse makes and ships about 24 a minute
	var dp: Vector2 = (hub["pos"] as Vector2) + Vector2(-1.5, 6.0)
	var dr := _build_placed("miner", dp, 0.0, gy(dp.x, dp.y), false, {"product": "ironsand"})
	var hin := -1
	for i in range(ports_of(hub).size()):
		if not port_taken(hub, i):
			hin = i
	_link_belt(dr, 0, hub, hin)
	_prod_hist.clear()
	for k in range(30):
		for i in range(50):
			factory.step(0.1)
		sample_production()
	var rates := production_rates()
	res["rates_made"] = rates.has("ironsand") and absf(float(rates["ironsand"][0]) - 24.0) < 3.0
	res["rates_shipped"] = rates.has("ironsand") and absf(float(rates["ironsand"][1]) - 24.0) < 3.0
	_toggle_stores()
	await get_tree().process_frame
	var shown := false
	for l in stores_prod.find_children("*", "Label", true, false):
		if (l as Label).text.contains("made") and (l as Label).text.contains("shipped"):
			shown = true
	res["stores_show_rates"] = shown
	await _snap("overview_stores")
	_toggle_stores()
	var ok := true
	for kk in res:
		ok = ok and res[kk]
	print("OVERVIEWTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


func _stores_sig() -> String:
	var ks := inv.keys()
	ks.sort()
	var parts := []
	for k in ks:
		if int(inv[k]) != 0:
			parts.append("%s=%d" % [k, int(inv[k])])
	return ",".join(parts)


## v0.19: undo brings back exactly what was there (paying again), and takes away
## exactly what was built (refunding it); re-routing a belt keeps it the same
## belt, and X puts the old route back untouched.
func _undo_test() -> void:
	for i in range(8):
		await get_tree().process_frame
	var res := {}
	for it in ["wood", "stone", "iron_ingot", "plank", "iron_plate", "brick"]:
		inv[it] = 200
	var hub = _first("hub")
	var o: Vector2 = (hub["pos"] as Vector2) + Vector2(3.0, 9.0)
	for e in placed.duplicate():
		if e["key"] in PL.NATURE and (e["pos"] as Vector2).distance_to(o + Vector2(3, 0)) < 9.0:
			_clear_nature(e, false)
	target = Vector3(o.x + 3.0, pad_y, o.y)
	cur_target = target
	dist = 16.0
	for i in range(30):
		await get_tree().process_frame
	res["no_undo_yet"] = undo_stack.is_empty() and not undo_btn.visible
	# 1. build, then undo: gone, and refunded
	var sig0 := _stores_sig()
	var n0 := placed.size()
	_start_placing("smelter")
	placer.raw = placer.find_free_near(o + Vector2(4.0, 0.0))
	placer._update()
	await _press(placer.place_btn)
	placer.cancel()
	var k: Dictionary = placed[placed.size() - 1]
	res["built_and_paid"] = placed.size() == n0 + 1 and _stores_sig() != sig0 and undo_btn.visible
	for i in range(20):
		await get_tree().process_frame
	await _snap("undo_button")
	if not res["built_and_paid"]:
		print("build: placed ", placed.size() - n0, " sig_changed ", _stores_sig() != sig0, " btn ", undo_btn.visible, " stack ", undo_stack.size())
	await _press(undo_btn)
	res["undo_build"] = placed.size() == n0 and not placed.has(k) and _stores_sig() == sig0
	# 2. move, then undo: back where it was
	var kl := _build_placed("smelter", o + Vector2(4.0, 0.0), 0.0, gy(o.x + 4.0, o.y), false)
	kl["paid"] = factory.cost_of("smelter")
	factory.pay(kl["paid"])
	var p_old: Vector2 = kl["pos"]
	placer.begin("smelter", kl)
	placer.raw = placer.find_free_near(p_old + Vector2(0.0, 3.0))
	placer._update()
	placer.confirm()
	var moved: bool = (kl["pos"] as Vector2).distance_to(p_old) > 1.0
	if not moved:
		print("move blocked: ", placer.block_why, " valid ", placer.valid)
	undo()
	res["undo_move"] = moved and (kl["pos"] as Vector2).distance_to(p_old) < 0.001
	# 3. a drill belted into the kiln; remove the kiln from its bubble, then undo
	var dr := _build_placed("miner", o, 0.0, gy(o.x, o.y), false, {"product": "ironsand"})
	_link_belt(dr, 0, kl, 0)
	var bl: Dictionary = belts[belts.size() - 1]
	bl["paid"] = {"wood": 3}
	var sig1 := _stores_sig()
	_select("building", kl, Vector3(kl["pos"].x, kl["y"] + 1.0, kl["pos"].y))
	await get_tree().process_frame
	await _press(remove_btn)
	var gone: bool = not placed.has(kl) and bl["lb"] == null
	undo()
	var back = _entry_by_id(kl["id"])
	res["undo_remove"] = gone and back != null and bl["lb"] != null and bl["lb"]["id"] == kl["id"] and _stores_sig() == sig1
	# 4. draw a belt, then undo
	var b_n := belts.size()
	var sig2 := _stores_sig()
	_start_belt()
	var fp := _off_belts(o + Vector2(0.0, -3.0))
	belt_tool.draw_between(fp, fp + Vector2(3.0, 0.0))
	belt_tool.build()
	belt_tool.end()
	var drew: bool = belts.size() == b_n + 1
	undo()
	res["undo_belt"] = drew and belts.size() == b_n and _stores_sig() == sig2
	# 5. branch off the drill's belt, then undo: no splitter, one belt again, stores as before
	var spot := belt_spot(Vector2(_belt_point(bl, float(bl["len"]) * 0.5).x, _belt_point(bl, float(bl["len"]) * 0.5).z), 0.5)
	_start_belt()
	belt_tool.draw_between(spot["c"], spot["c"] + Vector2(0.0, -2.5))
	belt_tool.build()
	belt_tool.end()
	var branched := false
	for e in placed:
		branched = branched or e["key"] == "splitter"
	undo()
	var any_split := false
	for e in placed:
		any_split = any_split or e["key"] == "splitter"
	res["undo_branch"] = branched and not any_split and belts.size() == b_n and bl["lb"] != null and bl["lb"]["id"] == kl["id"] and _stores_sig() == sig2
	# 6. re-route the belt (flip its corner): the same belt; undo puts the old route back
	var bid: int = bl["id"]
	var pts0: int = (bl["pts"] as Array).size()
	var len0: float = bl["len"]
	_select("belt", bl, _belt_point(bl, 1.0))
	await get_tree().process_frame
	res["belt_has_move"] = move_btn.visible
	for i in range(10):
		await get_tree().process_frame
	await _snap("belt_bubble")
	await _press(move_btn)
	res["reroute_opens"] = belt_tool.active and belt_tool.phase == "edit" and not belts.has(bl)
	belt_tool.b = (kl["pos"] as Vector2) + Vector2(0.0, 2.5)
	belt_tool.b_link = null
	belt_tool.b_fix = Vector2.ZERO
	belt_tool._recompute()
	belt_tool.build()
	belt_tool.end()
	var nb = _belt_by_id(bid)
	res["reroute_same_id"] = nb != null and nb != bl and absf(float(nb["len"]) - len0) > 0.2 and nb["lb"] == null
	undo()
	var ob = _belt_by_id(bid)
	res["undo_reroute"] = ob != null and absf(float(ob["len"]) - len0) < 0.01 and ob["lb"] != null and ob["lb"]["id"] == kl["id"] and _stores_sig() == sig2
	# 7. re-route, then X: the old belt is back untouched, nothing to undo added
	var stack_n := undo_stack.size()
	var sig3 := _stores_sig()
	belt_tool.reroute(ob)
	belt_tool._discard()
	belt_tool.end()
	var cb = _belt_by_id(bid)
	res["reroute_cancel_restores"] = cb != null and (cb["pts"] as Array).size() == (ob["pts"] as Array).size() and cb["lb"] != null and cb["la"]["id"] == dr["id"] and undo_stack.size() == stack_n and _stores_sig() == sig3
	# 8. planting a tree, then undo: gone, and what it cost is back
	var sig4 := _stores_sig()
	inv["wood"] = int(inv.get("wood", 0)) + 0
	_start_placing("tree")
	placer.raw = placer.find_free_near(o + Vector2(-3.0, 3.0))
	placer._update()
	var nt := placed.size()
	placer.confirm()
	placer.cancel()
	var planted: bool = placed.size() == nt + 1 and placed[placed.size() - 1]["key"] == "tree"
	undo()
	res["undo_plant"] = planted and placed.size() == nt and _stores_sig() == sig4
	# 9. a splitter taken down from its bubble heals the belt and isn't put on the undo list
	var spot9 := belt_spot(Vector2(_belt_point(bl, float(bl["len"]) * 0.5).x, _belt_point(bl, float(bl["len"]) * 0.5).z), 0.5)
	var j9 = _cut_belt(spot9, "splitter") if spot9.has("c") else null
	var n9 := undo_stack.size()
	if j9 != null:
		_select("building", j9, Vector3(j9["pos"].x, j9["y"] + 0.8, j9["pos"].y))
		await get_tree().process_frame
		await _press(remove_btn)
	res["junction_removal_not_undoable"] = j9 != null and undo_stack.size() == n9 and not placed.has(j9) and bl["lb"] != null and bl["lb"]["id"] == kl["id"]
	# 10. undo empties out, and the button goes
	while not undo_stack.is_empty():
		undo()
	res["button_hides"] = not undo_btn.visible
	var ok := true
	for kk in res:
		ok = ok and res[kk]
	print("UNDOTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## The nearest point to `p` (on the quarter grid) that no belt passes within a tile of.
func _off_belts(p: Vector2) -> Vector2:
	for ring in range(0, 12):
		for k in range(maxi(1, ring * 4)):
			var a := TAU * k / maxi(1, ring * 4)
			var q: Vector2 = ((p + Vector2(cos(a), sin(a)) * 0.5 * ring) / 0.25).round() * 0.25
			var near := false
			for bl in belts:
				for pt in bl["pts"]:
					if Vector2(pt.x, pt.z).distance_to(q) < 1.0:
						near = true
						break
				if near:
					break
			if not near:
				return q
	return p


## Count every ironsand in the world: stores, belts, machines, junctions.
func _sand_total() -> int:
	var n := int(inv.get("ironsand", 0))
	for bl in belts:
		for it in bl.get("flow", []):
			if it["it"] == "ironsand":
				n += 1
	for e in placed:
		n += int(factory.contents(e).get("ironsand", 0))
	return n


## v0.19: a real drag from a belt's middle makes a splitter that shares the line
## evenly; a blocked branch sends everything the other way; dragging onto a
## belt's middle makes a merger that carries both; taking the junction down
## heals the belt with nothing lost; costs refund in full.
func _junction_test() -> void:
	for i in range(8):
		await get_tree().process_frame
	var res := {}
	var hub = _first("hub")
	var o: Vector2 = (hub["pos"] as Vector2) + Vector2(2.0, 9.0)
	for e in placed.duplicate():
		if e["key"] in PL.NATURE and (e["pos"] as Vector2).distance_to(o + Vector2(4, 0)) < 10.0:
			_clear_nature(e, false)
	factory.free_build = true
	# a drill feeding a kiln 8 tiles east, and a second kiln north of the belt
	var dr := _build_placed("miner", o, 0.0, gy(o.x, o.y), false, {"product": "ironsand"})
	var k1 := _build_placed("smelter", o + Vector2(8.5, 0.2), 0.0, gy(o.x + 8.5, o.y), false)
	var k2 := _build_placed("smelter", o + Vector2(4.5, -4.0), 0.0, gy(o.x + 4.5, o.y - 4.0), false)
	_link_belt(dr, 0, k1, 0)
	var main: Dictionary = belts[belts.size() - 1]
	var belts0 := belts.size()
	target = Vector3(o.x + 4.5, pad_y, o.y - 1.0)
	cur_target = target
	dist = 17.0
	for i in range(40):
		await get_tree().process_frame
	# drag from the middle of the belt to the second kiln's input
	var mid := _belt_point(main, float(main["len"]) * 0.5)
	var k2in: Dictionary = ports_of(k2)[0]
	_start_belt()
	var s_mid := cam.unproject_position(mid + Vector3(0, 0.05, 0))
	var s_in := cam.unproject_position(Vector3(k2in["pos"].x, k2["y"], k2in["pos"].y))
	await _touch_ev(0, s_mid, true)
	await _drag_ev([[0, s_mid, s_in]])
	await _touch_ev(0, s_in, false)
	res["preview_branches"] = not belt_tool.a_split.is_empty() and belt_tool.b_link != null and belts.size() == belts0
	await _snap("junction_preview")
	await _press(belt_tool.build_btn)
	belt_tool.end()
	var sp = null
	for e in placed:
		if e["key"] == "splitter":
			sp = e
	res["splitter_made"] = sp != null and belts.size() == belts0 + 2
	res["cut_links"] = sp != null and main["lb"] != null and main["lb"]["id"] == sp["id"] and main["lb"]["port"] == 0
	var down = null
	var branch = null
	for bl in belts:
		if bl["la"] != null and sp != null and bl["la"]["id"] == sp["id"]:
			if int(bl["la"]["port"]) == 1:
				down = bl
			else:
				branch = bl
	res["down_and_branch"] = down != null and down["lb"]["id"] == k1["id"] and branch != null and branch["lb"]["id"] == k2["id"]
	for i in range(240):
		await get_tree().process_frame
	await _snap("junction_split")
	# the line is shared in turn: both kilns get about the same
	var m1: Dictionary = factory.state(k1)
	var m2: Dictionary = factory.state(k2)
	var got := func(m: Dictionary) -> int:
		return int(m["made"]) + int(m["in"].get("ironsand", 0)) + (1 if m["busy"] != null else 0)
	for i in range(150):   # warm up: what was already past the cut has arrived
		factory.step(0.1)
		m1["out"].clear()
		m2["out"].clear()
	var g10: int = got.call(m1)
	var g20: int = got.call(m2)
	for i in range(500):
		factory.step(0.1)
		m1["out"].clear()
		m2["out"].clear()
	var got1: int = got.call(m1) - g10
	var got2: int = got.call(m2) - g20
	res["shared_evenly"] = got1 >= 8 and absi(got1 - got2) <= 1
	print("JUNCTION split k1=", got1, " k2=", got2)
	# the branch blocked (its kiln gone): everything goes on to the first kiln
	_remove_placed(k2, false)
	var cap := int(float(branch["len"]) / FX.SPACING)
	for i in range(3000):   # until the branch's belt has filled up
		factory.step(0.1)
		m1["out"].clear()
		if (branch["flow"] as Array).size() >= cap:
			break
	var made_a := int(m1["made"])
	for i in range(300):
		factory.step(0.1)
		m1["out"].clear()
	var rate_after := int(m1["made"]) - made_a
	res["blocked_branch_diverts"] = rate_after >= 10   # a drill's whole 24 a minute over 30 s is 12
	print("JUNCTION after block k1 made ", rate_after, " in 30 s")
	# taking the branch and the splitter down heals the belt, and nothing is lost
	var before := _sand_total()
	_remove_belt(branch)
	_remove_placed(sp, false)
	res["healed"] = belts.size() == belts0 and belts.has(main) and main["lb"] != null and main["lb"]["id"] == k1["id"] and main["la"]["id"] == dr["id"]
	res["nothing_lost"] = _sand_total() == before
	for i in range(100):
		factory.step(0.1)
		m1["out"].clear()
	res["healed_belt_flows"] = int(m1["made"]) > made_a + rate_after
	# a belt stopped by an item its machine can never use says so
	var back_in: Dictionary = factory.clear_belt(main)
	for it in back_in:
		_add_inv(it, back_in[it])
	factory._push(main, "wire")
	main["flow"][0]["s"] = float(main["len"])
	res["stuck_explained"] = factory.stuck_why(main).contains("can't use copper wire")
	factory.clear_belt(main)
	# a merger: a second drill's belt joins the middle of a belt into the lighthouse
	var o2: Vector2 = o + Vector2(0.0, 5.0)
	var hp: Dictionary = ports_of(hub)[1]
	var d2 := _build_placed("miner", o2, 0.0, gy(o2.x, o2.y), false, {"product": "ironsand"})
	var hin := -1
	for i in range(ports_of(hub).size()):
		if not port_taken(hub, i):
			hin = i
	_link_belt(d2, 0, hub, hin)
	var line: Dictionary = belts[belts.size() - 1]
	# the second drill stands 3 tiles beside the line, its output facing it
	var at3 := _belt_point(line, 3.0)
	var side := _belt_dir(line, 3.0)
	var nrm := Vector2(-side.y, side.x)
	var p3: Vector2 = Vector2(at3.x, at3.z) + nrm * 3.0
	var d3 := _build_placed("miner", p3, (-nrm).angle(), gy(p3.x, p3.y), false, {"product": "ironsand"})
	target = Vector3(o2.x + 3.0, pad_y, o2.y)
	cur_target = target
	for i in range(30):
		await get_tree().process_frame
	var spot := belt_spot(Vector2(_belt_point(line, 3.0).x, _belt_point(line, 3.0).z), 1.0)
	var d3out: Dictionary = ports_of(d3)[0]
	_start_belt()
	if spot.has("c"):
		var s_from := cam.unproject_position(Vector3(d3out["pos"].x, d3["y"], d3out["pos"].y))
		var s_to := cam.unproject_position(Vector3(spot["c"].x, spot["y"] + 0.05, spot["c"].y))
		await _touch_ev(0, s_from, true)
		await _drag_ev([[0, s_from, s_to]])
		await _touch_ev(0, s_to, false)
		res["preview_merges"] = not belt_tool.b_merge.is_empty() and belt_tool.a_link != null
		if belt_tool.state == 2:
			print("merge preview blocked: ", belt_tool.why)
		await _press(belt_tool.build_btn)
	belt_tool.end()
	var mg = null
	for e in placed:
		if e["key"] == "merger":
			mg = e
	res["merger_made"] = mg != null
	for i in range(200):
		await get_tree().process_frame
	await _snap("junction_merge")
	var del0 := int(factory.delivered.get("ironsand", 0))
	for i in range(600):
		factory.step(0.1)
	var del1 := int(factory.delivered.get("ironsand", 0)) - del0
	res["merge_carries_both"] = del1 >= 36   # two drills at 24 a minute for a minute (less the belt's travel)
	print("JUNCTION merged delivered ", del1, " in 60 s")
	# costs refund in full: build the cut for real money and take it down again
	factory.free_build = false
	for it in ["wood", "stone"]:
		inv[it] = 40
	var line2: Dictionary = main
	var sp2 := belt_spot(Vector2(_belt_point(line2, 3.0).x, _belt_point(line2, 3.0).z), 1.0)
	line2["paid"] = {"wood": 5}
	var w0 := int(inv["wood"]) + 5
	var s0 := int(inv["stone"])
	var j2 = null
	if sp2.has("c") and factory.pay(factory.cost_of("splitter")):
		j2 = _cut_belt(sp2, "splitter")
		j2["paid"] = factory.cost_of("splitter")
	var halves_paid := 0
	for bl in belts:
		halves_paid += int(bl.get("paid", {}).get("wood", 0)) if (bl == line2 or (j2 != null and bl["la"] != null and bl["la"]["id"] == j2["id"])) else 0
	res["paid_split_sums"] = halves_paid == 5
	if j2 != null:
		_remove_placed(j2, false)
	_remove_belt(line2)
	res["refunds_in_full"] = int(inv["wood"]) == w0 and int(inv["stone"]) == s0
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("JUNCTIONTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## v0.18: the view stays put when picking a drill (an arrow points the way),
## placing carries on after a build, a new ghost starts on free ground, the
## "your machines hold..." and shipment warnings, the unlock card and NEW
## badges, the settings panel on screen, and larger text.
func _edge_test() -> void:
	for i in range(8):
		await get_tree().process_frame
	var res := {}
	for it in ["wood", "stone", "iron_ingot", "plank", "brick", "iron_plate"]:
		inv[it] = 200
	var hub = _first("hub")
	# 1. a drill card with every free node off screen: the view stays, an arrow shows
	var far := Vector2(hub["pos"].x, hub["pos"].y)
	var best = null
	for k in range(12):
		target = Vector3(far.x, pad_y, far.y)
		cur_target = target
		dist = 9.0
		for i in range(4):
			await get_tree().process_frame
		best = _nearest_free_node(far)
		if best != null and not placer.on_screen(best["pos"]):
			break
		far += (far - (best["pos"] as Vector2)).normalized() * 3.0 if best != null else Vector2(3, 0)
	var tg0 := target
	_start_placing("miner")
	for i in range(3):
		await get_tree().process_frame
	res["drill_card_view_stays"] = target.distance_to(tg0) < 0.001
	res["arrow_shows"] = place_arrow.visible and place_spot != null
	await _snap("edge_arrow")
	await _press(place_arrow)
	for i in range(3):
		await get_tree().process_frame
	res["arrow_takes_you"] = best != null and Vector2(target.x, target.z).distance_to(best["pos"]) < 0.01 and placer.drill_node != null and not place_arrow.visible
	placer.cancel()
	# 2. placing carries on after a build, the next ghost beside the last
	target = Vector3(hub["pos"].x + 6.0, pad_y, hub["pos"].y + 6.0)
	cur_target = target
	dist = 16.0
	for e in placed.duplicate():
		if e["key"] in PL.NATURE and Vector2(target.x, target.z).distance_to(e["pos"]) < 7.0:
			_clear_nature(e, false)
	for i in range(30):
		await get_tree().process_frame
	_start_placing("smelter")
	res["free_start"] = placer.geo_ok
	var n0 := placed.size()
	await _press(placer.place_btn)
	var first = placed[placed.size() - 1]
	res["check_ends_placing"] = placed.size() == n0 + 1 and not placer.active and dock.visible
	# repeat placing (a PC with Shift) puts the next ghost beside the last one
	_start_placing("smelter")
	placer.repeat = true
	placer.raw = placer.find_free_near((first["pos"] as Vector2) + Vector2(4.0, 0.0))
	placer._update()
	await _press(placer.place_btn)
	var second = placed[placed.size() - 1]
	res["repeat_keeps_placing"] = placed.size() == n0 + 2 and placer.active and placer.key == "smelter"
	res["next_beside"] = placer.geo_ok and placer.pos.distance_to(second["pos"]) > 1.5 and placer.pos.distance_to(second["pos"]) < 4.5
	placer.repeat = false
	placer.cancel()
	res["x_ends_it"] = not placer.active and dock.visible
	# 3. a new ghost never starts on top of what's in the middle of the screen
	var mid := _screen_to_ground(get_viewport().get_visible_rect().size * Vector2(0.5, 0.45))
	var blocker := _build_placed("smelter", Vector2(mid.x, mid.z), 0.0, gy(mid.x, mid.z), false)
	_start_placing("sawmill")
	res["ghost_avoids_building"] = placer.geo_ok and placer.pos.distance_to(blocker["pos"]) > 1.0
	placer.cancel()
	# 4. short of something your machines hold: it says so
	factory.state(first)["out"] = ["iron_ingot", "iron_ingot", "iron_ingot"]
	res["says_machines_hold"] = short_text({"iron_ingot": 6}).contains("Your machines hold 3 iron ingot")
	res["stone_tip"] = short_text({"stone": 4}).contains("stone node")
	# 5. a build that would leave the shipment short says so
	goal_i = 0
	inv["iron_ingot"] = 18
	res["shipment_eats"] = shipment_eats({"iron_ingot": 6}) == ["iron_ingot"] and shipment_eats({"wood": 4}).is_empty()
	factory.unlocked["constructor"] = true
	_start_placing("constructor")
	res["hint_warns_shipment"] = placer.hint.text.contains("Landfall needs that iron ingot too")
	if not res["hint_warns_shipment"]:
		print("hint: ", placer.hint.text)
	placer.cancel()
	# 6. shipping shows what it unlocked; NEW on the drawer until you pick it
	factory.unlocked.erase("constructor")
	inv["iron_ingot"] = 30
	_ship()
	await get_tree().process_frame
	res["unlock_card"] = unlock_card != null and unlock_card.visible and goal_i == 1
	for i in range(10):
		await get_tree().process_frame
	await _snap("edge_unlock")
	res["new_marked"] = new_keys.has("constructor") and new_keys.has("sawmill") and dock_buttons["process"].get_meta("new_dot").visible
	_open_drawer("process")
	await get_tree().process_frame
	res["card_closed_by_drawer"] = unlock_card == null
	var press_card: Button = null
	for c in drawer_row.get_children():
		if c is Button and (c as Button).get_child_count() > 1:
			for l in c.find_children("*", "Label", true, false):
				if (l as Label).text == "Press Works":
					press_card = c
	if press_card != null:
		await _press(press_card)
	res["new_cleared"] = press_card != null and not new_keys.has("constructor") and new_keys.has("sawmill")
	placer.cancel()
	# 7. the settings panel stays on screen, above the tilt slider
	_toggle_menu()
	for i in range(3):
		await get_tree().process_frame
	var mr := menu_panel.get_global_rect()
	var vs := get_viewport().get_visible_rect().size
	res["settings_on_screen"] = mr.end.x <= vs.x - EDGE + 0.5 and mr.position.x >= 0.0 and menu_panel.get_index() > view_slider_box.get_index()
	# 8. larger text
	text_btn.button_pressed = true
	await get_tree().process_frame
	var probe: Label = _t("body", "x")
	res["larger_text"] = text_scale == TEXT_LARGE and probe.get_theme_font_size("font_size") == int(round(12 * TEXT_LARGE)) and int(new_btn.get_theme_font_size("font_size")) > 12
	text_btn.button_pressed = false
	probe.free()
	_toggle_menu()
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("EDGETEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## Screenshot: a Tide Mill on the shore, shafts through a gearbox to two kilns.
func _power_shot() -> void:
	for i in range(3):
		await get_tree().process_frame
	var hub = _first("hub")
	var spot = _shore_spot(hub["pos"])
	if spot == null:
		return
	var mill := _build_placed("tidemill", spot[0], spot[1], gy(spot[0].x, spot[0].y), false)
	var inland: Vector2 = (spot[0] as Vector2) + PL._rot2(Vector2(-3.0, 0), spot[1])
	var gb := _build_placed("gearbox", inland, 0.0, gy(inland.x, inland.y), false)
	var k1 := _build_placed("smelter", inland + PL._rot2(Vector2(-1.5, -3.0), spot[1]), spot[1], gy(inland.x, inland.y), false)
	var k2 := _build_placed("smelter", inland + PL._rot2(Vector2(-1.5, 3.0), spot[1]), spot[1], gy(inland.x, inland.y), false)
	_build_shaft(mill, gb, false)
	_build_shaft(gb, k1, false)
	_build_shaft(gb, k2, true)
	for k in [k1, k2]:
		factory.state(k)["in"]["ironsand"] = 6
	tide_pin = IL.LOW_WATER if _args.has("lowtide") else IL.HIGH_WATER
	var c: Vector2 = (spot[0] as Vector2) + PL._rot2(Vector2(1.6, 0), spot[1])
	target = Vector3(c.x, pad_y, c.y)
	cur_target = target
	dist = 15.0
	if _args.has("panel"):
		for i in range(20):
			await get_tree().process_frame
		machine_ui.open(mill if _args["panel"] == "mill" else k1)


## Run kilns with a steady supply of ironsand for `secs`; returns ingots made by each.
func _kiln_bench(kilns: Array, secs: float) -> Array:
	var made0 := kilns.map(func(k): return int(factory.state(k)["made"]))
	var n := int(secs / 0.1)
	for i in range(n):
		for k in kilns:
			var m: Dictionary = factory.state(k)
			m["in"]["ironsand"] = 6
			m["out"].clear()
		factory.step(0.1)
	var out := []
	for i in range(kilns.size()):
		out.append(int(factory.state(kilns[i])["made"]) - int(made0[i]))
	return out


## Tide Mill placement, shafts, power sharing, the tide, moving and removing.
func _power_test() -> void:
	for i in range(5):
		await get_tree().process_frame
	var res := {}
	var hub = _first("hub")
	# the mill goes on the shore with its wheel in the sea; not inland, not at sea
	var spot = _shore_spot(hub["pos"])
	res["shore_spot_found"] = spot != null
	_start_placing("tidemill")
	placer.raw = (hub["pos"] as Vector2) + Vector2(-6, 0)
	placer.raw_rot = 0.0
	placer._update()
	res["inland_refused"] = placer.state == placer.BLOCKED and placer.block_why.contains("shore")
	placer.raw = Vector2(4.0, 60.0)
	placer._update()
	res["sea_refused"] = placer.state == placer.BLOCKED
	placer.cancel()
	var mill = null
	if spot != null:
		_start_placing("tidemill")
		placer.raw = spot[0]
		placer.raw_rot = spot[1]
		placer._update()
		placer.confirm()
		mill = placed[placed.size() - 1]
	res["mill_built"] = mill != null and mill["key"] == "tidemill"
	if mill == null:
		print("mill: spot=", spot, " why=", placer.block_why, " state=", placer.state)
		var ok0 := true
		print("POWERTEST ", res, " FAIL")
		get_tree().quit()
		return
	# three kilns on one mill, one kiln on its own
	var base: Vector2 = (hub["pos"] as Vector2) + Vector2(-2, 6)
	var ks := []
	for i in range(3):
		ks.append(_build_placed("smelter", base + Vector2(i * 2.5, 0), 0.0, gy(base.x, base.y), false))
	var lone := _build_placed("smelter", base + Vector2(0, 3.0), 0.0, gy(base.x, base.y), false)
	var gb := _build_placed("gearbox", base + Vector2(2.5, -2.0), 0.0, gy(base.x, base.y), false)
	_start_shaft()
	shaft_tool.draw_between(mill, gb)
	var mill_shaft_ok: bool = shaft_tool.state != 2
	shaft_tool.build()
	for k in ks:
		shaft_tool.draw_between(gb, k)
		shaft_tool.build()
	shaft_tool.end()
	res["shafts_built"] = mill_shaft_ok and shafts.size() == 4
	# high water: plenty of power, the shafted kilns run at full speed (the demo factory's
	# lone kiln runs unpowered at full speed too; on a real island it would stop)
	tide_pin = IL.HIGH_WATER
	await get_tree().process_frame
	var hi := _kiln_bench(ks + [lone], 40.0)
	print("POWER high tide made ", hi)
	var r_on: float = factory.rate_per_min(ks[0]).get("iron_ingot", 0.0)
	var r_off: float = factory.rate_per_min(lone).get("iron_ingot", 0.0)
	res["rates_match_output"] = absf(r_on - hi[0] * 1.5) <= 4.0 and absf(r_off - hi[3] * 1.5) <= 4.0 and absf(r_on - 30.0) < 1.0 and absf(r_off - 30.0) < 1.0
	res["powered_full_speed"] = absi(hi[0] - hi[3]) <= 1 and absi(hi[1] - hi[3]) <= 1 and absi(hi[2] - hi[3]) <= 1
	# low water: three kilns want more than the mill makes, so they slow together (never below base)
	tide_pin = IL.LOW_WATER
	await get_tree().process_frame
	var lo := _kiln_bench(ks + [lone], 40.0)
	print("POWER low tide made ", lo)
	res["low_tide_slower"] = lo[0] < hi[0] and lo[0] > 0   # three kilns want 6, the mill makes 4.8 at low water
	res["shared_evenly"] = absi(lo[0] - lo[1]) <= 1 and absi(lo[1] - lo[2]) <= 1
	res["short_power_never_stops"] = lo[0] >= int(hi[0] * 0.6)
	res["shafts_turn"] = float(shafts[0].get("s", 0.0)) > 0.3
	tide_pin = -1.0
	# moving a powered kiln keeps its shaft; taking it down takes its shaft down too
	var n_sh := shafts.size()
	_move_placed(ks[2], (ks[2]["pos"] as Vector2) + Vector2(0, 1.5), 0.0, ks[2]["y"])
	var kept := false
	for sh in shafts:
		if sh["b"] == ks[2]["id"] and (sh["pts"][sh["pts"].size() - 1] as Vector3).distance_to(socket_of(ks[2])) < 0.01:
			kept = true
	res["move_keeps_shaft"] = kept and shafts.size() == n_sh
	_remove_placed(ks[2], false)
	res["remove_takes_shaft"] = shafts.size() == n_sh - 1
	# the tool by finger: drag knob to knob, lift (a preview, nothing built), move the end
	# to another knob, a second finger cancels a half-drawn shaft, open ground starts nothing
	var g2 := _build_placed("gearbox", base + Vector2(-3.0, -2.0), 0.0, gy(base.x, base.y), false)
	var g3 := _build_placed("gearbox", base + Vector2(-3.0, 1.0), 0.0, gy(base.x, base.y), false)
	target = Vector3(base.x - 2.0, pad_y, base.y - 0.5)
	dist = 16.0
	for i in range(40):
		await get_tree().process_frame
	_start_shaft()
	var n0 := shafts.size()
	var s_gb := cam.unproject_position(socket_of(gb))
	var s_g2 := cam.unproject_position(socket_of(g2))
	await _touch_ev(0, s_gb, true)
	await _drag_ev([[0, s_gb, s_g2]])
	await _touch_ev(0, s_g2, false)
	res["finger_draw_previews"] = shaft_tool.phase == "edit" and shaft_tool.b_e == g2 and shafts.size() == n0
	var hb = shaft_tool._end_screen("b")
	var s_g3 := cam.unproject_position(socket_of(g3))
	await _touch_ev(0, hb, true)
	await _drag_ev([[0, hb, s_g3]])
	await _touch_ev(0, s_g3, false)
	res["finger_moves_end"] = shaft_tool.phase == "edit" and shaft_tool.b_e == g3
	await _press(shaft_tool.build_btn)
	res["finger_builds"] = shafts.size() == n0 + 1
	await _touch_ev(0, s_g2, true)
	await _drag_ev([[0, s_g2, s_g2 + Vector2(60, 20)]])
	await _touch_ev(1, s_g2 + Vector2(120, -60), true)
	await _drag_ev([[0, s_g2 + Vector2(60, 20), s_g2 + Vector2(80, 30)], [1, s_g2 + Vector2(120, -60), s_g2 + Vector2(160, -80)]])
	await _touch_ev(1, s_g2 + Vector2(160, -80), false)
	await _touch_ev(0, s_g2 + Vector2(80, 30), false)
	res["second_finger_cancels"] = shaft_tool.phase == "idle" and shafts.size() == n0 + 1
	var open_p := cam.unproject_position(Vector3(base.x - 6.0, pad_y, base.y + 4.0))
	await _touch_ev(0, open_p, true)
	await _drag_ev([[0, open_p, open_p + Vector2(70, 0)]])
	await _touch_ev(0, open_p + Vector2(70, 0), false)
	res["open_ground_builds_nothing"] = shaft_tool.phase == "idle" and shafts.size() == n0 + 1
	shaft_tool.end()
	# tapping a built shaft (where it looks on screen) selects it; Remove takes it down
	var last_sh: Dictionary = shafts[shafts.size() - 1]
	var mid3: Vector3 = ((last_sh["pts"][0] as Vector3) + (last_sh["pts"][last_sh["pts"].size() - 1] as Vector3)) * 0.5
	if last_sh["pts"].size() == 3:
		mid3 = ((last_sh["pts"][0] as Vector3) + (last_sh["pts"][1] as Vector3)) * 0.5
	var s_mid := cam.unproject_position(mid3)
	await _touch_ev(0, s_mid, true)
	await _touch_ev(0, s_mid, false)
	res["tap_selects_shaft"] = sel != null and sel["kind"] == "shaft" and sel["obj"] == last_sh
	if sel != null and sel["kind"] == "shaft":
		await _press(remove_btn)
	res["remove_shaft"] = not shafts.has(last_sh)
	# the bubble says what power a machine has
	machine_ui.open(ks[0])
	res["panel_power_line"] = (machine_ui.power_lbl.text.begins_with("Powered") or machine_ui.power_lbl.text.begins_with("Power short")) and machine_ui.power_row.visible
	machine_ui.close()
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("POWERTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## Corner fit: the slider saves the player's value; Auto really goes back to automatic.
func _settings_test() -> void:
	for i in range(5):
		await get_tree().process_frame
	var res := {}
	corner_slider.value = 41.0
	var cf := ConfigFile.new()
	cf.load(settings_path)
	res["slider_saves"] = absf(float(cf.get_value("ui", "corner", -9.0)) - 41.0) < 0.01 and corner_src == "manual"
	res["panels_follow"] = goal_card.get_theme_stylebox("panel").corner_radius_top_left == int(round(clampf(41.0 - EDGE, 16.0, goal_card.size.y * 0.5)))
	corner_auto_btn.pressed.emit()
	var cf2 := ConfigFile.new()
	cf2.load(settings_path)
	res["auto_resets"] = float(cf2.get_value("ui", "corner", -9.0)) < 0.0 and corner_src != "manual"
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("SETTINGSTEST ", res, " ", "PASS" if ok else "FAIL")
	get_tree().quit()


## "Start over" reloads the whole scene: the second boot must come up clean.
func _new_island_test() -> void:
	var mark := "user://test_newisland.txt"
	for i in range(10):
		await get_tree().process_frame
	if not FileAccess.file_exists(mark):
		var f := FileAccess.open(mark, FileAccess.WRITE)
		f.store_string("1")
		f.close()
		_save_game()
		_toggle_menu()
		new_btn.pressed.emit()
		new_btn.pressed.emit()   # second tap confirms
		return
	DirAccess.remove_absolute(mark)
	var ok: bool = loaded and _first("hub") != null and _first("smelter") == null and not FileAccess.file_exists(save_path)
	print("NEWISLANDTEST ", "PASS" if ok else "FAIL")
	get_tree().quit()


## Save round trip, run as three separate starts: 1 builds things and saves,
## 2 loads and compares, 3 boots over a broken save (must start fresh, no crash).
func _save_test(phase: String) -> void:
	for i in range(10):
		await get_tree().process_frame
	var exp_path := "user://test_expect.json"
	var res := {}
	if phase == "1":
		res["fresh_start"] = _first("hub") != null and _first("crate") != null and _first("smelter") == null
		var tr = _first("tree")
		_clear_nature(tr, false)
		# a drill on the ironsand west of the start, feeding a kiln east of it
		var nd0 = _nearest_node("ironsand", Vector2(20.5, 38.5))
		var mspot: Vector2 = nd0["pos"]
		var mi := _build_placed("miner", mspot, 0.0, gy(mspot.x, mspot.y), false)
		var ki := _build_placed("smelter", mspot + Vector2(3.5, 0.5), 0.0, gy(mspot.x, mspot.y), false)
		_start_belt()
		belt_tool.draw_between(ports_of(mi)[0]["pos"], ports_of(ki)[0]["pos"])
		belt_tool.build()
		belt_tool.end()
		var gbx := _build_placed("gearbox", (ki["pos"] as Vector2) + Vector2(0, 3.0), 0.0, ki["y"], false)
		_build_shaft(gbx, ki, true, {"plank": 2})
		var bu1 := _build_placed("burner", mspot + Vector2(-1.5, 2.5), 0.0, gy(mspot.x, mspot.y), false)
		_build_shaft(bu1, mi, false)
		_build_shaft(bu1, gbx, false)
		factory.state(bu1)["in"]["wood"] = 10
		var bush = _first("bush")
		_move_placed(bush, (bush["pos"] as Vector2) + Vector2(0.5, 0.25), 0.7, bush["y"])
		target = Vector3(12.5, pad_y, 20.5)
		_ff(50.0)   # long enough for the kiln to fill up and the belt to back up
		# an idle kiln that last made copper (its panel shows copper after loading)
		var ks := _free_pair()
		var k_idle := _build_placed("smelter", ks, 0.0, gy(ks.x, ks.y), false)
		factory.state(k_idle)["last"] = "copper_ingot"
		_save_game()
		var bl: Dictionary = belts[belts.size() - 1]
		var expect := {"shafts": shafts.size(), "sh_a": shafts[0]["a"], "sh_b": shafts[0]["b"], "sh_f": shafts[0]["flip"], "flow": bl["flow"].size(), "kin": factory.contents(ki).values().reduce(func(a, b): return a + b, 0),
			"placed": placed.size(), "belts": belts.size(), "la": bl["la"]["id"] if bl["la"] != null else -1,
			"lb": bl["lb"]["id"] if bl["lb"] != null else -1, "wood": inv.get("wood", 0), "bush": bush["id"],
			"bx": bush["pos"].x, "bz": bush["pos"].y, "br": bush["rot"], "ids": placed.map(func(e): return e["id"]), "idle_kiln": k_idle["id"]}
		var f := FileAccess.open(exp_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(expect))
		f.close()
		res["saved"] = FileAccess.file_exists(save_path)
		res["belt_linked"] = expect["la"] == mi["id"] and expect["lb"] == ki["id"]
	elif phase == "2":
		var ex = JSON.parse_string(FileAccess.get_file_as_string(exp_path))
		res["same_count"] = placed.size() == int(ex["placed"]) and belts.size() == int(ex["belts"])
		var ids := placed.map(func(e): return e["id"])
		var same_ids := true
		for i in ex["ids"]:
			same_ids = same_ids and ids.has(int(i))
		res["same_ids"] = same_ids
		var bl2: Dictionary = belts[belts.size() - 1]
		res["belt_links_back"] = bl2["la"] != null and bl2["la"]["id"] == int(ex["la"]) and bl2["lb"] != null and bl2["lb"]["id"] == int(ex["lb"])
		res["items_in_flight_saved"] = _loaded_items == int(ex["flow"]) and int(ex["flow"]) > 0
		res["shafts_saved"] = shafts.size() == int(ex["shafts"]) and shafts[0]["a"] == int(ex["sh_a"]) and shafts[0]["b"] == int(ex["sh_b"]) and shafts[0]["flip"] == bool(ex["sh_f"]) and not shafts[0]["pts"].is_empty() and int(shafts[0]["paid"].get("plank", 0)) == 2
		if not res["items_in_flight_saved"]:
			print("flight: loaded=", _loaded_items, " saved=", ex["flow"])
		var ki2 = _entry_by_id(int(ex["lb"]))
		res["machine_contents_saved"] = ki2 != null and factory.contents(ki2).values().reduce(func(a, b): return a + b, 0) == int(ex["kin"])
		var kid = _entry_by_id(int(ex["idle_kiln"]))
		res["last_recipe_saved"] = kid != null and str(factory.state(kid).get("last", "")) == "copper_ingot" and factory.input_items(kid) == ["copper_ore"]
		res["belt_on_ports"] = bl2["la"] != null and (bl2["a"] as Vector2).distance_to(ports_of(_entry_by_id(bl2["la"]["id"]))[0]["pos"]) < 0.001
		res["stores_back"] = int(inv.get("wood", 0)) == int(ex["wood"]) and int(ex["wood"]) > 0
		var bush2 = _entry_by_id(int(ex["bush"]))
		res["moved_bush_back"] = bush2 != null and (bush2["pos"] as Vector2).distance_to(Vector2(float(ex["bx"]), float(ex["bz"]))) < 0.001 and absf(bush2["rot"] - float(ex["br"])) < 0.001
		res["camera_back"] = Vector2(target.x, target.z).distance_to(Vector2(12.5, 20.5)) < 0.01
		res["new_ids_unique"] = _next_id > ids.max()
		# saving again over an existing save really replaces it
		var w0 := int(inv.get("wood", 0))
		_clear_nature(_first("tree"), false)
		_save_game()
		var again = JSON.parse_string(FileAccess.get_file_as_string(save_path))
		res["overwrite_saves"] = typeof(again) == TYPE_DICTIONARY and int(again["inv"]["wood"]) > w0 and again["placed"].size() == int(ex["placed"]) - 1
	elif phase == "6":
		# a branched line: drill -> splitter -> kiln, and a branch to a second kiln; the splitter holds an item
		factory.free_build = true
		var hub6 = _first("hub")
		var o6: Vector2 = (hub6["pos"] as Vector2) + Vector2(2.0, 9.0)
		for e in placed.duplicate():
			if e["key"] in PL.NATURE and (e["pos"] as Vector2).distance_to(o6 + Vector2(4, 0)) < 9.0:
				_clear_nature(e, false)
		var d6 := _build_placed("miner", o6, 0.0, gy(o6.x, o6.y), false, {"product": "ironsand"})
		var k6 := _build_placed("smelter", o6 + Vector2(8.5, 0.2), 0.0, gy(o6.x + 8.5, o6.y), false)
		var k7 := _build_placed("smelter", o6 + Vector2(4.5, -4.0), 0.0, gy(o6.x + 4.5, o6.y - 4.0), false)
		_link_belt(d6, 0, k6, 0)
		var m6: Dictionary = belts[belts.size() - 1]
		var mp := _belt_point(m6, float(m6["len"]) * 0.5)
		var sp6 = _cut_belt(belt_spot(Vector2(mp.x, mp.z), 0.5), "splitter")
		_link_belt(sp6, 3, k7, 0)
		factory.jstate(sp6)["buf"] = ["ironsand"]
		factory.set_pick(k7, "copper_ingot")
		_save_game()
		var f6 := FileAccess.open(exp_path, FileAccess.WRITE)
		f6.store_string(JSON.stringify({"sp": sp6["id"], "d": d6["id"], "k6": k6["id"], "k7": k7["id"], "belts": belts.size()}))
		f6.close()
		res["saved_branch"] = sp6 != null and belts.size() == 3
	elif phase == "7":
		var ex7 = JSON.parse_string(FileAccess.get_file_as_string(exp_path))
		var sp7 = _entry_by_id(int(ex7["sp"]))
		var into := false
		var on := false
		var side := false
		for bl in belts:
			if bl["lb"] != null and sp7 != null and bl["lb"]["id"] == sp7["id"] and int(bl["lb"]["port"]) == 0 and bl["la"] != null and bl["la"]["id"] == int(ex7["d"]):
				into = true
			if bl["la"] != null and sp7 != null and bl["la"]["id"] == sp7["id"]:
				if int(bl["la"]["port"]) == 1 and bl["lb"] != null and bl["lb"]["id"] == int(ex7["k6"]):
					on = true
				if int(bl["la"]["port"]) == 3 and bl["lb"] != null and bl["lb"]["id"] == int(ex7["k7"]):
					side = true
		res["splitter_loaded"] = sp7 != null and sp7["key"] == "splitter" and belts.size() == int(ex7["belts"])
		res["links_loaded"] = into and on and side
		var k7b = _entry_by_id(int(ex7["k7"]))
		res["pick_loaded"] = k7b != null and str(factory.state(k7b).get("pick", "")) == "copper_ingot"
		# the held ironsand came back (the splitter may already have passed it on)
		res["holding_loaded"] = sp7 != null and _sand_total() - int(inv.get("ironsand", 0)) >= 1
	elif phase == "5":
		res["past_harbor_has_power"] = goal_i == 3 and factory.is_unlocked("tidemill") and factory.is_unlocked("shaft") and factory.is_unlocked("gearbox")
		_start_placing("tidemill")
		# the view doesn't jump to the shore: the ghost is there if it's on screen, else the arrow takes you
		if placer.state == placer.BLOCKED and place_spot != null:
			_go_to_spot()
		res["can_place_mill"] = placer.active and placer.key == "tidemill" and placer.state != placer.BLOCKED
		placer.cancel()
	elif phase == "4":
		var sm = _first("smelter")
		# an island from before machines needed power: a note, and wood and stone for two burners
		res["old_save_loads"] = placed.size() == 4 and sm != null and int(inv.get("wood", 0)) == 17 + 12
		res["power_note_shown"] = unlock_card != null
		res["old_goal_is_landfall"] = goal_i == 0
		var w0 := int(inv.get("wood", 0))
		_remove_placed(sm, false)
		res["free_built_refunds_nothing"] = int(inv.get("wood", 0)) == w0 and int(inv.get("stone", 0)) == 5 + 12
	else:
		res["bad_save_fresh_start"] = _first("hub") != null and _first("smelter") == null and placed.size() > 50
	var ok := true
	for k in res:
		ok = ok and res[k]
	print("SAVETEST%s %s %s" % [phase, res, "PASS" if ok else "FAIL"])
	get_tree().quit()


## Open ground for a 1x1 drill with a 2x2 kiln 3.5 tiles east of it.
func _free_pair() -> Vector2:
	for j in range(3, 20):
		for i in range(3, 17):
			var p := _o(i + 0.5, j + 0.5)
			var ok := true
			for kp in [["miner", p], ["smelter", p + Vector2(3.5, 0.5)]]:
				placer.begin(kp[0])
				placer.raw = kp[1]
				placer._update()
				ok = ok and placer.state == placer.OK and placer.pos.distance_to(kp[1]) < 0.01
				placer.cancel()
			if ok:
				# and the strip between them is clear too
				for o in obstacles:
					if placer.obb_overlap(p + Vector2(2.0, 0.25), Vector2(1.6, 0.8), 0.0, o["pos"], o["half"], o["rot"]):
						ok = false
			if ok:
				return p
	return Vector2(-1, -1)


## First and last legs leave/arrive straight along the port directions.
func _is_square(bl: Dictionary) -> bool:
	var p: Array = bl["pts"]
	if p.size() < 2:
		return false
	var f0 := Vector2(p[1].x - p[0].x, p[1].z - p[0].z).normalized()
	var f1 := Vector2(p[p.size() - 1].x - p[p.size() - 2].x, p[p.size() - 1].z - p[p.size() - 2].z).normalized()
	return f0.dot((bl["da"] as Vector2).normalized()) > 0.995 and f1.dot((bl["db"] as Vector2).normalized()) > 0.995


func _hoods_match(e: Dictionary) -> bool:
	var inner: Node3D = e["inner"]
	var locs: Array = inner.get_meta("hoods", [])
	var ports := ports_of(e)
	if locs.size() != ports.size():
		return false
	for i in range(locs.size()):
		# from the object's real transform (ignores the pop animation's scale)
		var w: Vector3 = Vector3(e["pos"].x, e["y"], e["pos"].y) + Basis(Vector3.UP, -e["rot"]) * (inner.position + (locs[i] as Vector3))
		if Vector2(w.x, w.z).distance_to(ports[i]["pos"]) > 0.01:
			print("hood ", i, " at ", Vector2(w.x, w.z), " port at ", ports[i]["pos"])
			return false
	return true


func _sm_belts_ok(sm: Dictionary, limit: float) -> bool:
	var ok := true
	for bl in belts:
		if (bl["la"] != null and bl["la"]["id"] == sm["id"]) or (bl["lb"] != null and bl["lb"]["id"] == sm["id"]):
			var mt := BeltSys.max_turn(bl["pts"])
			if not (bl["pts"].size() > 2 and mt <= limit):
				print("belt kink: max_turn=", snappedf(mt, 0.01), " limit=", limit, " a=", bl["a"], " b=", bl["b"])
				ok = false
	return ok
