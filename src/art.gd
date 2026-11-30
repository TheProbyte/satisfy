extends RefCounted
## Procedural pixel art. Every sprite in the game is painted here at startup:
## isometric boxes/cylinders are rasterised by inverse projection so edges get
## clean 2:1 pixel stairs, then outlined and rim-lit like hand-made pixel art.

const Data = preload("res://src/data.gd")

const OUTLINE := Color("#1e1530")
const TILE_W := 32
const TILE_H := 16
const TILE_IMG_H := 22  # diamond (16) + land side faces (4) + spare


# ===========================================================================
# Painter — a tiny isometric rasteriser over an Image.
# ===========================================================================
class Painter:
	var img: Image
	var fid: PackedInt32Array
	var w: int
	var h: int
	var ox: float
	var oy: float
	var _next := 1

	func _init(width: int, height: int, origin_x: float, origin_y: float) -> void:
		w = width
		h = height
		ox = origin_x
		oy = origin_y
		img = Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		fid = PackedInt32Array()
		fid.resize(w * h)

	func put(x: int, y: int, col: Color, f: int = 0) -> void:
		if x < 0 or y < 0 or x >= w or y >= h:
			return
		if col.a < 1.0:
			var under := img.get_pixel(x, y)
			if under.a > 0.0:
				col = under.lerp(Color(col, 1.0), col.a)
			else:
				col.a = col.a
		img.set_pixel(x, y, col)
		fid[y * w + x] = f

	func get_px(x: int, y: int) -> Color:
		if x < 0 or y < 0 or x >= w or y >= h:
			return Color(0, 0, 0, 0)
		return img.get_pixel(x, y)

	## Project a ground-plane point (u, v) at height z to pixel coordinates.
	func proj(u: float, v: float, z: float = 0.0) -> Vector2:
		return Vector2(ox + (u - v) * 16.0, oy + (u + v) * 8.0 - z)

	## Axis-aligned isometric box. `deco` may recolour pixels:
	## deco.call(face, a, b, base_color) -> Color, where face 0 = top (a=u, b=v),
	## 1 = left-front face (a=u, b=z), 2 = right-front face (a=v, b=z).
	func box(u0: float, v0: float, W: float, D: float, z0: float, H: float,
			top: Color, left: Color, right: Color, deco: Callable = Callable()) -> void:
		var id := _next * 4
		_next += 1
		var minx := int(floor(ox + (u0 - v0 - D) * 16.0)) - 1
		var maxx := int(ceil(ox + (u0 + W - v0) * 16.0)) + 1
		var miny := int(floor(oy + (u0 + v0) * 8.0 - z0 - H)) - 1
		var maxy := int(ceil(oy + (u0 + W + v0 + D) * 8.0 - z0)) + 1
		for py in range(maxi(miny, 0), mini(maxy, h)):
			for px in range(maxi(minx, 0), mini(maxx, w)):
				var a := (px + 0.5 - ox) / 16.0
				var fy := py + 0.5 - oy
				var b := (fy + z0 + H) / 8.0
				var u := (a + b) * 0.5
				var v := (b - a) * 0.5
				if u >= u0 and u <= u0 + W and v >= v0 and v <= v0 + D:
					var c0 := top
					if deco.is_valid():
						c0 = deco.call(0, u - u0, v - v0, c0)
					put(px, py, c0, id)
					continue
				v = v0 + D
				u = a + v
				var z := (u + v) * 8.0 - fy
				if u >= u0 and u <= u0 + W and z >= z0 and z <= z0 + H:
					var c1 := left
					if deco.is_valid():
						c1 = deco.call(1, u - u0, z - z0, c1)
					put(px, py, c1, id + 1)
					continue
				u = u0 + W
				v = u - a
				z = (u + v) * 8.0 - fy
				if v >= v0 and v <= v0 + D and z >= z0 and z <= z0 + H:
					var c2 := right
					if deco.is_valid():
						c2 = deco.call(2, v - v0, z - z0, c2)
					put(px, py, c2, id + 2)

	## Vertical cylinder centred on ground point (cu, cv) with radius r (tiles).
	func cylinder(cu: float, cv: float, r: float, z0: float, H: float,
			top: Color, light: Color, mid: Color, dark: Color, deco: Callable = Callable()) -> void:
		var id := _next * 4
		_next += 1
		var c := proj(cu, cv, 0.0)
		var rx := 16.0 * 1.4142 * r
		var ry := 8.0 * 1.4142 * r
		var minx := int(floor(c.x - rx)) - 1
		var maxx := int(ceil(c.x + rx)) + 1
		var miny := int(floor(c.y - z0 - H - ry)) - 1
		var maxy := int(ceil(c.y - z0 + ry)) + 1
		for py in range(maxi(miny, 0), mini(maxy, h)):
			for px in range(maxi(minx, 0), mini(maxx, w)):
				var dx := (px + 0.5 - c.x) / rx
				if absf(dx) > 1.0:
					continue
				var fy := py + 0.5
				var ty := c.y - z0 - H
				var dy := (fy - ty) / ry
				if dx * dx + dy * dy <= 1.0:
					var ct := top
					if deco.is_valid():
						ct = deco.call(0, dx, dy, ct)
					put(px, py, ct, id)
					continue
				var bottom := c.y - z0 + ry * sqrt(maxf(0.0, 1.0 - dx * dx))
				if fy >= ty and fy <= bottom:
					var col := mid
					if dx < -0.45:
						col = light
					elif dx > 0.35:
						col = dark
					var z := (c.y - z0 + 0.0) - fy + ry * sqrt(maxf(0.0, 1.0 - dx * dx)) * 0.0
					if deco.is_valid():
						col = deco.call(1, dx, (c.y - fy) - z0, col)
					put(px, py, col, id + 1)

	## Filled ellipse in screen space (for leaves, puffs, blobs).
	func ellipse(cx: float, cy: float, rx: float, ry: float, col: Color, f: int = 0) -> void:
		for py in range(int(floor(cy - ry)), int(ceil(cy + ry)) + 1):
			for px in range(int(floor(cx - rx)), int(ceil(cx + rx)) + 1):
				var dx := (px + 0.5 - cx) / rx
				var dy := (py + 0.5 - cy) / ry
				if dx * dx + dy * dy <= 1.0:
					put(px, py, col, f)

	func line(x0: float, y0: float, x1: float, y1: float, col: Color, thick: int = 1) -> void:
		var steps := int(maxf(absf(x1 - x0), absf(y1 - y0))) + 1
		for i in range(steps + 1):
			var t := float(i) / float(steps)
			var x := int(round(lerpf(x0, x1, t)))
			var y := int(round(lerpf(y0, y1, t)))
			for k in range(thick):
				put(x + k, y, col)

	## Light up top-face pixels sitting on a vertical face of the same box, and
	## the front corner where the two vertical faces meet.
	func rims(amount: float = 0.22) -> void:
		var src := fid.duplicate()
		for y in range(h - 1):
			for x in range(w - 1):
				var f := src[y * w + x]
				if f == 0:
					continue
				var face := f % 4
				var base := f - face
				if face == 0:
					var below := src[(y + 1) * w + x]
					if below == base + 1 or below == base + 2:
						img.set_pixel(x, y, img.get_pixel(x, y).lightened(amount))
				elif face == 1:
					if src[y * w + x + 1] == base + 2:
						img.set_pixel(x, y, img.get_pixel(x, y).lightened(amount * 0.6))

	## 1-pixel dark outline around the silhouette.
	func outline(col: Color = OUTLINE) -> void:
		var copy := img.duplicate()
		for y in range(h):
			for x in range(w):
				if copy.get_pixel(x, y).a > 0.0:
					continue
				var hit := false
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var nx: int = x + d.x
					var ny: int = y + d.y
					if nx >= 0 and ny >= 0 and nx < w and ny < h and copy.get_pixel(nx, ny).a > 0.5:
						hit = true
						break
				if hit:
					img.set_pixel(x, y, col)

	func texture() -> ImageTexture:
		return ImageTexture.create_from_image(img)


