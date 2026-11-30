extends Control
## Touch-first HUD: tier goals, tide gauge, inventory, build bar, inspector,
## hub panel and toasts. Everything is built in code.

const Data = preload("res://src/data.gd")

var game

const C_BG := Color("#151a2e")
const C_BG2 := Color("#222a48")
const C_EDGE := Color("#3fd0c8")
const C_GOLD := Color("#ffd166")
const C_TEXT := Color("#eef3ff")
const C_DIM := Color("#8f9bc4")
const C_BAD := Color("#ff6b6b")
const C_GOOD := Color("#5dff7a")

var goal_box: VBoxContainer
var goal_title: Label
var goal_rows: VBoxContainer
var tide_bar: ProgressBar
var tide_label: Label
var inv_strip: HBoxContainer
var build_bar: HBoxContainer
var build_buttons := {}
var actions: VBoxContainer
var btn_build: Button
var btn_rotate: Button
var hint: Label
var toast_label: Label
var toast_t := 0.0
var inspect: PanelContainer
var inspect_body: VBoxContainer
var hub_panel: PanelContainer
var hub_body: VBoxContainer
var menu_panel: PanelContainer
var _inspected = null
var insp_status: Label
var insp_bar: ProgressBar
var insp_bufs: HBoxContainer


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = _make_theme()
	_build()


# ----------------------------------------------------------------------
func _sb(bg: Color, edge: Color, bw: int = 2, pad: int = 4) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.border_color = edge
	s.set_border_width_all(bw)
	s.set_corner_radius_all(0)
	s.set_content_margin_all(pad)
	s.anti_aliasing = false
	return s


func _make_theme() -> Theme:
	var t := Theme.new()
	t.default_font_size = 10
	t.set_stylebox("panel", "PanelContainer", _sb(Color(C_BG, 0.92), C_EDGE))
	t.set_stylebox("normal", "Button", _sb(C_BG2, Color("#4a5688")))
	t.set_stylebox("hover", "Button", _sb(C_BG2.lightened(0.1), Color("#6a78b0")))
	t.set_stylebox("pressed", "Button", _sb(Color("#2d6e78"), C_EDGE))
	t.set_stylebox("disabled", "Button", _sb(Color("#191d30"), Color("#2e3452")))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", C_TEXT)
	t.set_color("font_pressed_color", "Button", C_GOLD)
	t.set_color("font_hover_color", "Button", C_TEXT)
	t.set_color("font_disabled_color", "Button", Color("#4e5780"))
	t.set_color("font_color", "Label", C_TEXT)
	t.set_constant("separation", "HBoxContainer", 3)
	t.set_constant("separation", "VBoxContainer", 2)
	var bg := _sb(Color("#0c1020"), Color("#2e3452"), 1, 0)
	var fill := _sb(C_EDGE, C_EDGE, 0, 0)
	t.set_stylebox("background", "ProgressBar", bg)
	t.set_stylebox("fill", "ProgressBar", fill)
	return t


func _label(text: String, size: int = 10, col: Color = C_TEXT) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return l


func _icon(tex: Texture2D, sz: Vector2) -> TextureRect:
	var r := TextureRect.new()
	r.texture = tex
	r.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	r.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	r.custom_minimum_size = sz
	r.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return r


func _button(text: String, cb: Callable, min_size := Vector2(0, 22)) -> Button:
	var b := Button.new()
	b.text = text
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = min_size
	b.pressed.connect(cb)
	return b


func _bar(col: Color, h: int = 4) -> ProgressBar:
	var p := ProgressBar.new()
	p.show_percentage = false
	p.custom_minimum_size = Vector2(0, h)
	p.max_value = 1.0
	p.step = 0.0
	p.add_theme_stylebox_override("fill", _sb(col, col, 0, 0))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return p


func _panel() -> PanelContainer:
	var p := PanelContainer.new()
	p.mouse_filter = Control.MOUSE_FILTER_STOP
	return p


