extends RefCounted
## Style Lab painter: projection-agnostic pixel-art rasteriser.
## Shapes (boxes, cylinders, ellipsoids) are ray-cast per pixel against any
## affine "ground -> screen" projection, lit by a fixed sun with ordered
## dithering, then given coloured outlines. The same sprite recipe therefore
## renders in isometric, top-down 3/4 and low-angle views.

const LIGHT := Vector3(-0.62, -0.18, 0.76)
const SHADOW_FID := -7
const BAYER := [0.0, 0.5, 0.75, 0.25]


# ===========================================================================
class Proj:
	var id: String
	var label: String
	var U: Vector2
	var V: Vector2
	var zs: float
	var inv: Transform2D

	func _init(i: String, l: String, u: Vector2, v: Vector2, z: float) -> void:
		id = i
		label = l
		U = u
		V = v
		zs = z
		inv = Transform2D(U, V, Vector2.ZERO).affine_inverse()

	func scr(u: float, v: float, z: float = 0.0) -> Vector2:
		return u * U + v * V - Vector2(0.0, z * zs)


static func projections() -> Array:
	return [
		Proj.new("topdown", "TOP-DOWN 3/4", Vector2(30, 0), Vector2(0, 24), 1.0),
		Proj.new("iso", "ISOMETRIC", Vector2(24, 12), Vector2(-24, 12), 1.0),
		Proj.new("low", "LOW ANGLE", Vector2(26, 8), Vector2(-26, 8), 1.35),
	]


# Material ramps: darkest -> highlight
const BRASS := ["#4e2f17", "#8a5a24", "#c78e36", "#efc35e", "#fff0a6"]
const TEAL := ["#0f3440", "#1b5f6a", "#2c9294", "#58cbc0", "#b4fff0"]
const CREAM := ["#5e4e40", "#9c886e", "#d6c4a2", "#f3e8cf", "#fffaf0"]
const COPPER := ["#43200f", "#843a22", "#c2623a", "#ec985c", "#ffd2a0"]
const IRON := ["#24263a", "#43475e", "#666d8a", "#9aa2be", "#dee5f5"]
const WOOD := ["#3a2213", "#653c21", "#935f39", "#bf8a57", "#e6b67e"]
const LEAF := ["#174a2a", "#26773a", "#43a84a", "#82d85c", "#cdf58c"]
const STONE := ["#3c3a4c", "#5f5d72", "#8a889e", "#b9b8c9", "#e8e8f0"]
const RED := ["#4a1622", "#8e2a36", "#d0464a", "#f27a6a", "#ffc0a8"]
const SAIL := ["#7a6c66", "#b8aaa2", "#e8ded4", "#fbf6ee", "#ffffff"]


static func ramp(r: Array) -> Array:
	var out := []
	for c in r:
		out.append(Color(c))
	return out


