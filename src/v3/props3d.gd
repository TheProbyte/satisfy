extends RefCounted
## Steampunk prop builders. Every part gets an inverted-hull outline.
## Builders return {node, anim: [...], lights: [...], steam: [...]} where
## anim entries are dictionaries the lab animates each frame.

const S = preload("res://src/v3/shaders.gd")

const PX := 1.0 / 30.0

# palette
const BRASS := Color("#d39a3e")
const BRASS_D := Color("#9a6a26")
const COPPER := Color("#c8693c")
const COPPER_D := Color("#8a3e22")
const IRON := Color("#4f5470")
const IRON_D := Color("#33364a")
const TEAL := Color("#2f9a9c")
const TEAL_L := Color("#58cbc0")
const CREAM := Color("#efe3c6")
const STONE := Color("#9a98aa")
const WOOD := Color("#9a643c")
const WOOD_D := Color("#6a4024")
const RED := Color("#d0464a")
const GLASS := Color("#9fe8e0")
const WARM := Color("#ffb04a")
const LEAF := Color("#3f9f46")
const LEAF_L := Color("#6cc85a")


static func _outline(mi: MeshInstance3D, col: Color) -> void:
	var h := MeshInstance3D.new()
	h.mesh = mi.mesh
	h.material_override = S.hull(S.outline_of(col))
	h.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(h)


static func part(parent: Node3D, mesh: Mesh, pos: Vector3, col: Color, opts: Dictionary = {}, outline: bool = true) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = S.mat(col, opts)
	mi.position = pos
	parent.add_child(mi)
	if outline:
		_outline(mi, col)
	return mi


## Box resting on `bottom` (centre of its base).
static func box(parent: Node3D, bottom: Vector3, size: Vector3, col: Color, opts: Dictionary = {}, outline: bool = true) -> MeshInstance3D:
	var m := BoxMesh.new()
	m.size = size
	return part(parent, m, bottom + Vector3(0, size.y * 0.5, 0), col, opts, outline)


static func cyl(parent: Node3D, bottom: Vector3, r: float, h: float, col: Color, opts: Dictionary = {}, top_r: float = -1.0, sides: int = 16) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.bottom_radius = r
	m.top_radius = r if top_r < 0.0 else top_r
	m.height = h
	m.radial_segments = sides
	m.rings = 1
	return part(parent, m, bottom + Vector3(0, h * 0.5, 0), col, opts)


static func ball(parent: Node3D, centre: Vector3, r: float, col: Color, opts: Dictionary = {}, hemi: bool = false, squash: Vector3 = Vector3.ONE) -> MeshInstance3D:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * (1.0 if hemi else 2.0)
	m.is_hemisphere = hemi
	m.radial_segments = 14
	m.rings = 7
	var mi := part(parent, m, centre, col, opts)
	mi.scale = squash
	return mi


## Cylinder between two points (pipes, axles, beams).
static func rod(parent: Node3D, a: Vector3, b: Vector3, r: float, col: Color, opts: Dictionary = {}, sides: int = 10) -> MeshInstance3D:
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = r
	m.height = a.distance_to(b)
	m.radial_segments = sides
	m.rings = 1
	var mi := part(parent, m, (a + b) * 0.5, col, opts)
	var dir := (b - a).normalized()
	var up := Vector3.UP
	if absf(dir.dot(up)) < 0.999:
		var axis := up.cross(dir).normalized()
		mi.basis = Basis(axis, up.angle_to(dir))
	elif dir.y < 0.0:
		mi.basis = Basis(Vector3.RIGHT, PI)
	return mi


