extends Node
## The machine panel, Satisfactory-style: tap a machine and this opens at the
## bottom of the screen. Input slots (tap one to fill it from your stores), the
## current item's progress, output slots (tap to take them into your stores),
## rates per minute at the current speed, power, the Press's plates/rods
## switch, Take all, Move and Remove. The machine gets an outline on the ground
## so you can see which one it is.

const FX = preload("res://src/v4/factory.gd")
const IL = preload("res://src/v4/island.gd")
const PL = preload("res://src/v4/placer.gd")
const TILE := Vector2(66, 74)

var game
var panel: PanelContainer
var entry = null
var title: Label
var status_dot: Control
var status: Label
var set_row: HBoxContainer
var set_plates: Button
var set_rods: Button
var io_box: VBoxContainer
var in_line: HBoxContainer
var in_row: HBoxContainer
var out_row: HBoxContainer
var prog_bar: Control
var recipe_lbl: Label
var power_row: HBoxContainer
var power_lbl: Label
var take_all_btn: Button
var move_btn: Button
var remove_btn: Button
var close_btn: Button
var slots := {}            # "in:item" / "out:item" -> [tile button, count label, rate label]
var _layout_key := ""      # which slots exist; rebuilt only when this changes
var _t := 0.0
var _prog := 0.0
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
	v.add_theme_constant_override("separation", 8)
	panel.add_child(v)
	# title row: status dot, name, close
	var head := _row(6)
	status_dot = Control.new()
	status_dot.custom_minimum_size = Vector2(12, 12)
	status_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	status_dot.mouse_filter = Control.MOUSE_FILTER_IGNORE
	status_dot.draw.connect(func():
		status_dot.draw_circle(Vector2(6, 6), 6.0, status_dot.get_meta("col", Color("#b8c0c0")))
		status_dot.draw_circle(Vector2(4.3, 4.3), 1.8, Color(1, 1, 1, 0.5)))
	head.add_child(status_dot)
	title = game._t("title")
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(title)
	close_btn = game._round_button(34, game.placer._ic_x, close)
	head.add_child(close_btn)
	v.add_child(head)
	status = game._t("small")
	status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status.custom_minimum_size = Vector2(280, 0)
	v.add_child(status)
	# the Press: plates or rods
	set_row = _row(6)
	set_row.add_child(game._t("caption", "IRON INTO"))
	set_plates = _seg_button("Plates", "plates")
	set_rods = _seg_button("Rods", "rods")
	set_row.add_child(set_plates)
	set_row.add_child(set_rods)
	v.add_child(set_row)
	# inputs, progress, outputs
	io_box = VBoxContainer.new()
	io_box.add_theme_constant_override("separation", 6)
	v.add_child(io_box)
	in_line = _row(6)
	var inc: Label = game._t("caption", "IN")
	inc.custom_minimum_size = Vector2(30, 0)
	in_line.add_child(inc)
	in_row = _row(6)
	in_line.add_child(in_row)
	io_box.add_child(in_line)
	var pl := _row(8)
	prog_bar = Control.new()
	prog_bar.custom_minimum_size = Vector2(110, 8)
	prog_bar.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	prog_bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	prog_bar.draw.connect(func():
		var r := Rect2(Vector2.ZERO, prog_bar.size)
		prog_bar.draw_rect(r, Color(0.2, 0.3, 0.35, 0.12))
		prog_bar.draw_rect(Rect2(Vector2.ZERO, Vector2(prog_bar.size.x * _prog, prog_bar.size.y)), Color("#5fb8ad")))
	var pad := Control.new()
	pad.custom_minimum_size = Vector2(30, 0)
	pl.add_child(pad)
	pl.add_child(prog_bar)
	recipe_lbl = game._t("small")
	recipe_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	recipe_lbl.clip_text = true
	pl.add_child(recipe_lbl)
	io_box.add_child(pl)
	var out_line := _row(6)
	var outc: Label = game._t("caption", "OUT")
	outc.custom_minimum_size = Vector2(30, 0)
	out_line.add_child(outc)
	out_row = _row(6)
	out_line.add_child(out_row)
	io_box.add_child(out_line)
	# power
	power_row = _row(5)
	var bolt := Control.new()
	bolt.custom_minimum_size = Vector2(12, 14)
	bolt.mouse_filter = Control.MOUSE_FILTER_IGNORE
	bolt.draw.connect(func(): game._draw_bolt(bolt, Vector2(6, 7), 6.0))
	power_row.add_child(bolt)
	power_lbl = game._t("small")
	power_row.add_child(power_lbl)
	v.add_child(power_row)
	# actions: Take all and Move on the left, Remove well away on the right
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
	_bring_into_view.call_deferred()


func close() -> void:
	if not panel.visible and entry == null:
		return
	panel.visible = false
	entry = null
	outline.visible = false
	if game.view_slider_box and game.dock and game.dock.visible and game.drawer_open == "":
		game.view_slider_box.visible = true


## If the machine sits under the panel, glide the view so it shows above it.
func _bring_into_view() -> void:
	if entry == null:
		return
	var p3 := Vector3(entry["pos"].x, entry["y"] + 0.5, entry["pos"].y)
	if game.cam.is_position_behind(p3):
		return
	var sp: Vector2 = game.cam.unproject_position(p3)
	var top := panel.get_global_rect().position.y
	if sp.y > top - 40.0:
		var b: Basis = game.cam.global_transform.basis
		var fwd := Vector3(-b.z.x, 0, -b.z.z).normalized()
		game.target = Vector3(entry["pos"].x, game.pad_y, entry["pos"].y) - fwd * game.cur_dist * 0.22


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
		_prog = game.factory.progress(entry) if game.factory.is_machine(entry) else 0.0
		prog_bar.queue_redraw()