# ===========================================================================
class Painter:
	const LIGHT := Vector3(-0.62, -0.18, 0.76)
	const SHADOW_FID := -7
	const BAYER := [0.0, 0.5, 0.75, 0.25]
	var img: Image
	var fid: PackedInt32Array
	var w: int
	var h: int
	var o: Vector2
	var P
	var _next := 1

	func _init(width: int, height: int, origin: Vector2, proj) -> void:
		w = width
		h = height
		o = origin
		P = proj
		img = Image.create(w, h, false, Image.FORMAT_RGBA8)
		img.fill(Color(0, 0, 0, 0))
		fid = PackedInt32Array()
		fid.resize(w * h)

	func scr(u: float, v: float, z: float = 0.0) -> Vector2:
		return o + P.scr(u, v, z)

	func put(x: int, y: int, col: Color, f: int = 0) -> void:
		if x < 0 or y < 0 or x >= w or y >= h:
			return
		img.set_pixel(x, y, col)
		fid[y * w + x] = f

	func _bbox(pts: Array) -> Rect2i:
		var mn := Vector2(1e9, 1e9)
		var mx := Vector2(-1e9, -1e9)
		for p in pts:
			var s: Vector2 = scr(p.x, p.y, p.z)
			mn = mn.min(s)
			mx = mx.max(s)
		var r := Rect2i(int(floor(mn.x)) - 1, int(floor(mn.y)) - 1, int(ceil(mx.x - mn.x)) + 3, int(ceil(mx.y - mn.y)) + 3)
		return r.intersection(Rect2i(0, 0, w, h))

	func _g0(px: int, py: int) -> Vector2:
		return P.inv * (Vector2(px + 0.5, py + 0.5) - o)

	func _k() -> Vector2:
		return P.inv.basis_xform(Vector2(0.0, P.zs))

	static func shade(rmp: Array, l: float, px: int, py: int) -> Color:
		l += (BAYER[(px % 2) + (py % 2) * 2] - 0.375) * 0.16
		var i := 0
		if l > 0.9:
			i = 4
		elif l > 0.55:
			i = 3
		elif l > 0.18:
			i = 2
		elif l > -0.25:
			i = 1
		return rmp[i]

	## Soft contact shadow on the ground (drawn first, skipped by outlines).
	func shadow(cu: float, cv: float, ru: float, rv: float, alpha: float = 0.28) -> void:
		var r := _bbox([Vector3(cu - ru, cv - rv, 0), Vector3(cu + ru, cv + rv, 0), Vector3(cu - ru, cv + rv, 0), Vector3(cu + ru, cv - rv, 0)])
		for py in range(r.position.y, r.end.y):
			for px in range(r.position.x, r.end.x):
				var g := _g0(px, py)
				var d := Vector2((g.x - cu) / ru, (g.y - cv) / rv)
				if d.length_squared() <= 1.0:
					put(px, py, Color(0.05, 0.08, 0.2, alpha), SHADOW_FID)

	func box(u0: float, v0: float, W: float, D: float, z0: float, H: float,
			rmp: Array, deco: Callable = Callable()) -> void:
		var id := _next * 4
		_next += 1
		var k := _k()
		var r := _bbox([Vector3(u0, v0, z0), Vector3(u0 + W, v0, z0), Vector3(u0, v0 + D, z0), Vector3(u0 + W, v0 + D, z0),
			Vector3(u0, v0, z0 + H), Vector3(u0 + W, v0, z0 + H), Vector3(u0, v0 + D, z0 + H), Vector3(u0 + W, v0 + D, z0 + H)])
		var lu: float = P.U.length()
		var lv: float = P.V.length()
		for py in range(r.position.y, r.end.y):
			for px in range(r.position.x, r.end.x):
				var g0 := _g0(px, py)
				var gt := g0 + (z0 + H) * k
				if gt.x >= u0 and gt.x <= u0 + W and gt.y >= v0 and gt.y <= v0 + D:
					var c: Color = rmp[3]
					if deco.is_valid():
						c = deco.call(0, (gt.x - u0) * lu, (gt.y - v0) * lv, c)
					if c.a > 0.0:
						put(px, py, c, id)
					continue
				if absf(k.y) > 0.0001 and P.V.y > 0.01:
					var z := (v0 + D - g0.y) / k.y
					var u := g0.x + z * k.x
					if u >= u0 and u <= u0 + W and z >= z0 and z <= z0 + H:
						var c1: Color = rmp[2]
						if deco.is_valid():
							c1 = deco.call(1, (u - u0) * lu, z - z0, c1)
						if c1.a > 0.0:
							put(px, py, c1, id + 1)
						continue
				if absf(k.x) > 0.0001 and P.U.y > 0.01:
					var z2 := (u0 + W - g0.x) / k.x
					var v := g0.y + z2 * k.y
					if v >= v0 and v <= v0 + D and z2 >= z0 and z2 <= z0 + H:
						var c2: Color = rmp[1]
						if deco.is_valid():
							c2 = deco.call(2, (v - v0) * lv, z2 - z0, c2)
						if c2.a > 0.0:
							put(px, py, c2, id + 2)

	func cylinder(cu: float, cv: float, r: float, z0: float, H: float, rmp: Array,
			deco: Callable = Callable(), top_rmp: Array = []) -> void:
		var id := _next * 4
		_next += 1
		var k := _k()
		var bb := _bbox([Vector3(cu - r, cv - r, z0), Vector3(cu + r, cv + r, z0), Vector3(cu - r, cv + r, z0), Vector3(cu + r, cv - r, z0),
			Vector3(cu - r, cv - r, z0 + H), Vector3(cu + r, cv + r, z0 + H), Vector3(cu - r, cv + r, z0 + H), Vector3(cu + r, cv - r, z0 + H)])
		var c := Vector2(cu, cv)
		var a := k.dot(k)
		var tr: Array = top_rmp if top_rmp.size() > 0 else rmp
		for py in range(bb.position.y, bb.end.y):
			for px in range(bb.position.x, bb.end.x):
				var g0 := _g0(px, py)
				var gt := g0 + (z0 + H) * k
				if gt.distance_squared_to(c) <= r * r:
					var ct: Color = tr[3]
					var dd := gt.distance_to(c) / r
					if dd > 0.78:
						ct = tr[4] if (gt - c).dot(Vector2(-1, -0.4)) > 0.0 else tr[2]
					if deco.is_valid():
						ct = deco.call(0, (gt.x - cu) / r, (gt.y - cv) / r, ct)
					if ct.a > 0.0:
						put(px, py, ct, id)
					continue
				var d0 := g0 - c
				var b := 2.0 * d0.dot(k)
				var cc := d0.dot(d0) - r * r
				var disc := b * b - 4.0 * a * cc
				if disc < 0.0 or a < 1e-9:
					continue
				var z := (-b + sqrt(disc)) / (2.0 * a)
				if z < z0 or z > z0 + H:
					continue
				var n := ((g0 + z * k) - c) / r
				var l := Vector3(n.x, n.y, 0.0).dot(LIGHT) + 0.25
				var cs := shade(rmp, l, px, py)
				if deco.is_valid():
					cs = deco.call(1, atan2(n.y, n.x), z - z0, cs)
				if cs.a > 0.0:
					put(px, py, cs, id + 1)

	## Ellipsoid (blobs, domes, foliage). zmin clips the bottom flat.
	func blob(cu: float, cv: float, cz: float, ru: float, rv: float, rz: float, rmp: Array,
			zmin: float = -1e9, deco: Callable = Callable(), boost: float = 0.0) -> void:
		var id := _next * 4
		_next += 1
		var k := _k()
		var bb := _bbox([Vector3(cu - ru, cv - rv, cz - rz), Vector3(cu + ru, cv + rv, cz - rz), Vector3(cu - ru, cv + rv, cz - rz), Vector3(cu + ru, cv - rv, cz - rz),
			Vector3(cu - ru, cv - rv, cz + rz), Vector3(cu + ru, cv + rv, cz + rz), Vector3(cu - ru, cv + rv, cz + rz), Vector3(cu + ru, cv - rv, cz + rz)])
		var ax := k.x / ru
		var ay := k.y / rv
		var az := 1.0 / rz
		var A := ax * ax + ay * ay + az * az
		for py in range(bb.position.y, bb.end.y):
			for px in range(bb.position.x, bb.end.x):
				var g0 := _g0(px, py)
				var bx := (g0.x - cu) / ru
				var by := (g0.y - cv) / rv
				var bz := -cz / rz
				var B := 2.0 * (ax * bx + ay * by + az * bz)
				var C := bx * bx + by * by + bz * bz - 1.0
				var disc := B * B - 4.0 * A * C
				if disc < 0.0:
					continue
				var z := (-B + sqrt(disc)) / (2.0 * A)
				if z < zmin:
					continue
				var g := g0 + z * k
				var n := Vector3((g.x - cu) / (ru * ru), (g.y - cv) / (rv * rv), (z - cz) / (rz * rz)).normalized()
				var col := shade(rmp, n.dot(LIGHT) + boost, px, py)
				if deco.is_valid():
					col = deco.call(3, g.x - cu, z - cz, col)
				if col.a > 0.0:
					put(px, py, col, id)

	func px_line(a: Vector2, b: Vector2, col: Color) -> void:
		var n := int(maxf(absf(b.x - a.x), absf(b.y - a.y))) + 1
		for i in range(n + 1):
			var p := a.lerp(b, float(i) / n)
			put(int(floor(p.x)), int(floor(p.y)), col, _next * 4)
		_next += 1

	## Highlight the top edge of every box/cylinder where it meets its own sides.
	func rims(amount: float = 0.18) -> void:
		var src := fid.duplicate()
		for y in range(h - 1):
			for x in range(w):
				var f := src[y * w + x]
				if f <= 0 or f % 4 != 0:
					continue
				var below := src[(y + 1) * w + x]
				if below == f + 1 or below == f + 2:
					img.set_pixel(x, y, img.get_pixel(x, y).lightened(amount))

	## Coloured outline: a dark, cool-shifted version of the neighbouring colour.
	func outline(strength: float = 0.55) -> void:
		var copy: Image = img.duplicate()
		var solid := func(x: int, y: int) -> bool:
			return x >= 0 and y >= 0 and x < w and y < h and fid[y * w + x] != SHADOW_FID and copy.get_pixel(x, y).a > 0.5
		for y in range(h):
			for x in range(w):
				if solid.call(x, y):
					continue
				var acc := Color(0, 0, 0, 0)
				var darkest := 9.0
				for d in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if solid.call(x + d.x, y + d.y):
						var c: Color = copy.get_pixel(x + d.x, y + d.y)
						var lum := c.get_luminance()
						if lum < darkest:
							darkest = lum
							acc = c
				if darkest < 9.0:
					var oc := acc.darkened(strength).lerp(Color("#1c1230"), 0.35)
					oc.a = 1.0
					var under := copy.get_pixel(x, y)
					if under.a > 0.0:
						oc = under.lerp(oc, 0.85)
						oc.a = 1.0
					img.set_pixel(x, y, oc)
					fid[y * w + x] = 0

	func texture() -> ImageTexture:
		return ImageTexture.create_from_image(img)