## A toothed gear standing on edge, facing `normal_axis` ("x" or "z").
static func gear(parent: Node3D, centre: Vector3, r: float, thick: float, teeth: int, col: Color, normal_axis: String = "z") -> Node3D:
	var pivot := Node3D.new()
	pivot.position = centre
	parent.add_child(pivot)
	var hub := Node3D.new()
	pivot.add_child(hub)
	if normal_axis == "z":
		hub.basis = Basis(Vector3.RIGHT, PI / 2.0)
	else:
		hub.basis = Basis(Vector3.FORWARD, PI / 2.0)
	var disc := CylinderMesh.new()
	disc.top_radius = r
	disc.bottom_radius = r
	disc.height = thick
	disc.radial_segments = 16
	disc.rings = 1
	part(hub, disc, Vector3.ZERO, col, {"shiny": 0.5, "alt": col.darkened(0.25)})
	var tb := BoxMesh.new()
	tb.size = Vector3(r * 0.32, thick, r * 0.28)
	for i in range(teeth):
		var a := i * TAU / teeth
		var t := part(hub, tb, Vector3(cos(a) * (r + r * 0.1), 0, sin(a) * (r + r * 0.1)), col, {"shiny": 0.5}, false)
		t.rotation.y = -a
	var cap := CylinderMesh.new()
	cap.top_radius = r * 0.28
	cap.bottom_radius = r * 0.28
	cap.height = thick * 1.6
	cap.radial_segments = 10
	part(hub, cap, Vector3.ZERO, IRON_D)
	return pivot


static func gauge(parent: Node3D, centre: Vector3, r: float, facing: String = "z") -> void:
	var g := Node3D.new()
	g.position = centre
	parent.add_child(g)
	var face := CylinderMesh.new()
	face.top_radius = r
	face.bottom_radius = r
	face.height = 0.03
	face.radial_segments = 12
	var mi := part(g, face, Vector3.ZERO, CREAM, {"alt": RED})
	if facing == "z":
		mi.basis = Basis(Vector3.RIGHT, PI / 2.0)
	else:
		mi.basis = Basis(Vector3.FORWARD, PI / 2.0)
	var ring := CylinderMesh.new()
	ring.top_radius = r * 1.2
	ring.bottom_radius = r * 1.2
	ring.height = 0.02
	ring.radial_segments = 12
	var rm := part(g, ring, Vector3.ZERO, BRASS, {"shiny": 0.6})
	rm.basis = mi.basis
	rm.position = -(mi.basis.y * 0.01)
	var needle := box(g, Vector3(0, 0, 0), Vector3(PX, r * 0.8, PX), RED, {}, false)
	needle.position = (mi.basis.y * 0.02) + Vector3(0, r * 0.3, 0) if facing == "z" else Vector3(0.02, r * 0.3, 0)


static func valve(parent: Node3D, centre: Vector3, r: float) -> void:
	var w := Node3D.new()
	w.position = centre
	parent.add_child(w)
	rod(w, Vector3(-r, 0, 0), Vector3(r, 0, 0), PX * 0.8, RED, {}, 6)
	rod(w, Vector3(0, -r, 0), Vector3(0, r, 0), PX * 0.8, RED, {}, 6)
	var rim := CylinderMesh.new()
	rim.top_radius = r
	rim.bottom_radius = r
	rim.height = PX * 1.5
	rim.radial_segments = 10
	var mi := part(w, rim, Vector3.ZERO, RED)
	mi.basis = Basis(Vector3.RIGHT, PI / 2.0)


static func _rec(node: Node3D) -> Dictionary:
	return {"node": node, "anim": [], "lights": [], "steam": [], "smoke": []}