# ----------------------------------------------------------------------
func _build() -> void:
	# --- goal panel (top-left), tap to open the hub
	var gp := _panel()
	gp.position = Vector2(6, 6)
	gp.custom_minimum_size = Vector2(150, 0)
	add_child(gp)
	goal_box = VBoxContainer.new()
	gp.add_child(goal_box)
	goal_title = _label("", 10, C_GOLD)
	goal_box.add_child(goal_title)
	goal_rows = VBoxContainer.new()
	goal_box.add_child(goal_rows)
	goal_box.add_child(_button("OPEN HUB", open_hub, Vector2(0, 18)))

	# --- tide panel (top-right)
	var tp := _panel()
	tp.anchor_left = 1.0
	tp.anchor_right = 1.0
	tp.offset_left = -136
	tp.offset_right = -6
	tp.offset_top = 6
	add_child(tp)
	var tv := VBoxContainer.new()
	tp.add_child(tv)
	var th := HBoxContainer.new()
	tv.add_child(th)
	th.add_child(_label("TIDE", 10, Color("#7ff0ff")))
	tide_label = _label("", 9, C_DIM)
	tide_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tide_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	th.add_child(tide_label)
	tide_bar = _bar(Color("#43c0c8"), 6)
	tv.add_child(tide_bar)
	tv.add_child(_button("MENU", _toggle_menu, Vector2(0, 18)))

	# --- inventory strip (top-centre)
	var ic := CenterContainer.new()
	ic.anchor_left = 0.0
	ic.anchor_right = 1.0
	ic.offset_top = 6
	ic.offset_bottom = 30
	ic.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(ic)
	var ip := _panel()
	ip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ic.add_child(ip)
	inv_strip = HBoxContainer.new()
	ip.add_child(inv_strip)

	# --- toast
	toast_label = _label("", 11, C_GOLD)
	toast_label.anchor_left = 0.0
	toast_label.anchor_right = 1.0
	toast_label.offset_top = 40
	toast_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	toast_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	toast_label.add_theme_color_override("font_outline_color", Color("#0c1020"))
	toast_label.add_theme_constant_override("outline_size", 4)
	add_child(toast_label)

	# --- build bar (bottom-centre)
	var bc := CenterContainer.new()
	bc.anchor_top = 1.0
	bc.anchor_bottom = 1.0
	bc.anchor_right = 1.0
	bc.offset_top = -58
	bc.offset_bottom = -4
	bc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bc)
	var bp := _panel()
	bc.add_child(bp)
	build_bar = HBoxContainer.new()
	bp.add_child(build_bar)

	hint = _label("", 10, C_TEXT)
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.anchor_right = 1.0
	hint.offset_top = -76
	hint.offset_bottom = -62
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_outline_color", Color("#0c1020"))
	hint.add_theme_constant_override("outline_size", 4)
	add_child(hint)

	# --- action column (bottom-right)
	actions = VBoxContainer.new()
	actions.anchor_left = 1.0
	actions.anchor_right = 1.0
	actions.anchor_top = 1.0
	actions.anchor_bottom = 1.0
	actions.offset_left = -66
	actions.offset_right = -6
	actions.offset_top = -130
	actions.offset_bottom = -64
	actions.alignment = BoxContainer.ALIGNMENT_END
	add_child(actions)
	btn_build = _button("BUILD", func(): game.confirm_ghost(), Vector2(60, 26))
	btn_build.add_theme_color_override("font_color", C_GOOD)
	actions.add_child(btn_build)
	btn_rotate = _button("ROTATE", func(): game.rotate_build(), Vector2(60, 26))
	actions.add_child(btn_rotate)
	actions.add_child(_button("DONE", func(): game.set_mode("none"), Vector2(60, 26)))
	actions.visible = false

	# --- inspector (right)
	inspect = _panel()
	inspect.anchor_left = 1.0
	inspect.anchor_right = 1.0
	inspect.offset_left = -176
	inspect.offset_right = -6
	inspect.offset_top = 70
	add_child(inspect)
	inspect_body = VBoxContainer.new()
	inspect.add_child(inspect_body)
	inspect.visible = false

	# --- hub panel (modal centre)
	hub_panel = _panel()
	hub_panel.anchor_left = 0.5
	hub_panel.anchor_right = 0.5
	hub_panel.anchor_top = 0.5
	hub_panel.anchor_bottom = 0.5
	hub_panel.offset_left = -160
	hub_panel.offset_right = 160
	hub_panel.offset_top = -120
	hub_panel.offset_bottom = 120
	add_child(hub_panel)
	hub_body = VBoxContainer.new()
	hub_panel.add_child(hub_body)
	hub_panel.visible = false

	# --- menu
	menu_panel = _panel()
	menu_panel.anchor_left = 0.5
	menu_panel.anchor_right = 0.5
	menu_panel.anchor_top = 0.5
	menu_panel.anchor_bottom = 0.5
	menu_panel.offset_left = -90
	menu_panel.offset_right = 90
	menu_panel.offset_top = -70
	menu_panel.offset_bottom = 70
	add_child(menu_panel)
	var mv := VBoxContainer.new()
	menu_panel.add_child(mv)
	mv.add_child(_label("TIDEWATER  v0.1", 12, C_GOLD))
	mv.add_child(_label("Drag: pan   Pinch: zoom\nBelts: drag a line\nTwo fingers: pan while building", 9, C_DIM))
	mv.add_child(_button("SAVE GAME", func():
		game.save_game()
		toast("Saved.")
		menu_panel.visible = false, Vector2(0, 22)))
	mv.add_child(_button("NEW ISLAND (erases save)", func():
		menu_panel.visible = false
		game.reset_game(), Vector2(0, 22)))
	mv.add_child(_button("CLOSE", func(): menu_panel.visible = false, Vector2(0, 22)))
	menu_panel.visible = false