# ===========================================================================
# Sprite recipes. Each returns {frames, origin, size, lights}. `origin` is the
# image position of the footprint's ground corner (u=0, v=0, z=0). `lights`
# are ground-space points (Vector3) where night glows go.
# ===========================================================================
static func _canvas(P, s: float, up: float, extra: float = 6.0) -> Dictionary:
	# Work out the image size needed for a footprint s x s and height `up`.
	var pts := [P.scr(0, 0, 0), P.scr(s, 0, 0), P.scr(0, s, 0), P.scr(s, s, 0),
		P.scr(0, 0, up), P.scr(s, 0, up), P.scr(0, s, up), P.scr(s, s, up)]
	var mn := Vector2(1e9, 1e9)
	var mx := Vector2(-1e9, -1e9)
	for p in pts:
		mn = mn.min(p)
		mx = mx.max(p)
	var size := Vector2i(int(ceil(mx.x - mn.x + extra * 2)), int(ceil(mx.y - mn.y + extra * 2)))
	return {"size": size, "origin": -mn + Vector2(extra, extra)}


static func _finish(p: Painter) -> ImageTexture:
	p.rims()
	p.outline()
	return p.texture()


static func rivet_band(face: int, a: float, b: float, col: Color, z_lo: float, z_hi: float, rmp: Array) -> Color:
	if face == 0 or face == 3:
		return col
	if b >= z_lo and b <= z_hi:
		if b >= z_hi - 1.0:
			return rmp[4]
		if int(a) % 5 == 2 and absf(b - (z_lo + z_hi) * 0.5) < 0.8:
			return rmp[4]
		return rmp[3]
	return col