# ===========================================================================
static func hub(parent: Node3D, at: Vector3) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var r := _rec(n)
	box(n, Vector3(1.5, 0, 1.5), Vector3(2.9, 0.16, 2.9), STONE, {"pattern": 4, "alt": STONE.darkened(0.18)})
	box(n, Vector3(1.5, 0.16, 1.5), Vector3(2.94, 0.03, 2.94), BRASS, {"shiny": 0.6})
	box(n, Vector3(1.5, 0.19, 1.5), Vector3(2.6, 0.04, 2.6), WOOD, {"pattern": 1, "pa": Vector4(0.2, 0, 0, 0), "alt": WOOD_D})
	var tower := Vector3(1.55, 0.23, 1.35)
	cyl(n, tower, 0.62, 1.3, CREAM, {"pattern": 2, "pa": Vector4(0.36, 0.0, 0, 0), "alt": TEAL}, 0.5)
	box(n, tower + Vector3(0, 0, 0.56), Vector3(0.24, 0.32, 0.12), WOOD_D)   # door
	for k in range(3):
		ball(n, tower + Vector3(0, 0.55 + k * 0.28, 0.52 - k * 0.025), 0.07, GLASS, {"emit": WARM}, false, Vector3(1, 1, 0.4))
	cyl(n, tower + Vector3(0, 1.3, 0), 0.8, 0.08, BRASS, {"shiny": 0.7})
	for i in range(10):
		var a := i * TAU / 10.0
		box(n, tower + Vector3(cos(a) * 0.74, 1.38, sin(a) * 0.74), Vector3(PX * 2, 0.16, PX * 2), BRASS, {}, false)
	cyl(n, tower + Vector3(0, 1.38, 0), 0.44, 0.3, GLASS, {"emit": Color("#fff0a0"), "shiny": 1.0})
	ball(n, tower + Vector3(0, 1.68, 0), 0.52, BRASS, {"shiny": 0.8}, true)
	cyl(n, tower + Vector3(0, 1.9, 0), 0.03, 0.3, IRON_D)
	ball(n, tower + Vector3(0, 2.22, 0), 0.05, RED, {"emit": RED})
	r["lights"].append({"pos": at + tower + Vector3(0, 1.53, 0), "col": Color("#fff0b0"), "range": 4.0, "beacon": true})
	r["lights"].append({"pos": at + tower + Vector3(0, 0.8, 0.6), "col": WARM, "range": 1.6})
	# big brass gear + pipes on the tower base
	var g := gear(n, tower + Vector3(-0.72, 0.55, 0.22), 0.32, 0.07, 10, BRASS, "x")
	r["anim"].append({"kind": "spin", "node": g, "axis": Vector3.RIGHT, "speed": 0.6})
	var g2 := gear(n, tower + Vector3(-0.72, 0.28, 0.62), 0.16, 0.07, 8, COPPER, "x")
	r["anim"].append({"kind": "spin", "node": g2, "axis": Vector3.RIGHT, "speed": -1.2})
	rod(n, tower + Vector3(0.6, 0.0, 0.2), tower + Vector3(0.48, 1.25, 0.2), 0.05, COPPER, {"pattern": 3, "pa": Vector4(-0.3, -0.25, 0.3, 0.35), "alt": BRASS})
	rod(n, Vector3(2.6, 0.23, 2.5), tower + Vector3(0.6, 0.05, 0.2), 0.05, COPPER)
	gauge(n, Vector3(2.62, 0.55, 2.62), 0.09)
	valve(n, Vector3(2.62, 0.38, 2.62), 0.09)
	r["steam"].append(at + Vector3(2.62, 0.75, 2.62))
	# crane, crates and barrel
	box(n, Vector3(0.35, 0.23, 2.45), Vector3(0.14, 0.8, 0.14), BRASS, {"pattern": 3, "pa": Vector4(0.0, 0.05, 0.7, 0.75), "alt": BRASS_D})
	box(n, Vector3(0.35, 1.03, 2.05), Vector3(0.1, 0.08, 0.9), BRASS)
	rod(n, Vector3(0.35, 1.03, 1.65), Vector3(0.35, 0.62, 1.65), PX * 0.8, IRON_D, {}, 6)
	box(n, Vector3(0.35, 0.47, 1.65), Vector3(0.26, 0.15, 0.26), COPPER, {"pattern": 6, "alt": COPPER_D})
	box(n, Vector3(2.4, 0.23, 2.35), Vector3(0.5, 0.34, 0.5), WOOD, {"pattern": 1, "pa": Vector4(0.17, 0, 0, 0), "alt": WOOD_D})
	box(n, Vector3(2.45, 0.23, 1.75), Vector3(0.4, 0.3, 0.4), TEAL, {"pattern": 6, "alt": TEAL.darkened(0.25)})
	cyl(n, Vector3(0.75, 0.23, 2.45), 0.18, 0.38, RED, {"pattern": 3, "pa": Vector4(0.06, 0.09, 0.28, 0.31), "alt": BRASS})
	return r


