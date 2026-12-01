extends Node
## The machine panel, Satisfactory-style: tap a machine and this opens at the
## bottom of the screen, without moving the view. One row shows what it's doing:
## input -> progress arrow -> output, for the recipe it's actually on (a kiln
## making iron shows ironsand and iron ingots, not copper or clay). Tap an input
## to add from your stores, tap an output to take it. Take all, Move, Remove.

const FX = preload("res://src/v4/factory.gd")
const IL = preload("res://src/v4/island.gd")
const PL = preload("res://src/v4/placer.gd")
const TILE_H := 58.0
const COL_W := 74.0
const ARROW_W := 60.0
const LIGHT_TEAL := Color("#5fb8ad")
const SLOT_BG := Color("#f6f2e8")
const READY_BG := Color("#dcf1ea")

var game
var panel: PanelContainer
var entry = null
var title: Label
var status_dot: Control
var status_pill: PanelContainer
var status: Label            # the pill's word: Working / Waiting / Full / Off
var set_row: HBoxContainer
var set_plates: Button
var set_rods: Button
var flow: HBoxContainer
var pick_row: VBoxContainer     # "MAKES" over one line of chips (no wrapping: it never shifts the slots)
var pick_chips: HBoxContainer
var pick_btns := {}        # out item ("" = Auto) -> Button
var _pick_for = null
var arrow: Control
var time_lbl: Label
var hint: Label
var power_row: HBoxContainer
var power_lbl: Label
var take_all_btn: Button
var move_btn: Button
var remove_btn: Button
var close_btn: Button
var slots := {}            # "in:item" / "out:item" -> [tile button, count label, rate label, name label, badge]
var rebuilds := 0          # how often the slots were rebuilt (tests: a mixed feed mustn't flicker)
var _layout_key := ""
var _t := 0.0
var _prog := 0.0
var _arrow_on := false
var outline: MeshInstance3D
var outline_mat: ShaderMaterial


func setup(g) -> void:
	game = g
	panel = PanelContainer.new()
	var ss: StyleBoxFlat = game._soft(Color(1, 1, 1, 0.96), 20, 8)
	ss.set_content_margin_all(12)
	panel.add_theme_stylebox_override("panel", ss)
	panel.anchor_top = 1.0
	panel.anchor_bottom = 1.0
	panel.anchor_right = 1.0
	panel.offset_left = game.EDGE
	panel.offset_right = -game.EDGE
	panel.offset_bottom = -(game.bar_top + 8)
	panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	panel.visible = false
	game.ui.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 10)
	panel.add_child(v)
	# name, a status pill, close
	var head := _row(8)
	status_dot = Control.new()
	status_dot.custom_minimum_size = Vector2(10, 10)
	status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_dot.draw.connect(func():
		status_dot.draw_circle(Vector2(5, 5), 5.0, status_dot.get_meta("col", Color("#b8c0c0"))))
	status_pill = PanelContainer.new()
	status_pill.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_pill.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var pill_row := _row(5)
	pill_row.add_child(status_dot)
	status = game._t("strong")
	pill_row.add_child(status)
	status_pill.add_child(pill_row)
	title = game._t("title")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	title.clip_text = true
	head.add_child(title)
	head.add_child(status_pill)
	close_btn = game._round_button(32, game.placer._ic_x, close)
	head.add_child(close_btn)
	v.add_child(head)
	# the Press: plates or rods
	set_row = _row(6)
	var mk: Label = game._t("caption", "MAKES")
	set_row.add_child(mk)
	set_plates = _seg_button("Plates", "plates")
	set_rods = _seg_button("Rods", "rods")
	set_row.add_child(set_plates)
	set_row.add_child(set_rods)
	v.add_child(set_row)
	# the others with more than one recipe: Auto, or pick one
	pick_row = VBoxContainer.new()
	pick_row.add_theme_constant_override("separation", 4)
	pick_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	pick_row.add_child(game._t("caption", "MAKES"))
	pick_chips = _row(6)
	pick_row.add_child(pick_chips)
	v.add_child(pick_row)
	# input -> progress -> output
	flow = _row(6)
	flow.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_child(flow)
	var ac := VBoxContainer.new()
	ac.add_theme_constant_override("separation", 2)
	ac.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow = Control.new()
	arrow.custom_minimum_size = Vector2(ARROW_W, TILE_H)
	arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	arrow.draw.connect(_draw_arrow)
	ac.add_child(arrow)
	time_lbl = game._t("caption")
	time_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ac.add_child(time_lbl)
	ac.set_meta("arrow", true)
	flow.add_child(ac)
	# one short line, only when it isn't simply working
	hint = game._t("small")
	hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.custom_minimum_size = Vector2(260, 0)
	v.add_child(hint)
	# power
	power_row = _row(5)
	power_row.alignment = BoxContainer.ALIGNMENT_CENTER
	var bolt := Control.new()
	bolt.custom_minimum_size = Vector2(12, 14)
	bolt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bolt.draw.connect(func(): game._draw_bolt(bolt, Vector2(6, 7), 6.0))
	power_row.add_child(bolt)
	power_lbl = game._t("small")
	power_row.add_child(power_lbl)
	v.add_child(power_row)
	# Take all and Move on the left, Remove well away on the right
	var foot := _row(8)
	take_all_btn = game._menu_button("Take all", game.TEAL, Color("#e6f4f0"))
	take_all_btn.pressed.connect(_take_all)
	foot.add_child(take_all_btn)
	move_btn = game._menu_button("Move", game.TEAL, Color("#eef3f1"))
	move_btn.pressed.connect(_move)
	foot.add_child(move_btn)
	var gap := Control.new()
	gap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	foot.add_child(gap)
	remove_btn = game._menu_button("Remove", Color("#b0564e"), Color("#fbf0ec"))
	remove_btn.pressed.connect(_remove)
	foot.add_child(remove_btn)
	v.add_child(foot)
	# the ground outline that marks which machine this is
	outline = MeshInstance3D.new()
	outline.mesh = PlaneMesh.new()
	outline_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = PL.OUTLINE_SHADER
	outline_mat.shader = sh
	outline_mat.set_shader_parameter("tint", Color("#5fd3c0"))
	outline.material_override = outline_mat
	outline.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	outline.visible = false
	game.world.add_child(outline)


