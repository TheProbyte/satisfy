extends RefCounted
## Island ground, horizon-wide sea, swaying grass and flowers.

const SH = preload("res://src/v4/shaders4.gd")

const R := 6           # ground vertices per tile
const BASE_E := 0.46   # elevation that sits exactly at y = 0
const Y_SCALE := 1.0


static func _h(p: Vector2) -> float:
	var v := sin(p.dot(Vector2(127.1, 311.7))) * 43758.5453
	return v - floor(v)


static func vnoise(p: Vector2) -> float:
	var i := Vector2(floor(p.x), floor(p.y))
	var f := p - i
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	return lerpf(lerpf(_h(i), _h(i + Vector2(1, 0)), f.x), lerpf(_h(i + Vector2(0, 1)), _h(i + Vector2(1, 1)), f.x), f.y)


static func y_of(e: float) -> float:
	var d := e - BASE_E
	# steeper below sea level so the sea floor never fights with the water
	return d * Y_SCALE if d >= 0.0 else d * 3.0


## Returns {ground, water, water_mat, ground_mat, sample: Callable(x,z)->e}
static func build(parent: Node3D, elev: PackedFloat32Array, n: int, heights: Image) -> Dictionary:
	var img16 := Image.create(n, n, false, Image.FORMAT_RG8)
	for j in range(n):
		for i in range(n):
			var v16 := clampi(int(round(elev[j * n + i] * 65535.0)), 0, 65535)
			img16.set_pixel(i, j, Color((v16 >> 8) / 255.0, (v16 & 255) / 255.0, 0.0))
	var tex := ImageTexture.create_from_image(img16)
	var sample := func(x: float, z: float) -> float:
		var q := Vector2(x, z) - Vector2(0.5, 0.5)
		var x0 := clampi(int(floor(q.x)), 0, n - 1)
		var z0 := clampi(int(floor(q.y)), 0, n - 1)
		var x1 := mini(x0 + 1, n - 1)
		var z1 := mini(z0 + 1, n - 1)
		var fx := clampf(q.x - floor(q.x), 0.0, 1.0)
		var fz := clampf(q.y - floor(q.y), 0.0, 1.0)
		var e := lerpf(lerpf(elev[z0 * n + x0], elev[z0 * n + x1], fx), lerpf(elev[z1 * n + x0], elev[z1 * n + x1], fx), fz)
		return e + (vnoise(Vector2(x, z) * 1.7) - 0.5) * 0.035
	var g := n * R + 1
	var ys := PackedFloat32Array()
	ys.resize(g * g)
	for j in range(g):
		for i in range(g):
			ys[j * g + i] = y_of(sample.call(float(i) / R, float(j) / R))
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var idx := PackedInt32Array()
	verts.resize(g * g)
	norms.resize(g * g)
	var step := 1.0 / R
	for j in range(g):
		for i in range(g):
			verts[j * g + i] = Vector3(i * step, ys[j * g + i], j * step)
			var hl := ys[j * g + maxi(i - 1, 0)]
			var hr := ys[j * g + mini(i + 1, g - 1)]
			var hd := ys[maxi(j - 1, 0) * g + i]
			var hu := ys[mini(j + 1, g - 1) * g + i]
			norms[j * g + i] = Vector3(hl - hr, 2.0 * step, hd - hu).normalized()
	for j in range(g - 1):
		for i in range(g - 1):
			var a := j * g + i
			idx.append_array([a, a + 1, a + g, a + 1, a + g + 1, a + g])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = verts
	arrays[Mesh.ARRAY_NORMAL] = norms
	arrays[Mesh.ARRAY_INDEX] = idx
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var gm := SH.make(SH.GROUND)
	gm.set_shader_parameter("hmap", tex)
	gm.set_shader_parameter("N", float(n))
	var ground := MeshInstance3D.new()
	ground.mesh = mesh
	ground.material_override = gm
	parent.add_child(ground)
	# The sea is a large plane that follows the camera so it always reaches the horizon.
	var wm := SH.make(SH.WATER)
	wm.set_shader_parameter("hmap", tex)
	wm.set_shader_parameter("N", float(n))
	var plane := PlaneMesh.new()
	plane.size = Vector2(4000, 4000)
	plane.subdivide_width = 24
	plane.subdivide_depth = 24
	var water := MeshInstance3D.new()
	water.mesh = plane
	water.material_override = wm
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(water)
	return {"ground": ground, "ground_mat": gm, "water": water, "water_mat": wm, "sample": sample}


