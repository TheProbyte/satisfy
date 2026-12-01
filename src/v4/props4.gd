extends RefCounted
## Cozy seaside-workshop props: timber-framed plaster cottages, stone kilns,
## shingle roofs and brass/copper machinery. Each builder returns
## {node, anim, lights, smoke, steam}; `lights` mark night-glow spots.

const Kit = preload("res://src/v4/kit.gd")

const STONE := Color("#dcd2c1")
const STONE_D := Color("#beb09b")
const COBBLE := Color("#c9bfae")
const PLASTER := Color("#f4ecdb")
const TIMBER := Color("#76503a")
const WOOD := Color("#b27c4e")
const WOOD_D := Color("#805638")
const ROOF_RED := Color("#c96a4e")
const ROOF_TEAL := Color("#4f9e98")
const ROOF_BLUE := Color("#6585b5")
const SHUTTER := Color("#5fae9f")
const BRASS := Color("#dcab52")
const COPPER := Color("#cf7c50")
const IRON := Color("#5d6274")
const GLASS := Color("#ffd99a")
const RED := Color("#d9605a")
const CREAM := Color("#f8f0de")
const TEAL := Color("#62bdb4")
const LEAF := Color("#4f9a45")
const LEAF_L := Color("#8fcb5c")
const TRUNK := Color("#a07a54")

const PLAIN := 0
const PLANKS := 1
const SHINGLES := 2
const STONEY := 3
const BRASSY := 4
const STRIPES := 5
const FOLIAGE := 6
const METAL := 7
const LIT := 8


static func _rec(node: Node3D) -> Dictionary:
	return {"node": node, "anim": [], "lights": [], "smoke": [], "steam": []}