func _row(sep: int) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	return h


func _seg_button(text: String, value: String) -> Button:
	var b: Button = game._menu_button(text, game.TEAL, Color("#eef3f1"))
	b.custom_minimum_size = Vector2(0, 30)
	b.toggle_mode = true
	b.add_theme_stylebox_override("pressed", game._soft(Color("#bfe6dc"), 12, 1))
	b.add_theme_stylebox_override("hover_pressed", game._soft(Color("#bfe6dc"), 12, 1))
	b.pressed.connect(func():
		if entry != null and game.factory.state(entry)["set"] != value:
			game.factory.cycle_setting(entry)
			game._changed()
		refresh(true))
	return b


func is_open() -> bool:
	return panel.visible and entry != null


## Open on a machine. The view stays exactly where it is.
func open(e: Dictionary) -> void:
	game._close_overlays("machine")
	game._deselect()
	entry = e
	_layout_key = ""
	panel.visible = true
	if game.view_slider_box:
		game.view_slider_box.visible = false   # it would poke through the panel
	var f: Array = PL.FOOT[e["key"]]
	(outline.mesh as PlaneMesh).size = f[0] + Vector2(0.3, 0.3)
	outline_mat.set_shader_parameter("half_size", f[0] * 0.5 + Vector2(0.07, 0.07))
	outline.position = Vector3(e["pos"].x, e["y"] + 0.04, e["pos"].y)
	outline.rotation = Vector3(0, -e["rot"], 0)
	outline.visible = true
	refresh(true)


func close() -> void:
	if not panel.visible and entry == null:
		return
	panel.visible = false
	entry = null
	outline.visible = false
	if game.view_slider_box and game.dock and game.dock.visible and game.drawer_open == "":
		game.view_slider_box.visible = true


func _process(dt: float) -> void:
	if not is_open():
		return
	if not game.placed.has(entry):
		close()
		return
	_t -= dt
	if _t <= 0.0:
		_t = 0.15
		refresh(false)
	else:
		_prog = game.factory.progress(entry) if game.factory.is_machine(entry) or game.factory.is_burner(entry) else 0.0
		arrow.queue_redraw()