# ----------------------------------------------------------------------
func rebuild() -> void:
	for c in build_bar.get_children():
		c.queue_free()
	build_buttons.clear()
	for k in Data.BUILD_ORDER:
		var info: Dictionary = Data.BUILDINGS[k]
		var b := Button.new()
		b.focus_mode = Control.FOCUS_NONE
		b.toggle_mode = true
		b.custom_minimum_size = Vector2(56, 44)
		var v := VBoxContainer.new()
		v.mouse_filter = Control.MOUSE_FILTER_IGNORE
		v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		v.offset_top = 2
		b.add_child(v)
		var tex: Texture2D
		if k == "belt":
			tex = game.tex_belt[0][1][0]
		else:
			tex = game.tex_buildings[k]["tex"]
		v.add_child(_icon(tex, Vector2(52, 28)))
		var locked: bool = not game.unlocked(k)
		var nm := _label(info["name"] if not locked else "TIER %d" % info["tier"], 8, C_TEXT if not locked else C_DIM)
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		v.add_child(nm)
		b.disabled = locked
		if locked:
			b.modulate = Color(0.55, 0.55, 0.65)
		b.pressed.connect(_on_build_button.bind(k))
		build_bar.add_child(b)
		build_buttons[k] = b
	var d := Button.new()
	d.focus_mode = Control.FOCUS_NONE
	d.toggle_mode = true
	d.custom_minimum_size = Vector2(56, 44)
	var dv := VBoxContainer.new()
	dv.mouse_filter = Control.MOUSE_FILTER_IGNORE
	dv.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dv.offset_top = 2
	d.add_child(dv)
	dv.add_child(_icon(game.tex_ui["demolish"], Vector2(52, 28)))
	var dl := _label("Demolish", 8)
	dl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	dv.add_child(dl)
	d.pressed.connect(_on_demolish)
	build_bar.add_child(d)
	build_buttons["demolish"] = d
	update_mode()
	refresh()
	if hub_panel.visible:
		open_hub()


