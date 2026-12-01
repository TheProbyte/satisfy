extends Node
## Drive shafts: drag from one brass knob (a Tide Mill, a gearbox or a machine)
## to another. A shaft runs straight, or turns once through a gearbox at the
## corner; tap it (or the flip button) to turn the other way. Lifting leaves a
## preview with a handle on each end; nothing is built until the check.
## Shafts ride on posts above the ground, so they cross conveyors freely.

const IL = preload("res://src/v4/island.gd")
const PL = preload("res://src/v4/placer.gd")
const HANDLE_PX := 34.0
const FINGER_PX := 28.0
const SNAP := 0.75
const HEIGHT := 0.34       # shafts ride this far above their machine's base

var game
var active := false
var phase := "idle"        # idle | drawing | edit
var drag := ""             # "" | pending | a | b | pan
var multi := false
var _moved := 0.0
var _down := Vector2.ZERO
var _saved := {}
var a_e = null             # the knob it starts at (an entry)
var b_e = null             # the knob it ends at (null while the finger is in the open)
var b_free := Vector3.ZERO
var flip := false
var pts := []
var state := 0
var why := ""
var cost := {}
var clears := []
var _feel_len := 0

var preview: MeshInstance3D
var preview_mesh: ImmediateMesh
var marks := []
var bar: Control
var close_btn: Button
var flip_btn: Button
var build_btn: Button
var hint: Label
var overlay: Control


func setup(g) -> void:
	game = g
	preview_mesh = ImmediateMesh.new()
	preview = MeshInstance3D.new()
	preview.mesh = preview_mesh
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.vertex_color_use_as_albedo = true
	preview.material_override = mat
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preview.visible = false
	game.world.add_child(preview)
	_build_ui()


# ---------------------------------------------------------------------------
# Geometry (static, shared with the built shafts)
# ---------------------------------------------------------------------------
## Straight, or one right-angle turn (the corner gets a gearbox). Returns
## the waypoints at shaft height.
static func route(a: Vector3, b: Vector3, flip_it: bool) -> Array:
	var y := maxf(a.y, b.y)
	var A := Vector3(a.x, y, a.z)
	var B := Vector3(b.x, y, b.z)
	if absf(A.x - B.x) < 0.06 or absf(A.z - B.z) < 0.06:
		return [A, B]
	var corner := Vector3(A.x, y, B.z) if flip_it else Vector3(B.x, y, A.z)
	return [A, corner, B]


static func length_of(p: Array) -> float:
	var L := 0.0
	for i in range(1, p.size()):
		L += (p[i] - p[i - 1]).length()
	return L


static func obstacles_for(p: Array) -> Array:
	var out := []
	for i in range(1, p.size()):
		var a: Vector3 = p[i - 1]
		var b: Vector3 = p[i]
		var d := Vector2(b.x - a.x, b.z - a.z)
		out.append({"pos": Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5), "half": Vector2(d.length() * 0.5 + 0.06, 0.13),
			"rot": atan2(d.y, d.x), "kind": "shaft", "top": a.y})
	return out


# ---------------------------------------------------------------------------
# Tool
# ---------------------------------------------------------------------------
func begin() -> void:
	active = true
	_discard()
	bar.visible = true
	hint.visible = true
	overlay.visible = true
	_show_knobs(true)
	_refresh_ui()


func end() -> void:
	active = false
	phase = "idle"
	drag = ""
	preview.visible = false
	bar.visible = false
	hint.visible = false
	overlay.visible = false
	_show_knobs(false)
	game._placing_changed(false)


func _discard() -> void:
	phase = "idle"
	drag = ""
	pts = []
	a_e = null
	b_e = null
	flip = false
	preview.visible = false
	_refresh_ui()