## Rebuild the tiles only when which items it shows changes (in recipe order, so
## they never swap places); otherwise just update the numbers.
func refresh(force: bool) -> void:
	if entry == null:
		return
	var e: Dictionary = entry
	var fac = game.factory
	var mach: bool = fac.is_machine(e)
	title.text = game.NAMES.get(e["key"], e["key"].capitalize())
	set_row.visible = e["key"] == "constructor"
	_refresh_picks(e, force)
	flow.visible = mach
	take_all_btn.visible = mach
	status_pill.visible = mach
	remove_btn.visible = not (e["key"] in PL.KEEP)
	if fac.is_burner(e):
		_refresh_burner(e, force)
		return
	if not mach:
		# the Tide Mill: what it makes and what's being used
		hint.visible = true
		hint.text = fac.mill_text(e) + ". More power the higher the tide."
		power_row.visible = false
		return
	var st: String = fac.state_of(e)
	var col: Color = game.STATE_COLS.get(st, Color("#b8c0c0"))
	status.text = {"working": "Working", "waiting": "Waiting", "full": "Full", "off": "Off"}.get(st, "Idle")
	status_dot.set_meta("col", col)
	status_dot.queue_redraw()
	if status_pill.get_meta("col", Color.BLACK) != col:
		status_pill.set_meta("col", col)
		var ps: StyleBoxFlat = game._soft(Color(col, 0.16), 11, 0)
		ps.content_margin_left = 9
		ps.content_margin_right = 10
		ps.content_margin_top = 3
		ps.content_margin_bottom = 3
		status_pill.add_theme_stylebox_override("panel", ps)
	if e["key"] == "constructor":
		var cur: String = fac.state(e)["set"]
		set_plates.set_pressed_no_signal(cur == "plates")
		set_rods.set_pressed_no_signal(cur == "rods")
	var ins: Array = fac.input_items(e)
	var outs: Array = fac.output_items(e)
	var key: String = str(e["key"]) + ":" + "|".join(ins) + ">" + "|".join(outs)
	if force or key != _layout_key:
		_layout_key = key
		_rebuild(e, ins, outs)
	var rates: Dictionary = fac.io_rates(e)
	var r = fac.current_recipe(e)
	for it in ins:
		var sl: Array = slots["in:" + it]
		var n: int = fac.in_count(e, it)
		var active: bool = r != null and (r["in"] as Dictionary).has(it)
		(sl[1] as Label).text = str(n)
		(sl[2] as Label).text = _rate(rates["in"][it]) if active and rates["in"].has(it) else ""
		(sl[0] as Control).modulate.a = 1.0 if active or n > 0 else 0.55
		# "+": you have some to add and it has room
		(sl[4] as Control).visible = int(game.inv.get(it, 0)) > 0 and fac.accepts(e, it)
	for it2 in outs:
		var sl2: Array = slots["out:" + it2]
		var n2: int = fac.out_count(e, it2)
		(sl2[1] as Label).text = str(n2)
		var made_now: bool = rates["out"].has(it2) and (r == null or (r["out"] as Dictionary).has(it2))
		(sl2[2] as Label).text = _rate(rates["out"][it2]) if made_now else ""
		_set_ready(sl2[0], n2 > 0)
		(sl2[0] as Control).modulate.a = 1.0 if made_now or n2 > 0 else 0.55
	_prog = fac.progress(e)
	_arrow_on = st == "working"
	arrow.queue_redraw()
	time_lbl.text = _time_text(e)
	hint.text = _hint(e, st)
	hint.visible = hint.text != ""
	var pw: String = fac.power_text(e)
	power_lbl.text = pw
	power_row.visible = pw != ""
	var m: Dictionary = fac.state(e)
	var held: bool = not m["out"].is_empty()
	for it3 in m["in"]:
		held = held or int(m["in"][it3]) > 0
	take_all_btn.disabled = not held   # what's waiting in its slots (a running craft isn't)


