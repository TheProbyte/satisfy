extends RefCounted
## Cozy seaside-workshop props: wood, stone, plaster and shingles with brass
## and copper machinery. Each returns {node, anim, lights, smoke, steam}.

const Kit = preload("res://src/v4/kit.gd")

const STONE := Color("#ddd3c2")
const STONE_D := Color("#bfb19c")
const PLASTER := Color("#f3ead8")
const TIMBER := Color("#7a5236")
const WOOD := Color("#b07a4c")
const WOOD_D := Color("#7f5434")
const ROOF_RED := Color("#cc6a4c")
const ROOF_TEAL := Color("#4f9e98")
const ROOF_BLUE := Color("#6283b4")
const BRASS := Color("#dcaa50")
const COPPER := Color("#cf7b4f")
const IRON := Color("#5f6475")
const GLASS := Color("#ffd99a")
const RED := Color("#d9605a")
const CREAM := Color("#f8f0de")
const TEAL := Color("#62bdb4")
const LEAF := Color("#5ea64c")
const LEAF_L := Color("#86c45e")
const TRUNK := Color("#9c7650")

# style ids (see shaders4.gd)
const PLAIN := 0
const PLANKS := 1
const SHINGLES := 2
const STONEY := 3
const BRASSY := 4
const STRIPES := 5
const FOLIAGE := 6
const METAL := 7
const LIT := 8
const PLASTERY := 9


static func _rec(node: Node3D) -> Dictionary:
	return {"node": node, "anim": [], "lights": [], "smoke": [], "steam": []}


