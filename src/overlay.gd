extends Node2D
## Build ghosts, belt previews, selection outlines and ambient seagulls.

const Data = preload("res://src/data.gd")

var game
var gulls := []


func _ready() -> void:
	for i in range(5):
		gulls.append({"p": Vector2(randf_range(-900, 900), randf_range(0, 1100)),
			"v": Vector2(randf_range(10, 22), randf_range(-4, 4)), "ph": randf() * TAU})


func _process(dt: float) -> void:
	for g in gulls:
		g["p"] += g["v"] * dt
		g["ph"] += dt * 7.0
		if g["p"].x > 1300:
			g["p"] = Vector2(-1300, randf_range(0, 1100))
	queue_redraw()


func _iso(c: Vector2) -> Vector2:
	return Vector2((c.x - c.y) * 16.0, (c.x + c.y) * 8.0)


func _diamond(c: Vector2i, s: int, lift: float, col: Color, width: float = 1.0) -> void:
	var o := Vector2(0, -lift)
	var a := _iso(Vector2(c)) + o
	var b := _iso(Vector2(c) + Vector2(s, 0)) + o
	var d := _iso(Vector2(c) + Vector2(s, s)) + o
	var e := _iso(Vector2(c) + Vector2(0, s)) + o
	draw_polyline(PackedVector2Array([a, b, d, e, a]), col, width)


func _arrow(c: Vector2i, d: int, lift: float, col: Color) -> void:
	var centre := _iso(Vector2(c) + Vector2(0.5, 0.5)) - Vector2(0, lift + 2)
	var dv := Vector2(Data.DIRS[d])
	var tip := _iso(Vector2(c) + Vector2(0.5, 0.5) + dv * 0.35) - Vector2(0, lift + 2)
	var side := _iso(Vector2(c) + Vector2(0.5, 0.5) + Vector2(-dv.y, dv.x) * 0.2) - Vector2(0, lift + 2)
	var side2 := _iso(Vector2(c) + Vector2(0.5, 0.5) - Vector2(-dv.y, dv.x) * 0.2) - Vector2(0, lift + 2)
	draw_colored_polygon(PackedVector2Array([tip, side, side2]), col)
	draw_line(centre, tip, col, 1.0)


func _draw() -> void:
	var t: float = game.time
	var pulse := 0.6 + 0.4 * sin(t * 6.0)
	# selection
	var sel = game.selected
	if sel != null and is_instance_valid(sel):
		var lift: float = game.footprint_height(sel.cell, sel.size)
		_diamond(sel.cell, sel.size, lift, Color(1, 1, 1, pulse), 1.0)
		for oc in sel.output_cells():
			_arrow(oc, sel.dir, game.height_at(oc), Color(1.0, 0.85, 0.3, 0.9))
	# belt drag preview
	for step in game.belt_preview:
		var c: Vector2i = step[0]
		var ok: bool = step[2]
		var col := Color(0.45, 1.0, 0.6, 0.55) if ok else Color(1.0, 0.35, 0.35, 0.55)
		var lift: float = game.height_at(c)
		_diamond(c, 1, lift, col)
		_arrow(c, step[1], lift, col)
	# building ghost
	if game.mode == "build" and game.ghost_cell != null and game.build_kind != "belt":
		var k: String = game.build_kind
		var s: int = Data.BUILDINGS[k]["size"]
		var gc: Vector2i = game.ghost_cell
		var check: Dictionary = game.can_place(k, gc)
		var ok: bool = check["ok"]
		var spr: Dictionary = game.tex_buildings[k]
		var centre := Vector2(gc) + Vector2(s, s) * 0.5
		var lift: float = game.footprint_height(gc, s)
		var pos := _iso(centre) - Vector2(0, lift) + Vector2(-spr["ox"], -spr["oy"] - s * 8.0)
		var tint := Color(0.7, 1.0, 0.75, 0.55 + 0.15 * pulse) if ok else Color(1.0, 0.45, 0.45, 0.55)
		draw_texture(spr["tex"], pos.round(), tint)
		_diamond(gc, s, lift, Color(tint, 1.0))
		var dummy_dirs := []
		for k2 in range(s):
			var oc: Vector2i
			match game.build_dir:
				0: oc = gc + Vector2i(s, k2)
				1: oc = gc + Vector2i(k2, s)
				2: oc = gc + Vector2i(-1, k2)
				3: oc = gc + Vector2i(k2, -1)
			_arrow(oc, game.build_dir, game.height_at(oc), Color(1.0, 0.85, 0.3, 0.9))
	# single-belt ghost (shows direction before dragging)
	if game.mode == "build" and game.build_kind == "belt" and game.ghost_cell != null and game.belt_preview.is_empty():
		var gc2: Vector2i = game.ghost_cell
		var lift2: float = game.height_at(gc2)
		_diamond(gc2, 1, lift2, Color(0.45, 1.0, 0.6, pulse))
		_arrow(gc2, game.build_dir, lift2, Color(0.45, 1.0, 0.6, pulse))
	# seagulls (drawn high above everything, with a soft shadow on the ground)
	for g in gulls:
		var p: Vector2 = g["p"]
		var flap := sin(g["ph"]) * 2.0
		draw_rect(Rect2((p + Vector2(10, 40)).round(), Vector2(3, 1)), Color(0, 0, 0, 0.18))
		var wc := Color("#ffffff")
		draw_line(p.round(), (p + Vector2(-3, -1 - flap)).round(), wc, 1.0)
		draw_line(p.round(), (p + Vector2(3, -1 - flap)).round(), wc, 1.0)
		draw_rect(Rect2(p.round(), Vector2(1, 1)), Color("#f2c230"))