func _show_knobs(on: bool) -> void:
	for m in marks:
		m.queue_free()
	marks.clear()
	if not on:
		return
	for e in game.placed:
		if not PL.SOCKETS.has(e["key"]) or not game.socket_room(e):
			continue
		var m := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 0.13
		tm.outer_radius = 0.18
		tm.rings = 16
		tm.ring_segments = 6
		m.mesh = tm
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_color = Color("#ffd166") if e["key"] in ["tidemill", "gearbox"] else Color("#f0c070")
		m.material_override = mat
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		m.position = game.socket_of(e) + Vector3(0, 0.08, 0)
		game.world.add_child(m)
		marks.append(m)


## The knob nearest the ground point p (with room for another shaft), or null.
func _knob_at(p: Vector2, skip) -> Variant:
	var best := maxf(SNAP, FINGER_PX * game._world_per_px())
	var hit = null
	for e in game.placed:
		if e == skip or not PL.SOCKETS.has(e["key"]) or not game.socket_room(e):
			continue
		var s: Vector3 = game.socket_of(e)
		var d := Vector2(s.x, s.z).distance_to(p)
		if d < best:
			best = d
			hit = e
	return hit


func _start_draw(p: Vector2) -> bool:
	var e = _knob_at(p, null)
	if e == null:
		game._toast("Start on a brass knob: a Tide Mill, a gearbox or a machine")
		return false
	a_e = e
	b_e = null
	b_free = game.socket_of(e)
	flip = false
	phase = "drawing"
	drag = "b"
	_recompute()
	return true


func _move_end(which: String, p: Vector2) -> void:
	var other = b_e if which == "a" else a_e
	var e = _knob_at(p, other)
	if which == "a":
		if e != null:
			a_e = e
	else:
		b_e = e
		b_free = Vector3(p.x, game.gy(p.x, p.y) + HEIGHT, p.y)
	_recompute()


## Join two knobs in one go (tests and screenshots).
func draw_between(ea: Dictionary, eb: Dictionary) -> void:
	a_e = ea
	b_e = eb
	flip = false
	phase = "edit"
	_recompute()


func _end_pos() -> Vector3:
	return game.socket_of(b_e) if b_e != null else b_free


func _recompute() -> void:
	pts = []
	if a_e == null:
		_draw_preview()
		_refresh_ui()
		return
	pts = route(game.socket_of(a_e), _end_pos(), flip)
	_validate()
	_draw_preview()
	_refresh_ui()


func flip_corner() -> void:
	if pts.size() == 3:
		flip = not flip
		_recompute()


func _validate() -> void:
	state = 0
	why = ""
	clears = []
	cost = {}
	if b_e == null:
		state = 2
		why = "End on another brass knob"
		return
	var L := length_of(pts)
	if L < 0.4:
		state = 2
		why = "Too short"
		return
	# no shafts over the sea (the ends sit on dry land already)
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var n := int((b - a).length() / 0.25) + 1
		for k in range(1, n):
			var q := a.lerp(b, float(k) / n)
			if game.sample.call(q.x, q.z) < IL.HIGH_WATER + 0.005:
				state = 2
				why = "Shafts can't cross water"
				return
	var mine := obstacles_for(pts)
	for o in game.obstacles:
		if o["kind"] in ["foundation", "belt", "shaft"]:
			continue   # shafts ride above conveyors and other shafts
		var rec = o.get("rec")
		if rec != null and (rec == a_e or rec == b_e):
			continue
		for m in mine:
			if game.placer.obb_overlap(m["pos"], m["half"], m["rot"], o["pos"], o["half"], o["rot"]):
				state = 1
				if o["kind"] == "nature" and not clears.has(rec):
					clears.append(rec)
				break
	cost = game.factory.cost_of_shaft(L)
	var miss: Dictionary = game.factory.missing(cost)
	if not miss.is_empty():
		state = 2
		why = "Needs " + game.factory.cost_text(miss) + " more"