static func porthole(a: float, b: float, ac: float, bc: float, r: float, frame_rmp: Array, glass: Array, lit: bool) -> Variant:
	var d := Vector2(a - ac, (b - bc) * 1.1).length()
	if d <= r - 1.2:
		if lit:
			return Color("#ffd27a") if d < r * 0.45 else Color("#ff9e4a")
		if a - ac < -r * 0.2 and b - bc > r * 0.2:
			return glass[4]
		return glass[2] if d < r * 0.55 else glass[1]
	if d <= r:
		return frame_rmp[3]
	return null


static func hub(P) -> Dictionary:
	var B := ramp(BRASS)
	var T := ramp(TEAL)
	var Cr := ramp(CREAM)
	var S := ramp(STONE)
	var Rd := ramp(RED)
	var Wd := ramp(WOOD)
	var cv := _canvas(P, 3.0, 78.0)
	var frames := []
	for f in range(2):
		var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
		p.shadow(1.7, 1.7, 1.8, 1.8, 0.22)
		# stone foundation with brass trim
		p.box(0.05, 0.05, 2.9, 2.9, 0, 5, S, func(face: int, a: float, b: float, c: Color) -> Color:
			if face == 0:
				return S[3] if (int(a / 6.0) + int(b / 6.0)) % 2 == 0 else S[2].lerp(S[3], 0.5)
			if b > 3.5:
				return B[3]
			return c if int(a / 5.0 + (1 if b > 2 else 0)) % 2 == 0 else c.darkened(0.08))
		# plank deck
		p.box(0.2, 0.2, 2.6, 2.6, 5, 1.5, ramp(WOOD), func(face: int, a: float, b: float, c: Color) -> Color:
			if face == 0 and int(a) % 5 == 0:
				return Wd[1]
			return c)
		# lighthouse tower: cream with teal bands
		p.cylinder(1.55, 1.45, 0.62, 6.5, 40, Cr, func(face: int, ang: float, z: float, c: Color) -> Color:
			if face == 1:
				if int(z / 9.0) % 2 == 1:
					return T[2] if c == Cr[2] or c == Cr[3] else (T[3] if c == Cr[4] else T[1])
				# little door + windows on the front
				var front := absf(ang - 1.0) < 0.5
				if front and z < 9.0:
					return Wd[1]
				if front and absf(z - 22.0) < 2.5:
					return Color("#ffd27a") if f == 1 else T[4]
			return c)
		# gallery ring
		p.cylinder(1.55, 1.45, 0.82, 46.5, 2.5, B, func(face: int, a: float, z: float, c: Color) -> Color:
			if face == 0:
				return B[2] if Vector2(a, z).length() < 0.7 else c
			return c)
		# railing posts
		for i in range(8):
			var ang := i * TAU / 8.0
			p.box(1.55 + cos(ang) * 0.74 - 0.03, 1.45 + sin(ang) * 0.74 - 0.03, 0.06, 0.06, 49, 5, B)
		# lantern room (glass) + dome
		p.cylinder(1.55, 1.45, 0.46, 49, 10, T, func(face: int, ang: float, z: float, c: Color) -> Color:
			if face == 1:
				if int((ang + PI) * 4.0) % 3 == 0:
					return B[2]
				if f == 1:
					return Color("#fff2b0") if z > 3 and z < 8 else Color("#ffcf6a")
				return T[4] if z > 6 else T[3]
			return c)
		p.blob(1.55, 1.45, 59.0, 0.55, 0.55, 8.0, T, 59.0, Callable(), 0.15)
		p.box(1.52, 1.42, 0.06, 0.06, 66, 5, B)
		# brass crane on the left
		p.box(0.3, 2.3, 0.18, 0.18, 6.5, 18, B)
		p.box(0.3, 1.7, 0.12, 0.78, 24.5, 2, B)
		p.box(0.32, 1.72, 0.08, 0.08, 14, 10.5, ramp(IRON))
		p.box(0.22, 1.62, 0.28, 0.28, 9, 5, ramp(COPPER))
		# crates & barrel on deck
		p.box(2.2, 2.1, 0.5, 0.5, 6.5, 7, ramp(WOOD), func(face: int, a: float, b: float, c: Color) -> Color:
			if face != 0 and (int(b) == 3 or int(a) % 6 == 0):
				return c.darkened(0.18)
			return c)
		p.box(2.25, 1.55, 0.42, 0.42, 6.5, 6, T)
		p.cylinder(0.75, 2.4, 0.2, 6.5, 8, Rd, func(face: int, ang: float, z: float, c: Color) -> Color:
			if face == 1 and (int(z) == 2 or int(z) == 6):
				return B[3]
			return c)
		frames.append(_finish(p))
	return {"frames": frames, "origin": cv["origin"], "size": 3,
		"lights": [Vector3(1.55, 1.45, 54), Vector3(1.55, 2.07, 22)], "beacon": Vector3(1.55, 1.45, 54)}


static func WOOD_C(i: int) -> Color:
	return Color(WOOD[i])