static func smelter(parent: Node3D, at: Vector3) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var r := _rec(n)
	box(n, Vector3(1, 0, 1), Vector3(1.9, 0.12, 1.9), STONE, {"pattern": 4, "alt": STONE.darkened(0.18)})
	# firebox with glowing door
	box(n, Vector3(0.6, 0.12, 1.2), Vector3(0.9, 0.62, 1.0), IRON, {"pattern": 3, "pa": Vector4(0.0, 0.06, 0.52, 0.6), "alt": BRASS})
	box(n, Vector3(0.6, 0.2, 1.71), Vector3(0.42, 0.3, 0.04), Color("#ff8a3a"), {"emit": Color("#ffb050"), "glow": 0.0})
	box(n, Vector3(0.6, 0.18, 1.73), Vector3(0.5, 0.04, 0.03), BRASS, {}, false)
	r["lights"].append({"pos": at + Vector3(0.6, 0.35, 1.85), "col": Color("#ff9040"), "range": 1.8, "always": true})
	# copper boiler drum lying along x
	var drum := rod(n, Vector3(0.95, 0.95, 0.65), Vector3(1.85, 0.95, 0.65), 0.36, COPPER,
		{"shiny": 0.4, "pattern": 0, "alt": BRASS}, 16)
	for xb in [1.0, 1.4, 1.8]:
		var band := CylinderMesh.new()
		band.top_radius = 0.38
		band.bottom_radius = 0.38
		band.height = 0.05
		band.radial_segments = 16
		var bm := part(n, band, Vector3(xb, 0.95, 0.65), BRASS, {"shiny": 0.7}, false)
		bm.rotation = Vector3(0, 0, PI / 2.0)
	box(n, Vector3(1.4, 0.12, 0.65), Vector3(0.12, 0.47, 0.5), IRON_D)
	box(n, Vector3(1.4, 0.12, 0.65), Vector3(0.9, 0.12, 0.12), IRON_D)
	# chimney with brass rings and crown
	var ch := Vector3(0.45, 0.74, 0.45)
	cyl(n, ch, 0.2, 1.1, IRON_D, {"pattern": 3, "pa": Vector4(0.15, 0.2, 0.75, 0.8), "alt": BRASS}, 0.17)
	cyl(n, ch + Vector3(0, 1.1, 0), 0.25, 0.08, BRASS, {"shiny": 0.7})
	r["smoke"].append(at + ch + Vector3(0, 1.25, 0))
	# pipes, gauge and valve
	rod(n, Vector3(1.4, 1.3, 0.65), Vector3(1.4, 1.5, 0.65), 0.05, COPPER)
	rod(n, Vector3(1.4, 1.5, 0.65), Vector3(0.55, 1.5, 0.5), 0.05, COPPER)
	gauge(n, Vector3(1.4, 0.95, 1.03), 0.1)
	valve(n, Vector3(1.85, 1.05, 1.0), 0.08)
	r["steam"].append(at + Vector3(1.4, 1.6, 0.65))
	return r