func _draw_preview() -> void:
	preview_mesh.clear_surfaces()
	if pts.size() < 2:
		preview.visible = false
		return
	var cols := [Color(1.0, 0.85, 0.4, 0.75), Color(1.0, 0.75, 0.25, 0.75), Color(1.0, 0.45, 0.4, 0.75)]
	var col: Color = cols[state]
	preview_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		var d := (b - a)
		d.y = 0.0
		var side := d.normalized().cross(Vector3.UP) * 0.07
		var quad := [a + side, a - side, b + side, a - side, b - side, b + side]
		for v in quad:
			preview_mesh.surface_set_color(col)
			preview_mesh.surface_add_vertex(v)
	preview_mesh.surface_end()
	preview.visible = true


func build() -> void:
	if phase != "edit":
		return
	if state == 2:
		game._toast(why)
		return
	var price := cost.duplicate()
	if not game.factory.pay(price):
		game._toast("Needs " + game.factory.cost_text(game.factory.missing(price)) + " more")
		return
	game._clear_many(clears.duplicate())
	var sh: Dictionary = game._build_shaft(a_e, b_e, flip, price)
	game.remember({"t": "shaft", "id": sh["id"], "what": "Drive Shaft"})
	if game.sound:
		game.sound.play("place", -5.0)
	_discard()
	game._changed()
	game._toast("Shaft built")
	if game.desktop and Input.is_key_pressed(KEY_SHIFT):
		_show_knobs(true)
	else:
		end()


# ---------------------------------------------------------------------------
# Input (routed here by the game while active)
# ---------------------------------------------------------------------------
func _ground(screen: Vector2) -> Variant:
	var d: Vector3 = game.cam.project_ray_normal(screen)
	if d.y > -0.04:
		return null
	var h: Vector3 = game._screen_to_ground(screen)
	return Vector2(clampf(h.x, 0.3, game.N - 0.3), clampf(h.z, 0.3, game.N - 0.3))


func _end_screen(which: String) -> Variant:
	if pts.size() < 2:
		return null
	var p: Vector3 = pts[0] if which == "a" else pts[pts.size() - 1]
	if game.cam.is_position_behind(p):
		return null
	return game.cam.unproject_position(p)


func touch_down(screen: Vector2) -> void:
	multi = false
	_moved = 0.0
	_down = screen
	drag = "pending"
	if phase == "edit":
		var ha = _end_screen("a")
		var hb = _end_screen("b")
		var da: float = INF if ha == null else (ha as Vector2).distance_to(screen)
		var db: float = INF if hb == null else (hb as Vector2).distance_to(screen)
		if minf(da, db) < HANDLE_PX:
			drag = "a" if da <= db else "b"
			_saved = {"a": a_e, "b": b_e, "f": b_free}
		else:
			drag = "pan"


func second_finger() -> void:
	if multi:
		return
	multi = true
	if phase == "drawing":
		_discard()
	elif drag == "a" or drag == "b":
		a_e = _saved["a"]
		b_e = _saved["b"]
		b_free = _saved["f"]
		_recompute()
	drag = ""


func touch_drag(screen: Vector2, rel: Vector2) -> void:
	if multi or drag == "":
		return
	_moved += rel.length()
	if drag == "pan":
		game.target += game._pan_by(rel)
		return
	if _moved < 6.0:
		return
	if drag == "pending":
		var g0 = _ground(_down)
		if g0 == null or not _start_draw(g0):
			drag = "pan"
			return
		game._tick()
		_feel_len = 0
	var g = _ground(screen)
	if g != null:
		var was = a_e if drag == "a" else b_e
		_move_end(drag, g)
		var now = a_e if drag == "a" else b_e
		if now != null and now != was:
			game._tick_strong()   # clicked onto a knob
		var L := int(length_of(pts)) if pts.size() > 1 else 0
		if L != _feel_len:
			_feel_len = L
			game._tick()


func touch_up(screen: Vector2) -> void:
	if multi:
		return
	var was := drag
	drag = ""
	if phase == "drawing":
		if b_e == null:
			_discard()
			game._toast("End the shaft on another brass knob")
			return
		phase = "edit"
		_refresh_ui()
		return
	if was == "a" or was == "b":
		_refresh_ui()
		return
	if _moved < 8.0 and phase == "edit" and _near_path(screen):
		flip_corner()


