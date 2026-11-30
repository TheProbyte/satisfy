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
