extends Node2D
## Draws the whole map once into this canvas item; redrawn only when the tide
## floods or drains flats. `water` = true draws the sea layer (animated by a
## shader), otherwise the dry land layer.

const Data = preload("res://src/data.gd")
const Art = preload("res://src/art.gd")

var game  # main.gd
var water := false

const WATER_SHADER := """
shader_type canvas_item;
varying vec2 wpos;
void vertex() { wpos = VERTEX; }
void fragment() {
	vec4 c = texture(TEXTURE, UV);
	vec2 p = floor(wpos);
	float t = TIME;
	float w = sin(p.x * 0.19 + p.y * 0.52 + t * 1.6)
		+ sin(p.x * 0.07 - p.y * 0.31 - t * 0.9)
		+ 0.6 * sin((p.x * 0.5 + p.y) * 0.13 + t * 0.4);
	float glint = step(2.05, w);
	float soft = step(1.6, w) - glint;
	// make glints horizontal dashes rather than blobs
	float dash = step(0.5, fract(p.x * 0.25 + p.y * 0.5));
	c.rgb = mix(c.rgb, vec3(0.86, 0.98, 1.0), glint * dash * 0.8 * c.a);
	c.rgb = mix(c.rgb, c.rgb * 1.12 + vec3(0.02, 0.05, 0.06), soft * c.a);
	COLOR = c * COLOR;
}
"""


func setup(g, is_water: bool) -> void:
	game = g
	water = is_water
	if water:
		var mat := ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = WATER_SHADER
		mat.shader = sh
		material = mat


func _tile_src(t: int, v: int) -> Rect2:
	return Rect2(v * Art.TILE_W, t * Art.TILE_IMG_H, Art.TILE_W, Art.TILE_IMG_H)


func _draw() -> void:
	var w: int = game.map_w
	var h: int = game.map_h
	var atlas: Texture2D = game.tex_terrain
	var size := Vector2(Art.TILE_W, Art.TILE_IMG_H)
	if water:
		for d in range(w + h - 1):
			for x in range(maxi(0, d - h + 1), mini(d, w - 1) + 1):
				var y := d - x
				var t: int = game.terrain_at(Vector2i(x, y))
				if t == Data.FLATS and game.is_flooded(Vector2i(x, y)):
					t = Data.FLOODED
				elif t != Data.DEEP and t != Data.SHALLOW:
					continue
				var pos := Vector2((x - y) * 16 - 16, (x + y) * 8)
				var v := (x * 7 + y * 13) % 4
				draw_texture_rect_region(atlas, Rect2(pos, size), _tile_src(t, v))
				var nk = game.nodes.get(Vector2i(x, y))
				if nk != null:
					draw_texture(game.tex_node_decal[nk], pos, Color(1, 1, 1, 0.75))
				# foam where the sea meets dry ground
				for di in range(4):
					var n: Vector2i = Vector2i(x, y) + Data.DIRS[di]
					var nt: int = game.terrain_at(n)
					if Data.is_land(nt) or (nt == Data.FLATS and not game.is_flooded(n)):
						draw_texture(game.tex_foam[di], pos)
		return
	# Land: dry flats first (sea level), then raised land in painter order.
	for pass_i in range(2):
		for d in range(w + h - 1):
			for x in range(maxi(0, d - h + 1), mini(d, w - 1) + 1):
				var y := d - x
				var c := Vector2i(x, y)
				var t: int = game.terrain_at(c)
				var raised := Data.is_land(t)
				if pass_i == 0:
					if t != Data.FLATS or game.is_flooded(c):
						continue
				elif not raised:
					continue
				var lift := Data.LAND_H if raised else 0
				var pos := Vector2((x - y) * 16 - 16, (x + y) * 8 - lift)
				var v := (x * 7 + y * 13) % 4
				draw_texture_rect_region(atlas, Rect2(pos, size), _tile_src(t, v))
				var nk = game.nodes.get(c)
				if nk != null:
					draw_texture(game.tex_node_decal[nk], pos)