static func smelter(P) -> Dictionary:
	var B := ramp(BRASS)
	var Cu := ramp(COPPER)
	var S := ramp(STONE)
	var T := ramp(TEAL)
	var cv := _canvas(P, 2.0, 52.0)
	var frames := []
	for f in range(3):
		var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
		p.shadow(1.15, 1.15, 1.25, 1.25)
		p.box(0.05, 0.05, 1.9, 1.9, 0, 4, S)
		# main furnace body: copper with brass rivet bands and glowing portholes
		p.box(0.2, 0.25, 1.45, 1.5, 4, 20, Cu, func(face: int, a: float, b: float, c: Color) -> Color:
			if face == 0:
				return B[2] if a < 3 or b < 3 else Cu[3]
			var rb := rivet_band(face, a, b, c, 0, 3, B)
			if rb != c:
				return rb
			rb = rivet_band(face, a, b, c, 15, 18, B)
			if rb != c:
				return rb
			if face == 1:
				var ph = porthole(a, b, 10.0, 9.0, 4.5, B, T, true)
				if ph != null:
					var pc: Color = ph
					return pc.lightened(0.15 * f) if pc.r > 0.9 else pc
				var ph2 = porthole(a, b, 24.0, 9.0, 4.5, B, T, true)
				if ph2 != null:
					return ph2
			if int(a) % 9 == 0:
				return c.darkened(0.12)
			return c)
		# chimney
		p.cylinder(0.65, 0.7, 0.24, 24, 22, Cu, func(face: int, ang: float, z: float, c: Color) -> Color:
			if face == 0:
				return Color("#2a1a1a") if Vector2(ang, z).length() < 0.6 else B[3]
			if int(z) % 7 == 0 or int(z) % 7 == 1:
				return B[3] if c == Cu[3] or c == Cu[4] else B[2]
			return c)
		# hopper dome
		p.blob(1.25, 1.15, 24, 0.38, 0.38, 6, T, 24.0)
		p.box(1.2, 1.1, 0.1, 0.1, 29, 3, B)
		# pressure gauge
		p.cylinder(1.62, 1.8, 0.12, 10, 2, B)
		frames.append(_finish(p))
	return {"frames": frames, "origin": cv["origin"], "size": 2,
		"lights": [Vector3(0.55, 1.75, 13), Vector3(1.1, 1.75, 13)], "smoke": Vector3(0.65, 0.7, 47)}


static func constructor(P) -> Dictionary:
	var B := ramp(BRASS)
	var T := ramp(TEAL)
	var Cr := ramp(CREAM)
	var I := ramp(IRON)
	var cv := _canvas(P, 2.0, 44.0)
	var frames := []
	for f in range(4):
		var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
		p.shadow(1.15, 1.15, 1.25, 1.25)
		p.box(0.05, 0.05, 1.9, 1.9, 0, 4, ramp(STONE))
		p.box(0.15, 0.2, 1.7, 1.6, 4, 16, T, func(face: int, a: float, b: float, c: Color) -> Color:
			if face == 0:
				if a > 8 and a < 30 and b > 6 and b < 22:
					return I[1] if (int(a) + int(b)) % 2 == 0 else I[2]
				return c
			if b > 6 and b < 9:
				return Cr[3]
			var rb := rivet_band(face, a, b, c, 13, 16, B)
			if rb != c:
				return rb
			if face == 1:
				var ph = porthole(a, b, 10.0, 3.0, 3.0, B, T, false)
				if ph != null:
					return ph
				var lamp := int(a / 6.0) == (f % 4) + 2 and b > 10 and b < 12
				if lamp:
					return Color("#8dff9a")
			return c)
		# brass gantry + press head (animated)
		p.box(0.25, 0.3, 0.14, 0.14, 20, 14, B)
		p.box(1.6, 0.3, 0.14, 0.14, 20, 14, B)
		p.box(0.25, 0.3, 1.49, 0.14, 34, 3, B)
		var ph: float = [0.0, 3.0, 5.0, 3.0][f]
		p.box(0.8, 0.5, 0.4, 0.4, 28.0 - ph, 6, I)
		p.box(0.95, 0.65, 0.1, 0.1, 34.0 - ph, ph + 1.0, B)
		# side tank
		p.cylinder(1.6, 1.5, 0.22, 20, 10, ramp(COPPER))
		p.blob(1.6, 1.5, 30, 0.22, 0.22, 3.0, ramp(COPPER), 30.0)
		frames.append(_finish(p))
	return {"frames": frames, "origin": cv["origin"], "size": 2, "lights": [Vector3(0.6, 1.8, 7)]}


static func miner(P) -> Dictionary:
	var B := ramp(BRASS)
	var T := ramp(TEAL)
	var I := ramp(IRON)
	var cv := _canvas(P, 1.0, 40.0)
	var frames := []
	for f in range(4):
		var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
		p.shadow(0.6, 0.6, 0.6, 0.6)
		p.cylinder(0.5, 0.5, 0.44, 0, 4, B, func(face: int, a: float, z: float, c: Color) -> Color:
			if face == 1 and int((a + PI) * 3.0) % 2 == 0 and int(z) == 2:
				return B[4]
			return c)
		var bob: float = [0.0, 2.0, 4.0, 2.0][f]
		p.cylinder(0.5, 0.5, 0.11, 2.0 - bob * 0.4, 20, I, func(face: int, a: float, z: float, c: Color) -> Color:
			if face == 1 and int(z + a * 2.0 + f * 2) % 4 == 0:
				return c.darkened(0.3)
			return c)
		for lp in [Vector2(0.15, 0.15), Vector2(0.73, 0.15), Vector2(0.15, 0.73), Vector2(0.73, 0.73)]:
			p.box(lp.x, lp.y, 0.1, 0.1, 4, 18, B)
		p.box(0.1, 0.1, 0.8, 0.8, 22.0 - bob, 6, T, func(face: int, a: float, b: float, c: Color) -> Color:
			var rb := rivet_band(face, a, b, c, 0, 2, B)
			if rb != c:
				return rb
			if face == 1:
				var ph = porthole(a, b, 12.0, 3.5, 2.5, B, T, false)
				if ph != null:
					return ph
			return c)
		p.blob(0.5, 0.5, 28.0 - bob, 0.3, 0.3, 4.0, B, 28.0 - bob)
		frames.append(_finish(p))
	return {"frames": frames, "origin": cv["origin"], "size": 1, "lights": [Vector3(0.5, 0.9, 25)]}