# ===========================================================================
# Helpers
# ===========================================================================
static func hash2(x: int, y: int, s: int = 0) -> float:
	var n := (x * 374761393 + y * 668265263 + s * 2147483647) & 0x7fffffff
	n = (n ^ (n >> 13)) * 1274126177
	n = n & 0x7fffffff
	return float(n % 10007) / 10007.0


static func diamond_hw(r: int) -> int:
	return (r + 1) * 2 if r < 8 else (16 - r) * 2


static func in_diamond(px: int, py: int) -> bool:
	if py < 0 or py > 15:
		return false
	var hw := diamond_hw(py)
	return px >= 16 - hw and px < 16 + hw


## Returns a sprite record: {tex, frames, ox, oy, size}
static func _rec(frames: Array, ox: float, oy: float, size: int) -> Dictionary:
	return {"tex": frames[0], "frames": frames, "ox": ox, "oy": oy, "size": size}


# ===========================================================================
# Terrain atlas
# ===========================================================================
const TERRAIN_PAL := {
	0: ["#1f4f8f", "#1b4682", "#2a62a6"],             # deep
	1: ["#2ba3b8", "#2496ad", "#43c0c8"],             # shallows
	2: ["#c7a57c", "#b9966d", "#8cc4bf"],             # dry flats (wet sand, puddle)
	3: ["#f4d896", "#e9c983", "#fff0c0"],             # sand
	4: ["#72c74b", "#5fb240", "#9be05e"],             # meadow
	5: ["#55a052", "#4d974b", "#9aa0ae"],             # highland (rock speckle)
	6: ["#4cc4c2", "#43b4b6", "#a6e2cf"],             # flooded flats
}
const SIDE_PAL := {
	3: ["#d9a965", "#b98a4e"],
	4: ["#9b6a3f", "#7c5233"],
	5: ["#7d5a3e", "#5f4330"],
}

