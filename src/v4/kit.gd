extends RefCounted
## Geometry kit: rounded primitives appended straight into one mesh per prop.
## Each vertex stores colour + ambient occlusion (by height above the prop's
## base), its primitive-local position (for surface patterns) and a style id.

const SH = preload("res://src/v4/shaders4.gd")

var v := PackedVector3Array()
var n := PackedVector3Array()
var uv := PackedVector2Array()
var uv2 := PackedVector2Array()
var col := PackedColorArray()
var idx := PackedInt32Array()
var base_y := 0.0
var ao_h := 0.55
var ao_floor := 0.0


static func _arrays(mesh: PrimitiveMesh) -> Array:
	return mesh.get_mesh_arrays()


## Push vertices of a box/cylinder outward into rounded edges of radius r.
static func _round_box(arr: Array, size: Vector3, r: float) -> void:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var h := size * 0.5
	r = minf(r, minf(h.x, minf(h.y, h.z)) * 0.95)
	var inner := h - Vector3(r, r, r)
	for i in range(vs.size()):
		var p := vs[i]
		var q := p.clamp(-inner, inner)
		var d := p - q
		if d.length_squared() < 1e-10:
			continue
		var dn := d.normalized()
		vs[i] = q + dn * r
		ns[i] = dn
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns


static func _round_cyl(arr: Array, radius: float, height: float, r: float) -> void:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	r = minf(r, minf(radius, height * 0.5) * 0.95)
	var ir := radius - r
	var ih := height * 0.5 - r
	for i in range(vs.size()):
		var p := vs[i]
		var rad := Vector2(p.x, p.z).length()
		var dir := Vector2(p.x, p.z) / rad if rad > 1e-6 else Vector2.ZERO
		var qr := minf(rad, ir)
		var qy := clampf(p.y, -ih, ih)
		var d := Vector2(rad - qr, p.y - qy)
		if d.length_squared() < 1e-10:
			continue
		var dn := d.normalized()
		var nr := qr + dn.x * r
		vs[i] = Vector3(dir.x * nr, qy + dn.y * r, dir.y * nr)
		ns[i] = Vector3(dir.x * dn.x, dn.y, dir.y * dn.x).normalized()
	arr[Mesh.ARRAY_VERTEX] = vs
	arr[Mesh.ARRAY_NORMAL] = ns


func add(arr: Array, xf: Transform3D, c: Color, style: int) -> void:
	var vs: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ids = arr[Mesh.ARRAY_INDEX]
	var start := v.size()
	var nb := xf.basis.inverse().transposed()
	for i in range(vs.size()):
		var lv := vs[i]
		var w := xf * lv
		v.append(w)
		n.append((nb * ns[i]).normalized())
		uv.append(Vector2(lv.x, lv.y))
		uv2.append(Vector2(lv.z, float(style)))
		var ao := clampf((w.y - base_y) / ao_h, 0.0, 1.0)
		ao = maxf(ao_floor, smoothstep(0.0, 1.0, ao))
		col.append(Color(c.r, c.g, c.b, ao))
	if ids == null or (ids as PackedInt32Array).is_empty():
		for i in range(vs.size()):
			idx.append(start + i)
	else:
		for k in ids:
			idx.append(start + k)


## Append already-placed geometry. `lps` are pattern coordinates per vertex.
func add_raw(vs: PackedVector3Array, ns: PackedVector3Array, lps: PackedVector3Array, ids: PackedInt32Array,
		c: Color, style: int, colors: PackedColorArray = PackedColorArray()) -> void:
	var start := v.size()
	for i in range(vs.size()):
		var w := vs[i]
		v.append(w)
		n.append(ns[i])
		var lv := lps[i]
		uv.append(Vector2(lv.x, lv.y))
		uv2.append(Vector2(lv.z, float(style)))
		var ao := clampf((w.y - base_y) / ao_h, 0.0, 1.0)
		ao = maxf(ao_floor, smoothstep(0.0, 1.0, ao))
		var cc := colors[i] if colors.size() > i else c
		col.append(Color(cc.r, cc.g, cc.b, ao))
	for k in ids:
		idx.append(start + k)