static func harvester(P) -> Dictionary:
	var B := ramp(BRASS)
	var T := ramp(TEAL)
	var W := ramp(WOOD)
	var cv := _canvas(P, 1.0, 30.0)
	var frames := []
	for f in range(4):
		var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
		p.blob(0.5, 0.2, 1.0, 0.45, 0.14, 3.0, ramp(RED), 0.0)
		p.blob(0.5, 0.8, 1.0, 0.45, 0.14, 3.0, ramp(RED), 0.0)
		p.box(0.12, 0.15, 0.76, 0.7, 3, 2, W, func(face: int, a: float, b: float, c: Color) -> Color:
			if face == 0 and int(a) % 4 == 0:
				return W[1]
			return c)
		p.cylinder(0.38, 0.5, 0.18, 5, 9, T)
		p.blob(0.38, 0.5, 14, 0.18, 0.18, 3.0, B, 14.0)
		p.box(0.68, 0.45, 0.08, 0.08, 5, 13, B)
		var ang := f * PI / 4.0
		var c := p.scr(0.72, 0.5, 18)
		for kk in range(2):
			var a2 := ang + kk * PI / 2.0
			p.px_line(c - Vector2(cos(a2) * 6, sin(a2) * 2), c + Vector2(cos(a2) * 6, sin(a2) * 2), B[4])
		frames.append(_finish(p))
	return {"frames": frames, "origin": cv["origin"], "size": 1, "lights": [Vector3(0.38, 0.5, 10)]}


# --- nature -----------------------------------------------------------------
static func palm(P, v: int) -> Dictionary:
	var W := ramp(WOOD)
	var L := ramp(LEAF)
	var cv := _canvas(P, 1.0, 46.0, 18.0)
	var frames := []
	var hgt: float = [34.0, 40.0, 30.0][v]
	var lean := Vector2([0.25, -0.2, 0.1][v], [0.1, 0.15, -0.25][v])
	for f in range(3):
		var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
		p.shadow(0.5 + lean.x + 0.25, 0.5 + lean.y + 0.25, 0.45, 0.4, 0.13)
		# trunk as stacked short cylinders following a curve
		var segs := 10
		var top := Vector3.ZERO
		for i in range(segs):
			var t := float(i) / segs
			var off := lean * t * t
			var z := t * hgt
			p.cylinder(0.5 + off.x, 0.5 + off.y, 0.075 - t * 0.02, z, hgt / segs + 0.5, W,
				func(face: int, a: float, zz: float, c: Color) -> Color:
					if face == 1 and int(zz) == 1:
						return c.darkened(0.2)
					return c)
			top = Vector3(0.5 + off.x, 0.5 + off.y, z + hgt / segs)
		# coconuts
		p.blob(top.x + 0.05, top.y + 0.08, top.z - 2, 0.07, 0.07, 2.2, W)
		p.blob(top.x - 0.06, top.y + 0.1, top.z - 3, 0.07, 0.07, 2.2, W)
		# fronds: drooping arcs built from overlapping leaf blobs
		var sway: float = [0.0, 0.06, -0.04][f]
		for pass_i in range(2):
			for k in range(7):
				var ang := k * TAU / 7.0 + v * 0.7
				var dir := Vector2(cos(ang + sway), sin(ang + sway))
				for s in range(13):
					var t2 := float(s) / 12.0
					var pos := Vector2(top.x, top.y) + dir * (t2 * 0.9)
					var z2 := top.z + 2.5 - t2 * t2 * 13.0 - (1.2 if pass_i == 0 else 0.0)
					var rr := 0.075 - t2 * 0.035
					p.blob(pos.x, pos.y, z2, rr, rr, 1.6, L, -1e9, Callable(), -0.35 if pass_i == 0 else 0.15)
		p.blob(top.x, top.y, top.z + 1.5, 0.12, 0.12, 2.5, L, -1e9, Callable(), 0.1)
		frames.append(_finish(p))
	return {"frames": frames, "origin": cv["origin"], "size": 1, "lights": []}


static func bush(P, v: int) -> Dictionary:
	var L := ramp(LEAF)
	var cv := _canvas(P, 1.0, 16.0, 8.0)
	var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
	p.shadow(0.55, 0.55, 0.45, 0.4, 0.22)
	var rng := RandomNumberGenerator.new()
	rng.seed = 77 + v
	for i in range(6):
		p.blob(0.5 + rng.randf_range(-0.22, 0.22), 0.5 + rng.randf_range(-0.22, 0.22), 5.0 + rng.randf_range(0, 5),
			0.2, 0.2, 5.0, L, 0.0, Callable(), 0.05)
	var petals := [Color("#ff8fb1"), Color("#ffe06a"), Color("#ffffff")]
	var img := p.img
	for i in range(7):
		var s := p.scr(0.5 + rng.randf_range(-0.3, 0.3), 0.5 + rng.randf_range(-0.3, 0.3), rng.randf_range(6, 11))
		var x := int(s.x)
		var y := int(s.y)
		if x > 0 and y > 0 and x < p.w and y < p.h and img.get_pixel(x, y).a > 0.5:
			p.put(x, y, petals[v % 3])
	return {"frames": [_finish(p)], "origin": cv["origin"], "size": 1, "lights": []}