static func _node(parent: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	return n


static func _kit(base: float = 0.0) -> Kit:
	var k := Kit.new()
	k.base_y = base
	return k


static func _rot(facing: Vector3) -> Basis:
	return Basis(Vector3.UP, atan2(facing.x, facing.z))


# --- shared building parts ---------------------------------------------------
## Window on a wall facing `facing`, centred at `c` (its middle), with frame,
## sill, shutters and an optional flower box.
static func window(k: Kit, c: Vector3, w: float, h: float, facing: Vector3, shutters: bool = true, flowers: bool = false) -> void:
	var b := _rot(facing)
	var f := facing.normalized()
	k.box(c - Vector3(0, h * 0.5 + 0.03, 0) + f * 0.01, Vector3(w + 0.07, h + 0.07, 0.035), TIMBER, PLAIN, 0.012, b)
	k.box(c - Vector3(0, h * 0.5, 0) + f * 0.025, Vector3(w, h, 0.02), GLASS, LIT, 0.006, b)
	k.box(c - Vector3(0, 0.01, 0) + f * 0.04, Vector3(0.018, h, 0.012), TIMBER, PLAIN, 0.0, b)
	k.box(c - Vector3(0, h * 0.5 + 0.06, 0) + f * 0.045, Vector3(w + 0.12, 0.035, 0.08), WOOD, PLAIN, 0.012, b)
	if shutters:
		var side := b * Vector3(1, 0, 0)
		for s in [-1.0, 1.0]:
			k.box(c - Vector3(0, h * 0.5 + 0.02, 0) + side * s * (w * 0.5 + 0.07) + f * 0.03, Vector3(w * 0.42, h + 0.03, 0.02), SHUTTER, PLANKS, 0.008, b)
	if flowers:
		k.box(c - Vector3(0, h * 0.5 + 0.13, 0) + f * 0.08, Vector3(w + 0.06, 0.07, 0.09), WOOD_D, PLANKS, 0.015, b)
		var side2 := b * Vector3(1, 0, 0)
		var petals := [Color("#ff8fb1"), Color("#ffe27a"), Color("#ffffff"), Color("#ff8fb1")]
		for i in range(4):
			var p := c - Vector3(0, h * 0.5 - 0.0, 0) + f * 0.09 + side2 * ((i - 1.5) * w * 0.26)
			k.lump(p + Vector3(0, -0.06, 0), 0.04, LEAF, FOLIAGE, Vector3.ONE, 0.2, float(i))
			k.ball(p + Vector3(0, -0.02, 0), 0.022, petals[i], PLAIN)


static func door(k: Kit, c: Vector3, w: float, h: float, facing: Vector3, col: Color = WOOD_D) -> void:
	var b := _rot(facing)
	var f := facing.normalized()
	k.box(c + f * 0.01, Vector3(w + 0.08, h + 0.04, 0.04), TIMBER, PLAIN, 0.012, b)
	k.box(c + f * 0.03, Vector3(w, h, 0.03), col, PLANKS, 0.01, b)
	k.ball(c + Vector3(0, h * 0.5, 0) + f * 0.05 + (b * Vector3(1, 0, 0)) * w * 0.3, 0.016, BRASS, BRASSY)
	k.box(c - Vector3(0, 0.03, 0) + f * 0.08, Vector3(w + 0.14, 0.04, 0.16), COBBLE, STONEY, 0.02, b)


## Plastered walls with a real timber frame (corner posts, mid rail, braces).
static func timber_walls(k: Kit, bottom: Vector3, size: Vector3) -> void:
	k.box(bottom, size, PLASTER, PLAIN, 0.02)
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	var t := 0.06
	for cx in [-hx, hx]:
		for cz in [-hz, hz]:
			k.box(bottom + Vector3(cx, 0, cz), Vector3(t, size.y, t), TIMBER, PLANKS, 0.01)
	for y in [0.02, size.y * 0.52, size.y - 0.03]:
		k.box(bottom + Vector3(0, y, hz), Vector3(size.x, t * 0.8, t * 0.6), TIMBER, PLANKS, 0.008)
		k.box(bottom + Vector3(0, y, -hz), Vector3(size.x, t * 0.8, t * 0.6), TIMBER, PLANKS, 0.008)
		k.box(bottom + Vector3(hx, y, 0), Vector3(t * 0.6, t * 0.8, size.z), TIMBER, PLANKS, 0.008)
		k.box(bottom + Vector3(-hx, y, 0), Vector3(t * 0.6, t * 0.8, size.z), TIMBER, PLANKS, 0.008)
	# diagonal braces on the long walls (lower storey)
	var bh := size.y * 0.5
	var ang := atan2(bh, hx * 0.5)
	for zz in [hz, -hz]:
		for s in [-1.0, 1.0]:
			var len := sqrt(bh * bh + (hx * 0.5) * (hx * 0.5))
			var bb := Basis(Vector3.FORWARD, -ang * s)
			k.box(bottom + Vector3(s * hx * 0.75, bh * 0.5 - len * 0.5 * cos(ang) * 0.0, zz), Vector3(t * 0.6, len, t * 0.5), TIMBER, PLANKS, 0.005, bb)


## Thick shingle roof with eaves, fascia, ridge cap and plaster gables (ridge along x).
static func roof(k: Kit, bottom: Vector3, w: float, d: float, h: float, c: Color) -> void:
	var over := 0.14
	var half := d * 0.5 + over
	var slope := sqrt(half * half + h * h)
	var ang := atan2(h, half)
	for s in [-1.0, 1.0]:
		var b := Basis(Vector3.RIGHT, -ang * s)
		var mid := bottom + Vector3(0, h * 0.5 - over * tan(ang) * 0.5, s * (half * 0.5))
		k.box(mid, Vector3(w + over * 2.0, 0.075, slope), c, SHINGLES, 0.02, b)
		k.box(mid + b * Vector3(0, -0.02, s * slope * 0.5), Vector3(w + over * 2.0, 0.06, 0.035), TIMBER, PLAIN, 0.01, b)
	var ridge := Basis(Vector3.FORWARD, PI / 2.0)
	k.cyl(bottom + Vector3(-(w * 0.5 + over), h + 0.01, 0), 0.05, w + over * 2.0, c.darkened(0.18), SHINGLES, -1.0, 0.02, 10, ridge)
	var g := PrismMesh.new()
	g.size = Vector3(d, h, w - 0.02)
	k.add(g.get_mesh_arrays(), Transform3D(Basis(Vector3.UP, PI / 2.0), bottom + Vector3(0, h * 0.5, 0)), PLASTER, PLAIN)
	for s2 in [-1.0, 1.0]:
		k.cyl(bottom + Vector3(s2 * (w * 0.5 - 0.005), h * 0.42, 0), 0.07, 0.03, TIMBER, PLAIN, -1.0, 0.01, 14, Basis(Vector3.FORWARD, -PI / 2.0 * s2))
		k.cyl(bottom + Vector3(s2 * (w * 0.5 + 0.015), h * 0.42, 0), 0.05, 0.02, GLASS, LIT, -1.0, 0.0, 14, Basis(Vector3.FORWARD, -PI / 2.0 * s2))


static func chimney(k: Kit, bottom: Vector3, h: float) -> Vector3:
	k.box(bottom, Vector3(0.2, h, 0.2), STONE_D, STONEY, 0.02)
	k.box(bottom + Vector3(0, h, 0), Vector3(0.26, 0.05, 0.26), STONE, STONEY, 0.015)
	k.cyl(bottom + Vector3(0, h + 0.05, 0), 0.05, 0.08, COPPER, METAL, -1.0, 0.01, 10)
	return bottom + Vector3(0, h + 0.2, 0)


## Raised stone foundation with a soft bevel and a darker skirting course.
static func plinth(k: Kit, centre: Vector3, sx: float, sz: float, h: float = 0.16) -> void:
	k.box(centre - Vector3(0, h * 0.75, 0), Vector3(sx + 0.06, h * 0.55, sz + 0.06), STONE_D, STONEY, 0.04)
	k.box(centre - Vector3(0, h * 0.45, 0), Vector3(sx, h * 0.5, sz), STONE, STONEY, 0.05)


static func crate(k: Kit, p: Vector3, s: float) -> void:
	k.box(p, Vector3(s, s, s), WOOD, PLANKS, 0.02)
	for y in [0.06, s - 0.06]:
		k.box(p + Vector3(0, y - 0.02, 0), Vector3(s + 0.01, 0.04, s + 0.01), WOOD_D, PLAIN, 0.01)


static func barrel(k: Kit, p: Vector3, r: float, h: float, c: Color) -> void:
	var pts := []
	var radii := []
	for i in range(7):
		var t := i / 6.0
		pts.append(p + Vector3(0, t * h, 0))
		radii.append(r * (0.86 + 0.14 * sin(t * PI)))
	k.tube(pts, radii, c, PLANKS, 14, true)
	k.cyl(p, r * 0.86, 0.01, c.darkened(0.2), PLAIN, -1.0, 0.0, 14)
	for y in [0.18, 0.82]:
		k.cyl(p + Vector3(0, h * y - 0.015, 0), r * (0.88 + 0.14 * sin(y * PI)) + 0.008, 0.03, IRON, METAL, -1.0, 0.008, 14)


# ===========================================================================
static func hub(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	plinth(k, Vector3(1.5, 0.08, 1.5), 2.9, 2.9, 0.22)
	k.box(Vector3(1.5, 0.08, 1.5), Vector3(2.7, 0.06, 2.7), WOOD, PLANKS, 0.02)
	# lighthouse tower: one smooth tapered, striped tube
	var tw := Vector3(1.95, 0.14, 1.05)
	k.cyl(tw, 0.6, 0.18, STONE_D, STONEY, -1.0, 0.05, 22)
	var pts := []
	var radii := []
	for i in range(9):
		var t := i / 8.0
		pts.append(tw + Vector3(0, 0.18 + t * 1.9, 0))
		radii.append(lerpf(0.52, 0.41, t))
	k.tube(pts, radii, RED, STRIPES, 22, false)
	door(k, tw + Vector3(0, 0.18, 0.5), 0.2, 0.36, Vector3(0, 0, 1), Color("#4f8f8a"))
	window(k, tw + Vector3(0, 1.3, 0.44), 0.12, 0.16, Vector3(0, 0, 1), false)
	window(k, tw + Vector3(0.43, 0.85, 0.0), 0.11, 0.14, Vector3(1, 0, 0), false)
	k.cyl(tw + Vector3(0, 2.06, 0), 0.62, 0.08, BRASS, BRASSY, -1.0, 0.03, 24)
	var ring := []
	for i in range(25):
		var a := i * TAU / 24.0
		ring.append(tw + Vector3(cos(a) * 0.58, 2.33, sin(a) * 0.58))
	k.tube(ring, [0.016], BRASS, BRASSY, 6, false)
	for i in range(12):
		var a2 := i * TAU / 12.0
		k.cyl(tw + Vector3(cos(a2) * 0.58, 2.14, sin(a2) * 0.58), 0.012, 0.2, BRASS, BRASSY, -1.0, 0.0, 6)
	k.cyl(tw + Vector3(0, 2.14, 0), 0.34, 0.36, GLASS, LIT, -1.0, 0.02, 18)
	for i in range(8):
		var a3 := i * TAU / 8.0
		k.box(tw + Vector3(cos(a3) * 0.34, 2.14, sin(a3) * 0.34), Vector3(0.025, 0.36, 0.025), IRON, METAL, 0.0)
	k.cyl(tw + Vector3(0, 2.5, 0), 0.4, 0.05, IRON, METAL, -1.0, 0.02, 20)
	k.cone(tw + Vector3(0, 2.55, 0), 0.42, 0.42, ROOF_TEAL, SHINGLES, 22)
	k.ball(tw + Vector3(0, 3.0, 0), 0.05, BRASS, BRASSY)
	k.cyl(tw + Vector3(0, 3.03, 0), 0.01, 0.16, IRON, METAL, -1.0, 0.0, 6)
	r["lights"].append({"pos": at + tw + Vector3(0, 2.3, 0), "col": Color("#ffe3a0"), "size": 2.4, "beacon": true})
	# keeper's cottage
	var ct := Vector3(0.82, 0.11, 1.95)
	timber_walls(k, ct, Vector3(1.15, 0.7, 0.95))
	roof(k, ct + Vector3(0, 0.7, 0), 1.15, 0.95, 0.5, ROOF_RED)
	door(k, ct + Vector3(0.22, 0.0, 0.48), 0.2, 0.4, Vector3(0, 0, 1))
	window(k, ct + Vector3(-0.25, 0.48, 0.48), 0.2, 0.17, Vector3(0, 0, 1), true, true)
	window(k, ct + Vector3(-0.58, 0.46, 0.0), 0.16, 0.15, Vector3(-1, 0, 0), true, false)
	var sm := chimney(k, ct + Vector3(-0.32, 0.85, -0.22), 0.55)
	r["smoke"].append(at + sm)
	r["lights"].append({"pos": at + ct + Vector3(-0.2, 0.3, 0.75), "col": Color("#ffc070"), "size": 1.3})
	# yard props
	k.tube([tw + Vector3(0.48, 0.0, 0.22), tw + Vector3(0.47, 0.8, 0.22), tw + Vector3(0.44, 1.6, 0.2)], [0.035], COPPER, METAL, 8)
	crate(k, Vector3(2.6, 0.11, 2.5), 0.34)
	crate(k, Vector3(2.58, 0.45, 2.5), 0.24)
	barrel(k, Vector3(2.18, 0.11, 2.62), 0.13, 0.34, WOOD)
	barrel(k, Vector3(0.32, 0.11, 0.38), 0.13, 0.34, TEAL)
	k.lump(Vector3(0.25, 0.2, 2.65), 0.16, LEAF, FOLIAGE, Vector3(1, 0.8, 1), 0.15, 3.0)
	k.commit(n)
	# turning brass gear by the door
	var gp := Node3D.new()
	gp.position = Vector3(1.47, 0.48, 2.12)
	n.add_child(gp)
	var gk := _kit(-0.4)
	gk.wheel(Vector3.ZERO, 0.22, 0.06, 10, BRASS)
	gk.commit(gp)
	r["anim"].append({"kind": "spin", "node": gp, "axis": Vector3.RIGHT, "speed": 0.7})
	# flag on a pole
	var fp := _node(n, Vector3(0.32, 0.11, 2.55))
	var fk := _kit(-0.3)
	fk.cyl(Vector3.ZERO, 0.018, 0.95, WOOD_D, PLAIN, -1.0, 0.0, 8)
	fk.ball(Vector3(0, 0.96, 0), 0.025, BRASS, BRASSY)
	fk.commit(fp)
	var flag := Node3D.new()
	flag.position = Vector3(0, 0.9, 0)
	fp.add_child(flag)
	var fl := _kit(-1.0)
	fl.ao_floor = 1.0
	var tri := PrismMesh.new()
	tri.size = Vector3(0.16, 0.34, 0.01)
	fl.add(tri.get_mesh_arrays(), Transform3D(Basis(Vector3.FORWARD, -PI / 2.0), Vector3(0.17, -0.08, 0)), TEAL, PLAIN)
	fl.commit(flag)
	r["anim"].append({"kind": "flap", "node": flag, "amp": 0.3, "speed": 2.6})
	return r


static func smelter(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	plinth(k, Vector3(1, 0.06, 1), 1.9, 1.9, 0.16)
	# beehive stone kiln with an arched, glowing mouth
	var kc := Vector3(0.65, 0.06, 1.15)
	k.lump(kc + Vector3(0, 0.38, 0), 0.52, STONE, STONEY, Vector3(1.0, 0.85, 1.0), 0.05, 2.0, true)
	k.box(kc + Vector3(0, 0.0, 0.42), Vector3(0.38, 0.32, 0.16), STONE_D, STONEY, 0.05)
	k.ball(kc + Vector3(0, 0.3, 0.46), 0.19, STONE_D, STONEY, Vector3(1, 0.7, 0.45), true)
	k.box(kc + Vector3(0, 0.02, 0.52), Vector3(0.24, 0.24, 0.02), Color("#ff9a4a"), LIT, 0.03)
	k.ball(kc + Vector3(0, 0.26, 0.53), 0.12, Color("#ff9a4a"), LIT, Vector3(1, 0.6, 0.1), true)
	r["lights"].append({"pos": at + kc + Vector3(0, 0.15, 0.7), "col": Color("#ff9a4a"), "size": 1.4, "always": true})
	# copper boiler drum on iron saddles, with rivet bands
	var a := Vector3(1.08, 0.66, 0.55)
	var z := Vector3(1.85, 0.66, 0.55)
	k.rod(a, z, 0.29, COPPER, METAL, 20)
	k.ball(a, 0.29, COPPER, METAL, Vector3(0.35, 1, 1))
	k.ball(z, 0.29, COPPER, METAL, Vector3(0.35, 1, 1))
	for xb in [1.18, 1.46, 1.74]:
		k.rod(Vector3(xb - 0.02, 0.66, 0.55), Vector3(xb + 0.02, 0.66, 0.55), 0.302, BRASS, BRASSY, 20)
	for xs in [1.25, 1.7]:
		k.box(Vector3(xs, 0.08, 0.55), Vector3(0.07, 0.34, 0.42), IRON, METAL, 0.02)
	# chimney: stone foot and a tall copper stack, joined to the boiler by a bent pipe
	var ch := Vector3(0.32, 0.06, 0.38)
	k.box(ch, Vector3(0.38, 0.55, 0.38), STONE_D, STONEY, 0.04)
	k.cyl(ch + Vector3(0, 0.55, 0), 0.13, 1.05, COPPER, METAL, 0.11, 0.0, 16)
	for yy in [0.8, 1.2]:
		k.cyl(ch + Vector3(0, yy, 0), 0.135, 0.04, BRASS, BRASSY, -1.0, 0.01, 16)
	k.cyl(ch + Vector3(0, 1.58, 0), 0.16, 0.07, BRASS, BRASSY, -1.0, 0.02, 16)
	r["smoke"].append(at + ch + Vector3(0, 1.72, 0))
	k.tube([Vector3(1.1, 0.92, 0.55), Vector3(0.95, 1.08, 0.5), Vector3(0.7, 1.12, 0.44), Vector3(0.44, 1.12, 0.4)], [0.045], COPPER, METAL, 10)
	k.rod(Vector3(1.5, 0.92, 0.55), Vector3(1.5, 1.08, 0.55), 0.035, BRASS, BRASSY)
	r["steam"].append(at + Vector3(1.5, 1.14, 0.55))
	# gauge + valve wheel + coal heap
	k.cyl(Vector3(1.87, 0.66, 0.55), 0.09, 0.03, CREAM, PLAIN, -1.0, 0.01, 14, Basis(Vector3.FORWARD, PI / 2.0))
	k.cyl(Vector3(1.88, 0.66, 0.55), 0.105, 0.02, BRASS, BRASSY, -1.0, 0.005, 14, Basis(Vector3.FORWARD, PI / 2.0))
	k.wheel(Vector3(1.78, 0.4, 1.2), 0.09, 0.025, 0, RED, PLAIN)
	for i in range(6):
		k.lump(Vector3(1.3 + (i % 3) * 0.09, 0.08 + (i / 3) * 0.05, 1.62 + (i % 2) * 0.05), 0.07, Color("#545266"), STONEY, Vector3(1, 0.7, 1), 0.25, float(i))
	crate(k, Vector3(1.68, 0.06, 1.62), 0.26)
	k.commit(n)
	return r


## Woodcutter's hut (1x1): a little log cabin with an axe in the chopping
## block and a log pile. It gathers wood from the trees around it.
static func woodcutter(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	plinth(k, Vector3(0.5, 0.06, 0.5), 0.94, 0.94, 0.1)
	# log walls
	var c := Vector3(0.42, 0.06, 0.46)
	for i in range(5):
		var yy := 0.06 + i * 0.085
		k.rod(Vector3(c.x - 0.28, yy + 0.04, c.z - 0.24), Vector3(c.x + 0.28, yy + 0.04, c.z - 0.24), 0.045, WOOD if i % 2 else WOOD.darkened(0.08), PLANKS, 8)
		k.rod(Vector3(c.x - 0.28, yy + 0.04, c.z + 0.24), Vector3(c.x + 0.28, yy + 0.04, c.z + 0.24), 0.045, WOOD if i % 2 == 0 else WOOD.darkened(0.08), PLANKS, 8)
		k.rod(Vector3(c.x - 0.26, yy + 0.08, c.z - 0.28), Vector3(c.x - 0.26, yy + 0.08, c.z + 0.28), 0.045, WOOD.darkened(0.04), PLANKS, 8)
		k.rod(Vector3(c.x + 0.26, yy + 0.08, c.z - 0.28), Vector3(c.x + 0.26, yy + 0.08, c.z + 0.28), 0.045, WOOD.darkened(0.04), PLANKS, 8)
	k.box(c + Vector3(0, 0.06, 0), Vector3(0.5, 0.4, 0.44), WOOD_D, PLANKS, 0.02)
	door(k, c + Vector3(0, 0.06, 0.245), 0.14, 0.24, Vector3(0, 0, 1))
	roof(k, c + Vector3(0, 0.5, 0), 0.7, 0.62, 0.3, ROOF_TEAL)
	chimney(k, c + Vector3(0.18, 0.55, -0.12), 0.28)
	r["smoke"].append(at + c + Vector3(0.18, 0.92, -0.12))
	# log pile and chopping block by the door
	for i in range(3):
		k.rod(Vector3(0.62, 0.1 + i * 0.07, 0.78 + i * 0.0), Vector3(0.9, 0.1 + i * 0.07, 0.78), 0.04, Color("#9a6a40"), PLANKS, 8)
	k.cyl(Vector3(0.2, 0.06, 0.84), 0.08, 0.1, Color("#a47a50"), PLANKS, -1.0, 0.01, 12)
	k.rod(Vector3(0.2, 0.16, 0.84), Vector3(0.12, 0.34, 0.88), 0.012, Color("#7a5634"), PLAIN, 6)
	k.box(Vector3(0.2, 0.16, 0.84), Vector3(0.08, 0.05, 0.015), Color("#7d8a93"), METAL, 0.005, Basis(Vector3.FORWARD, 0.4))
	k.commit(n)
	return r


## Sawmill (2x2): an open timber shed with a big spinning saw, a log on the
## bench and planks stacked at the side.
static func sawmill(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	plinth(k, Vector3(1, 0.06, 1), 1.9, 1.9, 0.14)
	# timber frame posts and a shingle roof
	for px in [0.3, 1.7]:
		for pz in [0.35, 1.55]:
			k.box(Vector3(px, 0.06, pz), Vector3(0.1, 0.95, 0.1), TIMBER, PLANKS, 0.02)
	roof(k, Vector3(1.0, 1.0, 0.95), 1.75, 1.55, 0.42, ROOF_RED)
	# the bench and a log on it
	k.box(Vector3(1.0, 0.06, 0.95), Vector3(1.3, 0.34, 0.34), WOOD_D, PLANKS, 0.03)
	k.rod(Vector3(0.42, 0.5, 0.95), Vector3(0.9, 0.5, 0.95), 0.1, Color("#a47a50"), PLANKS, 12)
	k.cyl(Vector3(0.42, 0.5, 0.95), 0.1, 0.01, Color("#e2b98a"), PLAIN, -1.0, 0.0, 12, Basis(Vector3.FORWARD, PI / 2.0))
	# plank stack
	for i in range(4):
		k.box(Vector3(1.55, 0.08 + i * 0.05, 1.45), Vector3(0.5, 0.04, 0.16), Color("#d9b07a") if i % 2 else Color("#cfa36c"), PLANKS, 0.01)
	# brass housing for the saw and its drive wheel
	k.box(Vector3(1.12, 0.4, 0.95), Vector3(0.12, 0.12, 0.5), BRASS, BRASSY, 0.02)
	k.commit(n)
	var saw := Node3D.new()
	saw.position = Vector3(1.12, 0.62, 0.95)
	n.add_child(saw)
	var sk := _kit(-0.6)
	sk.ao_floor = 0.9
	sk.wheel(Vector3.ZERO, 0.26, 0.02, 16, Color("#c8d2d8"), METAL)
	sk.cyl(Vector3(-0.025, 0, 0), 0.06, 0.05, BRASS, BRASSY, -1.0, 0.01, 12, Basis(Vector3.FORWARD, PI / 2.0))
	sk.commit(saw)
	saw.rotation.y = PI / 2.0
	r["anim"].append({"kind": "spin", "node": saw, "axis": Vector3.BACK, "speed": 6.0})
	r["steam"].append(at + Vector3(1.6, 1.3, 0.5))
	return r


static func constructor(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	plinth(k, Vector3(1, 0.06, 1), 1.9, 1.9, 0.16)
	var ws := Vector3(0.82, 0.06, 0.85)
	timber_walls(k, ws, Vector3(1.35, 0.72, 1.05))
	roof(k, ws + Vector3(0, 0.72, 0), 1.35, 1.05, 0.52, ROOF_BLUE)
	door(k, ws + Vector3(0.0, 0.0, 0.53), 0.36, 0.48, Vector3(0, 0, 1), Color("#4f8f8a"))
	window(k, ws + Vector3(-0.45, 0.5, 0.53), 0.2, 0.17, Vector3(0, 0, 1), true, true)
	window(k, ws + Vector3(0.45, 0.5, 0.53), 0.2, 0.17, Vector3(0, 0, 1), true, false)
	r["lights"].append({"pos": at + ws + Vector3(0, 0.3, 0.8), "col": Color("#ffc070"), "size": 1.3})
	# striped awning on posts over the press
	k.box(Vector3(1.05, 0.82, 1.66), Vector3(1.15, 0.035, 0.48), Color("#f3e2bd"), STRIPES, 0.012, Basis(Vector3.RIGHT, 0.28))
	for xx in [0.5, 1.6]:
		k.cyl(Vector3(xx, 0.06, 1.86), 0.025, 0.74, WOOD_D, PLAIN, -1.0, 0.0, 8)
	k.box(Vector3(1.05, 0.06, 1.68), Vector3(0.5, 0.24, 0.3), IRON, METAL, 0.04)
	k.box(Vector3(1.05, 0.3, 1.68), Vector3(0.4, 0.03, 0.22), BRASS, BRASSY, 0.01)
	# little steam engine driving the flywheel
	k.cyl(Vector3(1.6, 0.06, 0.3), 0.15, 0.4, COPPER, METAL, -1.0, 0.04, 16)
	k.ball(Vector3(1.6, 0.46, 0.3), 0.15, COPPER, METAL, Vector3.ONE, true)
	k.rod(Vector3(1.6, 0.56, 0.3), Vector3(1.6, 0.68, 0.3), 0.025, BRASS, BRASSY)
	r["steam"].append(at + Vector3(1.6, 0.72, 0.3))
	barrel(k, Vector3(0.22, 0.06, 0.25), 0.12, 0.32, WOOD)
	crate(k, Vector3(0.22, 0.06, 1.7), 0.26)
	k.commit(n)
	# press head (animated)
	var ph := Node3D.new()
	ph.position = Vector3(1.05, 0.62, 1.68)
	n.add_child(ph)
	var pk := _kit(-0.55)
	pk.box(Vector3(0, -0.1, 0), Vector3(0.24, 0.1, 0.18), BRASS, BRASSY, 0.02)
	pk.rod(Vector3(0, 0.0, 0), Vector3(0, 0.22, 0), 0.028, IRON, METAL)
	pk.commit(ph)
	r["anim"].append({"kind": "piston", "node": ph, "base": ph.position, "amp": 0.12, "speed": 3.0})
	# big spoked flywheel on the east wall
	var fw := Node3D.new()
	fw.position = Vector3(1.64, 0.58, 0.95)
	n.add_child(fw)
	var fk := _kit(-0.5)
	var rim := []
	for i in range(33):
		var a := i * TAU / 32.0
		rim.append(Vector3(0, sin(a), cos(a)) * 0.34)
	fk.tube(rim, [0.035], BRASS, BRASSY, 8, false)
	for i in range(6):
		var a2 := i * TAU / 6.0
		fk.rod(Vector3.ZERO, Vector3(0, sin(a2), cos(a2)) * 0.33, 0.018, BRASS, BRASSY, 6)
	fk.cyl(Vector3(-0.05, 0, 0), 0.06, 0.1, IRON, METAL, -1.0, 0.015, 12, Basis(Vector3.FORWARD, PI / 2.0))
	fk.commit(fw)
	r["anim"].append({"kind": "spin", "node": fw, "axis": Vector3.RIGHT, "speed": 1.8})
	return r


static func miner(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	k.cyl(Vector3(0.5, -0.04, 0.5), 0.47, 0.12, STONE_D, STONEY, -1.0, 0.05, 20)
	# timber derrick with cross braces
	var top := Vector3(0.5, 0.86, 0.5)
	var feet := [Vector3(0.18, 0.08, 0.22), Vector3(0.82, 0.08, 0.22), Vector3(0.18, 0.08, 0.78), Vector3(0.82, 0.08, 0.78)]
	for f in feet:
		k.tube([f, f.lerp(top, 0.5), top], [0.038, 0.032, 0.028], WOOD, PLANKS, 8, false)
	for pair in [[0, 1], [2, 3], [0, 2], [1, 3]]:
		var p0: Vector3 = (feet[pair[0]] as Vector3).lerp(top, 0.35)
		var p1: Vector3 = (feet[pair[1]] as Vector3).lerp(top, 0.35)
		k.rod(p0, p1, 0.02, WOOD_D, PLAIN, 6)
	k.box(top + Vector3(0, -0.02, 0), Vector3(0.14, 0.06, 0.14), IRON, METAL, 0.02)
	# boiler + stack
	k.cyl(Vector3(0.85, 0.08, 0.85), 0.12, 0.3, COPPER, METAL, -1.0, 0.03, 14)
	k.ball(Vector3(0.85, 0.38, 0.85), 0.12, COPPER, METAL, Vector3.ONE, true)
	k.cyl(Vector3(0.85, 0.44, 0.85), 0.03, 0.2, IRON, METAL, -1.0, 0.0, 8)
	r["smoke"].append(at + Vector3(0.85, 0.7, 0.85))
	# ore spill
	for i in range(5):
		k.lump(Vector3(0.18 + i * 0.05, 0.08, 0.8 + (i % 2) * 0.06), 0.055, Color("#8a87a6"), STONEY, Vector3(1, 0.75, 1), 0.25, float(i) * 1.3)
	k.commit(n)
	# rocking walking beam with horse head
	var pv := Node3D.new()
	pv.position = top + Vector3(0, 0.03, 0)
	n.add_child(pv)
	var bk := _kit(-0.9)
	bk.box(Vector3(0, -0.035, 0), Vector3(0.07, 0.07, 0.92), BRASS, BRASSY, 0.02)
	var hh := []
	for i in range(7):
		var a := -PI * 0.5 + i * PI / 6.0
		hh.append(Vector3(0, -0.12 + sin(a) * 0.12, -0.46 + cos(a) * 0.06))
	bk.tube(hh, [0.04], BRASS, BRASSY, 8)
	bk.box(Vector3(0, -0.06, 0.44), Vector3(0.13, 0.13, 0.13), IRON, METAL, 0.03)
	bk.commit(pv)
	r["anim"].append({"kind": "rock", "node": pv, "axis": Vector3.RIGHT, "amp": 0.24, "speed": 2.0})
	# crank wheel turning at the back
	var cw := Node3D.new()
	cw.position = Vector3(0.5, 0.3, 0.9)
	n.add_child(cw)
	var ck := _kit(-0.3)
	ck.wheel(Vector3.ZERO, 0.13, 0.04, 8, IRON, METAL)
	ck.commit(cw)
	r["anim"].append({"kind": "spin", "node": cw, "axis": Vector3.RIGHT, "speed": 2.0})
	r["lights"].append({"pos": at + Vector3(0.85, 0.25, 1.0), "col": Color("#ffc070"), "size": 0.7})
	return r


static func harvester(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit(-0.2)
	for zz in [0.18, 0.82]:
		k.tube([Vector3(0.05, 0.02, zz), Vector3(0.5, 0.0, zz), Vector3(0.95, 0.02, zz)], [0.09, 0.11, 0.09], WOOD_D, PLANKS, 10)
	for i in range(8):
		k.box(Vector3(0.1 + i * 0.115, 0.08, 0.5), Vector3(0.1, 0.035, 0.84), WOOD if i % 2 else WOOD.darkened(0.06), PLANKS, 0.01)
	timber_walls(k, Vector3(0.36, 0.11, 0.5), Vector3(0.42, 0.34, 0.42))
	roof(k, Vector3(0.36, 0.45, 0.5), 0.42, 0.42, 0.24, ROOF_TEAL)
	window(k, Vector3(0.36, 0.33, 0.715), 0.1, 0.1, Vector3(0, 0, 1), false)
	k.cyl(Vector3(0.78, 0.11, 0.3), 0.1, 0.14, WOOD_D, PLANKS, -1.0, 0.02, 12)
	for i in range(5):
		k.lump(Vector3(0.74 + (i % 2) * 0.06, 0.27, 0.27 + i * 0.015), 0.05, Color("#4f9a52"), FOLIAGE, Vector3(1, 0.8, 1), 0.2, float(i))
	k.commit(n)
	var wh := Node3D.new()
	wh.position = Vector3(1.0, 0.16, 0.62)
	n.add_child(wh)
	var wk := _kit(-0.5)
	var rim := []
	for i in range(25):
		var a := i * TAU / 24.0
		rim.append(Vector3(0, sin(a), cos(a)) * 0.2)
	wk.tube(rim, [0.02], WOOD_D, PLANKS, 6, false)
	for i in range(8):
		var a2 := i * TAU / 8.0
		wk.box(Vector3(0, sin(a2), cos(a2)) * 0.15 - Vector3(0, 0.05, 0), Vector3(0.1, 0.1, 0.02), WOOD, PLANKS, 0.005, Basis(Vector3.RIGHT, -a2))
	wk.commit(wh)
	r["anim"].append({"kind": "spin", "node": wh, "axis": Vector3.RIGHT, "speed": 1.3})
	r["anim"].append({"kind": "bob", "node": n, "base": at, "amp": 0.02, "speed": 1.5})
	r["lights"].append({"pos": at + Vector3(0.36, 0.3, 0.8), "col": Color("#ffc070"), "size": 0.7})
	return r


static func lamp(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	k.cyl(Vector3(0.5, 0, 0.5), 0.08, 0.06, STONE_D, STONEY, -1.0, 0.02, 12)
	k.tube([Vector3(0.5, 0.05, 0.5), Vector3(0.5, 0.5, 0.5), Vector3(0.5, 0.74, 0.5), Vector3(0.55, 0.82, 0.5), Vector3(0.64, 0.82, 0.5)],
		[0.03, 0.022, 0.02, 0.018, 0.016], IRON, METAL, 8)
	k.rod(Vector3(0.66, 0.82, 0.5), Vector3(0.66, 0.76, 0.5), 0.006, IRON, METAL, 4)
	var lc := Vector3(0.66, 0.6, 0.5)
	k.box(lc, Vector3(0.1, 0.14, 0.1), GLASS, LIT, 0.02)
	for cx in [-0.05, 0.05]:
		for cz in [-0.05, 0.05]:
			k.box(lc + Vector3(cx, 0, cz), Vector3(0.015, 0.14, 0.015), IRON, METAL, 0.0)
	k.box(lc - Vector3(0, 0.02, 0), Vector3(0.12, 0.025, 0.12), IRON, METAL, 0.01)
	k.cone(lc + Vector3(0, 0.14, 0), 0.085, 0.07, BRASS, BRASSY, 12)
	k.commit(n)
	r["lights"].append({"pos": at + lc + Vector3(0, 0.07, 0), "col": Color("#ffcf80"), "size": 1.6})
	return r


static func laundry(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	for xx in [0.2, 1.8]:
		k.cyl(Vector3(xx, 0, 0.5), 0.03, 0.74, WOOD_D, PLAIN, -1.0, 0.0, 8)
		k.box(Vector3(xx, 0.68, 0.5), Vector3(0.05, 0.03, 0.16), WOOD_D, PLAIN, 0.008)
	var line := []
	for i in range(9):
		var tt := i / 8.0
		line.append(Vector3(lerpf(0.2, 1.8, tt), 0.7 - sin(tt * PI) * 0.05, 0.5))
	k.tube(line, [0.006], CREAM, PLAIN, 5, false)
	k.commit(n)
	var cols := [Color("#ff9ab8"), TEAL, Color("#ffe27a"), Color("#ffffff"), Color("#8ab4ff")]
	for i in range(5):
		var tt2 := 0.15 + i * 0.175
		var cp := Node3D.new()
		cp.position = Vector3(lerpf(0.2, 1.8, tt2), 0.7 - sin(tt2 * PI) * 0.05, 0.5)
		n.add_child(cp)
		var ck := _kit(-0.7)
		ck.ao_floor = 1.0
		var hh := 0.2 + (i % 2) * 0.07
		ck.box(Vector3(0, -hh, 0), Vector3(0.19, hh, 0.012), cols[i], PLAIN, 0.004)
		ck.box(Vector3(-0.06, -0.01, 0), Vector3(0.015, 0.04, 0.02), WOOD, PLAIN, 0.0)
		ck.box(Vector3(0.06, -0.01, 0), Vector3(0.015, 0.04, 0.02), WOOD, PLAIN, 0.0)
		ck.commit(cp)
		r["anim"].append({"kind": "flap", "node": cp, "amp": 0.22, "speed": 1.7 + i * 0.25})
	return r


static func boat(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit(-0.3)
	k.lump(Vector3(1.0, 0.04, 0.5), 0.8, CREAM, STRIPES, Vector3(1.0, 0.22, 0.36), 0.0, 0.0)
	k.box(Vector3(1.0, 0.1, 0.5), Vector3(1.1, 0.03, 0.42), WOOD, PLANKS, 0.02)
	k.cyl(Vector3(1.0, 0.1, 0.5), 0.022, 1.1, WOOD_D, PLAIN, -1.0, 0.0, 8)
	var sail := PrismMesh.new()
	sail.size = Vector3(0.6, 0.85, 0.015)
	sail.left_to_right = 0.0
	k.add(sail.get_mesh_arrays(), Transform3D(Basis(), Vector3(1.32, 0.66, 0.5)), CREAM, PLAIN)
	k.commit(n)
	r["anim"].append({"kind": "bob", "node": n, "base": at, "amp": 0.03, "speed": 1.3})
	return r


static func pier(parent: Node3D, at: Vector3, length: int) -> Dictionary:
	var n := _node(parent, at)
	var k := _kit(-0.4)
	for i in range(length + 1):
		for zz in [0.1, 0.9]:
			k.cyl(Vector3(i * 1.0 + 0.05, -0.5, zz), 0.05, 0.7, WOOD_D, PLAIN, -1.0, 0.02, 10)
	for zz2 in [0.12, 0.88]:
		k.box(Vector3(length * 0.5, 0.06, zz2), Vector3(float(length) + 0.1, 0.05, 0.06), WOOD_D, PLANKS, 0.01)
	for i in range(length * 5):
		k.box(Vector3(i * 0.2 + 0.1, 0.09, 0.5), Vector3(0.18, 0.035, 0.88), WOOD if i % 3 else WOOD.darkened(0.08), PLANKS, 0.012)
	k.commit(n)
	return _rec(n)


static func palm(parent: Node3D, at: Vector3, v: int) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	var hgt: float = [1.5, 1.8, 1.3][v]
	var lean := Vector3([0.32, -0.26, 0.16][v], 0, [0.12, 0.22, -0.3][v])
	var pts := []
	var radii := []
	for i in range(10):
		var t := i / 9.0
		pts.append(Vector3(0.5, 0, 0.5) + lean * t * t + Vector3(0, hgt * t, 0))
		radii.append(lerpf(0.085, 0.05, t))
	k.tube(pts, radii, TRUNK, PLANKS, 10, false)
	k.lump(Vector3(0.5, 0.02, 0.5), 0.1, TRUNK.darkened(0.15), PLAIN, Vector3(1.2, 0.4, 1.2), 0.2, 1.0)
	k.commit(n)
	var top: Vector3 = pts[pts.size() - 1]
	var crown := Node3D.new()
	crown.position = top
	n.add_child(crown)
	var ck := _kit(-hgt)
	ck.ao_floor = 0.85
	ck.lump(Vector3.ZERO, 0.08, TRUNK.darkened(0.1), PLAIN, Vector3(1, 0.8, 1), 0.2, 2.0)
	for j in range(9):
		var ang := j * TAU / 9.0 + v * 0.5
		var length := 0.85 + 0.15 * sin(j * 2.3)
		ck.frond(Vector3(0, 0.02, 0), Vector3(cos(ang), 0, sin(ang)), length, 0.17, 0.22, 0.72, LEAF, LEAF_L)
	for j in range(3):
		var ang2 := j * TAU / 3.0 + 0.5
		ck.frond(Vector3(0, 0.04, 0), Vector3(cos(ang2), 0, sin(ang2)), 0.45, 0.1, 0.38, 0.2, LEAF_L, LEAF_L.lightened(0.1))
	for j in range(3):
		var ang3 := j * TAU / 3.0
		ck.ball(Vector3(cos(ang3) * 0.07, -0.08, sin(ang3) * 0.07), 0.055, Color("#7a5a36"), PLAIN)
	ck.commit(crown)
	r["anim"].append({"kind": "sway", "node": crown, "amp": 0.045, "speed": 1.0 + v * 0.2})
	return r


## A round, cozy broadleaf tree (the forest's wood). v: 0 deep green, 1 fresh, 2 golden.
static func tree(parent: Node3D, at: Vector3, v: int) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	var bark := Color("#8a6446")
	var hgt: float = [0.78, 0.98, 0.66][v]
	var bend := Vector3([0.07, -0.05, 0.04][v], 0, [0.03, 0.06, -0.06][v])
	var pts := []
	var radii := []
	for i in range(8):
		var t := i / 7.0
		pts.append(Vector3(0.5, 0, 0.5) + bend * t * t + Vector3(0, hgt * t, 0))
		radii.append(lerpf(0.085, 0.055, t))
	k.tube(pts, radii, bark, PLANKS, 9, false)
	k.lump(Vector3(0.5, 0.02, 0.5), 0.11, bark.darkened(0.15), PLAIN, Vector3(1.3, 0.35, 1.3), 0.25, 2.0 + v)
	var mid: Vector3 = pts[5]
	k.rod(mid, mid + Vector3(0.16, 0.16, -0.06), 0.022, bark, PLAIN, 6)
	k.rod(mid - Vector3(0, 0.08, 0), mid + Vector3(-0.13, 0.1, 0.1), 0.02, bark, PLAIN, 6)
	k.commit(n)
	var top: Vector3 = pts[pts.size() - 1]
	var crown := Node3D.new()
	crown.position = top
	n.add_child(crown)
	var ck := _kit(-hgt)
	ck.ao_floor = 0.7
	var sets := [[Color("#4f9440"), Color("#5ea64a"), Color("#3f8238")],
		[Color("#6cb54e"), Color("#82c45a"), Color("#5aa646")],
		[Color("#9fbf4e"), Color("#c2c95a"), Color("#88b049")]]
	var g: Array = sets[v]
	var rng := RandomNumberGenerator.new()
	rng.seed = 70 + v
	var size: float = [1.0, 1.12, 0.9][v]
	ck.lump(Vector3(0, 0.16, 0) * size, 0.36 * size, g[0], FOLIAGE, Vector3(1, 0.86, 1), 0.16, 1.0 + v)
	for i in range(5):
		var a := i * TAU / 5.0 + rng.randf() * 0.5
		var rr := rng.randf_range(0.18, 0.26) * size
		var p := Vector3(cos(a) * rr, rng.randf_range(0.0, 0.22) * size, sin(a) * rr)
		ck.lump(p, rng.randf_range(0.18, 0.25) * size, g[i % 3], FOLIAGE, Vector3(1, 0.85, 1), 0.2, rng.randf() * 10.0)
	ck.lump(Vector3(0.02, 0.4, -0.02) * size, 0.2 * size, g[1].lightened(0.06), FOLIAGE, Vector3(1, 0.8, 1), 0.2, 5.0 + v)
	ck.commit(crown)
	r["anim"].append({"kind": "sway", "node": crown, "amp": 0.022, "speed": 0.8 + v * 0.15})
	return r


static func bush(parent: Node3D, at: Vector3, v: int) -> Dictionary:
	var n := _node(parent, at)
	var k := _kit()
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + v
	var greens := [LEAF, LEAF.lerp(LEAF_L, 0.5), LEAF_L]
	for i in range(5):
		var p := Vector3(0.5 + rng.randf_range(-0.14, 0.14), 0.12 + rng.randf() * 0.08, 0.5 + rng.randf_range(-0.14, 0.14))
		k.lump(p, rng.randf_range(0.13, 0.19), greens[i % 3], FOLIAGE, Vector3(1, 0.85, 1), 0.18, rng.randf() * 10.0, true)
	var petals := [Color("#ff9ab8"), Color("#ffe27a"), Color("#ffffff")]
	for i in range(9):
		var a := rng.randf() * TAU
		var rr := rng.randf_range(0.12, 0.22)
		k.ball(Vector3(0.5 + cos(a) * rr, 0.2 + rng.randf() * 0.12, 0.5 + sin(a) * rr), 0.026, petals[v % 3], PLAIN)
	k.commit(n)
	return _rec(n)


static func rock(parent: Node3D, at: Vector3, v: int) -> Dictionary:
	var n := _node(parent, at)
	var k := _kit()
	var sz: float = [1.0, 0.75, 1.3][v]
	k.lump(Vector3(0.5, 0.06, 0.5), 0.24 * sz, Color("#bcb7c4"), STONEY, Vector3(1.25, 0.72, 1.0), 0.14, 3.0 + v, true)
	k.lump(Vector3(0.76, 0.03, 0.68), 0.11 * sz, Color("#aaa5b4"), STONEY, Vector3(1.1, 0.7, 1.0), 0.18, 7.0 + v, true)
	if v != 1:
		k.lump(Vector3(0.46, 0.18 * sz, 0.46), 0.13 * sz, LEAF_L, FOLIAGE, Vector3(1.3, 0.3, 1.0), 0.2, 1.0)
	k.commit(n)
	return _rec(n)


static func ore(parent: Node3D, at: Vector3, kind: String) -> Dictionary:
	var n := _node(parent, at)
	var k := _kit()
	var c := Color("#8f8cb8") if kind == "iron" else Color("#e0874e")
	var c2 := Color("#d4d0f4") if kind == "iron" else Color("#6fd0b0")
	k.lump(Vector3(0.5, 0.05, 0.5), 0.3, Color("#b8b2bf"), STONEY, Vector3(1.2, 0.55, 1.0), 0.15, 4.0, true)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3 if kind == "iron" else 9
	for i in range(8):
		var a := rng.randf() * TAU
		var rr := rng.randf_range(0.05, 0.3)
		var p := Vector3(0.5 + cos(a) * rr, 0.12 + (0.3 - rr) * 0.4, 0.5 + sin(a) * rr)
		if i < 5:
			k.lump(p, rng.randf_range(0.05, 0.08), c, METAL, Vector3(1, 0.9, 1), 0.3, float(i))
		else:
			k.box(p, Vector3(0.045, 0.14, 0.045), c2, LIT if kind == "iron" else METAL, 0.01, Basis(Vector3(rng.randf() - 0.5, 0, rng.randf() - 0.5).normalized(), 0.3))
	k.commit(n)
	return _rec(n)


## A resource node: a fixed outcrop drills will sit on. Rich nodes are bigger
## and sparkle. kinds: ironsand, copper, clay, stone.
static func res_node(parent: Node3D, at: Vector3, kind: String, rich: bool) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	var sz := 1.25 if rich else 1.0
	var pal := {
		"ironsand": [Color("#5f5a6e"), Color("#8f8cb8"), Color("#d4d0f4"), LIT],
		"copper": [Color("#b8b2bf"), Color("#e0874e"), Color("#6fd0b0"), METAL],
		"clay": [Color("#a8785a"), Color("#c9805a"), Color("#e6b08a"), PLAIN],
		"stone": [Color("#b6b1c0"), Color("#d6d0c6"), Color("#ece6da"), STONEY],
	}
	var c: Array = pal.get(kind, pal["stone"])
	var rng := RandomNumberGenerator.new()
	rng.seed = kind.hash() + (7 if rich else 0)
	var mid := Vector3(0.5, 0, 0.5)
	if kind == "ironsand":
		# a dark, glittering patch of sand with lumps of ore on it
		k.lump(mid + Vector3(0, 0.0, 0), 0.46 * sz, c[0], PLAIN, Vector3(1.2, 0.12, 1.0), 0.25, 2.0, true)
		for i in range(6):
			var a := rng.randf() * TAU
			var rr := rng.randf_range(0.05, 0.3) * sz
			k.lump(mid + Vector3(cos(a) * rr, 0.04, sin(a) * rr), rng.randf_range(0.06, 0.1) * sz, c[1], METAL, Vector3(1.1, 0.7, 1), 0.3, float(i))
	elif kind == "clay":
		# soft, wet-looking mounds
		k.lump(mid, 0.4 * sz, c[0], PLAIN, Vector3(1.3, 0.35, 1.1), 0.2, 3.0, true)
		for i in range(4):
			var a2 := i * TAU / 4.0 + rng.randf() * 0.6
			var rr2 := rng.randf_range(0.12, 0.26) * sz
			k.lump(mid + Vector3(cos(a2) * rr2, 0.08, sin(a2) * rr2), rng.randf_range(0.1, 0.15) * sz, c[1], PLAIN, Vector3(1, 0.7, 1), 0.2, float(i) + 4.0, true)
	else:
		k.lump(mid + Vector3(0, 0.05, 0), 0.3 * sz, c[0], STONEY, Vector3(1.2, 0.55, 1.0), 0.15, 4.0, true)
		for i in range(5):
			var a3 := rng.randf() * TAU
			var rr3 := rng.randf_range(0.05, 0.28) * sz
			var p := mid + Vector3(cos(a3) * rr3, 0.12 + (0.3 - rr3) * 0.4, sin(a3) * rr3)
			if kind == "stone":
				k.box(p - Vector3(0, 0.05, 0), Vector3(0.12, 0.1, 0.1) * sz, c[1], STONEY, 0.02, Basis(Vector3.UP, rng.randf() * TAU))
			else:
				k.lump(p, rng.randf_range(0.05, 0.08) * sz, c[1], METAL, Vector3(1, 0.9, 1), 0.3, float(i))
	# crystals / cut blocks on top (more on rich nodes)
	for i in range(5 if rich else 3):
		var a4 := rng.randf() * TAU
		var rr4 := rng.randf_range(0.05, 0.22) * sz
		var p4 := mid + Vector3(cos(a4) * rr4, 0.1, sin(a4) * rr4)
		k.box(p4, Vector3(0.045, 0.14, 0.045) * sz, c[2], c[3], 0.01, Basis(Vector3(rng.randf() - 0.5, 0, rng.randf() - 0.5).normalized(), 0.3))
	k.commit(n)
	return r


## The supply crate beside the lighthouse: stacked crates, a barrel and a pennant.
static func supply(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	k.box(Vector3(0.5, 0.0, 0.5), Vector3(0.92, 0.06, 0.92), WOOD_D, PLANKS, 0.02)
	crate(k, Vector3(0.32, 0.06, 0.36), 0.36)
	crate(k, Vector3(0.68, 0.06, 0.4), 0.32)
	crate(k, Vector3(0.45, 0.42, 0.4), 0.28)
	barrel(k, Vector3(0.66, 0.06, 0.74), 0.13, 0.32, Color("#9a6a40"))
	k.cyl(Vector3(0.18, 0.06, 0.76), 0.018, 0.95, WOOD_D, PLAIN, -1.0, 0.0, 6)
	k.commit(n)
	var flag := Node3D.new()
	flag.position = Vector3(0.18, 0.92, 0.76)
	n.add_child(flag)
	var fk := _kit(-0.9)
	fk.box(Vector3(0.14, -0.08, 0), Vector3(0.26, 0.15, 0.012), TEAL, PLAIN, 0.01)
	fk.commit(flag)
	r["anim"].append({"kind": "flap", "node": flag, "amp": 0.3, "speed": 2.2})
	return r


## Tide Mill (2x2 on the shore): a stone mill house with a big wooden water
## wheel on its east side that dips into the sea. The tide turns it.
static func tidemill(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	plinth(k, Vector3(1, 0.06, 1), 1.9, 1.9, 0.14)
	var c := Vector3(0.9, 0.06, 1.0)
	k.box(c, Vector3(1.25, 0.95, 1.3), STONE, STONEY, 0.05)
	timber_walls(k, c + Vector3(0, 0.95, 0), Vector3(1.25, 0.4, 1.3))
	roof(k, c + Vector3(0, 1.35, 0), 1.5, 1.55, 0.6, ROOF_BLUE)
	window(k, c + Vector3(-0.63, 0.55, 0.0), 0.26, 0.3, Vector3(-1, 0, 0), true, true)
	door(k, c + Vector3(0, 0.0, 0.66), 0.3, 0.5, Vector3(0, 0, 1))
	# axle housing through the east wall, and a little jetty out to the wheel
	k.box(Vector3(1.58, 0.32, 1.0), Vector3(0.12, 0.24, 0.3), STONE_D, STONEY, 0.03)
	k.rod(Vector3(1.5, 0.34, 1.0), Vector3(3.25, 0.34, 1.0), 0.06, IRON, METAL, 10)
	for i in range(7):
		k.box(Vector3(2.05 + i * 0.18, 0.12, 0.62), Vector3(0.16, 0.04, 0.28), WOOD if i % 2 else WOOD.darkened(0.08), PLANKS, 0.01)
		k.box(Vector3(2.05 + i * 0.18, 0.12, 1.38), Vector3(0.16, 0.04, 0.28), WOOD if i % 2 == 0 else WOOD.darkened(0.08), PLANKS, 0.01)
	for px in [2.0, 2.6, 3.15]:
		for pz in [0.5, 1.5]:
			k.cyl(Vector3(px, -0.6, pz), 0.045, 0.76, WOOD_D, PLAIN, -1.0, 0.01, 8)
	k.box(Vector3(3.2, 0.12, 1.0), Vector3(0.12, 0.34, 1.1), WOOD_D, PLANKS, 0.02)
	# brass gear box by the socket on the west side
	k.box(Vector3(0.1, 0.06, 1.0), Vector3(0.2, 0.26, 0.3), BRASS, BRASSY, 0.03)
	k.commit(n)
	var wheel := Node3D.new()
	wheel.position = Vector3(3.4, 0.34, 1.0)
	n.add_child(wheel)
	var wk := _kit(-1.0)
	wk.ao_floor = 0.85
	# rim, hub and paddles; the wheel's axis is x
	for i in range(16):
		var a0 := i * TAU / 16.0
		var a1 := (i + 1) * TAU / 16.0
		for side in [-0.14, 0.14]:
			wk.rod(Vector3(side, cos(a0) * 0.62, sin(a0) * 0.62), Vector3(side, cos(a1) * 0.62, sin(a1) * 0.62), 0.03, WOOD_D, PLANKS, 6)
	for i in range(8):
		var a := i * TAU / 8.0
		wk.rod(Vector3(0, 0, 0), Vector3(0, cos(a) * 0.6, sin(a) * 0.6), 0.025, WOOD, PLANKS, 6)
		var pb := Basis(Vector3.RIGHT, -a)
		wk.box(Vector3(0, cos(a) * 0.62, sin(a) * 0.62) - pb * Vector3(0, 0.08, 0), Vector3(0.3, 0.16, 0.04), WOOD, PLANKS, 0.01, pb)
	wk.cyl(Vector3(-0.17, 0, 0), 0.1, 0.34, BRASS, BRASSY, -1.0, 0.02, 12, Basis(Vector3.FORWARD, PI / 2.0))
	wk.commit(wheel)
	r["anim"].append({"kind": "spin", "node": wheel, "axis": Vector3.RIGHT, "speed": 0.9})
	r["steam"].append(at + Vector3(3.4, 0.05, 1.45))
	return r


## Gearbox: a small brass housing on a stone base with a gear turning on top.
## Drive shafts branch and turn here.
static func gearbox(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	k.box(Vector3(0.5, 0.0, 0.5), Vector3(0.56, 0.12, 0.56), STONE_D, STONEY, 0.03)
	k.box(Vector3(0.5, 0.12, 0.5), Vector3(0.36, 0.22, 0.36), BRASS, BRASSY, 0.04)
	k.commit(n)
	var g := Node3D.new()
	g.position = Vector3(0.5, 0.36, 0.5)
	n.add_child(g)
	var gk := _kit(-0.4)
	gk.ao_floor = 0.9
	gk.wheel(Vector3.ZERO, 0.16, 0.04, 10, COPPER, METAL)
	gk.commit(g)
	g.rotation.z = PI / 2.0
	r["anim"].append({"kind": "spin", "node": g, "axis": Vector3.UP, "speed": 1.6})
	return r


## The Assembler: a teal-roofed workshop with a little gantry crane over its bench.
static func assembler(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	plinth(k, Vector3(1, 0.06, 1), 1.9, 1.9, 0.15)
	var ws := Vector3(0.75, 0.06, 0.8)
	timber_walls(k, ws, Vector3(1.2, 0.66, 1.0))
	roof(k, ws + Vector3(0, 0.66, 0), 1.2, 1.0, 0.46, ROOF_TEAL)
	door(k, ws + Vector3(0.0, 0.0, 0.51), 0.34, 0.46, Vector3(0, 0, 1), Color("#4f8f8a"))
	window(k, ws + Vector3(-0.4, 0.46, 0.51), 0.18, 0.16, Vector3(0, 0, 1), true, true)
	r["lights"].append({"pos": at + ws + Vector3(0, 0.3, 0.8), "col": Color("#ffc070"), "size": 1.2})
	# gantry over the bench
	for gx in [1.35, 1.85]:
		k.box(Vector3(gx, 0.06, 1.55), Vector3(0.07, 0.95, 0.07), IRON, METAL, 0.015)
	k.box(Vector3(1.6, 1.0, 1.55), Vector3(0.62, 0.07, 0.09), IRON, METAL, 0.015)
	k.box(Vector3(1.6, 0.06, 1.55), Vector3(0.5, 0.3, 0.36), WOOD_D, PLANKS, 0.03)
	k.box(Vector3(1.6, 0.36, 1.55), Vector3(0.3, 0.06, 0.24), Color("#aeb7c6"), METAL, 0.01)
	k.commit(n)
	# the hook bobs up and down
	var hook := Node3D.new()
	hook.position = Vector3(1.6, 0.98, 1.55)
	n.add_child(hook)
	var hk := _kit(-0.3)
	hk.rod(Vector3(0, -0.32, 0), Vector3(0, 0, 0), 0.012, Color("#3d4450"), METAL, 6)
	hk.box(Vector3(0, -0.4, 0), Vector3(0.09, 0.08, 0.09), BRASS, BRASSY, 0.015)
	hk.commit(hook)
	r["anim"].append({"kind": "piston", "node": hook, "base": hook.position, "amp": 0.08, "speed": 2.2})
	return r


## The Foundry: a brick furnace with a tall chimney and a glowing mouth.
static func foundry(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	plinth(k, Vector3(1, 0.06, 1), 1.9, 1.9, 0.15)
	var brick := Color("#c2603f")
	k.box(Vector3(0.8, 0.06, 0.95), Vector3(1.2, 0.8, 1.1), brick, STONEY, 0.05)
	k.box(Vector3(0.8, 0.86, 0.95), Vector3(1.3, 0.1, 1.2), STONE_D, STONEY, 0.03)
	k.cyl(Vector3(0.55, 0.96, 0.7), 0.17, 0.95, brick.darkened(0.08), STONEY, 0.14, 0.02, 14)
	k.cyl(Vector3(0.55, 1.9, 0.7), 0.19, 0.08, STONE_D, STONEY, -1.0, 0.02, 14)
	# the glowing mouth and a crucible
	k.box(Vector3(0.8, 0.18, 1.5), Vector3(0.44, 0.34, 0.05), Color("#ff9a3c"), PLAIN, 0.02)
	k.box(Vector3(0.8, 0.14, 1.53), Vector3(0.56, 0.06, 0.08), STONE_D, STONEY, 0.01)
	k.cyl(Vector3(1.6, 0.06, 1.5), 0.17, 0.26, IRON, METAL, 0.2, 0.03, 14)
	k.cyl(Vector3(1.6, 0.3, 1.5), 0.13, 0.02, Color("#ffb347"), PLAIN, -1.0, 0.0, 14)
	k.commit(n)
	r["lights"].append({"pos": at + Vector3(0.8, 0.4, 1.7), "col": Color("#ff8a3a"), "size": 1.6})
	r["smoke"].append(at + Vector3(0.55, 2.0, 0.7))
	return r


## The Wood Burner: a squat brick firebox with a glowing door and a chimney.
static func burner(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	var brick := Color("#b8583c")
	k.box(Vector3(0.5, 0.0, 0.5), Vector3(0.92, 0.1, 0.92), STONE_D, STONEY, 0.03)
	k.box(Vector3(0.55, 0.1, 0.5), Vector3(0.6, 0.48, 0.62), brick, STONEY, 0.05)
	k.box(Vector3(0.55, 0.58, 0.5), Vector3(0.66, 0.06, 0.68), STONE_D, STONEY, 0.02)
	k.cyl(Vector3(0.68, 0.64, 0.36), 0.08, 0.55, IRON, METAL, 0.07, 0.01, 10)
	k.cyl(Vector3(0.68, 1.18, 0.36), 0.1, 0.04, IRON, METAL, -1.0, 0.01, 10)
	# the door glows; a little pile of logs waits beside it
	k.box(Vector3(0.24, 0.16, 0.5), Vector3(0.04, 0.26, 0.3), IRON, METAL, 0.01)
	k.box(Vector3(0.235, 0.2, 0.5), Vector3(0.03, 0.16, 0.2), Color("#ff9a3c"), PLAIN, 0.01)
	for i in range(3):
		k.rod(Vector3(0.62 + i * 0.09, 0.05 + (i % 2) * 0.05, 0.86), Vector3(0.62 + i * 0.09, 0.05 + (i % 2) * 0.05, 0.96), 0.045, Color("#9a6a40"), PLANKS, 8)
	k.commit(n)
	r["lights"].append({"pos": at + Vector3(0.15, 0.3, 0.5), "col": Color("#ff8a3a"), "size": 1.1})
	r["smoke"].append(at + Vector3(0.68, 1.25, 0.36))
	return r


## A wooden bench (decor).
static func bench(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	for lx in [0.12, 0.88]:
		k.box(Vector3(lx, 0.0, 0.5), Vector3(0.06, 0.22, 0.3), WOOD_D, PLANKS, 0.01)
	for i in range(3):
		k.box(Vector3(0.5, 0.22, 0.4 + i * 0.1), Vector3(0.98, 0.03, 0.085), WOOD if i % 2 == 0 else Color("#c08a58"), PLANKS, 0.01)
	k.box(Vector3(0.5, 0.42, 0.66), Vector3(0.98, 0.09, 0.03), WOOD, PLANKS, 0.01, Basis(Vector3.RIGHT, -0.2))
	for lx2 in [0.12, 0.88]:
		k.box(Vector3(lx2, 0.22, 0.67), Vector3(0.05, 0.28, 0.04), WOOD_D, PLANKS, 0.01)
	k.commit(n)
	return r


## A planter box of flowers (decor).
static func planter(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	var c := Vector3(0.5, 0.0, 0.5)
	k.box(c, Vector3(0.62, 0.26, 0.62), WOOD, PLANKS, 0.03)
	k.box(c + Vector3(0, 0.26, 0), Vector3(0.66, 0.04, 0.66), WOOD_D, PLANKS, 0.01)
	k.box(c + Vector3(0, 0.22, 0), Vector3(0.54, 0.06, 0.54), Color("#6b4a32"), PLAIN, 0.02)
	var cols := [Color("#ff9ab8"), Color("#ffe27a"), Color("#ffffff"), Color("#c79bff"), Color("#ff9a5a")]
	for i in range(9):
		var a := i * 2.4
		var rr := 0.06 + (i % 3) * 0.07
		var p := c + Vector3(cos(a) * rr, 0.28, sin(a) * rr)
		k.cyl(p, 0.012, 0.12 + (i % 2) * 0.05, LEAF, PLAIN, -1.0, 0.0, 5)
		k.ball(p + Vector3(0, 0.15 + (i % 2) * 0.05, 0), 0.045, cols[i % cols.size()], PLAIN)
	k.commit(n)
	return r


## Bunting: two poles and a string of little flags (decor).
static func bunting(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	for xx in [0.05, 1.95]:
		k.cyl(Vector3(xx, 0, 0.5), 0.03, 0.95, WOOD_D, PLAIN, -1.0, 0.0, 8)
		k.ball(Vector3(xx, 0.97, 0.5), 0.04, BRASS, BRASSY)
	var line := []
	for i in range(11):
		var tt := i / 10.0
		line.append(Vector3(lerpf(0.05, 1.95, tt), 0.9 - sin(tt * PI) * 0.12, 0.5))
	k.tube(line, [0.006], CREAM, PLAIN, 5, false)
	var cols := [Color("#ff9ab8"), TEAL, Color("#ffe27a"), Color("#8ab4ff"), Color("#ff9a5a")]
	for i in range(9):
		var tt2 := 0.1 + i * 0.1
		var p := Vector3(lerpf(0.05, 1.95, tt2), 0.9 - sin(tt2 * PI) * 0.12, 0.5)
		k.cone(p - Vector3(0, 0.13, 0), 0.06, 0.13, cols[i % cols.size()], PLAIN, 3)
	k.commit(n)
	return r


## A little stone fountain (decor).
static func fountain(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	var c := Vector3(1.0, 0.0, 1.0)
	k.cyl(c, 0.68, 0.28, STONE, STONEY, -1.0, 0.04, 24)
	k.cyl(c + Vector3(0, 0.22, 0), 0.6, 0.04, Color("#5fb8c8"), PLAIN, -1.0, 0.0, 24)
	k.cyl(c, 0.12, 0.62, STONE_D, STONEY, 0.09, 0.02, 12)
	k.cyl(c + Vector3(0, 0.6, 0), 0.3, 0.07, STONE, STONEY, -1.0, 0.02, 16)
	k.cyl(c + Vector3(0, 0.64, 0), 0.26, 0.03, Color("#7fcbd8"), PLAIN, -1.0, 0.0, 16)
	k.ball(c + Vector3(0, 0.78, 0), 0.07, Color("#a8e2ea"), PLAIN, Vector3(1, 1.6, 1))
	k.commit(n)
	r["steam"].append(at + c + Vector3(0, 0.85, 0))
	return r


## A little flag on a pole, for decorating.
static func flag(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	k.cyl(Vector3(0.5, 0.0, 0.5), 0.07, 0.06, STONE_D, STONEY, -1.0, 0.01, 10)
	k.cyl(Vector3(0.5, 0.0, 0.5), 0.022, 1.25, WOOD_D, PLAIN, -1.0, 0.0, 8)
	k.ball(Vector3(0.5, 1.27, 0.5), 0.035, BRASS, BRASSY)
	k.commit(n)
	var fl := Node3D.new()
	fl.position = Vector3(0.5, 1.1, 0.5)
	n.add_child(fl)
	var fk := _kit(-0.2)
	fk.box(Vector3(0.2, -0.11, 0), Vector3(0.4, 0.22, 0.015), TEAL, PLAIN, 0.005)
	fk.box(Vector3(0.2, -0.04, 0), Vector3(0.4, 0.05, 0.02), CREAM, PLAIN, 0.005)
	fk.commit(fl)
	r["anim"].append({"kind": "flap", "node": fl, "amp": 0.3, "speed": 2.0})
	return r


## A belt junction: a low stone block with a belt-coloured top and arrows
## (splitter: one in, out three ways; merger: in three ways, one out).
static func junction(parent: Node3D, at: Vector3, merger: bool) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit(-0.2)
	var c := Vector3(0.5, 0.0, 0.5)
	k.box(c, Vector3(0.7, 0.14, 0.7), STONE_D, STONEY, 0.05)
	k.box(c + Vector3(0, 0.14, 0), Vector3(0.6, 0.05, 0.6), BELT, PLAIN, 0.04)
	k.box(c + Vector3(0, 0.12, 0), Vector3(0.64, 0.04, 0.64), BRASS, BRASSY, 0.02)
	var g := Color("#53d39b")
	var bl := Color("#6aa8ff")
	# arrows: little chevrons pointing the way items go
	var dirs := [Vector2(1, 0), Vector2(0, -1), Vector2(0, 1)] if not merger else [Vector2(1, 0)]
	var ins := [Vector2(-1, 0)] if not merger else [Vector2(-1, 0), Vector2(0, -1), Vector2(0, 1)]
	for d in dirs:
		var b := Basis(Vector3.UP, -atan2(d.y, d.x))
		var o := c + Vector3(d.x, 0, d.y) * 0.2 + Vector3(0, 0.2, 0)
		for side in [-1.0, 1.0]:
			k.box(o + b * Vector3(0, 0, 0.05 * side), Vector3(0.12, 0.02, 0.035), g, PLAIN, 0.008, b * Basis(Vector3.UP, 0.7 * side))
	for d2 in ins:
		var b2 := Basis(Vector3.UP, -atan2(d2.y, d2.x))
		var o2 := c + Vector3(d2.x, 0, d2.y) * 0.2 + Vector3(0, 0.2, 0)
		for side2 in [-1.0, 1.0]:
			k.box(o2 + b2 * Vector3(0, 0, 0.05 * side2), Vector3(0.12, 0.02, 0.035), bl, PLAIN, 0.008, b2 * Basis(Vector3.UP, -0.7 * side2))
	k.cyl(c + Vector3(0, 0.19, 0), 0.07, 0.03, BRASS, BRASSY, -1.0, 0.01, 12)
	k.commit(n)
	return r


## The brass knobs drive shafts plug into. sockets: [local Vector2], centre = footprint centre.
static func socket_knobs(parent: Node3D, sockets: Array, centre: Vector2, h: float) -> void:
	var k := _kit(-0.1)
	for sp in sockets:
		var p: Vector2 = centre + sp
		k.cyl(Vector3(p.x, 0.0, p.y), 0.05, h - 0.04, WOOD_D, PLAIN, -1.0, 0.01, 8)
		k.cyl(Vector3(p.x, h - 0.06, p.y), 0.1, 0.08, BRASS, BRASSY, -1.0, 0.02, 14)
		k.cyl(Vector3(p.x, h + 0.02, p.y), 0.05, 0.03, COPPER, METAL, -1.0, 0.01, 10)
	if not sockets.is_empty():
		k.commit(parent)


## Foundation platform (size s): sits on the ground, top at FOUND_TOP.
const FOUND_TOP := 0.16


static func foundation(parent: Node3D, at: Vector3, s: int) -> Dictionary:
	var n := _node(parent, at)
	var k := _kit(-0.2)
	k.ao_floor = 0.55
	var c := Vector3(s * 0.5, 0, s * 0.5)
	k.box(c - Vector3(0, 0.22, 0), Vector3(s, 0.3, s), STONE_D, STONEY, 0.02)
	k.box(c + Vector3(0, 0.08, 0), Vector3(s - 0.04, 0.08, s - 0.04), Color("#e3d9c6"), STONEY, 0.03)
	# soft plank inset on top so platforms read as a buildable surface
	k.box(c + Vector3(0, 0.155, 0), Vector3(s - 0.16, 0.01, s - 0.16), WOOD, PLANKS, 0.0)
	for cx in [0.06, s - 0.06]:
		for cz in [0.06, s - 0.06]:
			k.box(Vector3(cx, 0.1, cz), Vector3(0.1, 0.07, 0.1), BRASS, BRASSY, 0.02)
	k.commit(n)
	return _rec(n)


## Conveyor hoods: one mesh with a framed mouth for every port of a machine.
## The hood reaches out over the belt end so items slide in / out of sight.
## ports: [{p (local Vector2), d (outward), k ("in"/"out")}], centre = footprint centre.
static func port_hoods(parent: Node3D, ports: Array, centre: Vector2) -> Array:
	var k := _kit(-0.1)
	var locals := []
	var body := Color("#6f9a96")
	var trim := BRASS
	for pd in ports:
		var pp: Vector2 = centre + pd["p"]
		var d: Vector2 = pd["d"]
		var b := Basis(Vector3.UP, -atan2(d.y, d.x))
		var o := Vector3(pp.x, 0, pp.y)
		locals.append(o)
		var X := b * Vector3(1, 0, 0)
		# side walls and roof reaching 0.32 out over the belt
		for sz in [-0.37, 0.37]:
			k.box(o + X * 0.1 + b * Vector3(0, 0, sz), Vector3(0.46, 0.36, 0.06), body, PLANKS, 0.015, b)
		k.box(o + X * 0.1 + Vector3(0, 0.36, 0), Vector3(0.5, 0.06, 0.82), body.lightened(0.1), PLAIN, 0.02, b)
		k.box(o + X * 0.33 + Vector3(0, 0.34, 0), Vector3(0.05, 0.09, 0.86), trim, BRASSY, 0.012, b)
		# dark mouth at the back
		k.box(o - X * 0.12, Vector3(0.04, 0.36, 0.7), Color("#20242c"), PLAIN, 0.0, b)
		# arrow on the roof: green points out, blue points in
		var col := Color("#53d39b") if pd["k"] == "out" else Color("#6aa8ff")
		var sgn := 1.0 if pd["k"] == "out" else -1.0
		for side in [-1.0, 1.0]:
			var ab := b * Basis(Vector3.UP, 0.6 * side * sgn)
			k.box(o + X * (0.1 - 0.02 * sgn) + b * Vector3(0, 0.42, 0.07 * side), Vector3(0.2, 0.025, 0.05), col, PLAIN, 0.01, ab)
		# coloured lip so the direction reads from any angle
		k.box(o + X * 0.33 + Vector3(0, 0.0, 0), Vector3(0.06, 0.04, 0.8), col, PLAIN, 0.01, b)
	if ports.size() > 0:
		k.commit(parent)
	return locals


# --- conveyors ---------------------------------------------------------------
const BELT := Color("#4a5660")
const RAIL := Color("#9a6c46")


## Straight conveyor across a whole tile (travel along dir).
static func belt_straight(k: Kit, cell: Vector2i, dir: int, y: float) -> void:
	var dv: Vector3 = [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1)][dir]
	var b := Basis(Vector3.UP, -atan2(dv.z, dv.x))
	var c := Vector3(cell.x + 0.5, y, cell.y + 0.5)
	k.box(c + Vector3(0, 0.07, 0), Vector3(1.0, 0.035, 0.5), BELT, 10, 0.0, b)
	k.box(c + Vector3(0, 0.03, 0), Vector3(1.0, 0.05, 0.54), RAIL.darkened(0.2), PLAIN, 0.0, b)
	for s in [-1.0, 1.0]:
		k.box(c + b * Vector3(0, 0.03, s * 0.29), Vector3(1.0, 0.1, 0.06), RAIL, PLANKS, 0.0, b)
		k.box(c + b * Vector3(0, 0.13, s * 0.29), Vector3(1.0, 0.018, 0.07), BRASS, BRASSY, 0.0, b)
		k.box(c + b * Vector3(0.0, -0.06, s * 0.27), Vector3(0.06, 0.1, 0.05), WOOD_D, PLAIN, 0.01, b)


## Quarter-turn conveyor: enters travelling `din`, leaves travelling `dout`.
static func belt_corner(k: Kit, cell: Vector2i, din: int, dout: int, y: float) -> Array:
	const DV := [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1)]
	var c := Vector3(cell.x + 0.5, 0, cell.y + 0.5)
	var entry: Vector3 = c - DV[din] * 0.5
	var exit: Vector3 = c + DV[dout] * 0.5
	var pivot: Vector3 = entry + DV[dout] * 0.5
	var a0 := atan2(entry.z - pivot.z, entry.x - pivot.x)
	var a1 := atan2(exit.z - pivot.z, exit.x - pivot.x)
	var da := wrapf(a1 - a0, -PI, PI)
	a1 = a0 + da
	k.arc_strip(pivot, 0.25, 0.75, a0, a1, y + 0.088, BELT, 10)
	k.arc_strip(pivot, 0.23, 0.77, a0, a1, y + 0.055, RAIL.darkened(0.2), PLAIN)
	for rr in [0.21, 0.79]:
		var rail := []
		for i in range(9):
			var a := lerpf(a0, a1, i / 8.0)
			rail.append(pivot + Vector3(cos(a), 0, sin(a)) * rr + Vector3(0, y + 0.09, 0))
		k.tube(rail, [0.04], RAIL, PLANKS, 6, false)
		var cap := []
		for p in rail:
			cap.append(p + Vector3(0, 0.05, 0))
		k.tube(cap, [0.014], BRASS, BRASSY, 5, false)
	k.box(Vector3(c.x, y - 0.11, c.z), Vector3(0.08, 0.12, 0.08), WOOD_D, PLAIN, 0.01)
	# path points for items
	var pts := []
	for i in range(9):
		var a2 := lerpf(a0, a1, i / 8.0)
		var p2 := pivot + Vector3(cos(a2), 0, sin(a2)) * 0.5
		pts.append(Vector2(p2.x, p2.z))
	return pts


static func item_mesh(kind: String) -> Mesh:
	var k := _kit(-1.0)
	k.ao_floor = 1.0
	match kind:
		"iron_ingot":
			k.box(Vector3.ZERO, Vector3(0.2, 0.08, 0.11), Color("#e4e8f0"), METAL, 0.03)
			k.box(Vector3(0, 0.08, 0), Vector3(0.15, 0.02, 0.07), Color("#f4f6fa"), METAL, 0.008)
		"copper_ingot":
			k.box(Vector3.ZERO, Vector3(0.2, 0.08, 0.11), Color("#e8995c"), METAL, 0.03)
			k.box(Vector3(0, 0.08, 0), Vector3(0.15, 0.02, 0.07), Color("#f2b07a"), METAL, 0.008)
		"iron_plate":
			k.box(Vector3.ZERO, Vector3(0.2, 0.035, 0.2), Color("#d4d9e4"), METAL, 0.012)
			k.box(Vector3(0, 0.035, 0), Vector3(0.18, 0.03, 0.18), Color("#dfe3ec"), METAL, 0.01)
		"iron_rod":
			k.rod(Vector3(-0.12, 0.03, 0), Vector3(0.12, 0.03, 0), 0.025, Color("#aab3c2"), METAL, 8)
			k.rod(Vector3(-0.12, 0.03, 0.06), Vector3(0.12, 0.03, 0.06), 0.025, Color("#9aa3b2"), METAL, 8)
		"wire":
			k.cyl(Vector3(0, 0.0, 0), 0.08, 0.07, Color("#e3a15f"), METAL, -1.0, 0.02, 14)
			k.cyl(Vector3(0, 0.0, 0), 0.03, 0.08, Color("#8a6446"), PLAIN, -1.0, 0.005, 10)
		"brick":
			k.box(Vector3.ZERO, Vector3(0.2, 0.07, 0.1), Color("#c2603f"), STONEY, 0.015)
		"steel":
			k.box(Vector3.ZERO, Vector3(0.22, 0.08, 0.11), Color("#7d879c"), METAL, 0.02)
			k.box(Vector3(0, 0.08, 0), Vector3(0.17, 0.02, 0.07), Color("#a3acbd"), METAL, 0.008)
		"glass":
			k.box(Vector3.ZERO, Vector3(0.16, 0.12, 0.16), Color("#a8e2ea"), METAL, 0.04)
		"frame":
			for z in [-0.08, 0.08]:
				k.box(Vector3(0, 0.0, z), Vector3(0.22, 0.04, 0.035), Color("#9aa7b8"), METAL, 0.008)
			for x in [-0.09, 0.09]:
				k.box(Vector3(x, 0.0, 0), Vector3(0.035, 0.04, 0.2), Color("#8a97a8"), METAL, 0.008)
		"motor":
			k.cyl(Vector3(0, 0.0, 0), 0.08, 0.13, Color("#5f8fa8"), METAL, -1.0, 0.02, 14)
			k.cyl(Vector3(0, 0.13, 0), 0.03, 0.05, Color("#e3a15f"), METAL, -1.0, 0.005, 8)
		"plank":
			k.box(Vector3.ZERO, Vector3(0.26, 0.04, 0.1), Color("#d9b07a"), PLANKS, 0.01)
			k.box(Vector3(0, 0.04, 0), Vector3(0.24, 0.035, 0.09), Color("#cfa36c"), PLANKS, 0.01)
		"wood":
			k.rod(Vector3(-0.12, 0.05, 0), Vector3(0.12, 0.05, 0), 0.05, Color("#9a6a40"), PLANKS, 10)
			k.cyl(Vector3(0.12, 0.05, 0), 0.048, 0.006, Color("#e2b98a"), PLAIN, -1.0, 0.0, 10, Basis(Vector3.FORWARD, PI / 2.0))
		"stone":
			k.lump(Vector3(0, 0.06, 0), 0.08, Color("#bcb7c4"), STONEY, Vector3(1.2, 0.8, 1.0), 0.3, 2.0)
		"clay":
			k.lump(Vector3(0, 0.05, 0), 0.08, Color("#c9805a"), PLAIN, Vector3(1.2, 0.7, 1.0), 0.2, 5.0)
		"fiber":
			for i in range(3):
				k.rod(Vector3(-0.1, 0.03 + i * 0.015, -0.03 + i * 0.03), Vector3(0.1, 0.03 + i * 0.015, 0.03 - i * 0.03), 0.015, Color("#76b852"), PLAIN, 6)
		"copper_ore":
			k.lump(Vector3(0, 0.06, 0), 0.075, Color("#e0874e"), METAL, Vector3(1.2, 0.85, 1.0), 0.25, 3.0)
		_:
			k.lump(Vector3(0, 0.06, 0), 0.075, Color("#8f8cb8"), METAL, Vector3(1.2, 0.85, 1.0), 0.25, 1.0)
	var holder := Node3D.new()
	var mi := k.commit(holder)
	var m := mi.mesh
	holder.free()
	return m