## Smooth tube swept through `pts` with per-point radii (trunks, bent pipes, rails).
func tube(pts: Array, radii: Array, c: Color, style: int = 0, sides: int = 10, cap_end: bool = true) -> void:
	var count := pts.size()
	if count < 2:
		return
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var lps := PackedVector3Array()
	var ids := PackedInt32Array()
	var tangent: Vector3 = (pts[1] - pts[0]).normalized()
	var nrm := Vector3.UP if absf(tangent.dot(Vector3.UP)) < 0.9 else Vector3.RIGHT
	nrm = (nrm - tangent * nrm.dot(tangent)).normalized()
	var along := 0.0
	for i in range(count):
		var p: Vector3 = pts[i]
		if i > 0:
			along += p.distance_to(pts[i - 1])
		var tg: Vector3
		if i == 0:
			tg = (pts[1] - pts[0]).normalized()
		elif i == count - 1:
			tg = (pts[i] - pts[i - 1]).normalized()
		else:
			tg = (pts[i + 1] - pts[i - 1]).normalized()
		nrm = (nrm - tg * nrm.dot(tg)).normalized()
		var bin := tg.cross(nrm).normalized()
		var r: float = radii[mini(i, radii.size() - 1)]
		for s in range(sides + 1):
			var a := float(s) / sides * TAU
			var d := nrm * cos(a) + bin * sin(a)
			vs.append(p + d * r)
			ns.append(d)
			lps.append(Vector3(cos(a) * r, along, sin(a) * r))
	for i in range(count - 1):
		for s in range(sides):
			var a0 := i * (sides + 1) + s
			var b0 := a0 + sides + 1
			ids.append_array([a0, b0, a0 + 1, a0 + 1, b0, b0 + 1])
	if cap_end:
		var last: Vector3 = pts[count - 1]
		var tip := vs.size()
		var tg2: Vector3 = (pts[count - 1] - pts[count - 2]).normalized()
		vs.append(last + tg2 * float(radii[radii.size() - 1]) * 0.3)
		ns.append(tg2)
		lps.append(Vector3(0, along, 0))
		var ring := (count - 1) * (sides + 1)
		for s in range(sides):
			ids.append_array([ring + s, tip, ring + s + 1])
	add_raw(vs, ns, lps, ids, c, style)


## Palm frond: one continuous, slightly V-folded leaf with serrated leaflets.
func frond(base: Vector3, dir: Vector3, length: float, width: float, lift: float, droop: float, c: Color, c_tip: Color) -> void:
	var steps := 14
	dir = Vector3(dir.x, 0, dir.z).normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var lps := PackedVector3Array()
	var cs := PackedColorArray()
	var ids := PackedInt32Array()
	for i in range(steps + 1):
		var t := float(i) / steps
		var spine := base + dir * length * t + Vector3(0, lift * t - droop * t * t, 0)
		var w := width * pow(sin(PI * minf(t * 1.08, 1.0)), 0.6) * (1.0 - t * 0.25)
		var serr := 0.65 if i % 2 == 1 else 1.0
		var fold := Vector3(0, -w * 0.35, 0)
		var back := -dir * w * 0.25
		var cc := c.lerp(c_tip, t * t)
		for s in [-1.0, 0.0, 1.0]:
			var p := spine
			if s != 0.0:
				p = spine + side * s * w * serr + fold * serr + back * serr
			vs.append(p)
			var up: Vector3 = Vector3.UP + side * float(s) * 0.4
			ns.append(up.normalized())
			lps.append(Vector3(s * w, t * length, 0))
			cs.append(cc.darkened(0.08) if s == 0.0 else cc)
	for i in range(steps):
		var a := i * 3
		var b := a + 3
		# top faces
		ids.append_array([a, b, a + 1, a + 1, b, b + 1, a + 1, b + 1, a + 2, a + 2, b + 1, b + 2])
	# underside copy so it reads from below too
	var nv := vs.size()
	for i in range(nv):
		vs.append(vs[i] - Vector3(0, 0.004, 0))
		ns.append(-ns[i])
		lps.append(lps[i])
		cs.append(cs[i].darkened(0.15))
	var top_count := ids.size()
	for k in range(0, top_count, 3):
		ids.append_array([ids[k] + nv, ids[k + 2] + nv, ids[k + 1] + nv])
	add_raw(vs, ns, lps, ids, c, 6, cs)