func _refresh_picks(e: Dictionary, force: bool) -> void:
	var fac = game.factory
	var opts: Array = fac.pickable(e) if fac.is_machine(e) and e["key"] != "constructor" else []
	pick_row.visible = opts.size() > 1
	if not pick_row.visible:
		return
	if force or _pick_for != e or pick_btns.size() != opts.size() + 1:
		_pick_for = e
		for c in pick_chips.get_children():
			pick_chips.remove_child(c)
			c.queue_free()
		pick_btns.clear()
		var keys := [""]
		for r in opts:
			keys.append((r["out"] as Dictionary).keys()[0])
		for k in keys:
			var b: Button = game._menu_button("Auto" if k == "" else str(FX.ITEMS[k][0]).split(" ")[0], game.TEAL, Color("#eef3f1"))
			b.custom_minimum_size = Vector2(0, 30)
			b.toggle_mode = true
			b.add_theme_stylebox_override("pressed", game._soft(Color("#bfe6dc"), 12, 1))
			b.add_theme_stylebox_override("hover_pressed", game._soft(Color("#bfe6dc"), 12, 1))
			b.pressed.connect(func():
				if entry != null:
					game.factory.set_pick(entry, k)
					game._toast("Makes whatever comes in" if k == "" else "Makes only " + FX.ITEMS[k][0].to_lower())
					game._changed()
				refresh(true))
			pick_chips.add_child(b)
			pick_btns[k] = b
	var cur: String = str(fac.state(e).get("pick", ""))
	for k2 in pick_btns:
		(pick_btns[k2] as Button).set_pressed_no_signal(k2 == cur)


func _refresh_burner(e: Dictionary, force: bool) -> void:
	var fac = game.factory
	set_row.visible = false
	pick_row.visible = false
	flow.visible = true
	status_pill.visible = true
	take_all_btn.visible = true
	power_row.visible = false
	var st: String = fac.state_of(e)
	var col: Color = game.STATE_COLS.get(st, Color("#b8c0c0"))
	status.text = {"working": "Burning", "waiting": "Ready", "off": "Out of wood"}.get(st, "Ready")
	status_dot.set_meta("col", col)
	status_dot.queue_redraw()
	if status_pill.get_meta("col", Color.BLACK) != col:
		status_pill.set_meta("col", col)
		var ps: StyleBoxFlat = game._soft(Color(col, 0.16), 11, 0)
		ps.content_margin_left = 9
		ps.content_margin_right = 10
		ps.content_margin_top = 3
		ps.content_margin_bottom = 3
		status_pill.add_theme_stylebox_override("panel", ps)
	if force or _layout_key != "burner":
		_layout_key = "burner"
		rebuilds += 1
		for c in flow.get_children():
			if not c.has_meta("arrow"):
				flow.remove_child(c)
				c.queue_free()
		slots.clear()
		var t := _tile("wood", COL_W, false)
		t[0].pressed.connect(_fill.bind("wood"))
		flow.add_child(t[5])
		flow.move_child(t[5], 0)
		slots["in:wood"] = t
		var col2 := VBoxContainer.new()
		col2.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var card := PanelContainer.new()
		card.custom_minimum_size = Vector2(COL_W, TILE_H)
		card.mouse_filter = Control.MOUSE_FILTER_IGNORE
		card.add_theme_stylebox_override("panel", game._soft(Color("#fff1d6"), 12, 0))
		var l: Label = game._t("strong", "%d\nPOWER" % int(FX.BURNER_POWER))
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		card.add_child(l)
		col2.add_child(card)
		flow.add_child(col2)
	var sl: Array = slots["in:wood"]
	(sl[1] as Label).text = str(fac.in_count(e, "wood"))
	(sl[2] as Label).text = "6/min" if st == "working" else ""
	(sl[4] as Control).visible = int(game.inv.get("wood", 0)) > 0 and fac.accepts(e, "wood")
	_prog = fac.progress(e)
	_arrow_on = st == "working"
	arrow.queue_redraw()
	time_lbl.text = "%d s a log" % int(FX.BURN_TIME)
	hint.text = fac.status_of(e) + ". " + fac.burner_text(e) if st != "working" else fac.burner_text(e)
	hint.visible = true
	take_all_btn.disabled = fac.in_count(e, "wood") <= 0