static func _node(parent: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	return n


static func _pivot(parent: Node3D, at: Vector3) -> Node3D:
	var p := Node3D.new()
	p.position = at
	parent.add_child(p)
	return p


static func _kit(base: float = 0.0) -> Kit:
	var k := Kit.new()
	k.base_y = base
	return k


static func _window(k: Kit, centre: Vector3, w: float, h: float, facing: Vector3) -> void:
	var b := Basis(Vector3.UP, atan2(facing.x, facing.z))
	k.box(centre - Vector3(0, h * 0.5, 0) + facing * 0.01, Vector3(w + 0.06, h + 0.06, 0.04), TIMBER, PLAIN, 0.015, b)
	k.box(centre - Vector3(0, h * 0.5, 0) + facing * 0.03, Vector3(w, h, 0.03), GLASS, LIT, 0.01, b)
	k.box(centre - Vector3(0, h * 0.5 + 0.04, 0) + facing * 0.05, Vector3(w + 0.1, 0.04, 0.07), WOOD, PLAIN, 0.015, b)


static func _crate(k: Kit, p: Vector3, s: float) -> void:
	k.box(p, Vector3(s, s, s), WOOD, PLANKS, 0.03)


static func _barrel(k: Kit, p: Vector3, r: float, h: float, c: Color) -> void:
	k.cyl(p, r, h, c, PLANKS, -1.0, 0.04, 16)
	k.cyl(p + Vector3(0, h * 0.2, 0), r * 1.03, 0.03, IRON, METAL, -1.0, 0.01, 16)
	k.cyl(p + Vector3(0, h * 0.75, 0), r * 1.03, 0.03, IRON, METAL, -1.0, 0.01, 16)


# ===========================================================================
static func hub(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	k.box(Vector3(1.5, -0.1, 1.5), Vector3(2.9, 0.34, 2.9), STONE, STONEY, 0.08)
	k.box(Vector3(1.5, 0.24, 1.5), Vector3(2.7, 0.07, 2.7), WOOD, PLANKS, 0.03)
	# lighthouse: red with cream stripes, brass gallery, glowing lantern, teal cap
	var tw := Vector3(1.9, 0.3, 1.1)
	k.cyl(tw, 0.56, 0.16, STONE_D, STONEY, -1.0, 0.04, 20)
	k.cyl(tw + Vector3(0, 0.16, 0), 0.5, 1.9, RED, STRIPES, 0.4, 0.0, 22)
	_window(k, tw + Vector3(0, 1.25, 0.43), 0.14, 0.2, Vector3(0, 0, 1))
	k.cyl(tw + Vector3(0, 2.05, 0), 0.6, 0.08, BRASS, BRASSY, -1.0, 0.03, 22)
	for i in range(12):
		var a := i * TAU / 12.0
		k.cyl(tw + Vector3(cos(a) * 0.55, 2.13, sin(a) * 0.55), 0.015, 0.2, BRASS, BRASSY, -1.0, 0.0, 6)
	k.cyl(tw + Vector3(0, 2.32, 0), 0.6, 0.025, BRASS, BRASSY, -1.0, 0.0, 22)
	k.cyl(tw + Vector3(0, 2.13, 0), 0.33, 0.36, GLASS, LIT, -1.0, 0.02, 18)
	for i in range(6):
		var a2 := i * TAU / 6.0
		k.box(tw + Vector3(cos(a2) * 0.33, 2.13, sin(a2) * 0.33), Vector3(0.03, 0.36, 0.03), BRASS, BRASSY, 0.0)
	k.cone(tw + Vector3(0, 2.49, 0), 0.44, 0.42, ROOF_TEAL, SHINGLES, 20)
	k.ball(tw + Vector3(0, 2.95, 0), 0.06, BRASS, BRASSY)
	r["lights"].append({"pos": at + tw + Vector3(0, 2.3, 0), "col": Color("#ffe3a0"), "range": 3.2, "energy": 0.7, "beacon": true})
	# keeper's cottage
	var ct := Vector3(0.85, 0.3, 1.9)
	k.box(ct, Vector3(1.15, 0.72, 0.95), PLASTER, PLASTERY, 0.04)
	k.box(ct + Vector3(0, -0.02, 0), Vector3(1.2, 0.14, 1.0), STONE_D, STONEY, 0.04)
	k.roof(ct + Vector3(0, 0.72, 0), 1.15, 0.95, 0.5, ROOF_RED)
	k.box(ct + Vector3(0.2, 0.0, 0.49), Vector3(0.22, 0.42, 0.05), WOOD_D, PLANKS, 0.02)
	k.ball(ct + Vector3(0.28, 0.22, 0.53), 0.018, BRASS, BRASSY)
	_window(k, ct + Vector3(-0.28, 0.5, 0.48), 0.2, 0.18, Vector3(0, 0, 1))
	_window(k, ct + Vector3(-0.58, 0.48, 0.0), 0.18, 0.16, Vector3(-1, 0, 0))
	k.box(ct + Vector3(-0.35, 0.95, -0.2), Vector3(0.16, 0.5, 0.16), STONE_D, STONEY, 0.03)
	r["smoke"].append(at + ct + Vector3(-0.35, 1.5, -0.2))
	r["lights"].append({"pos": at + ct + Vector3(-0.1, 0.45, 0.7), "col": Color("#ffc070"), "range": 2.2, "energy": 0.9})
	# copper pipe + gauge on the lighthouse, crates, barrels, flower boxes
	k.rod(tw + Vector3(0.45, 0.0, 0.25), tw + Vector3(0.42, 1.6, 0.22), 0.04, COPPER, METAL)
	k.cyl(tw + Vector3(0.5, 0.9, 0.3), 0.07, 0.03, CREAM, PLAIN, -1.0, 0.01, 12, Basis(Vector3.RIGHT, PI / 2.0))
	_crate(k, Vector3(2.55, 0.3, 2.45), 0.36)
	_crate(k, Vector3(2.5, 0.66, 2.45), 0.26)
	_barrel(k, Vector3(2.2, 0.3, 2.65), 0.14, 0.34, WOOD)
	_barrel(k, Vector3(0.3, 0.3, 0.4), 0.14, 0.34, TEAL)
	k.box(ct + Vector3(-0.28, 0.24, 0.56), Vector3(0.3, 0.07, 0.1), WOOD_D, PLANKS, 0.02)
	for i in range(3):
		k.ball(ct + Vector3(-0.38 + i * 0.1, 0.34, 0.57), 0.035, [Color("#ff8fb1"), Color("#ffe06a"), Color("#ffffff")][i], FOLIAGE)
	k.commit(n)
	# brass gear wheel turning beside the cottage door
	var gp := _pivot(n, Vector3(1.48, 0.62, 2.1))
	var gk := _kit(-0.32)
	gk.wheel(Vector3.ZERO, 0.24, 0.06, 10, BRASS)
	gk.commit(gp)
	r["anim"].append({"kind": "spin", "node": gp, "axis": Vector3.RIGHT, "speed": 0.7})
	# pennant on a flag pole
	var fk := _kit(-0.3)
	fk.cyl(Vector3.ZERO, 0.02, 0.9, WOOD_D, PLAIN, -1.0, 0.0, 8)
	var fp := _node(n, Vector3(0.3, 0.3, 2.6))
	fk.commit(fp)
	var flag := _pivot(fp, Vector3(0, 0.86, 0))
	var fl := _kit(-1.0)
	fl.box(Vector3(0.18, -0.12, 0), Vector3(0.34, 0.14, 0.01), TEAL, PLAIN, 0.0)
	fl.commit(flag)
	r["anim"].append({"kind": "flap", "node": flag, "amp": 0.35, "speed": 3.0})
	return r


static func smelter(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	k.box(Vector3(1, -0.08, 1), Vector3(1.9, 0.2, 1.9), STONE_D, STONEY, 0.06)
	# stone kiln with a glowing arched mouth
	k.box(Vector3(0.65, 0.1, 1.15), Vector3(1.0, 0.7, 1.0), STONE, STONEY, 0.12)
	k.ball(Vector3(0.65, 0.78, 1.15), 0.48, STONE, STONEY, Vector3(1, 0.6, 1), true)
	k.box(Vector3(0.65, 0.12, 1.64), Vector3(0.34, 0.3, 0.04), Color("#ff9a4a"), LIT, 0.05)
	k.ball(Vector3(0.65, 0.42, 1.64), 0.17, Color("#ff9a4a"), LIT, Vector3(1, 0.6, 0.2), true)
	r["lights"].append({"pos": at + Vector3(0.65, 0.35, 1.9), "col": Color("#ff9a4a"), "range": 2.0, "energy": 1.0, "always": true})
	# copper boiler drum under a little wooden lean-to
	k.rod(Vector3(1.05, 0.62, 0.55), Vector3(1.85, 0.62, 0.55), 0.3, COPPER, METAL, 18)
	for xb in [1.12, 1.45, 1.78]:
		k.rod(Vector3(xb - 0.025, 0.62, 0.55), Vector3(xb + 0.025, 0.62, 0.55), 0.315, BRASS, BRASSY, 18)
	k.box(Vector3(1.45, 0.1, 0.55), Vector3(0.6, 0.22, 0.32), STONE_D, STONEY, 0.04)
	for p in [Vector3(1.05, 0.1, 0.25), Vector3(1.85, 0.1, 0.25), Vector3(1.05, 0.1, 0.85), Vector3(1.85, 0.1, 0.85)]:
		k.box(p, Vector3(0.06, 0.9, 0.06), WOOD_D, PLAIN, 0.015)
	var lb := Basis(Vector3.RIGHT, 0.25)
	k.box(Vector3(1.45, 1.0, 0.55), Vector3(1.0, 0.05, 0.8), ROOF_TEAL, SHINGLES, 0.02, lb)
	# tall chimney: stone foot, copper stack with brass rings
	var ch := Vector3(0.35, 0.1, 0.4)
	k.box(ch, Vector3(0.36, 0.5, 0.36), STONE_D, STONEY, 0.05)
	k.cyl(ch + Vector3(0, 0.5, 0), 0.13, 1.05, COPPER, METAL, 0.11, 0.0, 16)
	for yy in [0.75, 1.15]:
		k.cyl(ch + Vector3(0, yy, 0), 0.135, 0.04, BRASS, BRASSY, -1.0, 0.01, 16)
	k.cyl(ch + Vector3(0, 1.52, 0), 0.16, 0.06, BRASS, BRASSY, -1.0, 0.02, 16)
	r["smoke"].append(at + ch + Vector3(0, 1.65, 0))
	k.rod(Vector3(1.45, 0.92, 0.55), Vector3(1.45, 1.12, 0.55), 0.04, BRASS, BRASSY)
	r["steam"].append(at + Vector3(1.45, 1.2, 0.55))
	# gauge + valve wheel
	k.cyl(Vector3(1.86, 0.62, 0.55), 0.09, 0.03, CREAM, PLAIN, -1.0, 0.01, 14, Basis(Vector3.FORWARD, PI / 2.0))
	k.wheel(Vector3(1.8, 0.35, 1.25), 0.1, 0.03, 0, RED, PLAIN)
	_crate(k, Vector3(1.6, 0.1, 1.55), 0.28)
	k.ball(Vector3(1.25, 0.16, 1.7), 0.09, Color("#7c7a90"), STONEY)
	k.ball(Vector3(1.38, 0.15, 1.75), 0.07, Color("#7c7a90"), STONEY)
	k.commit(n)
	return r


static func constructor(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	k.box(Vector3(1, -0.08, 1), Vector3(1.9, 0.2, 1.9), STONE_D, STONEY, 0.06)
	# timber-framed workshop with a slate-blue shingle roof
	var ws := Vector3(0.85, 0.1, 0.85)
	k.box(ws, Vector3(1.4, 0.75, 1.1), PLASTER, PLASTERY, 0.04)
	k.roof(ws + Vector3(0, 0.75, 0), 1.4, 1.1, 0.52, ROOF_BLUE)
	k.box(ws + Vector3(0, 0, 0.56), Vector3(0.5, 0.5, 0.04), WOOD_D, PLANKS, 0.02)
	_window(k, ws + Vector3(-0.45, 0.55, 0.56), 0.2, 0.18, Vector3(0, 0, 1))
	_window(k, ws + Vector3(0.45, 0.55, 0.56), 0.2, 0.18, Vector3(0, 0, 1))
	r["lights"].append({"pos": at + ws + Vector3(0, 0.4, 0.8), "col": Color("#ffc070"), "range": 2.0, "energy": 0.8})
	# front awning over the press
	k.box(Vector3(1.0, 0.8, 1.68), Vector3(1.2, 0.04, 0.42), Color("#e9d3a8"), STRIPES, 0.015, Basis(Vector3.RIGHT, 0.3))
	for xx in [0.45, 1.55]:
		k.box(Vector3(xx, 0.1, 1.82), Vector3(0.05, 0.7, 0.05), WOOD_D, PLAIN, 0.01)
	k.box(Vector3(1.0, 0.1, 1.68), Vector3(0.5, 0.22, 0.3), IRON, METAL, 0.04)
	# copper tank
	k.cyl(Vector3(0.25, 0.1, 0.25), 0.16, 0.55, COPPER, METAL, -1.0, 0.04, 16)
	k.ball(Vector3(0.25, 0.65, 0.25), 0.16, COPPER, METAL, Vector3.ONE, true)
	r["steam"].append(at + Vector3(0.25, 0.85, 0.25))
	_barrel(k, Vector3(1.7, 0.1, 0.25), 0.13, 0.32, WOOD)
	k.commit(n)
	# animated press head
	var ph := _pivot(n, Vector3(1.0, 0.65, 1.68))
	var pk := _kit(-0.55)
	pk.box(Vector3(0, -0.12, 0), Vector3(0.24, 0.12, 0.2), BRASS, BRASSY, 0.03)
	pk.rod(Vector3(0, 0.0, 0), Vector3(0, 0.25, 0), 0.03, IRON, METAL)
	pk.commit(ph)
	r["anim"].append({"kind": "piston", "node": ph, "base": ph.position, "amp": 0.12, "speed": 3.0})
	# big brass flywheel on the east wall
	var fw := _pivot(n, Vector3(1.7, 0.6, 0.95))
	var fk := _kit(-0.5)
	fk.wheel(Vector3.ZERO, 0.36, 0.07, 14, BRASS)
	for i in range(4):
		var a := i * TAU / 4.0
		fk.rod(Vector3.ZERO, Vector3(0, sin(a), cos(a)) * 0.33, 0.025, BRASS, BRASSY, 8)
	fk.commit(fw)
	r["anim"].append({"kind": "spin", "node": fw, "axis": Vector3.RIGHT, "speed": 1.8})
	return r


static func miner(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	k.cyl(Vector3(0.5, -0.05, 0.5), 0.46, 0.14, STONE_D, STONEY, -1.0, 0.05, 18)
	for s in [-1.0, 1.0]:
		k.rod(Vector3(0.5 + 0.3 * s, 0.08, 0.25), Vector3(0.5, 0.82, 0.5), 0.035, WOOD, PLANKS)
		k.rod(Vector3(0.5 + 0.3 * s, 0.08, 0.75), Vector3(0.5, 0.82, 0.5), 0.035, WOOD, PLANKS)
	k.cyl(Vector3(0.82, 0.08, 0.82), 0.12, 0.32, COPPER, METAL, -1.0, 0.03, 14)
	k.ball(Vector3(0.82, 0.4, 0.82), 0.12, COPPER, METAL, Vector3.ONE, true)
	k.cyl(Vector3(0.82, 0.45, 0.82), 0.035, 0.18, IRON, METAL, -1.0, 0.0, 8)
	r["smoke"].append(at + Vector3(0.82, 0.68, 0.82))
	k.ball(Vector3(0.2, 0.12, 0.8), 0.08, Color("#8a87a2"), STONEY)
	k.ball(Vector3(0.28, 0.1, 0.88), 0.06, Color("#8a87a2"), STONEY)
	k.commit(n)
	var pv := _pivot(n, Vector3(0.5, 0.84, 0.5))
	var bk := _kit(-0.8)
	bk.box(Vector3(0, -0.04, 0), Vector3(0.08, 0.08, 0.9), BRASS, BRASSY, 0.025)
	bk.box(Vector3(0, -0.2, -0.43), Vector3(0.1, 0.24, 0.1), BRASS, BRASSY, 0.03)
	bk.box(Vector3(0, -0.08, 0.42), Vector3(0.14, 0.14, 0.14), IRON, METAL, 0.03)
	bk.commit(pv)
	r["anim"].append({"kind": "rock", "node": pv, "axis": Vector3.RIGHT, "amp": 0.26, "speed": 2.0})
	r["lights"].append({"pos": at + Vector3(0.82, 0.3, 1.0), "col": Color("#ffc070"), "range": 1.2, "energy": 0.5})
	return r


static func harvester(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit(-0.2)
	for zz in [0.2, 0.8]:
		k.ball(Vector3(0.5, 0.02, zz), 0.45, WOOD, PLANKS, Vector3(1.0, 0.2, 0.28))
	k.box(Vector3(0.5, 0.06, 0.5), Vector3(0.85, 0.05, 0.8), WOOD, PLANKS, 0.02)
	k.box(Vector3(0.35, 0.11, 0.5), Vector3(0.4, 0.32, 0.4), PLASTER, PLASTERY, 0.03)
	k.roof(Vector3(0.35, 0.43, 0.5), 0.4, 0.4, 0.22, ROOF_TEAL)
	k.cyl(Vector3(0.75, 0.11, 0.3), 0.1, 0.14, WOOD_D, PLANKS, -1.0, 0.02, 12)
	for i in range(5):
		k.ball(Vector3(0.72 + (i % 2) * 0.05, 0.27, 0.27 + i * 0.015), 0.04, Color("#4f9a52"), FOLIAGE)
	k.box(Vector3(0.12, 0.43, 0.5), Vector3(0.06, 0.06, 0.06), GLASS, LIT, 0.01)
	k.commit(n)
	var wh := _pivot(n, Vector3(0.98, 0.14, 0.62))
	var wk := _kit(-0.5)
	wk.wheel(Vector3.ZERO, 0.2, 0.1, 8, WOOD, PLANKS)
	wk.commit(wh)
	r["anim"].append({"kind": "spin", "node": wh, "axis": Vector3.RIGHT, "speed": 1.3})
	r["anim"].append({"kind": "bob", "node": n, "base": at, "amp": 0.02, "speed": 1.5})
	r["lights"].append({"pos": at + Vector3(0.1, 0.45, 0.5), "col": Color("#ffc070"), "range": 1.2, "energy": 0.6})
	return r


static func lamp(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	k.cyl(Vector3(0.5, 0, 0.5), 0.07, 0.08, STONE_D, STONEY, -1.0, 0.02, 10)
	k.cyl(Vector3(0.5, 0.08, 0.5), 0.03, 0.72, WOOD_D, PLAIN, -1.0, 0.0, 8)
	k.rod(Vector3(0.5, 0.76, 0.5), Vector3(0.62, 0.78, 0.5), 0.015, IRON, METAL, 6)
	k.box(Vector3(0.66, 0.6, 0.5), Vector3(0.1, 0.14, 0.1), GLASS, LIT, 0.02)
	k.cone(Vector3(0.66, 0.74, 0.5), 0.08, 0.08, BRASS, BRASSY, 10)
	k.commit(n)
	r["lights"].append({"pos": at + Vector3(0.66, 0.66, 0.5), "col": Color("#ffcf80"), "range": 2.6, "energy": 1.2})
	return r


static func laundry(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	k.cyl(Vector3(0.2, 0, 0.5), 0.03, 0.72, WOOD_D, PLAIN, -1.0, 0.0, 8)
	k.cyl(Vector3(1.8, 0, 0.5), 0.03, 0.72, WOOD_D, PLAIN, -1.0, 0.0, 8)
	k.rod(Vector3(0.2, 0.68, 0.5), Vector3(1.8, 0.68, 0.5), 0.006, CREAM, PLAIN, 6)
	k.commit(n)
	var cols := [Color("#ff9ab8"), TEAL, Color("#ffe27a"), Color("#ffffff"), Color("#8ab4ff")]
	for i in range(5):
		var cp := _pivot(n, Vector3(0.42 + i * 0.29, 0.67, 0.5))
		var ck := _kit(-0.7)
		var hh := 0.2 + (i % 2) * 0.06
		ck.box(Vector3(0, -hh, 0), Vector3(0.18, hh, 0.012), cols[i], PLAIN, 0.004)
		ck.ao_floor = 1.0
		ck.commit(cp)
		r["anim"].append({"kind": "flap", "node": cp, "amp": 0.25, "speed": 1.7 + i * 0.25})
	return r


static func boat(parent: Node3D, at: Vector3) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit(-0.3)
	k.ball(Vector3(1.0, 0.04, 0.5), 0.8, CREAM, STRIPES, Vector3(1.0, 0.24, 0.36))
	k.box(Vector3(1.0, 0.1, 0.5), Vector3(1.1, 0.03, 0.42), WOOD, PLANKS, 0.02)
	k.cyl(Vector3(1.0, 0.1, 0.5), 0.025, 1.1, WOOD_D, PLAIN, -1.0, 0.0, 8)
	var sail := PrismMesh.new()
	sail.size = Vector3(0.6, 0.85, 0.02)
	sail.left_to_right = 0.0
	k.add(sail.get_mesh_arrays(), Transform3D(Basis(), Vector3(1.32, 0.66, 0.5)), CREAM, PLAIN)
	k.commit(n)
	r["anim"].append({"kind": "bob", "node": n, "base": at, "amp": 0.03, "speed": 1.3})
	return r


static func pier(parent: Node3D, at: Vector3, length: int) -> Dictionary:
	var n := _node(parent, at)
	var k := _kit(-0.4)
	for i in range(length + 1):
		for zz in [0.12, 0.88]:
			k.cyl(Vector3(i * 1.0 + 0.05, -0.45, zz), 0.05, 0.62, WOOD_D, PLAIN, -1.0, 0.02, 10)
	for i in range(length * 5):
		k.box(Vector3(i * 0.2 + 0.1, 0.1, 0.5), Vector3(0.18, 0.04, 0.86), WOOD if i % 3 else WOOD.darkened(0.08), PLANKS, 0.015)
	k.commit(n)
	return _rec(n)


static func palm(parent: Node3D, at: Vector3, v: int) -> Dictionary:
	var n := _node(parent, at)
	var r := _rec(n)
	var k := _kit()
	var hgt: float = [1.5, 1.8, 1.3][v]
	var lean := Vector3([0.3, -0.25, 0.15][v], 0, [0.12, 0.2, -0.28][v])
	var prev := Vector3(0.5, 0, 0.5)
	for i in range(7):
		var t := float(i + 1) / 7.0
		var p := Vector3(0.5, 0, 0.5) + lean * t * t + Vector3(0, hgt * t, 0)
		k.rod(prev, p, 0.07 - t * 0.025, TRUNK if i % 2 == 0 else TRUNK.darkened(0.1), PLANKS, 10)
		prev = p
	k.commit(n)
	var crown := _pivot(n, prev)
	var ck := _kit(-hgt)
	ck.ao_floor = 0.9
	for j in range(8):
		var ang := j * TAU / 8.0 + v
		var dir := Vector3(cos(ang), 0, sin(ang))
		for s in range(6):
			var t2 := float(s) / 5.0
			var p2 := dir * (0.08 + t2 * 0.55) + Vector3(0, 0.04 - t2 * t2 * 0.42, 0)
			var b := Basis(Vector3.UP, -ang)
			ck.ball(p2, 0.12 - t2 * 0.04, LEAF if s % 2 == 0 else LEAF_L, FOLIAGE, Vector3(1.6, 0.22, 0.75), false, b)
	ck.ball(Vector3(0.04, -0.07, 0.03), 0.06, Color("#7a5a3a"), PLAIN)
	ck.ball(Vector3(-0.05, -0.08, 0.02), 0.06, Color("#7a5a3a"), PLAIN)
	ck.commit(crown)
	r["anim"].append({"kind": "sway", "node": crown, "amp": 0.05, "speed": 1.0 + v * 0.2})
	return r


static func bush(parent: Node3D, at: Vector3, v: int) -> Dictionary:
	var n := _node(parent, at)
	var k := _kit()
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + v
	for i in range(6):
		k.ball(Vector3(0.5 + rng.randf_range(-0.16, 0.16), 0.13 + rng.randf() * 0.1, 0.5 + rng.randf_range(-0.16, 0.16)), 0.17, LEAF if i % 2 == 0 else LEAF_L, FOLIAGE)
	var petals := [Color("#ff9ab8"), Color("#ffe27a"), Color("#ffffff")]
	for i in range(7):
		var a := rng.randf() * TAU
		k.ball(Vector3(0.5 + cos(a) * 0.2, 0.22 + rng.randf() * 0.1, 0.5 + sin(a) * 0.2), 0.035, petals[v % 3], PLAIN)
	k.commit(n)
	return _rec(n)


static func rock(parent: Node3D, at: Vector3, v: int) -> Dictionary:
	var n := _node(parent, at)
	var k := _kit()
	var sz: float = [1.0, 0.75, 1.3][v]
	k.ball(Vector3(0.5, 0.04, 0.5), 0.24 * sz, Color("#bdb8c4"), STONEY, Vector3(1.25, 0.75, 1.0))
	k.ball(Vector3(0.75, 0.02, 0.68), 0.11 * sz, Color("#aaa5b4"), STONEY, Vector3(1.1, 0.7, 1.0))
	if v == 2:
		k.ball(Vector3(0.46, 0.18 * sz, 0.46), 0.13, LEAF_L, FOLIAGE, Vector3(1.3, 0.35, 1.0))
	k.commit(n)
	return _rec(n)


static func ore(parent: Node3D, at: Vector3, kind: String) -> Dictionary:
	var n := _node(parent, at)
	var k := _kit()
	var c := Color("#8f8cb8") if kind == "iron" else Color("#e0874e")
	var c2 := Color("#c8c4e8") if kind == "iron" else Color("#6fd0b0")
	var rng := RandomNumberGenerator.new()
	rng.seed = 3 if kind == "iron" else 9
	for i in range(7):
		k.ball(Vector3(0.5 + rng.randf_range(-0.25, 0.25), 0.04, 0.5 + rng.randf_range(-0.25, 0.25)), rng.randf_range(0.07, 0.13), c if i % 3 else c2, METAL, Vector3(1.2, 0.8, 1.0))
	k.commit(n)
	return _rec(n)


static func drone(parent: Node3D) -> Dictionary:
	var n := Node3D.new()
	parent.add_child(n)
	var r := _rec(n)
	var k := _kit(-1.0)
	k.ao_floor = 1.0
	k.ball(Vector3.ZERO, 0.17, BRASS, BRASSY)
	k.ball(Vector3(0, 0.08, 0), 0.11, TEAL, LIT, Vector3.ONE, true)
	k.ball(Vector3(0, -0.02, 0.16), 0.045, Color("#a8f0ff"), LIT)
	k.cyl(Vector3(0, -0.05, 0), 0.21, 0.04, COPPER, METAL, -1.0, 0.015, 18)
	for i in range(4):
		var a := i * TAU / 4.0 + PI / 4.0
		k.rod(Vector3.ZERO, Vector3(cos(a) * 0.3, 0.05, sin(a) * 0.3), 0.015, IRON, METAL, 6)
	k.commit(n)
	for i in range(4):
		var a2 := i * TAU / 4.0 + PI / 4.0
		var pp := _pivot(n, Vector3(cos(a2) * 0.3, 0.09, sin(a2) * 0.3))
		var pk := _kit(-1.0)
		pk.ao_floor = 1.0
		pk.box(Vector3(0, 0, 0), Vector3(0.24, 0.01, 0.04), Color("#f0f4fa"), PLAIN, 0.005)
		pk.commit(pp)
		r["anim"].append({"kind": "spin", "node": pp, "axis": Vector3.UP, "speed": 20.0 + i})
	r["lights"].append({"pos": Vector3.ZERO, "col": Color("#a8f0ff"), "range": 1.5, "energy": 0.6, "drone": true})
	return r


## Conveyor half-segment along +x of its local frame (scrolling top: style 10).
static func belt_half(k: Kit, cell: Vector2i, dir: int, half: int, y: float) -> void:
	var dv: Vector3 = [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1)][dir]
	var b := Basis(Vector3.UP, -atan2(dv.z, dv.x))
	var centre := Vector3(cell.x + 0.5, y, cell.y + 0.5) + dv * (-0.25 if half == 0 else 0.25)
	k.box(centre, Vector3(0.5, 0.08, 0.62), WOOD_D, PLANKS, 0.02, b)
	k.box(centre + Vector3(0, 0.08, 0), Vector3(0.52, 0.035, 0.5), Color("#3c4a52"), 10, 0.012, b)
	for s in [-1.0, 1.0]:
		k.box(centre + b * Vector3(0, 0.07, s * 0.29), Vector3(0.52, 0.06, 0.05), BRASS, BRASSY, 0.015, b)


## Small item meshes riding the belts.
static func item_mesh(kind: String) -> Mesh:
	var k := _kit(-1.0)
	k.ao_floor = 1.0
	match kind:
		"iron_ingot":
			k.box(Vector3.ZERO, Vector3(0.2, 0.08, 0.11), Color("#e4e8f0"), METAL, 0.03)
		"iron_plate":
			k.box(Vector3.ZERO, Vector3(0.2, 0.04, 0.2), Color("#d4d9e4"), METAL, 0.015)
		"copper_ore":
			k.ball(Vector3(0, 0.06, 0), 0.07, Color("#e0874e"), METAL, Vector3(1.2, 0.85, 1.0))
		_:
			k.ball(Vector3(0, 0.06, 0), 0.07, Color("#8f8cb8"), METAL, Vector3(1.2, 0.85, 1.0))
	var holder := Node3D.new()
	var mi := k.commit(holder)
	var m := mi.mesh
	holder.free()
	return m