static func constructor(parent: Node3D, at: Vector3) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var r := _rec(n)
	box(n, Vector3(1, 0, 1), Vector3(1.9, 0.12, 1.9), STONE, {"pattern": 5, "alt": Color("#f2c230")})
	box(n, Vector3(0.95, 0.12, 1.05), Vector3(1.5, 0.5, 1.4), TEAL, {"pattern": 3, "pa": Vector4(0.0, 0.05, 0.4, 0.46), "alt": BRASS})
	box(n, Vector3(0.95, 0.31, 1.76), Vector3(1.4, 0.06, 0.02), CREAM, {}, false)
	for k in range(3):
		ball(n, Vector3(0.45 + k * 0.45, 0.48, 1.76), 0.07, GLASS, {"emit": WARM}, false, Vector3(1, 1, 0.4))
	# brass gantry and moving press head
	box(n, Vector3(0.35, 0.62, 0.75), Vector3(0.08, 0.6, 0.08), BRASS, {"shiny": 0.5})
	box(n, Vector3(1.55, 0.62, 0.75), Vector3(0.08, 0.6, 0.08), BRASS, {"shiny": 0.5})
	box(n, Vector3(0.95, 1.22, 0.75), Vector3(1.3, 0.08, 0.1), BRASS, {"shiny": 0.5})
	var head := Node3D.new()
	n.add_child(head)
	box(head, Vector3(0.95, 0.0, 0.75), Vector3(0.3, 0.2, 0.3), IRON, {"pattern": 6, "alt": IRON_D})
	rod(head, Vector3(0.95, 0.2, 0.75), Vector3(0.95, 0.55, 0.75), 0.04, CREAM)
	head.position = Vector3(0, 0.75, 0)
	r["anim"].append({"kind": "piston", "node": head, "base": Vector3(0, 0.75, 0), "amp": 0.12, "speed": 4.0})
	# flywheel on the east side, spinning
	var fw := gear(n, Vector3(1.78, 0.6, 1.0), 0.34, 0.06, 12, BRASS, "x")
	r["anim"].append({"kind": "spin", "node": fw, "axis": Vector3.RIGHT, "speed": 2.4})
	rod(n, Vector3(1.7, 0.6, 1.0), Vector3(1.86, 0.6, 1.0), 0.05, IRON_D)
	# copper tank + pipe
	cyl(n, Vector3(0.32, 0.62, 1.45), 0.18, 0.4, COPPER, {"pattern": 3, "pa": Vector4(0.05, 0.08, 0.3, 0.33), "alt": BRASS})
	ball(n, Vector3(0.32, 1.02, 1.45), 0.18, COPPER, {"shiny": 0.4}, true)
	rod(n, Vector3(0.32, 0.9, 1.45), Vector3(0.75, 0.9, 1.45), 0.035, COPPER)
	r["steam"].append(at + Vector3(0.32, 1.25, 1.45))
	return r


static func miner(parent: Node3D, at: Vector3) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var r := _rec(n)
	cyl(n, Vector3(0.5, 0, 0.5), 0.44, 0.1, BRASS, {"shiny": 0.5, "pattern": 6, "alt": BRASS_D})
	# A-frame derrick
	for s in [-1.0, 1.0]:
		rod(n, Vector3(0.5 + 0.32 * s, 0.1, 0.2), Vector3(0.5, 0.75, 0.5), 0.035, BRASS)
		rod(n, Vector3(0.5 + 0.32 * s, 0.1, 0.8), Vector3(0.5, 0.75, 0.5), 0.035, BRASS)
	# rocking walking beam (pump-jack) with horse head
	var pivot := Node3D.new()
	pivot.position = Vector3(0.5, 0.78, 0.5)
	n.add_child(pivot)
	box(pivot, Vector3(0, -0.03, 0), Vector3(0.08, 0.07, 0.9), IRON, {"pattern": 6, "alt": IRON_D})
	box(pivot, Vector3(0, -0.12, -0.45), Vector3(0.1, 0.22, 0.1), COPPER)
	box(pivot, Vector3(0, -0.06, 0.42), Vector3(0.14, 0.12, 0.14), IRON_D)
	r["anim"].append({"kind": "rock", "node": pivot, "axis": Vector3.RIGHT, "amp": 0.28, "speed": 2.2})
	# drill rod and small boiler
	var drill := Node3D.new()
	n.add_child(drill)
	rod(drill, Vector3(0.5, 0.1, 0.06), Vector3(0.5, 0.62, 0.06), 0.03, CREAM)
	r["anim"].append({"kind": "piston", "node": drill, "base": Vector3.ZERO, "amp": 0.06, "speed": 2.2})
	cyl(n, Vector3(0.82, 0.1, 0.82), 0.12, 0.3, TEAL, {"pattern": 3, "pa": Vector4(0.02, 0.05, 0.22, 0.25), "alt": BRASS})
	cyl(n, Vector3(0.82, 0.4, 0.82), 0.04, 0.16, IRON_D)
	r["smoke"].append(at + Vector3(0.82, 0.6, 0.82))
	r["lights"].append({"pos": at + Vector3(0.82, 0.3, 0.95), "col": WARM, "range": 1.0})
	return r