## Organic lump (bushes, rocks): a sphere pushed in/out by noise.
func lump(centre: Vector3, radius: float, c: Color, style: int, squash: Vector3, amp: float, seed: float, flat_bottom: bool = false) -> void:
	var m := SphereMesh.new()
	m.radius = 1.0
	m.height = 2.0
	m.radial_segments = 18
	m.rings = 10
	var arr := _arrays(m)
	var vs0: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var ns0: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var ids0: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var lps := PackedVector3Array()
	for i in range(vs0.size()):
		var p := vs0[i]
		var nz := sin(p.x * 3.1 + seed) * sin(p.y * 2.7 + seed * 1.7) * sin(p.z * 3.3 + seed * 0.6)
		nz += 0.5 * sin(p.x * 7.0 - seed) * sin(p.z * 6.0 + seed * 2.0)
		var rr := 1.0 + nz * amp
		var q := p * rr
		if flat_bottom and q.y < -0.35:
			q.y = -0.35 - (q.y + 0.35) * 0.15
		var w := centre + Vector3(q.x * squash.x, q.y * squash.y, q.z * squash.z) * radius
		vs.append(w)
		ns.append(Vector3(ns0[i].x / squash.x, ns0[i].y / squash.y, ns0[i].z / squash.z).normalized())
		lps.append(q * radius)
	add_raw(vs, ns, lps, ids0, c, style)


## Flat curved strip (conveyor corner tops). Angles in radians around `centre`.
func arc_strip(centre: Vector3, r_in: float, r_out: float, a0: float, a1: float, y: float, c: Color, style: int, steps: int = 10) -> void:
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var lps := PackedVector3Array()
	var ids := PackedInt32Array()
	var rm := (r_in + r_out) * 0.5
	for i in range(steps + 1):
		var a := lerpf(a0, a1, float(i) / steps)
		var d := Vector3(cos(a), 0, sin(a))
		var along := absf(a - a0) * rm
		for r in [r_in, r_out]:
			vs.append(centre + d * r + Vector3(0, y, 0))
			ns.append(Vector3.UP)
			lps.append(Vector3(along, 0, r - rm))
	for i in range(steps):
		var k := i * 2
		if a1 > a0:
			ids.append_array([k, k + 1, k + 2, k + 1, k + 3, k + 2])
		else:
			ids.append_array([k, k + 2, k + 1, k + 1, k + 2, k + 3])
	add_raw(vs, ns, lps, ids, c, style)


# --- primitives ---------------------------------------------------------
func box(bottom: Vector3, size: Vector3, c: Color, style: int = 0, r: float = 0.04, b: Basis = Basis()) -> void:
	var m := BoxMesh.new()
	m.size = size
	m.subdivide_width = 2
	m.subdivide_height = 2
	m.subdivide_depth = 2
	var arr := _arrays(m)
	if r > 0.0:
		_round_box(arr, size, r)
	add(arr, Transform3D(b, bottom + b * Vector3(0, size.y * 0.5, 0)), c, style)


func cyl(bottom: Vector3, radius: float, height: float, c: Color, style: int = 0, top_r: float = -1.0,
		r: float = 0.03, sides: int = 18, b: Basis = Basis()) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = radius if top_r < 0.0 else top_r
	m.height = height
	m.radial_segments = sides
	m.rings = 2
	var arr := _arrays(m)
	if r > 0.0 and top_r < 0.0:
		_round_cyl(arr, radius, height, r)
	add(arr, Transform3D(b, bottom + b * Vector3(0, height * 0.5, 0)), c, style)