## Thousands of swaying grass blades plus flower heads, avoiding `blocked` cells.
static func grass(parent: Node3D, sample: Callable, n: int, blocked: Dictionary, count: int) -> void:
	var blade := ArrayMesh.new()
	var bv := PackedVector3Array([Vector3(-0.03, 0, 0), Vector3(0.03, 0, 0), Vector3(0.006, 0.12, 0.01),
		Vector3(0, 0, -0.03), Vector3(0, 0, 0.03), Vector3(0.01, 0.1, 0.0)])
	var bn := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	var ba := []
	ba.resize(Mesh.ARRAY_MAX)
	ba[Mesh.ARRAY_VERTEX] = bv
	ba[Mesh.ARRAY_NORMAL] = bn
	blade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ba)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = blade
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var xs := []
	var tries := 0
	while xs.size() < count and tries < count * 6:
		tries += 1
		var p := Vector2(rng.randf() * n, rng.randf() * n)
		var e: float = sample.call(p.x, p.y)
		if e < 0.575 + rng.randf() * 0.02:
			continue
		if blocked.has(Vector2i(int(p.x), int(p.y))):
			continue
		xs.append([p, e])
	mm.instance_count = xs.size()
	var greens := [Color("#7db84e"), Color("#8cc356"), Color("#74b04a"), Color("#9ccc5e")]
	for i in range(xs.size()):
		var p2: Vector2 = xs[i][0]
		var y := y_of(xs[i][1])
		var s := rng.randf_range(0.7, 1.35)
		var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
		mm.set_instance_transform(i, Transform3D(b, Vector3(p2.x, y - 0.01, p2.y)))
		mm.set_instance_color(i, greens[rng.randi() % greens.size()])
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.material_override = SH.make(SH.GRASS)
	mi.set_meta("grass", true)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	# flower heads
	var fm := MultiMesh.new()
	fm.transform_format = MultiMesh.TRANSFORM_3D
	fm.use_colors = true
	var sm := SphereMesh.new()
	sm.radius = 0.028
	sm.height = 0.04
	sm.radial_segments = 6
	sm.rings = 3
	fm.mesh = sm
	var fl := []
	tries = 0
	while fl.size() < count / 18 and tries < count:
		tries += 1
		var p3 := Vector2(rng.randf() * n, rng.randf() * n)
		var e3: float = sample.call(p3.x, p3.y)
		if e3 < 0.59 or blocked.has(Vector2i(int(p3.x), int(p3.y))):
			continue
		if vnoise(p3 * 0.6 + Vector2(5, 5)) < 0.55:
			continue
		fl.append([p3, e3])
	fm.instance_count = fl.size()
	var petals := [Color("#ff9ab8"), Color("#ffe27a"), Color("#ffffff"), Color("#c9a8ff")]
	for i in range(fl.size()):
		var p4: Vector2 = fl[i][0]
		fm.set_instance_transform(i, Transform3D(Basis(), Vector3(p4.x, y_of(fl[i][1]) + rng.randf_range(0.09, 0.14), p4.y)))
		fm.set_instance_color(i, petals[int(vnoise(p4 * 0.4) * 4.0) % 4])
	var fmi := MultiMeshInstance3D.new()
	fmi.multimesh = fm
	fmi.material_override = SH.make(SH.GRASS)
	fmi.material_override.set_shader_parameter("wind", 0.0)
	fmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	fmi.set_meta("grass", true)
	parent.add_child(fmi)