static func rock(P, v: int) -> Dictionary:
	var S := ramp(STONE)
	var cv := _canvas(P, 1.0, 14.0, 8.0)
	var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
	p.shadow(0.55, 0.55, 0.42, 0.36, 0.25)
	var sz: float = [1.0, 0.75, 1.2][v]
	p.blob(0.5, 0.5, 1.0, 0.3 * sz, 0.24 * sz, 7.0 * sz, S, 0.0)
	p.blob(0.78, 0.68, 0.0, 0.14, 0.12, 4.0, S, 0.0)
	if v == 2:
		p.blob(0.45, 0.45, 7.5 * sz, 0.16, 0.13, 1.6, ramp(LEAF), 7.0 * sz)
	return {"frames": [_finish(p)], "origin": cv["origin"], "size": 1, "lights": []}


static func crystals(P, kind: String) -> Dictionary:
	var R := ramp(["#3a2c5a", "#5c4a8a", "#8c7cc8", "#c8bcff", "#ffffff"]) if kind == "iron" else ramp(["#5a2a1a", "#a04a2a", "#e07b3a", "#ffb87a", "#c8fff0"])
	var cv := _canvas(P, 1.0, 16.0, 6.0)
	var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
	p.shadow(0.5, 0.5, 0.4, 0.35, 0.2)
	for sp in [Vector3(0.4, 0.45, 12), Vector3(0.62, 0.38, 8), Vector3(0.55, 0.65, 14), Vector3(0.3, 0.68, 6)]:
		p.box(sp.x - 0.05, sp.y - 0.05, 0.1, 0.1, 0, sp.z, R)
		p.blob(sp.x, sp.y, sp.z, 0.07, 0.07, 3.0, R, sp.z)
	return {"frames": [_finish(p)], "origin": cv["origin"], "size": 1, "lights": []}


static func lamp(P) -> Dictionary:
	var B := ramp(BRASS)
	var cv := _canvas(P, 1.0, 30.0, 6.0)
	var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
	p.shadow(0.55, 0.55, 0.2, 0.18, 0.25)
	p.cylinder(0.5, 0.5, 0.1, 0, 3, B)
	p.cylinder(0.5, 0.5, 0.04, 3, 20, ramp(IRON))
	p.cylinder(0.5, 0.5, 0.1, 22, 5, ramp(["#7a5a20", "#c89a40", "#ffe08a", "#fff4c0", "#ffffff"]))
	p.blob(0.5, 0.5, 27, 0.13, 0.13, 2.5, B, 27.0)
	return {"frames": [_finish(p)], "origin": cv["origin"], "size": 1, "lights": [Vector3(0.5, 0.5, 24)]}


static func laundry(P) -> Dictionary:
	# two posts with a line of colourful cloth between them (along u)
	var W := ramp(WOOD)
	var cv := _canvas(P, 2.0, 24.0, 6.0)
	var frames := []
	for f in range(2):
		var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
		p.box(0.2, 0.45, 0.08, 0.08, 0, 20, W)
		p.box(1.7, 0.45, 0.08, 0.08, 0, 20, W)
		var a := p.scr(0.24, 0.49, 19)
		var b := p.scr(1.74, 0.49, 19)
		for i in range(41):
			var t := i / 40.0
			var q := a.lerp(b, t) + Vector2(0, sin(t * PI) * 3.0)
			p.put(int(q.x), int(q.y), Color("#efe6d8"))
		var cloths := [Color("#ff8fb1"), Color("#5fd0c6"), Color("#ffe06a"), Color("#ffffff"), Color("#7aa8ff")]
		for i in range(5):
			var t := 0.15 + i * 0.17
			var q := a.lerp(b, t) + Vector2(0, sin(t * PI) * 3.0)
			var wv := 1 if (i + f) % 2 == 0 else 0
			for yy in range(1, 7 + (i % 2) * 2):
				for xx in range(-2, 3):
					var cc: Color = cloths[i]
					if xx == -2:
						cc = cc.darkened(0.15)
					p.put(int(q.x) + xx + (wv if yy > 4 else 0), int(q.y) + yy, cc)
		frames.append(_finish(p))
	return {"frames": frames, "origin": cv["origin"], "size": 2, "lights": []}