func _on_build_button(k: String) -> void:
	if game.mode == "build" and game.build_kind == k:
		game.set_mode("none")
	else:
		game.set_mode("build", k)


func _on_demolish() -> void:
	if game.mode == "demolish":
		game.set_mode("none")
	else:
		game.set_mode("demolish")


func update_mode() -> void:
	for k in build_buttons:
		var b: Button = build_buttons[k]
		var on: bool = (game.mode == "build" and game.build_kind == k) or (game.mode == "demolish" and k == "demolish")
		b.set_pressed_no_signal(on)
	actions.visible = game.mode != "none"
	btn_build.visible = game.mode == "build" and game.build_kind != "belt"
	btn_rotate.visible = game.mode == "build"
	match game.mode:
		"build":
			var info: Dictionary = Data.BUILDINGS[game.build_kind]
			set_hint("%s — %s  Cost: %s" % [info["name"], info["desc"], game.cost_text(info["cost"])])
		"demolish":
			set_hint("Tap a building, belt, plant or rock to remove it (full refund).")
		_:
			set_hint("")


func set_hint(text: String, err: bool = false) -> void:
	hint.text = text
	hint.add_theme_color_override("font_color", C_BAD if err else C_TEXT)


func toast(text: String, err: bool = false) -> void:
	toast_label.text = text
	toast_label.add_theme_color_override("font_color", C_BAD if err else C_GOLD)
	toast_t = 3.5
	toast_label.modulate.a = 1.0


func _process(dt: float) -> void:
	if toast_t > 0.0:
		toast_t -= dt
		toast_label.modulate.a = clampf(toast_t / 0.6, 0.0, 1.0)


func close_panels() -> bool:
	var any := hub_panel.visible or menu_panel.visible or inspect.visible
	hub_panel.visible = false
	menu_panel.visible = false
	if inspect.visible:
		hide_inspect()
		game.selected = null
	return any


func _toggle_menu() -> void:
	menu_panel.visible = not menu_panel.visible


# ----------------------------------------------------------------------
func refresh() -> void:
	if game == null or game.hub == null:
		return
	# goals
	var g: Dictionary = game.current_goal()
	for c in goal_rows.get_children():
		c.queue_free()
	if g.is_empty():
		goal_title.text = "ALL TIERS COMPLETE"
		goal_rows.add_child(_label("More coming next build!", 9, C_DIM))
	else:
		goal_title.text = "TIER %d  %s" % [game.tier, g["name"].to_upper()]
		for k in g["goal"]:
			var need: int = g["goal"][k]
			var have: int = int(game.inventory.get(k, 0))
			var row := HBoxContainer.new()
			row.add_child(_icon(game.tex_items[k], Vector2(14, 12)))
			var l := _label("%s  %d/%d" % [Data.item_name(k), mini(have, need), need], 9,
				C_GOOD if have >= need else C_TEXT)
			l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			row.add_child(l)
			goal_rows.add_child(row)
			var bar := _bar(C_GOOD if have >= need else C_GOLD, 3)
			bar.value = clampf(float(have) / need, 0.0, 1.0)
			goal_rows.add_child(bar)
		if game.can_launch():
			goal_rows.add_child(_label("READY! Open hub to launch", 9, C_GOOD))
	# tide
	tide_bar.value = game.tide
	var phase := fmod(game.time, Data.TIDE_PERIOD) / Data.TIDE_PERIOD
	var to_high := fposmod(0.5 - phase, 1.0) * Data.TIDE_PERIOD
	var to_low := fposmod(1.0 - phase, 1.0) * Data.TIDE_PERIOD
	if phase < 0.5:
		tide_label.text = "rising - high in %s" % _mmss(to_high)
	else:
		tide_label.text = "falling - low in %s" % _mmss(to_low)
	# inventory strip
	for c in inv_strip.get_children():
		c.queue_free()
	var shown := 0
	for k in Data.ITEM_ORDER:
		var n: int = int(game.inventory.get(k, 0))
		if n <= 0:
			continue
		inv_strip.add_child(_icon(game.tex_items[k], Vector2(14, 12)))
		inv_strip.add_child(_label(str(n) + " ", 10))
		shown += 1
	if shown == 0:
		inv_strip.add_child(_label("Hub storage empty", 9, C_DIM))
	if inspect.visible and _inspected != null and is_instance_valid(_inspected):
		_update_inspect(_inspected)
	if game.mode == "build" and game.build_kind != "belt":
		btn_build.disabled = game.ghost_cell == null or not game.can_place(game.build_kind, game.ghost_cell)["ok"]