func ball(centre: Vector3, radius: float, c: Color, style: int = 0, squash: Vector3 = Vector3.ONE,
		hemi: bool = false, b: Basis = Basis()) -> void:
	var m := SphereMesh.new()
	m.radius = radius
	m.height = radius * (1.0 if hemi else 2.0)
	m.is_hemisphere = hemi
	m.radial_segments = 16
	m.rings = 8
	var arr := _arrays(m)
	add(arr, Transform3D(b * Basis.from_scale(squash), centre), c, style)


func rod(a: Vector3, z: Vector3, radius: float, c: Color, style: int = 0, sides: int = 10) -> void:
	var dir := (z - a).normalized()
	var b := Basis()
	if absf(dir.dot(Vector3.UP)) < 0.999:
		var axis := Vector3.UP.cross(dir).normalized()
		b = Basis(axis, Vector3.UP.angle_to(dir))
	elif dir.y < 0.0:
		b = Basis(Vector3.RIGHT, PI)
	cyl(a, radius, a.distance_to(z), c, style, -1.0, radius * 0.4, sides, b)


func cone(bottom: Vector3, radius: float, height: float, c: Color, style: int = 0, sides: int = 18) -> void:
	var m := CylinderMesh.new()
	m.bottom_radius = radius
	m.top_radius = 0.01
	m.height = height
	m.radial_segments = sides
	m.rings = 4
	add(_arrays(m), Transform3D(Basis(), bottom + Vector3(0, height * 0.5, 0)), c, style)


## Gable roof along x with soft overhang.
func roof(bottom: Vector3, w: float, d: float, h: float, c: Color, style: int = 2) -> void:
	var half := d * 0.5 + 0.08
	var slope := sqrt(half * half + h * h)
	var ang := atan2(h, half)
	for s in [-1.0, 1.0]:
		var b := Basis(Vector3.RIGHT, -ang * s)
		var centre := bottom + Vector3(0, h * 0.5, s * half * 0.5)
		box(centre - b * Vector3(0, 0.03, 0), Vector3(w + 0.16, 0.06, slope + 0.02), c, style, 0.025, b)
	box(bottom + Vector3(0, h - 0.02, 0), Vector3(w + 0.2, 0.06, 0.08), c.darkened(0.15), style, 0.03)
	# gable walls
	var g := PrismMesh.new()
	g.size = Vector3(d, h, w)
	var arr := _arrays(g)
	add(arr, Transform3D(Basis(Vector3.UP, PI / 2.0), bottom + Vector3(0, h * 0.5, 0)), Color("#f1e8d6"), 9)


## A wheel/gear in the YZ plane (axle along x).
func wheel(centre: Vector3, radius: float, thick: float, teeth: int, c: Color, style: int = 4) -> void:
	var bx := Basis(Vector3.FORWARD, PI / 2.0)
	cyl(centre - bx * Vector3(0, thick * 0.5, 0), radius, thick, c, style, -1.0, 0.02, 20, bx)
	for i in range(teeth):
		var a := i * TAU / teeth
		var p := centre + Vector3(0, sin(a), cos(a)) * radius * 1.02
		box(p - Vector3(0, 0.0, 0), Vector3(thick * 0.9, radius * 0.22, radius * 0.22), c, style, 0.015, Basis(Vector3.RIGHT, -a))
	cyl(centre - bx * Vector3(0, thick * 0.8, 0), radius * 0.25, thick * 1.6, Color("#5a5f70"), 7, -1.0, 0.015, 12, bx)


func commit(parent: Node3D, pos: Vector3 = Vector3.ZERO) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_NORMAL] = n
	arrays[Mesh.ARRAY_TEX_UV] = uv
	arrays[Mesh.ARRAY_TEX_UV2] = uv2
	arrays[Mesh.ARRAY_COLOR] = col
	arrays[Mesh.ARRAY_INDEX] = idx
	var am := ArrayMesh.new()
	am.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance3D.new()
	mi.mesh = am
	mi.material_override = SH.prop_material()
	mi.position = pos
	parent.add_child(mi)
	return mi