static func boat(P) -> Dictionary:
	var W := ramp(WOOD)
	var cv := _canvas(P, 2.0, 36.0, 8.0)
	var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
	p.blob(1.0, 0.5, 2.0, 0.85, 0.32, 5.0, W, 0.0, func(face: int, a: float, z: float, c: Color) -> Color:
		if z > 2.0:
			return Color("#f3e8cf") if z > 2.5 else Color("#d0464a")
		return c)
	p.blob(1.0, 0.5, 4.8, 0.7, 0.22, 1.2, ramp(["#3a2213", "#653c21", "#935f39", "#a8744a", "#c08a58"]), 4.0)
	p.box(0.97, 0.47, 0.06, 0.06, 4, 28, W)
	var top := p.scr(1.0, 0.5, 31)
	var bot := p.scr(1.0, 0.5, 8)
	for yy in range(int(top.y), int(bot.y)):
		var t := float(yy - top.y) / (bot.y - top.y)
		var wdt := int(2 + t * 12)
		for xx in range(1, wdt):
			p.put(int(top.x) + xx, yy, Color("#fbf6ee") if xx < wdt - 1 else Color("#d8ccc0"))
	return {"frames": [_finish(p)], "origin": cv["origin"], "size": 2, "lights": []}


static func pier(P, length: int) -> Dictionary:
	var W := ramp(WOOD)
	var cv := _canvas(P, float(length), 10.0, 8.0)
	var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
	for i in range(length):
		for side in [0.12, 0.8]:
			p.cylinder(i + 0.5, side + 0.04, 0.06, -6, 10, W)
	p.box(0.0, 0.1, float(length), 0.8, 3.5, 1.5, W, func(face: int, a: float, b: float, c: Color) -> Color:
		if face == 0 and int(a) % 6 == 0:
			return W[1]
		return c)
	return {"frames": [_finish(p)], "origin": cv["origin"], "size": length, "lights": []}


static func drone(P) -> Dictionary:
	var T := ramp(TEAL)
	var B := ramp(BRASS)
	var cv := _canvas(P, 1.0, 14.0, 10.0)
	var frames := []
	for f in range(2):
		var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
		p.blob(0.5, 0.5, 5.0, 0.22, 0.22, 4.0, T, -1e9, Callable(), 0.1)
		p.cylinder(0.5, 0.5, 0.26, 4.0, 1.5, B)
		p.blob(0.5, 0.62, 5.5, 0.08, 0.08, 1.6, ramp(["#1a1a40", "#2a4a8a", "#5fd0ff", "#c0f4ff", "#ffffff"]), -1e9, Callable(), 0.4)
		for k in range(4):
			var a := k * TAU / 4.0 + PI / 4.0
			var cx := 0.5 + cos(a) * 0.38
			var cy := 0.5 + sin(a) * 0.38
			p.cylinder(cx, cy, 0.05, 5.5, 1.5, B)
			var c := p.scr(cx, cy, 8.5)
			var span := 5 if f == 0 else 2
			for xx in range(-span, span + 1):
				p.put(int(c.x) + xx, int(c.y), Color(0.9, 0.95, 1.0, 0.85))
		frames.append(_finish(p))
	return {"frames": frames, "origin": cv["origin"], "size": 1, "lights": [Vector3(0.5, 0.62, 5)]}


## Belt half-segments for this projection: [dir][half][frame]
static func belts(P) -> Array:
	var out := []
	for d in range(4):
		var halves := []
		for half in range(2):
			var frames := []
			for f in range(4):
				frames.append(_belt_half(P, d, half, f))
			halves.append(frames)
		out.append(halves)
	return out


static func _belt_half(P, d: int, half: int, frame: int) -> ImageTexture:
	var cv := _canvas(P, 1.0, 4.0, 2.0)
	var p := Painter.new(cv["size"].x, cv["size"].y, cv["origin"], P)
	var along_u := d == 0 or d == 2
	var forward := d == 0 or d == 1
	var t0 := 0.0 if half == 0 else 0.5
	var t1 := 0.5 if half == 0 else 1.0
	var a0 := t0 if forward else 1.0 - t1
	var a1 := t1 if forward else 1.0 - t0
	var body := ramp(["#122a33", "#1d3d48", "#2b5562", "#3f7280", "#7fb8c0"])
	var B := ramp(BRASS)
	var lu: float = P.U.length()
	var lv: float = P.V.length()
	var deco := func(face: int, a: float, b: float, c: Color) -> Color:
		if face != 0:
			return B[2] if b > 1.0 else B[1]
		var tr: float
		var lat: float
		if along_u:
			tr = a0 + a / lu
			lat = (b / lv) / 0.64
		else:
			tr = a0 + b / lv
			lat = (a / lu) / 0.64
		if not forward:
			tr = 1.0 - tr
		if lat < 0.12 or lat > 0.88:
			return B[3] if lat < 0.06 or lat > 0.94 else B[2]
		var s := fposmod(tr * 5.0 - frame * 0.25, 1.0)
		if s < 0.18:
			return body[3]
		if s < 0.26:
			return body[1]
		return body[2]
	if along_u:
		p.box(a0, 0.18, a1 - a0, 0.64, 0.0, 2.5, body, deco)
	else:
		p.box(0.18, a0, 0.64, a1 - a0, 0.0, 2.5, body, deco)
	p.outline(0.45)
	return p.texture()


## Soft radial glow sprite used for night lights (additive).
static func glow_texture(size: int = 64) -> ImageTexture:
	var img := Image.create(size, size, false, Image.FORMAT_RGBA8)
	var c := size / 2.0
	for y in range(size):
		for x in range(size):
			var d := Vector2(x + 0.5 - c, y + 0.5 - c).length() / c
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a
			# quantise to a few steps so it still reads as pixel art
			a = floor(a * 6.0) / 6.0
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)