func _mmss(s: float) -> String:
	return "%d:%02d" % [int(s) / 60, int(s) % 60]


# ----------------------------------------------------------------------
func show_inspect(b) -> void:
	_inspected = b
	if b == game.hub:
		hide_inspect()
		open_hub()
		return
	inspect.visible = true
	_fill_inspect(b)


func hide_inspect() -> void:
	inspect.visible = false
	_inspected = null


const STATUS_TEXT := {
	"working": ["Working", Color("#5dff7a")],
	"idle": ["Waiting for input", Color("#ffd23f")],
	"blocked": ["Output blocked - add a belt", Color("#ff6b6b")],
	"flooded": ["Flooded - waiting for low tide", Color("#4dc9ff")],
	"norecipe": ["Pick a recipe", Color("#ffd23f")],
	"dry": ["Dry - needs the tide to come in", Color("#ffd23f")],
}


func _fill_inspect(b) -> void:
	for c in inspect_body.get_children():
		c.queue_free()
	var info: Dictionary = Data.BUILDINGS[b.kind]
	var top := HBoxContainer.new()
	var title := _label(info["name"].to_upper(), 11, C_GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	top.add_child(_button("X", func():
		hide_inspect()
		game.selected = null, Vector2(20, 18)))
	inspect_body.add_child(top)
	insp_status = _label("", 9)
	inspect_body.add_child(insp_status)
	insp_bar = _bar(C_EDGE, 4)
	inspect_body.add_child(insp_bar)
	if b.kind == "miner" or b.kind == "harvester":
		var nk = game.nodes.get(b.cell)
		if nk != null:
			var it: String = Data.NODES[nk]["item"]
			var row := HBoxContainer.new()
			row.add_child(_label("Extracts", 9, C_DIM))
			row.add_child(_icon(game.tex_items[it], Vector2(14, 12)))
			row.add_child(_label("%s  %.0f/min" % [Data.item_name(it), 60.0 / Data.SPEED[b.kind]], 9))
			inspect_body.add_child(row)
	if b.kind == "smelter" or b.kind == "constructor":
		inspect_body.add_child(_label("RECIPE", 9, C_DIM))
		for rid in Data.recipes_for(b.kind, game.tier):
			var r: Dictionary = Data.RECIPES[rid]
			var btn := Button.new()
			btn.focus_mode = Control.FOCUS_NONE
			btn.toggle_mode = true
			btn.button_pressed = b.recipe == rid
			btn.custom_minimum_size = Vector2(0, 20)
			btn.pressed.connect(func():
				b.set_recipe(rid)
				_fill_inspect(b))
			var row := HBoxContainer.new()
			row.mouse_filter = Control.MOUSE_FILTER_IGNORE
			row.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			row.offset_left = 4
			for it in r["in"]:
				row.add_child(_label(str(r["in"][it]), 9))
				row.add_child(_icon(game.tex_items[it], Vector2(12, 12)))
			row.add_child(_label(">", 9, C_DIM))
			for it in r["out"]:
				row.add_child(_label(str(r["out"][it]), 9))
				row.add_child(_icon(game.tex_items[it], Vector2(12, 12)))
			row.add_child(_label(" %s  %.0fs" % [Data.item_name(r["out"].keys()[0]), r["time"]], 8, C_DIM))
			btn.add_child(row)
			inspect_body.add_child(btn)
	insp_bufs = HBoxContainer.new()
	inspect_body.add_child(insp_bufs)
	var acts := HBoxContainer.new()
	acts.add_child(_button("ROTATE", func():
		b.dir = (b.dir + 1) % 4
		game._refresh_belts_near(b.footprint() + b.output_cells()), Vector2(70, 20)))
	var dem := _button("REMOVE", func():
		game.remove_building(b), Vector2(70, 20))
	dem.add_theme_color_override("font_color", C_BAD)
	acts.add_child(dem)
	inspect_body.add_child(acts)
	_update_inspect(b)


func _update_inspect(b) -> void:
	var st: Array = STATUS_TEXT.get(b.status, [b.status, C_TEXT])
	insp_status.text = st[0]
	insp_status.add_theme_color_override("font_color", st[1])
	insp_bar.value = clampf(b.progress, 0.0, 1.0)
	for c in insp_bufs.get_children():
		c.queue_free()
	if b.inbuf.size() > 0:
		insp_bufs.add_child(_label("In:", 9, C_DIM))
	for it in b.inbuf:
		insp_bufs.add_child(_icon(game.tex_items[it], Vector2(12, 12)))
		insp_bufs.add_child(_label(str(b.inbuf[it]), 9))
	if b.outbuf.size() > 0:
		insp_bufs.add_child(_label("  Out:", 9, C_DIM))
	for it in b.outbuf:
		insp_bufs.add_child(_icon(game.tex_items[it], Vector2(12, 12)))
		insp_bufs.add_child(_label(str(b.outbuf[it]), 9))


# ----------------------------------------------------------------------
func open_hub() -> void:
	for c in hub_body.get_children():
		c.queue_free()
	hub_panel.visible = true
	var top := HBoxContainer.new()
	var t := _label("TIDE HUB  -  SHIPMENTS", 12, C_GOLD)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(_button("X", func(): hub_panel.visible = false, Vector2(22, 18)))
	hub_body.add_child(top)
	var g: Dictionary = game.current_goal()
	if g.is_empty():
		hub_body.add_child(_label("Every tier shipped. Tide Turbines and power\narrive in the next build!", 10, C_TEXT))
	else:
		hub_body.add_child(_label("TIER %d: %s" % [game.tier, g["name"]], 11, C_TEXT))
		hub_body.add_child(_label("Deliver by belt into the hub, then launch:", 9, C_DIM))
		for k in g["goal"]:
			var need: int = g["goal"][k]
			var have: int = int(game.inventory.get(k, 0))
			var row := HBoxContainer.new()
			row.add_child(_icon(game.tex_items[k], Vector2(18, 16)))
			var l := _label("%s   %d / %d" % [Data.item_name(k), have, need], 10, C_GOOD if have >= need else C_TEXT)
			row.add_child(l)
			hub_body.add_child(row)
		hub_body.add_child(_label("Unlocks: " + g["unlocks"], 9, Color("#7ff0ff")))
		var lb := _button("LAUNCH SHIPMENT", func():
			game.launch()
			open_hub(), Vector2(0, 26))
		lb.disabled = not game.can_launch()
		lb.add_theme_color_override("font_color", C_GOOD)
		hub_body.add_child(lb)
	hub_body.add_child(_label("STORAGE", 9, C_DIM))
	var grid := GridContainer.new()
	grid.columns = 6
	for k in Data.ITEM_ORDER:
		grid.add_child(_icon(game.tex_items[k], Vector2(14, 12)))
		grid.add_child(_label(str(int(game.inventory.get(k, 0))) + "  ", 9))
	hub_body.add_child(grid)