static func harvester(parent: Node3D, at: Vector3) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var r := _rec(n)
	for zz in [0.2, 0.8]:
		ball(n, Vector3(0.5, 0.0, zz), 0.45, RED, {}, false, Vector3(1.0, 0.18, 0.3))
	box(n, Vector3(0.5, 0.05, 0.5), Vector3(0.8, 0.05, 0.75), WOOD, {"pattern": 1, "pa": Vector4(0.13, 0, 0, 0), "alt": WOOD_D})
	cyl(n, Vector3(0.35, 0.1, 0.45), 0.16, 0.28, TEAL, {"pattern": 3, "pa": Vector4(0.02, 0.05, 0.2, 0.23), "alt": BRASS})
	ball(n, Vector3(0.35, 0.38, 0.45), 0.16, BRASS, {"shiny": 0.6}, true)
	var wheel := gear(n, Vector3(0.95, 0.15, 0.5), 0.22, 0.12, 8, WOOD, "x")
	r["anim"].append({"kind": "spin", "node": wheel, "axis": Vector3.RIGHT, "speed": 1.5})
	cyl(n, Vector3(0.7, 0.1, 0.7), 0.025, 0.45, IRON_D)
	r["lights"].append({"pos": at + Vector3(0.7, 0.55, 0.7), "col": WARM, "range": 1.0})
	ball(n, Vector3(0.7, 0.57, 0.7), 0.04, GLASS, {"emit": WARM})
	r["anim"].append({"kind": "bob", "node": n, "base": at, "amp": 0.02, "speed": 1.6})
	return r


static func lamp(parent: Node3D, at: Vector3) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var r := _rec(n)
	cyl(n, Vector3(0.5, 0, 0.5), 0.08, 0.06, IRON_D)
	cyl(n, Vector3(0.5, 0.06, 0.5), 0.025, 0.62, IRON)
	rod(n, Vector3(0.5, 0.62, 0.5), Vector3(0.62, 0.66, 0.5), 0.015, IRON, {}, 6)
	box(n, Vector3(0.5, 0.68, 0.5), Vector3(0.1, 0.12, 0.1), GLASS, {"emit": Color("#ffd27a"), "shiny": 0.6})
	ball(n, Vector3(0.5, 0.8, 0.5), 0.08, BRASS, {"shiny": 0.7}, true)
	r["lights"].append({"pos": at + Vector3(0.5, 0.74, 0.5), "col": Color("#ffcf7a"), "range": 2.4})
	return r


static func laundry(parent: Node3D, at: Vector3) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var r := _rec(n)
	box(n, Vector3(0.2, 0, 0.5), Vector3(0.05, 0.62, 0.05), WOOD)
	box(n, Vector3(1.8, 0, 0.5), Vector3(0.05, 0.62, 0.05), WOOD)
	rod(n, Vector3(0.2, 0.6, 0.5), Vector3(1.8, 0.6, 0.5), PX * 0.5, CREAM, {}, 4)
	var cols := [Color("#ff8fb1"), TEAL_L, Color("#ffe06a"), Color("#ffffff"), Color("#7aa8ff")]
	for i in range(5):
		var cloth := Node3D.new()
		cloth.position = Vector3(0.42 + i * 0.29, 0.59, 0.5)
		n.add_child(cloth)
		box(cloth, Vector3(0, -0.22 - (i % 2) * 0.05, 0), Vector3(0.18, 0.22 + (i % 2) * 0.05, PX), cols[i])
		r["anim"].append({"kind": "rock", "node": cloth, "axis": Vector3.RIGHT, "amp": 0.18, "speed": 1.8 + i * 0.3})
	return r


static func boat(parent: Node3D, at: Vector3) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var r := _rec(n)
	ball(n, Vector3(1.0, 0.04, 0.5), 0.8, WOOD, {"pattern": 2, "pa": Vector4(0.08, 0.0, 0, 0), "alt": RED}, false, Vector3(1.0, 0.22, 0.34))
	box(n, Vector3(1.0, 0.08, 0.5), Vector3(1.1, 0.03, 0.4), WOOD_D, {"pattern": 1, "pa": Vector4(0.12, 0, 0, 0), "alt": WOOD})
	cyl(n, Vector3(1.0, 0.1, 0.5), 0.025, 1.0, WOOD_D)
	var sail := MeshInstance3D.new()
	var pm := PrismMesh.new()
	pm.size = Vector3(0.55, 0.8, PX)
	pm.left_to_right = 0.0
	sail.mesh = pm
	sail.material_override = S.mat(Color("#fbf6ee"), {"pattern": 2, "pa": Vector4(0.3, 0, 0, 0), "alt": Color("#e8ddd0")})
	sail.position = Vector3(1.3, 0.62, 0.5)
	n.add_child(sail)
	_outline(sail, Color("#e8ddd0"))
	r["anim"].append({"kind": "bob", "node": n, "base": at, "amp": 0.03, "speed": 1.4})
	return r


