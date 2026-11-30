extends Node2D
## Draws every belt and the items riding on them. Redrawn each frame.

const Data = preload("res://src/data.gd")

var game


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	var frame := int(game.time * Data.BELT_SPEED * 16.0) % 4
	var cells: Array = game.belts.keys()
	cells.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x + a.y < b.x + b.y)
	var view: Rect2 = game.view_rect().grow(48)
	for c in cells:
		var b: Dictionary = game.belts[c]
		var base := Vector2((c.x - c.y) * 16 - 16, (c.x + c.y) * 8 - 3 - game.height_at(c))
		if not view.has_point(base):
			continue
		var dout: int = b["dir"]
		var din: int = b["in"]
		var tex_in: Texture2D = game.tex_belt[din][0][frame]
		var tex_out: Texture2D = game.tex_belt[dout][1][frame]
		# draw the half that is further back first
		if din == 2 or din == 3:
			draw_texture(tex_out, base)
			draw_texture(tex_in, base)
		else:
			draw_texture(tex_in, base)
			draw_texture(tex_out, base)
	# items
	for c in cells:
		var b: Dictionary = game.belts[c]
		var lift: float = game.height_at(c) + 4.0
		var dout: int = b["dir"]
		for it in b["items"]:
			var p: float = it[1]
			var cv := Vector2(c) + Vector2(0.5, 0.5)
			var g: Vector2
			if p < 0.5:
				g = cv - Vector2(Data.DIRS[it[2]]) * (0.5 - p)
			else:
				g = cv + Vector2(Data.DIRS[dout]) * (p - 0.5)
			var s := Vector2((g.x - g.y) * 16.0, (g.x + g.y) * 8.0 - lift)
			if not view.has_point(s):
				continue
			s = s.round()
			draw_rect(Rect2(s + Vector2(-3, 3), Vector2(7, 2)), Color(0, 0, 0, 0.28))
			draw_texture(game.tex_items[it[0]], s - Vector2(4, 4))