func _near_path(screen: Vector2) -> bool:
	for i in range(1, pts.size()):
		var a: Vector3 = pts[i - 1]
		var b: Vector3 = pts[i]
		if game.cam.is_position_behind(a) or game.cam.is_position_behind(b):
			continue
		var sa: Vector2 = game.cam.unproject_position(a)
		var sb: Vector2 = game.cam.unproject_position(b)
		if Geometry2D.get_closest_point_to_segment(screen, sa, sb).distance_to(screen) < 22.0:
			return true
	return false


func _process(_dt: float) -> void:
	if active and phase != "idle":
		overlay.queue_redraw()


# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------
func _refresh_ui() -> void:
	if bar == null:
		return
	build_btn.visible = phase != "idle"
	flip_btn.visible = phase == "edit" and pts.size() == 3
	build_btn.get_meta("icon").queue_redraw()
	close_btn.get_meta("icon").queue_redraw()
	hint.text = game.say(_hint_text())
	overlay.queue_redraw()


func _hint_text() -> String:
	if phase == "idle":
		return "Drag from a brass knob to another (Tide Mill, gearbox, machines)"
	if state == 2:
		return why
	var price: String = (" - costs " + game.factory.cost_text(cost)) if not cost.is_empty() else ""
	if phase == "drawing":
		return "Lift your finger to check it"
	if state == 1:
		if not clears.is_empty():
			return "Clears %s%s" % [game._clear_summary(clears), price]
		return "Runs past something - you can still build it" + price
	return "Drag the ends to adjust, then tap the check" + price


func _build_ui() -> void:
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_handles)
	overlay.visible = false
	game.ui.add_child(overlay)
	var bp: Array = game._bar_panel()
	bar = bp[0]
	var row: HBoxContainer = bp[1]
	close_btn = game._round_button(44, _ic_close, func():
		if phase == "idle":
			end()
		else:
			_discard())
	row.add_child(close_btn)
	flip_btn = game._round_button(44, game.belt_tool._ic_flip, flip_corner)
	row.add_child(flip_btn)
	build_btn = game._round_button(52, _ic_build, build)
	row.add_child(build_btn)
	hint = game._t("hint")
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -(game.BAR_TOP + 26)
	hint.offset_bottom = -(game.BAR_TOP + 6)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.9))
	hint.add_theme_constant_override("outline_size", 6)
	hint.visible = false
	game.ui.add_child(hint)
	_refresh_ui()


func _draw_handles() -> void:
	if not active or phase == "idle":
		return
	for which in ["a", "b"]:
		var sp = _end_screen(which)
		if sp == null:
			continue
		var linked: bool = (a_e != null) if which == "a" else (b_e != null)
		var col := Color("#d9a441")
		var r := 15.0 if drag == which else 12.0
		overlay.draw_circle(sp, r + 3.0, Color(0.1, 0.2, 0.2, 0.18))
		overlay.draw_circle(sp, r, Color(1, 1, 1, 0.95))
		overlay.draw_arc(sp, r - 1.5, 0.0, TAU, 28, col, 3.0, true)
		overlay.draw_circle(sp, r * 0.42, col if linked else col.lightened(0.5))


func _ic_close(ci: Control, c: Vector2, r: float) -> void:
	if phase == "idle":
		game.placer._ic_x(ci, c, r)
	else:
		game.placer._ic_trash(ci, c, r)


func _ic_build(ci: Control, c: Vector2, r: float) -> void:
	var cols := [Color("#3aa58f"), Color("#e0a92e"), Color("#b8c0c0")]
	var col: Color = cols[state] if phase == "edit" else Color("#b8c0c0")
	ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.7, 0), c + Vector2(-r * 0.15, r * 0.55), c + Vector2(r * 0.8, -r * 0.55)]), col, r * 0.3, true)