static func pier(parent: Node3D, at: Vector3, length: int) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var r := _rec(n)
	for i in range(length):
		for zz in [0.15, 0.85]:
			cyl(n, Vector3(i + 0.5, -0.3, zz), 0.05, 0.42, WOOD_D)
	box(n, Vector3(length * 0.5, 0.1, 0.5), Vector3(float(length), 0.05, 0.8), WOOD, {"pattern": 1, "pa": Vector4(0.2, 0, 0, 0), "alt": WOOD_D})
	return r


static func palm(parent: Node3D, at: Vector3, v: int) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var r := _rec(n)
	var hgt: float = [1.15, 1.35, 1.0][v]
	var lean := Vector3([0.25, -0.2, 0.12][v], 0, [0.1, 0.15, -0.22][v])
	var prev := Vector3(0.5, 0, 0.5)
	for i in range(6):
		var t := float(i + 1) / 6.0
		var p := Vector3(0.5, 0, 0.5) + lean * t * t + Vector3(0, hgt * t, 0)
		rod(n, prev, p, 0.055 - t * 0.015, WOOD if i % 2 == 0 else WOOD_D, {}, 8)
		prev = p
	var crown := Node3D.new()
	crown.position = prev
	n.add_child(crown)
	for k in range(7):
		var ang := k * TAU / 7.0 + v
		var frond := Node3D.new()
		frond.rotation = Vector3(0, ang, 0)
		crown.add_child(frond)
		for s in range(4):
			var t2 := float(s) / 3.0
			ball(frond, Vector3(0.12 + t2 * 0.26, 0.02 - t2 * t2 * 0.3, 0), 0.11 - t2 * 0.025, LEAF if s % 2 == 0 else LEAF_L, {}, false, Vector3(1.4, 0.3, 0.6))
	ball(crown, Vector3(0, -0.06, 0.05), 0.05, WOOD_D)
	ball(crown, Vector3(0.05, -0.08, -0.04), 0.05, WOOD_D)
	r["anim"].append({"kind": "sway", "node": crown, "amp": 0.06, "speed": 1.1 + v * 0.2})
	return r


static func bush(parent: Node3D, at: Vector3, v: int) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var rng := RandomNumberGenerator.new()
	rng.seed = 40 + v
	for i in range(5):
		ball(n, Vector3(0.5 + rng.randf_range(-0.15, 0.15), 0.12 + rng.randf() * 0.1, 0.5 + rng.randf_range(-0.15, 0.15)), 0.15, LEAF if i % 2 == 0 else LEAF_L)
	var petals := [Color("#ff8fb1"), Color("#ffe06a"), Color("#ffffff")]
	for i in range(5):
		box(n, Vector3(0.5 + rng.randf_range(-0.2, 0.2), 0.22 + rng.randf() * 0.08, 0.5 + rng.randf_range(-0.2, 0.2)), Vector3(PX * 1.5, PX * 1.5, PX * 1.5), petals[v % 3], {}, false)
	return _rec(n)


static func rock(parent: Node3D, at: Vector3, v: int) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var sz: float = [1.0, 0.75, 1.25][v]
	ball(n, Vector3(0.5, 0.05, 0.5), 0.22 * sz, STONE, {}, false, Vector3(1.2, 0.8, 1.0))
	ball(n, Vector3(0.72, 0.02, 0.66), 0.1 * sz, STONE.darkened(0.1), {}, false, Vector3(1.1, 0.7, 1.0))
	if v == 2:
		ball(n, Vector3(0.48, 0.2 * sz, 0.48), 0.12, LEAF_L, {}, true, Vector3(1.2, 0.4, 1.0))
	return _rec(n)


