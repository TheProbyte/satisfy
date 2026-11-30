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


## Ground vertices per tile: fine on small maps, lighter on the big island.
static func res_for(n: int) -> int:
	return 6 if n <= 32 else 4


## Smooth elevation sampler over the tile grid (plus a little painterly wobble).
static func make_sampler(elev: PackedFloat32Array, n: int) -> Callable:
	return func(x: float, z: float) -> float:
		var q := Vector2(x, z) - Vector2(0.5, 0.5)
		var x0 := clampi(int(floor(q.x)), 0, n - 1)
		var z0 := clampi(int(floor(q.y)), 0, n - 1)
		var x1 := mini(x0 + 1, n - 1)
		var z1 := mini(z0 + 1, n - 1)
		var fx := clampf(q.x - floor(q.x), 0.0, 1.0)
		var fz := clampf(q.y - floor(q.y), 0.0, 1.0)
		var e := lerpf(lerpf(elev[z0 * n + x0], elev[z0 * n + x1], fx), lerpf(elev[z1 * n + x0], elev[z1 * n + x1], fx), fz)
		return e + (vnoise(Vector2(x, z) * 1.7) - 0.5) * 0.035


## Builds the ground (in 16x16-tile chunks so off-screen parts are skipped)
## and the horizon-wide sea. A coroutine: it gives the phone a frame now and
## then through game._budget().
## Returns {ground, water, water_mat, ground_mat, hmap, sample: Callable(x,z)->e}
static func build(parent: Node3D, elev: PackedFloat32Array, n: int, game) -> Dictionary:
	var img16 := Image.create(n, n, false, Image.FORMAT_RG8)
	for j in range(n):
		for i in range(n):
			var v16 := clampi(int(round(elev[j * n + i] * 65535.0)), 0, 65535)
			img16.set_pixel(i, j, Color((v16 >> 8) / 255.0, (v16 & 255) / 255.0, 0.0))
	var tex := ImageTexture.create_from_image(img16)
	var sample := make_sampler(elev, n)
	var R := res_for(n)
	var g := n * R + 1
	var ys := PackedFloat32Array()
	ys.resize(g * g)
	for j in range(g):
		for i in range(g):
			ys[j * g + i] = y_of(sample.call(float(i) / R, float(j) / R))
		if game != null and j % 8 == 0:
			await game._budget()
	var gm := SH.make(SH.GROUND)
	gm.set_shader_parameter("hmap", tex)
	gm.set_shader_parameter("N", float(n))
	var step := 1.0 / R
	var CH := mini(16, n)
	var root := Node3D.new()
	root.name = "Ground"
	parent.add_child(root)
	for cz in range(0, n, CH):
		for cx in range(0, n, CH):
			var i0 := cx * R
			var j0 := cz * R
			var w := mini(CH, n - cx) * R + 1
			var h := mini(CH, n - cz) * R + 1
			var verts := PackedVector3Array()
			var norms := PackedVector3Array()
			var idx := PackedInt32Array()
			verts.resize(w * h)
			norms.resize(w * h)
			for jj in range(h):
				var j := j0 + jj
				for ii in range(w):
					var i := i0 + ii
					var k := jj * w + ii
					verts[k] = Vector3(i * step, ys[j * g + i], j * step)
					# normals from the shared grid, so chunk edges never show a seam
					var hl := ys[j * g + maxi(i - 1, 0)]
					var hr := ys[j * g + mini(i + 1, g - 1)]
					var hd := ys[maxi(j - 1, 0) * g + i]
					var hu := ys[mini(j + 1, g - 1) * g + i]
					norms[k] = Vector3(hl - hr, 2.0 * step, hd - hu).normalized()
			for jj in range(h - 1):
				for ii in range(w - 1):
					var a := jj * w + ii
					idx.append_array([a, a + 1, a + w, a + 1, a + w + 1, a + w])
			var arrays := []
			arrays.resize(Mesh.ARRAY_MAX)
			arrays[Mesh.ARRAY_VERTEX] = verts
			arrays[Mesh.ARRAY_NORMAL] = norms
			arrays[Mesh.ARRAY_INDEX] = idx
			var mesh := ArrayMesh.new()
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var chunk := MeshInstance3D.new()
			chunk.mesh = mesh
			chunk.material_override = gm
			root.add_child(chunk)
			if game != null:
				await game._budget()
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
	return {"ground": root, "ground_mat": gm, "water": water, "water_mat": wm, "sample": sample, "hmap": tex}


## Swaying grass and flower heads in a square "field" that follows the camera:
## the GPU wraps every blade into the square around `centre` and stands it on
## the terrain, so any size of island has lush grass for the same cost.
## Returns the two materials (set their "centre" every frame).
static func grass_field(parent: Node3D, hmap: Texture2D, n: int, count: int, field: float) -> Array:
	var blade := ArrayMesh.new()
	var bv := PackedVector3Array([Vector3(-0.03, 0, 0), Vector3(0.03, 0, 0), Vector3(0.006, 0.12, 0.01),
		Vector3(0, 0, -0.03), Vector3(0, 0, 0.03), Vector3(0.01, 0.1, 0.0)])
	var bn := PackedVector3Array([Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP, Vector3.UP])
	var ba := []
	ba.resize(Mesh.ARRAY_MAX)
	ba[Mesh.ARRAY_VERTEX] = bv
	ba[Mesh.ARRAY_NORMAL] = bn
	blade.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ba)
	var rng := RandomNumberGenerator.new()
	rng.seed = 21
	var mats := []
	var greens := [Color("#7db84e"), Color("#8cc356"), Color("#74b04a"), Color("#9ccc5e")]
	var petals := [Color("#ff9ab8"), Color("#ffe27a"), Color("#ffffff"), Color("#c9a8ff")]
	for kind in ["grass", "flowers"]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		var flowers: bool = kind == "flowers"
		if flowers:
			var sm := SphereMesh.new()
			sm.radius = 0.028
			sm.height = 0.04
			sm.radial_segments = 6
			sm.rings = 3
			mm.mesh = sm
			mm.instance_count = count / 9
		else:
			mm.mesh = blade
			mm.instance_count = count
		for i in range(mm.instance_count):
			var p := Vector2(rng.randf() * field, rng.randf() * field)
			if flowers:
				mm.set_instance_transform(i, Transform3D(Basis(), Vector3(p.x, rng.randf_range(0.09, 0.14), p.y)))
				mm.set_instance_color(i, petals[rng.randi() % petals.size()])
			else:
				var s := rng.randf_range(0.7, 1.35)
				var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.8, 1.3), s))
				mm.set_instance_transform(i, Transform3D(b, Vector3(p.x, -0.01, p.y)))
				mm.set_instance_color(i, greens[rng.randi() % greens.size()])
		var mi := MultiMeshInstance3D.new()
		mi.multimesh = mm
		var mat := SH.make(SH.GRASS)
		mat.set_shader_parameter("hmap", hmap)
		mat.set_shader_parameter("N", float(n))
		mat.set_shader_parameter("field", field)
		mat.set_shader_parameter("flowers", flowers)
		mat.set_shader_parameter("min_e", 0.59 if flowers else 0.575)
		if flowers:
			mat.set_shader_parameter("wind", 0.0)
		mi.material_override = mat
		# blades are moved on the GPU, so never let the engine cull them by their start square
		mi.custom_aabb = AABB(Vector3(-field, -2.0, -field), Vector3(n + field * 2.0, 6.0, n + field * 2.0))
		mi.set_meta("grass", true)
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)
		mats.append(mat)
	return mats