func _rate(per_min: float) -> String:
	if absf(per_min - roundf(per_min)) < 0.05:
		return "%d/min" % int(roundf(per_min))
	return "%.1f/min" % per_min


## Seconds per item at the current speed, under the arrow.
func _time_text(e: Dictionary) -> String:
	var fac = game.factory
	var mult: float = fac.shown_speed(e)
	match e["key"]:
		"miner":
			var nd = fac.node_under(e)
			if nd == null:
				return ""
			return "%.1f s" % ((FX.RICH_TIME if nd["rich"] else FX.DRILL_TIME) / mult)
		"woodcutter":
			var n: int = fac.trees_near(e)
			return ("%.1f s" % (FX.WOODCUT_TIME / minf(1.0, n / 4.0) / mult)) if n > 0 else ""
	var r = fac.current_recipe(e)
	return ("%.1f s" % (float(r["time"]) / mult)) if r != null else ""


## One plain line when it isn't simply working.
func _hint(e: Dictionary, st: String) -> String:
	var fac = game.factory
	match st:
		"working":
			return ""
		"off":
			return fac.status_of(e)
		"full":
			return "Output full. Tap it to take, or run a conveyor from its output."
	var r = fac.current_recipe(e)
	if r == null:
		return fac.status_of(e)
	var need := []
	var have := false
	for it in r["in"]:
		need.append(FX.ITEMS[it][0].to_lower())
		have = have or int(game.inv.get(it, 0)) > 0
	return "Needs %s.%s" % [" and ".join(need), " Tap it to add some from your stores." if have else " Bring it by conveyor."]


func _rebuild(e: Dictionary, ins: Array, outs: Array) -> void:
	rebuilds += 1
	for c in flow.get_children():
		if not c.has_meta("arrow"):
			flow.remove_child(c)
			c.queue_free()
	slots.clear()
	var cols := maxi(ins.size(), 1) + outs.size()
	var avail: float = game.ui.size.x - 2.0 * game.EDGE - 24.0 - ARROW_W - 6.0 * cols
	var w := clampf(avail / float(cols), 46.0, COL_W)
	var before := 0
	if ins.is_empty():
		# drills and huts: where it comes from, instead of an input slot
		flow.add_child(_source(e, w))
		flow.move_child(flow.get_child(flow.get_child_count() - 1), 0)
		before = 1
	for it in ins:
		var t := _tile(it, w, false)
		t[0].pressed.connect(_fill.bind(it))
		flow.add_child(t[5])
		flow.move_child(t[5], before)
		before += 1
		slots["in:" + it] = t
	for it2 in outs:
		var t2 := _tile(it2, w, true)
		t2[0].pressed.connect(_take.bind(it2))
		flow.add_child(t2[5])
		slots["out:" + it2] = t2


## A slot column: the tile (icon and count; a button), the item's name, its rate.
func _tile(item: String, w: float, is_out: bool) -> Array:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.custom_minimum_size = Vector2(w, 0)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(w, TILE_H)
	for st in ["normal", "hover", "disabled"]:
		b.add_theme_stylebox_override(st, game._soft(SLOT_BG, 12, 0))
	b.add_theme_stylebox_override("pressed", game._soft(Color("#e6f4f0"), 12, 0))
	b.button_down.connect(game._tick)
	b.set_meta("ready", false)
	col.add_child(b)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 1)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var ic: Control = game._item_icon(item, 24)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var cnt: Label = game._t("strong")
	cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cnt)
	# "+" on an input you can add to from your stores
	var badge := Control.new()
	badge.mouse_filter = Control.MOUSE_FILTER_IGNORE
	badge.custom_minimum_size = Vector2(16, 16)
	badge.size = Vector2(16, 16)
	badge.position = Vector2(w - 19, 3)
	badge.visible = false
	badge.draw.connect(func():
		badge.draw_circle(Vector2(8, 8), 8.0, LIGHT_TEAL)
		badge.draw_line(Vector2(4.5, 8), Vector2(11.5, 8), Color.WHITE, 2.0, true)
		badge.draw_line(Vector2(8, 4.5), Vector2(8, 11.5), Color.WHITE, 2.0, true))
	if not is_out:
		b.add_child(badge)
	var nm: Label = game._t("caption", FX.ITEMS[item][0])
	nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	nm.clip_text = true
	nm.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	nm.custom_minimum_size = Vector2(w, 0)
	col.add_child(nm)
	var rate: Label = game._t("caption")
	rate.add_theme_color_override("font_color", game.TEAL)
	rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	col.add_child(rate)
	b.tooltip_text = FX.ITEMS[item][0]
	return [b, cnt, rate, nm, badge, col]