static func crystals(parent: Node3D, at: Vector3, kind: String) -> Dictionary:
	var n := Node3D.new()
	n.position = at
	parent.add_child(n)
	var col := Color("#9c8ae0") if kind == "iron" else Color("#ef8a4a")
	for sp in [Vector3(0.4, 0.4, 0.45), Vector3(0.62, 0.28, 0.38), Vector3(0.55, 0.48, 0.65), Vector3(0.32, 0.22, 0.66)]:
		var c := box(n, Vector3(sp.x, 0, sp.z), Vector3(0.09, sp.y, 0.09), col, {"emit": col, "shiny": 0.6})
		c.rotation = Vector3(sp.x - 0.5, sp.z * 3.0, sp.z - 0.5) * 0.5
	return _rec(n)


static func drone(parent: Node3D) -> Dictionary:
	var n := Node3D.new()
	parent.add_child(n)
	var r := _rec(n)
	ball(n, Vector3.ZERO, 0.16, BRASS, {"shiny": 0.8})
	ball(n, Vector3(0, 0.08, 0), 0.1, TEAL_L, {"shiny": 0.8}, true)
	ball(n, Vector3(0, -0.02, 0.15), 0.05, GLASS, {"emit": Color("#8ff0ff")})
	cyl(n, Vector3(0, -0.04, 0), 0.2, 0.04, COPPER)
	for k in range(4):
		var a := k * TAU / 4.0 + PI / 4.0
		var tip := Vector3(cos(a) * 0.3, 0.06, sin(a) * 0.3)
		rod(n, Vector3.ZERO, tip, 0.015, IRON_D, {}, 6)
		var prop := Node3D.new()
		prop.position = tip + Vector3(0, 0.03, 0)
		n.add_child(prop)
		box(prop, Vector3.ZERO, Vector3(0.22, PX * 0.6, 0.03), Color("#e8eef6"), {}, false)
		r["anim"].append({"kind": "spin", "node": prop, "axis": Vector3.UP, "speed": 22.0 + k})
	return r


## Belt half-segment: a slim box running along +x of its local frame.
const BELT_SHADER := """
shader_type spatial;
uniform float speed = 1.1;
""" + S.COMMON + """
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz); lpos = VERTEX; }
void fragment() {
	vec3 lq = floor(lpos * 30.0) / 30.0;
	vec3 c = vec3(0.17, 0.33, 0.38);
	float lat = abs(lq.z) / 0.32;
	if (wnorm.y > 0.6) {
		if (lat > 0.84) c = vec3(0.83, 0.6, 0.24);
		else {
			float s = fract((lq.x - TIME * speed) * 5.0 - lat * 0.4);
			if (s < 0.2) c = vec3(0.3, 0.5, 0.55);
			else if (s < 0.28) c = vec3(0.1, 0.22, 0.27);
		}
	} else {
		c = vec3(0.6, 0.42, 0.18);
	}
	if (rain > 0.0) {
		c *= 1.0 - 0.15 * rain;
		if (wnorm.y > 0.7 && splash(wpos, TIME) > 0.5) c = mix(c, vec3(0.9, 0.95, 1.0), 0.8 * rain);
	}
	ALBEDO = pow(c, vec3(2.2));
}
""" + S.LIGHT_FN

static var _belt_mat: ShaderMaterial


static func belt_half(parent: Node3D, cell: Vector2i, dir: int, half: int, y: float) -> void:
	if _belt_mat == null:
		_belt_mat = ShaderMaterial.new()
		var sh := Shader.new()
		sh.code = BELT_SHADER
		_belt_mat.shader = sh
		S.all_mats.append(_belt_mat)
	var dv: Vector3 = [Vector3(1, 0, 0), Vector3(0, 0, 1), Vector3(-1, 0, 0), Vector3(0, 0, -1)][dir]
	var centre := Vector3(cell.x + 0.5, y, cell.y + 0.5)
	var off: float = -0.25 if half == 0 else 0.25
	var m := BoxMesh.new()
	m.size = Vector3(0.5, 0.07, 0.64)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	mi.material_override = _belt_mat
	mi.position = centre + dv * off + Vector3(0, 0.035, 0)
	mi.rotation.y = -atan2(dv.z, dv.x)
	parent.add_child(mi)
	_outline(mi, Color("#1d3d48"))