## Builds a 4-variant atlas for each terrain class (rows = classes 0..6).
static func terrain_atlas() -> ImageTexture:
	var img := Image.create(TILE_W * 4, TILE_IMG_H * 7, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	for t in range(7):
		for v in range(4):
			_paint_tile(img, t, v, v * TILE_W, t * TILE_IMG_H)
	return ImageTexture.create_from_image(img)


static func _paint_tile(img: Image, t: int, variant: int, bx: int, by: int) -> void:
	var pal: Array = TERRAIN_PAL[t]
	var c0 := Color(pal[0])
	var c1 := Color(pal[1])
	var c2 := Color(pal[2])
	var seed := t * 31 + variant * 7
	for py in range(16):
		var hw := diamond_hw(py)
		for px in range(16 - hw, 16 + hw):
			var n := hash2(px, py, seed)
			var col := c0
			match t:
				Data.DEEP:
					col = c1 if n < 0.45 else c0
					if (px + py * 2 + variant * 5) % 11 == 0 and n > 0.55:
						col = c2
				Data.SHALLOW:
					col = c1 if n < 0.4 else c0
					if (px * 3 + py * 5 + variant) % 17 == 0:
						col = c2
				Data.FLATS:
					col = c1 if n < 0.35 else c0
					# ripple marks
					if (px + py * 2 + variant * 3) % 7 == 0 and n > 0.3:
						col = c0.darkened(0.08)
					# puddles
					var spots := [[], [Vector3(10, 7, 4.5)], [Vector3(21, 9, 5.5)], [Vector3(9, 9, 3.0), Vector3(20, 6, 3.0)]]
					for sp in spots[variant]:
						var pdx: float = (px - sp.x) / sp.z
						var pdy: float = (py - sp.y) / (sp.z * 0.5)
						if pdx * pdx + pdy * pdy < 1.0:
							col = c2
				Data.SAND:
					col = c1 if n < 0.3 else c0
					if n > 0.96:
						col = c2
					elif n < 0.03:
						col = Color("#d4a8c8")  # tiny pink shell bits
				Data.GRASS:
					col = c1 if n < 0.38 else c0
					if n > 0.93:
						col = c2
					elif n < 0.02 and variant % 2 == 0:
						col = Color("#ffe06a")  # buttercup
					elif n > 0.88 and variant == 3:
						col = Color("#ff8fb1")
				Data.HIGH:
					col = c1 if hash2(px / 3, py / 2, seed) < 0.5 else c0
					if n > 0.965:
						col = c2
					elif n < 0.006:
						col = Color("#c9b6ff")
				Data.FLOODED:
					col = c1 if n < 0.4 else c0
					if (px + py * 2 + variant * 3) % 7 == 0 and n > 0.3:
						col = c2
			# soft rim light along the upper-left edge to read tiles at a glance
			if px == 16 - hw and Data.is_land(t):
				col = col.lightened(0.08)
			img.set_pixel(bx + px, by + py, col)
	# side faces for raised land
	if Data.is_land(t):
		var sp: Array = SIDE_PAL[t]
		for px in range(32):
			var bottom := 0
			for py in range(15, -1, -1):
				if in_diamond(px, py):
					bottom = py
					break
			for k in range(1, Data.LAND_H + 1):
				var col := Color(sp[0]) if px < 16 else Color(sp[1])
				if k == 1:
					col = col.lightened(0.1)
				if hash2(px, k, seed) > 0.85:
					col = col.darkened(0.12)
				img.set_pixel(bx + px, by + bottom + k, col)


## Foam strips for water tiles touching land. Returns 4 textures, one per edge
## direction (matching Data.DIRS: which neighbour is land).
static func foam_textures() -> Array:
	var out := []
	for d in range(4):
		var img := Image.create(TILE_W, 16, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		for py in range(16):
			for px in range(32):
				if not in_diamond(px, py):
					continue
				# Distance to the edge facing neighbour d, measured in diamond space.
				var a := (px + 0.5 - 16.0) / 16.0
				var b := (py + 0.5) / 8.0
				var u := (a + b) * 0.5
				var v := (b - a) * 0.5
				var dist := 0.0
				match d:
					0: dist = 1.0 - u
					1: dist = 1.0 - v
					2: dist = u
					3: dist = v
				if dist < 0.09:
					img.set_pixel(px, py, Color(1, 1, 1, 0.9))
				elif dist < 0.2 and hash2(px, py, d) > 0.5:
					img.set_pixel(px, py, Color(0.85, 0.98, 1.0, 0.55))
		out.append(ImageTexture.create_from_image(img))
	return out


## Ore patch decals drawn on the tile surface.
static func node_decals() -> Dictionary:
	var out := {}
	var specs := {
		"ironsand": ["#3b3550", "#5a5274", "#9a92c0"],
		"copper": ["#8a4a2a", "#c7743f", "#57d6b0"],
		"kelp": ["#1f6e4a", "#2f8f5a", "#5fbf6a"],
	}
	for k in specs:
		var cols: Array = specs[k]
		var img := Image.create(TILE_W, 16, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		for py in range(16):
			for px in range(32):
				if not in_diamond(px, py):
					continue
				var dx := (px - 16) / 13.0
				var dy := (py - 8) / 6.5
				var r := dx * dx + dy * dy
				var n := hash2(px, py, k.length())
				if r < 1.0 and n > r * 0.7:
					var col := Color(cols[0]) if n < 0.6 else Color(cols[1])
					if n > 0.94:
						col = Color(cols[2])
					img.set_pixel(px, py, col)
		out[k] = ImageTexture.create_from_image(img)
	return out


# ===========================================================================
# Belts
# ===========================================================================
## Belt half-segments: tex[dir][half][frame]. half 0 runs from the entry edge to
## the centre, half 1 from the centre to the exit edge.
static func belt_textures() -> Array:
	var out := []
	for d in range(4):
		var halves := []
		for half in range(2):
			var frames := []
			for f in range(4):
				frames.append(_belt_half(d, half, f))
			halves.append(frames)
		out.append(halves)
	return out


static func _belt_half(d: int, half: int, frame: int) -> ImageTexture:
	var p := Painter.new(TILE_W, 20, 16.0, 3.0)
	var along_u := d == 0 or d == 2
	var forward := d == 0 or d == 1
	# travel coordinate range for this half (0..1 along travel)
	var t0 := 0.0 if half == 0 else 0.5
	var t1 := 0.5 if half == 0 else 1.0
	# convert travel range to u/v range
	var a0 := t0 if forward else 1.0 - t1
	var a1 := t1 if forward else 1.0 - t0
	var lat0 := 0.18
	var lat1 := 0.82
	var body := Color("#3b4060")
	var chev := Color("#7a84b8")
	var rail := Color("#e0b95a")
	var deco := func(face: int, a: float, b: float, base: Color) -> Color:
		if face != 0:
			return base
		var tr: float
		var lat: float
		if along_u:
			tr = a0 + a
			lat = (b) / (lat1 - lat0)
		else:
			tr = a0 + b
			lat = (a) / (lat1 - lat0)
		if not forward:
			tr = 1.0 - tr
		if lat < 0.14 or lat > 0.86:
			return rail
		var s := fposmod(tr * 4.0 - absf(lat - 0.5) * 0.9 - frame * 0.25, 1.0)
		if s < 0.28:
			return chev
		return base
	if along_u:
		p.box(a0, lat0, a1 - a0, lat1 - lat0, 0.0, 2.0, body, Color("#2b2f48"), Color("#232740"), deco)
	else:
		p.box(lat0, a0, lat1 - lat0, a1 - a0, 0.0, 2.0, body, Color("#2b2f48"), Color("#232740"), deco)
	return p.texture()


# ===========================================================================
# Item icons (8x8, hand-drawn)
# ===========================================================================
const ICONS := {
	"ore": [
		"........",
		"..kkkk..",
		".kaabbk.",
		"kaabbbck",
		"kabbbcck",
		"kbbbccck",
		".kccckk.",
		"..kkk...",
	],
	"ingot": [
		"........",
		"........",
		"..kkkkk.",
		".kaaaabk",
		"kaaaabbk",
		"kbbbbbck",
		".kkkkkk.",
		"........",
	],
	"plate": [
		"........",
		".kkkkkk.",
		"kaaaaabk",
		"kabbbbck",
		"kabbbbck",
		"kbccccck",
		".kkkkkk.",
		"........",
	],
	"rod": [
		"......kk",
		".....kak",
		"....kabk",
		"...kabk.",
		"..kabk..",
		".kabk...",
		"kabk....",
		"kkk.....",
	],
	"wire": [
		"..kkkk..",
		".kabbak.",
		"kab..bak",
		"kb.kk.bk",
		"kb.kk.bk",
		"kab..bak",
		".kabbak.",
		"..kkkk..",
	],
	"kelp": [
		"...k....",
		"..kak.k.",
		"..kbkkak",
		".kabkbk.",
		".kbkabk.",
		"kabkbk..",
		"kbkak...",
		".kkkk...",
	],
	"fiber": [
		"........",
		"..kkkkk.",
		".kabababk",
		"kccccccck",
		"kabababk.",
		".kkkkkkk.",
		"........",
		"........",
	],
}
const ICON_SPEC := {
	"ironsand": ["ore", "#b8b0d8", "#7c739e", "#4a4466"],
	"copper_ore": ["ore", "#ffb877", "#d0703a", "#7f3a24"],
	"kelp": ["kelp", "#8fe06a", "#3f9a46", "#22603a"],
	"iron_ingot": ["ingot", "#e8ecf4", "#a8b0c4", "#6a7088"],
	"copper_ingot": ["ingot", "#ffd2a0", "#e5874a", "#9a4a2a"],
	"iron_plate": ["plate", "#f0f4fa", "#b4bccc", "#7a8296"],
	"iron_rod": ["rod", "#f0f4fa", "#9aa2b8", "#6a7088"],
	"wire": ["wire", "#ffd27a", "#e08a3a", "#9a4a2a"],
	"kelp_fiber": ["fiber", "#d8e890", "#8fb04a", "#5a7a30"],
}


static func item_icons() -> Dictionary:
	var out := {}
	for id in ICON_SPEC:
		var spec: Array = ICON_SPEC[id]
		var rows: Array = ICONS[spec[0]]
		var img := Image.create(9, 8, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		for y in range(rows.size()):
			var row: String = rows[y]
			for x in range(mini(row.length(), 9)):
				var ch := row[x]
				var col := Color(0, 0, 0, 0)
				match ch:
					"k": col = OUTLINE
					"a": col = Color(spec[1])
					"b": col = Color(spec[2])
					"c": col = Color(spec[3])
				if col.a > 0.0:
					img.set_pixel(x, y, col)
		out[id] = ImageTexture.create_from_image(img)
	return out


# ===========================================================================
# Buildings
# ===========================================================================
static func _stripes(face: int, a: float, b: float, base: Color, z_lo: float, z_hi: float) -> Color:
	if face == 0:
		return base
	if b >= z_lo and b <= z_hi:
		var k := int(floor(a * 8.0 + b * 0.25))
		return Color("#f2c230") if k % 2 == 0 else Color("#2a2440")
	return base


static func building_sprites() -> Dictionary:
	return {
		"hub": _hub(),
		"miner": _miner(),
		"smelter": _smelter(),
		"constructor": _constructor(),
		"harvester": _harvester(),
	}


static func _hub() -> Dictionary:
	var s := 3
	var tall := 52
	var W := s * 32 + 8
	var H := s * 16 + tall + 6
	var frames := []
	for f in range(2):
		var p := Painter.new(W, H, W / 2.0, float(tall))
		# foundation slab with hazard banding
		var slab := func(face: int, a: float, b: float, base: Color) -> Color:
			if face == 0:
				if fmod(a + b, 0.5) < 0.04:
					return base.darkened(0.06)
				return base
			return _stripes(face, a, b, base, 1.0, 3.0)
		p.box(0.0, 0.0, 3.0, 3.0, 0.0, 5.0, Color("#8fa3b8"), Color("#5f7088"), Color("#4a5872"), slab)
		# landing pad ring
		p.cylinder(2.15, 2.1, 0.55, 5.0, 0.5, Color("#ff7a59"), Color("#ff7a59"), Color("#d85f45"), Color("#b04a38"),
			func(face: int, dx: float, dy: float, base: Color) -> Color:
				var r := dx * dx + dy * dy
				if face == 0 and r < 0.55:
					return Color("#8fa3b8") if r > 0.2 else Color("#ffffff")
				return base)
		# main hall
		var hall := func(face: int, a: float, b: float, base: Color) -> Color:
			if face == 0:
				return base
			if b > 6.0 and b < 11.0 and fmod(a * 4.0, 1.0) > 0.35:
				return Color("#7ff0ff") if f == 0 or a > 0.5 else Color("#c9fbff")
			if b < 1.5:
				return base.darkened(0.15)
			return base
		p.box(0.25, 0.25, 1.6, 1.7, 5.0, 15.0, Color("#3cc0b4"), Color("#f2efe6"), Color("#cfcabd"), hall)
		# roof trim
		p.box(0.2, 0.2, 1.7, 1.8, 20.0, 2.0, Color("#2a9d94"), Color("#1f7f78"), Color("#196a64"))
		# uplink tower
		p.cylinder(1.6, 0.6, 0.28, 22.0, 16.0, Color("#ffb347"), Color("#ffc46b"), Color("#f29a2e"), Color("#c87420"),
			func(face: int, dx: float, dz: float, base: Color) -> Color:
				if face == 1 and int(dz) % 5 == 0:
					return base.darkened(0.2)
				return base)
		# dish
		p.cylinder(1.6, 0.6, 0.55, 38.0, 3.0, Color("#ffffff"), Color("#e8eef6"), Color("#c8d2e0"), Color("#9aa8bc"),
			func(face: int, dx: float, dy: float, base: Color) -> Color:
				if face == 0 and dx * dx + dy * dy < 0.12:
					return Color("#5a6a82")
				return base)
		# mast
		p.box(1.55, 0.55, 0.1, 0.1, 41.0, 9.0, Color("#dfe6ee"), Color("#aab4c2"), Color("#8794a6"))
		# cargo crates
		p.box(2.25, 0.25, 0.5, 0.5, 5.0, 5.0, Color("#ff9f43"), Color("#e07b2a"), Color("#b85f1f"))
		p.box(2.3, 0.85, 0.45, 0.45, 5.0, 4.0, Color("#5f8cff"), Color("#476fd8"), Color("#3656ac"))
		p.box(2.28, 0.3, 0.42, 0.42, 10.0, 4.0, Color("#5fe08a"), Color("#3fb86a"), Color("#2f8f52"))
		p.rims()
		p.outline()
		frames.append(p.texture())
	return _rec(frames, W / 2.0, float(tall), s)


static func _miner() -> Dictionary:
	var s := 1
	var tall := 30
	var W := 40
	var H := 16 + tall + 6
	var frames := []
	for f in range(4):
		var p := Painter.new(W, H, W / 2.0, float(tall))
		p.box(0.08, 0.08, 0.84, 0.84, 0.0, 4.0, Color("#6b7394"), Color("#4a5070"), Color("#3a3f5a"),
			func(face: int, a: float, b: float, base: Color) -> Color:
				return _stripes(face, a, b, base, 1.0, 2.5))
		var bob: float = [0.0, 2.0, 4.0, 2.0][f]
		# drill shaft
		p.cylinder(0.5, 0.5, 0.12, 4.0 - bob * 0.5, 18.0, Color("#d8dde8"), Color("#e6eaf2"), Color("#aab2c4"), Color("#7c8498"),
			func(face: int, dx: float, dz: float, base: Color) -> Color:
				if face == 1 and int(dz + f) % 4 == 0:
					return base.darkened(0.25)
				return base)
		# legs
		for lp in [Vector2(0.12, 0.12), Vector2(0.76, 0.12), Vector2(0.12, 0.76), Vector2(0.76, 0.76)]:
			p.box(lp.x, lp.y, 0.12, 0.12, 4.0, 16.0, Color("#ffb347"), Color("#e8952e"), Color("#c47522"))
		# head
		p.box(0.1, 0.1, 0.8, 0.8, 18.0 - bob, 6.0, Color("#ff9f43"), Color("#e07b2a"), Color("#b85f1f"),
			func(face: int, a: float, b: float, base: Color) -> Color:
				if face == 2 and b > 2.0 and b < 4.0 and a > 0.3 and a < 0.7:
					return Color("#7ff0ff")
				return base)
		p.rims()
		p.outline()
		frames.append(p.texture())
	return _rec(frames, W / 2.0, float(tall), s)


static func _smelter() -> Dictionary:
	var s := 2
	var tall := 40
	var W := s * 32 + 8
	var H := s * 16 + tall + 6
	var frames := []
	for f in range(2):
		var p := Painter.new(W, H, W / 2.0, float(tall))
		p.box(0.0, 0.0, 2.0, 2.0, 0.0, 3.0, Color("#9a9aa8"), Color("#6c6c7c"), Color("#565666"))
		var brick := func(face: int, a: float, b: float, base: Color) -> Color:
			if face == 0:
				return base
			var row := int(b / 3.0)
			var col_off := 0.5 if row % 2 == 0 else 0.0
			if fmod(b, 3.0) < 0.9 or fmod(a * 5.0 + col_off, 1.0) < 0.12:
				return base.darkened(0.22)
			# furnace mouth on the left-front face
			if face == 1 and a > 0.55 and a < 1.25 and b > 1.0 and b < 7.0:
				return Color("#ffd166") if (f == 0) == (int(a * 10 + b) % 3 == 0) else Color("#ff7a2e")
			return base
		p.box(0.15, 0.15, 1.7, 1.55, 3.0, 13.0, Color("#d0604a"), Color("#c4503c"), Color("#9c3c2e"), brick)
		# roof
		p.box(0.1, 0.1, 1.8, 1.65, 16.0, 2.0, Color("#5a4a5a"), Color("#463a48"), Color("#382e3a"))
		# chimney
		p.cylinder(0.55, 0.55, 0.26, 18.0, 16.0, Color("#2a2030"), Color("#8a5a4a"), Color("#6e4638"), Color("#52342a"),
			func(face: int, dx: float, dz: float, base: Color) -> Color:
				if face == 0:
					return Color("#ff9f43") if dx * dx + dz * dz < 0.35 else base
				if int(dz) % 4 == 0:
					return base.darkened(0.2)
				return base)
		# hopper
		p.box(1.3, 0.25, 0.5, 0.5, 18.0, 4.0, Color("#8fa3b8"), Color("#5f7088"), Color("#4a5872"))
		p.rims()
		p.outline()
		frames.append(p.texture())
	return _rec(frames, W / 2.0, float(tall), s)


static func _constructor() -> Dictionary:
	var s := 2
	var tall := 36
	var W := s * 32 + 8
	var H := s * 16 + tall + 6
	var frames := []
	for f in range(4):
		var p := Painter.new(W, H, W / 2.0, float(tall))
		p.box(0.0, 0.0, 2.0, 2.0, 0.0, 3.0, Color("#8fa3b8"), Color("#5f7088"), Color("#4a5872"),
			func(face: int, a: float, b: float, base: Color) -> Color:
				return _stripes(face, a, b, base, 0.8, 2.2))
		var body := func(face: int, a: float, b: float, base: Color) -> Color:
			if face == 0:
				if a > 0.2 and a < 0.6 and b > 0.2 and b < 1.2:
					return Color("#3a3f5a")
				return base
			if b > 3.0 and b < 5.0:
				return Color("#f2c230")
			if face == 1 and b > 7.0 and b < 9.0 and int(a * 6.0) == (f % 4) + 2:
				return Color("#7dff8a")
			if face == 2 and b > 7.0 and b < 9.0 and fmod(a * 6.0, 1.0) > 0.5:
				return Color("#7ff0ff")
			return base
		p.box(0.15, 0.2, 1.7, 1.6, 3.0, 11.0, Color("#7d8cf0"), Color("#5a68d0"), Color("#4552a8"), body)
		# gantry
		var arm: float = [0.3, 0.6, 0.9, 0.6][f]
		p.box(0.25, 0.3, 0.12, 0.12, 14.0, 10.0, Color("#ffb347"), Color("#e8952e"), Color("#c47522"))
		p.box(1.6, 0.3, 0.12, 0.12, 14.0, 10.0, Color("#ffb347"), Color("#e8952e"), Color("#c47522"))
		p.box(0.25, 0.3, 1.47, 0.12, 24.0, 2.0, Color("#ffb347"), Color("#e8952e"), Color("#c47522"))
		p.box(0.25 + arm, 0.32, 0.18, 0.5, 21.0, 3.0, Color("#e8ecf4"), Color("#aab2c4"), Color("#7c8498"))
		# side tank
		p.cylinder(1.55, 1.45, 0.22, 14.0, 8.0, Color("#5fe08a"), Color("#7aeaa0"), Color("#3fb86a"), Color("#2f8f52"))
		p.rims()
		p.outline()
		frames.append(p.texture())
	return _rec(frames, W / 2.0, float(tall), s)


static func _harvester() -> Dictionary:
	var s := 1
	var tall := 26
	var W := 40
	var H := 16 + tall + 6
	var frames := []
	for f in range(4):
		var p := Painter.new(W, H, W / 2.0, float(tall))
		p.box(0.05, 0.1, 0.9, 0.22, 0.0, 3.0, Color("#ff7a59"), Color("#d85f45"), Color("#b04a38"))
		p.box(0.05, 0.68, 0.9, 0.22, 0.0, 3.0, Color("#ff7a59"), Color("#d85f45"), Color("#b04a38"))
		p.box(0.12, 0.15, 0.76, 0.7, 3.0, 3.0, Color("#e8dcc0"), Color("#c4b494"), Color("#a49474"),
			func(face: int, a: float, b: float, base: Color) -> Color:
				if face == 0 and fmod(a * 5.0, 1.0) < 0.15:
					return base.darkened(0.15)
				return base)
		p.cylinder(0.4, 0.45, 0.2, 6.0, 9.0, Color("#5fe08a"), Color("#8af0aa"), Color("#3fb86a"), Color("#2f8f52"))
		p.box(0.65, 0.55, 0.1, 0.1, 6.0, 12.0, Color("#dfe6ee"), Color("#aab4c2"), Color("#8794a6"))
		# spinning rotor
		var ang := f * PI / 4.0
		var c := p.proj(0.7, 0.6, 19.0)
		for k in range(2):
			var a2 := ang + k * PI / 2.0
			p.line(c.x - cos(a2) * 7, c.y - sin(a2) * 2, c.x + cos(a2) * 7, c.y + sin(a2) * 2, Color("#ffd166"))
		p.rims()
		p.outline()
		frames.append(p.texture())
	return _rec(frames, W / 2.0, float(tall), s)


# ===========================================================================
# Decorations & node crystals
# ===========================================================================
static func decor_sprites() -> Dictionary:
	var out := {}
	out["palm"] = []
	for i in range(3):
		out["palm"].append(_palm(i))
	out["bush"] = []
	for i in range(3):
		out["bush"].append(_bush(i))
	out["rock"] = []
	for i in range(3):
		out["rock"].append(_rock(i))
	out["pine"] = []
	for i in range(2):
		out["pine"].append(_pine(i))
	out["crystal_ironsand"] = [_crystals(0, ["#c8c0f0", "#8a80b8", "#4a4470"])]
	out["crystal_copper"] = [_crystals(1, ["#ffc48a", "#e07b3a", "#57d6b0"])]
	out["crystal_kelp"] = [_kelp_fronds()]
	return out


static func _palm(v: int) -> Dictionary:
	var W := 40
	var tall := 34
	var p := Painter.new(W, 16 + tall + 4, W / 2.0, float(tall))
	var base := p.proj(0.5, 0.5)
	var lean: float = [3.0, -4.0, 1.5][v]
	var hgt: int = [24, 28, 21][v]
	var top := Vector2.ZERO
	for i in range(hgt):
		var t := float(i) / hgt
		var x := base.x + lean * t * t
		var y := base.y - i
		var col := Color("#a8743f") if (i / 2) % 2 == 0 else Color("#8a5a30")
		p.put(int(x), int(y), col)
		p.put(int(x) + 1, int(y), col.darkened(0.15))
		top = Vector2(x, y)
	var leaf := Color("#3fae4a")
	var leaf_hi := Color("#7ddc5a")
	for k in range(6):
		var ang := k * TAU / 6.0 + v
		var dir := Vector2(cos(ang) * 1.0, sin(ang) * 0.45)
		for t in range(11):
			var pt := top + dir * t + Vector2(0, t * t * 0.06)
			p.put(int(pt.x), int(pt.y), leaf if t % 3 != 0 else leaf_hi)
			p.put(int(pt.x), int(pt.y) + 1, leaf.darkened(0.2))
	p.put(int(top.x) - 1, int(top.y) + 2, Color("#6a4a2a"))
	p.put(int(top.x) + 2, int(top.y) + 2, Color("#6a4a2a"))
	p.outline()
	return _rec([p.texture()], W / 2.0, float(tall), 1)


static func _pine(v: int) -> Dictionary:
	var W := 30
	var tall := 30
	var p := Painter.new(W, 16 + tall + 4, W / 2.0, float(tall))
	var base := p.proj(0.5, 0.5)
	p.box(0.45, 0.45, 0.1, 0.1, 0.0, 6.0, Color("#8a5a30"), Color("#7a4a28"), Color("#5a3820"))
	var layers := 4 + v
	for i in range(layers):
		var y := base.y - 6 - i * 5
		var r := 9.0 - i * 1.6
		p.ellipse(base.x, y, r, 4.0, Color("#2f8f52").lightened(i * 0.05))
		p.ellipse(base.x - r * 0.35, y - 1, r * 0.4, 1.5, Color("#5fbf6a"))
	p.outline()
	return _rec([p.texture()], W / 2.0, float(tall), 1)


static func _bush(v: int) -> Dictionary:
	var W := 30
	var tall := 14
	var p := Painter.new(W, 16 + tall + 4, W / 2.0, float(tall))
	var base := p.proj(0.5, 0.5)
	var greens := [Color("#3f9a46"), Color("#4fb050"), Color("#6cc85a")]
	for i in range(5):
		var ox := (hash2(i, v, 3) - 0.5) * 12.0
		var oy := -3.0 - hash2(i, v, 5) * 6.0
		p.ellipse(base.x + ox, base.y + oy, 4.5, 3.5, greens[i % 3])
	for i in range(4):
		var fx := base.x + (hash2(i, v, 9) - 0.5) * 12.0
		var fy := base.y - 3.0 - hash2(i, v, 11) * 6.0
		p.put(int(fx), int(fy), [Color("#ff8fb1"), Color("#ffe06a"), Color("#ffffff")][v])
	p.outline()
	return _rec([p.texture()], W / 2.0, float(tall), 1)


static func _rock(v: int) -> Dictionary:
	var W := 30
	var tall := 14
	var p := Painter.new(W, 16 + tall + 4, W / 2.0, float(tall))
	var base := p.proj(0.5, 0.5)
	var rw: float = [7.0, 5.5, 8.5][v]
	var rh: float = [5.0, 4.0, 4.5][v]
	var shade := [Color("#6f7389"), Color("#8f93a8"), Color("#b6bacb"), Color("#dfe2ec")]
	# main boulder
	p.ellipse(base.x, base.y - rh, rw, rh + 1.0, shade[0])
	p.ellipse(base.x - 0.8, base.y - rh - 1.0, rw - 1.2, rh, shade[1])
	p.ellipse(base.x - rw * 0.3, base.y - rh - 2.0, rw * 0.55, rh * 0.55, shade[2])
	p.put(int(base.x - rw * 0.45), int(base.y - rh - 3.0), shade[3])
	p.put(int(base.x - rw * 0.45) + 1, int(base.y - rh - 3.0), shade[3])
	# little companion stone
	if v != 1:
		var sx := base.x + rw * 0.9
		p.ellipse(sx, base.y - 1.5, 3.0, 2.0, shade[0])
		p.ellipse(sx - 0.6, base.y - 2.0, 2.2, 1.4, shade[1])
	if v == 2:
		# moss cap
		p.ellipse(base.x - 1.0, base.y - rh * 2.0 + 0.5, rw * 0.5, 1.2, Color("#6cc85a"))
	p.outline()
	return _rec([p.texture()], W / 2.0, float(tall), 1)


static func _crystals(seed: int, cols: Array) -> Dictionary:
	var W := 30
	var tall := 16
	var p := Painter.new(W, 16 + tall + 4, W / 2.0, float(tall))
	var spots := [Vector3(0.35, 0.45, 9), Vector3(0.6, 0.35, 6), Vector3(0.55, 0.65, 11), Vector3(0.25, 0.7, 5)]
	for sp in spots:
		p.box(sp.x, sp.y, 0.14, 0.14, 0.0, sp.z, Color(cols[0]), Color(cols[1]), Color(cols[2]))
	p.rims(0.3)
	p.outline()
	return _rec([p.texture()], W / 2.0, float(tall), 1)


static func _kelp_fronds() -> Dictionary:
	var W := 30
	var tall := 12
	var p := Painter.new(W, 16 + tall + 4, W / 2.0, float(tall))
	var base := p.proj(0.5, 0.5)
	for k in range(5):
		var x0 := base.x + (k - 2) * 4.0
		var y0 := base.y + (hash2(k, 1, 2) - 0.5) * 4.0
		for t in range(6 + k % 3):
			var x := x0 + sin(t * 0.8 + k) * 1.2
			p.put(int(x), int(y0 - t), Color("#3faf5a") if t % 2 == 0 else Color("#6fd06a"))
	p.outline(Color("#155a3a"))
	return _rec([p.texture()], W / 2.0, float(tall), 1)


# ===========================================================================
# UI glyphs
# ===========================================================================
static func ui_icons() -> Dictionary:
	var out := {}
	# demolish: red X on a tile
	var d := Painter.new(32, 24, 16.0, 4.0)
	d.box(0.1, 0.1, 0.8, 0.8, 0.0, 3.0, Color("#ff6b6b"), Color("#d84a4a"), Color("#a83636"))
	d.line(10, 7, 21, 14, Color("#ffffff"), 2)
	d.line(21, 7, 10, 14, Color("#ffffff"), 2)
	d.outline()
	out["demolish"] = d.texture()
	return out