## Rebuild the slots only when which items it handles changes; otherwise just
## update numbers (so a tap never lands on a button that's being replaced).
func refresh(force: bool) -> void:
	if entry == null:
		return
	var e: Dictionary = entry
	var fac = game.factory
	var mach: bool = fac.is_machine(e)
	title.text = game.NAMES.get(e["key"], e["key"].capitalize())
	set_row.visible = e["key"] == "constructor"
	io_box.visible = mach
	take_all_btn.visible = mach
	remove_btn.visible = not (e["key"] in PL.KEEP)
	if not mach:
		# the Tide Mill: what it makes and what's being used
		status_dot.visible = false
		status.text = fac.mill_text(e) + ". More power the higher the tide."
		power_row.visible = false
		return
	status_dot.visible = true
	status_dot.set_meta("col", game.STATE_COLS.get(fac.state_of(e), Color("#b8c0c0")))
	status_dot.queue_redraw()
	status.text = fac.status_of(e)
	if e["key"] == "constructor":
		var cur: String = fac.state(e)["set"]
		set_plates.set_pressed_no_signal(cur == "plates")
		set_rods.set_pressed_no_signal(cur == "rods")
	var ins: Array = fac.input_items(e)
	var outs: Array = fac.output_items(e)
	var key := "|".join(ins) + ">" + "|".join(outs)
	if force or key != _layout_key:
		_layout_key = key
		_rebuild_slots(ins, outs)
	var rates: Dictionary = fac.io_rates(e)
	for it in ins:
		var sl: Array = slots["in:" + it]
		(sl[1] as Label).text = "%d/%d" % [fac.in_count(e, it), FX.IN_MAX]
		(sl[2] as Label).text = ("%d/min" % int(round(rates["in"][it]))) if rates["in"].has(it) else ""
	for it2 in outs:
		var sl2: Array = slots["out:" + it2]
		(sl2[1] as Label).text = "%d/%d" % [fac.out_count(e, it2), FX.OUT_MAX]
		(sl2[2] as Label).text = ("%d/min" % int(round(rates["out"][it2]))) if rates["out"].has(it2) else ""
	in_line.visible = not ins.is_empty()
	_prog = fac.progress(e)
	prog_bar.queue_redraw()
	recipe_lbl.text = _recipe_text(e)
	var pw: String = fac.power_text(e)
	power_lbl.text = pw
	power_row.visible = pw != ""
	var held: Dictionary = fac.contents(e)
	take_all_btn.disabled = held.is_empty()


func _recipe_text(e: Dictionary) -> String:
	var fac = game.factory
	match e["key"]:
		"miner":
			var nd = fac.node_under(e)
			if nd == null:
				return "Not on a node"
			return "%s%s node, every %.1f s" % ["Rich " if nd["rich"] else "", IL.NODE_NAMES[nd["type"]].to_lower(), (FX.RICH_TIME if nd["rich"] else FX.DRILL_TIME) / fac.mult_of(e)]
		"woodcutter":
			var n: int = fac.trees_near(e)
			return "%d trees nearby%s" % [n, (", every %.1f s" % (FX.WOODCUT_TIME / minf(1.0, n / 4.0) / fac.mult_of(e))) if n > 0 else ""]
	var r = fac.current_recipe(e)
	if r == null:
		return ""
	var a := []
	for it in r["in"]:
		a.append("%d %s" % [r["in"][it], FX.ITEMS[it][0].to_lower()])
	var b := []
	for it2 in r["out"]:
		b.append("%d %s" % [r["out"][it2], FX.ITEMS[it2][0].to_lower()])
	return "%s -> %s, %.1f s" % [", ".join(a), ", ".join(b), float(r["time"]) / fac.mult_of(e)]


func _rebuild_slots(ins: Array, outs: Array) -> void:
	for c in in_row.get_children():
		in_row.remove_child(c)
		c.queue_free()
	for c2 in out_row.get_children():
		out_row.remove_child(c2)
		c2.queue_free()
	slots.clear()
	for it in ins:
		var t := _tile(it, "fill")
		t[0].pressed.connect(_fill.bind(it))
		in_row.add_child(t[0])
		slots["in:" + it] = t
	for it2 in outs:
		var t2 := _tile(it2, "take")
		t2[0].pressed.connect(_take.bind(it2))
		out_row.add_child(t2[0])
		slots["out:" + it2] = t2


## A slot: the item's icon, how many are in it, and its rate. A button.
func _tile(item: String, verb: String) -> Array:
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = TILE
	for st in ["normal", "hover"]:
		b.add_theme_stylebox_override(st, game._soft(Color("#f6f2e8"), 12, 0))
	b.add_theme_stylebox_override("pressed", game._soft(Color("#e6f4f0"), 12, 0))
	b.add_theme_stylebox_override("disabled", game._soft(Color("#f6f2e8"), 12, 0))
	b.button_down.connect(game._tick)
	var v := VBoxContainer.new()
	v.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	v.add_theme_constant_override("separation", 0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	b.add_child(v)
	var ic: Control = game._item_icon(item, 24)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	var cnt: Label = game._t("strong")
	cnt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(cnt)
	var rate: Label = game._t("caption")
	rate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(rate)
	b.set_meta("verb", verb)
	b.tooltip_text = FX.ITEMS[item][0]
	return [b, cnt, rate]


func _fill(item: String) -> void:
	if entry == null:
		return
	var n: int = game.factory.fill_from_stores(entry, item)
	if n > 0:
		game._toast("Put %d %s in" % [n, FX.ITEMS[item][0].to_lower()])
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
	game._remove_placed(e, true)
	game._changed()