## Outputs with something waiting turn soft green: tap to take.
func _set_ready(b: Button, on: bool) -> void:
	if bool(b.get_meta("ready", false)) == on:
		return
	b.set_meta("ready", on)
	for st in ["normal", "hover", "disabled"]:
		b.add_theme_stylebox_override(st, game._soft(READY_BG if on else SLOT_BG, 12, 0))


## Where a drill or woodcutter gets its things from (not a slot, just a card).
func _source(e: Dictionary, w: float) -> Control:
	var fac = game.factory
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 1)
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var card := PanelContainer.new()
	card.custom_minimum_size = Vector2(w, TILE_H)
	card.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var cs: StyleBoxFlat = game._soft(Color(SLOT_BG, 0.55), 12, 0)
	card.add_theme_stylebox_override("panel", cs)
	var l: Label = game._t("caption")
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	if e["key"] == "miner":
		var nd = fac.node_under(e)
		if nd == null:
			l.text = "NO NODE" if fac.drill_item(e) == "" else "NODE"
		else:
			l.text = "RICH\nNODE" if nd["rich"] else "NODE"
	else:
		var n: int = fac.trees_near(e)
		l.text = "%d TREE%s\nNEARBY" % [n, "" if n == 1 else "S"]
	card.add_child(l)
	col.add_child(card)
	return col


func _draw_arrow() -> void:
	var w := arrow.size.x
	var y := TILE_H * 0.5
	var track := Color(0.2, 0.3, 0.35, 0.14)
	arrow.draw_line(Vector2(3, y), Vector2(w - 9, y), track, 5.0, true)
	if _prog > 0.0:
		arrow.draw_line(Vector2(3, y), Vector2(3 + (w - 12) * _prog, y), LIGHT_TEAL, 5.0, true)
	arrow.draw_colored_polygon(PackedVector2Array([Vector2(w - 12, y - 7), Vector2(w - 1, y), Vector2(w - 12, y + 7)]),
		LIGHT_TEAL if _arrow_on else Color(0.2, 0.3, 0.35, 0.22))


func _fill(item: String) -> void:
	if entry == null:
		return
	var n: int = game.factory.fill_from_stores(entry, item)
	if n > 0:
		game._toast("Put %d %s in" % [n, FX.ITEMS[item][0].to_lower()])
		if game.sound:
			game.sound.play("take", -6.0)
	elif int(game.inv.get(item, 0)) <= 0:
		game._toast("No %s in your stores" % FX.ITEMS[item][0].to_lower())
	else:
		game._toast("It's full")
	refresh(false)


func _take(item: String) -> void:
	if entry == null:
		return
	var got: Dictionary = game.factory.take_out(entry, item)
	if got.is_empty():
		game._toast("Nothing to take yet")
	else:
		var sl: Array = slots.get("out:" + item, [])
		var from: Vector2 = (sl[0] as Control).get_global_rect().get_center() if not sl.is_empty() else panel.get_global_rect().get_center()
		game._fly_items(got, from)
		if game.sound:
			game.sound.play("take", -4.0)
	refresh(false)


func _take_all() -> void:
	if entry == null:
		return
	var got: Dictionary = game.factory.take_all(entry)
	if not got.is_empty():
		game._fly_items(got, take_all_btn.get_global_rect().get_center())
		game._toast("Took " + game._yield_text(got).replace("+", ""))
	refresh(false)


func _move() -> void:
	if entry == null:
		return
	var e: Dictionary = entry
	close()
	game._placing_changed(true)
	game.placer.begin(e["key"], e)


func _remove() -> void:
	if entry == null:
		return
	var e: Dictionary = entry
	close()
	game.remember_unbuild(e)
	game._remove_placed(e, true)
	game._changed()
