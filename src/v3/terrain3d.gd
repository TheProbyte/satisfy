extends RefCounted
## Terraced island mesh + sea plane, both with pixel-art toon shaders.

const S = preload("res://src/v3/shaders.gd")

const R := 8             # mesh vertices per tile
const SAND_Y := 0.1      # ~3 px
const GRASS_Y := 0.2     # ~6 px
const SEA_K := 1.0       # depth scale below sea level

const TERRAIN_SHADER := """
shader_type spatial;
render_mode cull_back;
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform float N = 24.0;
uniform float water = 0.46;
""" + S.COMMON + """
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = NORMAL;
}
float elev(vec2 q) {
	float e = texture(hmap, q / N).r;
	e += (vnoise(q * 2.1) - 0.5) * 0.045 + (vnoise(q * 6.3) - 0.5) * 0.014;
	return e;
}
void fragment() {
	vec2 q = wpos.xz;
	vec2 p = floor(wpos.xz * 30.0);
	float e = elev(q);
	float h = hash12(p);
	vec3 c;
	if (wnorm.y < 0.62) {
		// terrace walls
		float k = clamp(wpos.y / 0.2, 0.0, 1.0);
		c = wpos.y > 0.11 ? mix(vec3(0.55, 0.38, 0.25), vec3(0.68, 0.48, 0.3), k) : mix(vec3(0.86, 0.72, 0.5), vec3(0.95, 0.83, 0.6), k);
		if (wpos.y > 0.185) c = vec3(0.36, 0.66, 0.26);
		if (hash12(vec2(p.x + p.y, floor(wpos.y * 30.0))) > 0.85) c *= 0.9;
	} else if (e >= 0.565) {
		float n1 = vnoise(q * 1.3);
		c = mix(vec3(0.38, 0.73, 0.27), vec3(0.50, 0.82, 0.31), smoothstep(0.35, 0.7, n1));
		float tuft = vnoise(q * 9.0);
		if (tuft > 0.72) c = mix(c, vec3(0.62, 0.89, 0.37), 0.7);
		if (tuft < 0.22) c *= 0.9;
		float fl = vnoise(q * 0.9 + 17.0);
		if (fl > 0.62 && h > 0.985) c = vec3(1.0, 0.56, 0.69);
		else if (fl < 0.3 && h > 0.988) c = vec3(1.0, 0.88, 0.42);
		else if (h > 0.997) c = vec3(0.97, 0.97, 1.0);
	} else if (e >= 0.5) {
		c = mix(vec3(0.96, 0.85, 0.6), vec3(0.99, 0.9, 0.68), vnoise(q * 1.7));
		if (h > 0.97) c *= 0.9;
		if (h < 0.012) c = vec3(0.95, 0.72, 0.78);
	} else {
		c = mix(vec3(0.80, 0.69, 0.52), vec3(0.85, 0.74, 0.56), vnoise(q * 2.0));
		float rip = sin((q.x * 0.7 + q.y) * 9.0 + vnoise(q * 2.0) * 3.0);
		if (rip > 0.75) c *= 0.94;
		if (vnoise(q * 2.6 + 5.0) > 0.7) c = mix(c, vec3(0.55, 0.8, 0.82), 0.7);
		c = mix(c * 0.86, c, smoothstep(0.0, 0.025, e - water));
	}
	if (rain > 0.0 && wnorm.y >= 0.55) {
		// wet ground: darker, puddles in low spots, splashes everywhere
		c *= 1.0 - 0.22 * rain;
		float pd = vnoise(q * 1.1 + 31.0);
		if (pd > 0.78 && e >= 0.5) {
			c = mix(c, vec3(0.48, 0.62, 0.72), 0.6 * rain);
			vec2 cell = floor(q * 5.0);
			float ph = fract(TIME * 1.3 + hash12(cell) * 5.0);
			float r = length((q - (cell + 0.5) / 5.0) * 30.0);
			if (abs(r - ph * 3.0) < 0.5) c = mix(c, vec3(0.85, 0.93, 1.0), 0.6 * rain * (1.0 - ph));
		}
		if (splash(wpos, TIME) > 0.5) c = mix(c, vec3(0.92, 0.96, 1.0), 0.85 * rain);
	}
	ALBEDO = pow(c, vec3(2.2));
}
""" + S.LIGHT_FN

const WATER_SHADER := """
shader_type spatial;
render_mode cull_disabled;
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform float N = 24.0;
uniform float water = 0.46;
""" + S.COMMON + """
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = vec3(0.0, 1.0, 0.0);
}
float elev(vec2 q) {
	float e = texture(hmap, q / N).r;
	e += (vnoise(q * 2.1) - 0.5) * 0.045 + (vnoise(q * 6.3) - 0.5) * 0.014;
	return e;
}
void fragment() {
	vec2 q = floor(wpos.xz * 30.0) / 30.0;
	vec2 p = floor(wpos.xz * 30.0);
	float e = elev(q);
	float depth = water - e;
	float t = TIME;
	vec3 c = mix(vec3(0.36, 0.86, 0.84), vec3(0.22, 0.70, 0.80), smoothstep(0.0, 0.06, depth));
	c = mix(c, vec3(0.17, 0.52, 0.78), smoothstep(0.06, 0.18, depth));
	float ca = vnoise(q * 3.0 + vec2(t * 0.25, t * 0.18)) + vnoise(q * 3.7 - vec2(t * 0.2, -t * 0.15));
	if (depth < 0.08 && abs(ca - 1.0) < 0.06) c = mix(c, vec3(0.75, 1.0, 0.95), 0.55);
	float g = sin(q.x * 2.3 + q.y * 1.1 + t * 0.9) + sin(q.y * 3.1 - t * 0.7) + vnoise(q * 1.5 + t * 0.1) * 1.4;
	float row = mod(p.y, 4.0);
	if (depth > 0.06 && g > 2.6 && row < 1.0 && fract(p.x * 0.17 + floor(p.y / 4.0) * 0.31) < 0.55) c = mix(c, vec3(0.85, 0.97, 1.0), 0.55);
	float fw = 0.010 + 0.004 * sin(t * 1.3 + q.x * 0.9 + q.y * 0.7);
	if (depth < fw) c = mix(c, vec3(0.97, 1.0, 1.0), 0.85);
	else if (depth < fw + 0.012 && vnoise(q * 5.0 + t * 0.3) > 0.55) c = mix(c, vec3(0.9, 1.0, 1.0), 0.45);
	if (rain > 0.0) {
		vec2 cell = floor(p / 9.0);
		float ph = fract(t * 0.9 + hash12(cell) * 7.0);
		vec2 ctr = (cell + vec2(hash12(cell + 3.1), hash12(cell + 7.7))) * 9.0;
		float r = length(p - ctr);
		if (hash12(cell + 1.3) < rain && abs(r - ph * 5.0) < 0.6) c = mix(c, vec3(0.9, 0.97, 1.0), 0.5 * (1.0 - ph));
		c *= 1.0 - 0.1 * rain;
	}
	if (depth < -0.002) discard;
	ALBEDO = pow(c, vec3(2.2));
}
""" + S.LIGHT_FN


static func vnoise_cpu(p: Vector2) -> float:
	# Must match the GLSL vnoise (approximately is fine for geometry).
	var i := Vector2(floor(p.x), floor(p.y))
	var f := p - i
	f = f * f * (Vector2(3, 3) - 2.0 * f)
	var a := _h(i)
	var b := _h(i + Vector2(1, 0))
	var c := _h(i + Vector2(0, 1))
	var d := _h(i + Vector2(1, 1))
	return lerpf(lerpf(a, b, f.x), lerpf(c, d, f.x), f.y)


static func _h(p: Vector2) -> float:
	var v := sin(p.dot(Vector2(127.1, 311.7))) * 43758.5453
	return v - floor(v)


static func level_y(e: float) -> float:
	# smooth, steep ramps between terraces: colours stay crisp in the shader
	var y := SAND_Y * smoothstep(0.494, 0.506, e) + (GRASS_Y - SAND_Y) * smoothstep(0.559, 0.571, e)
	if e < 0.5:
		y += (e - 0.5) * SEA_K
	return y


static func build(parent: Node3D, elev: PackedFloat32Array, n: int, heights: Image) -> Dictionary:
	var tex := ImageTexture.create_from_image(heights)
	var g := n * R + 1
	var ys := PackedFloat32Array()
	ys.resize(g * g)
	var sample := func(x: float, z: float) -> float:
		var q := Vector2(x, z) - Vector2(0.5, 0.5)
		var x0 := clampi(int(floor(q.x)), 0, n - 1)
		var z0 := clampi(int(floor(q.y)), 0, n - 1)
		var x1 := mini(x0 + 1, n - 1)
		var z1 := mini(z0 + 1, n - 1)
		var fx := clampf(q.x - floor(q.x), 0.0, 1.0)
		var fz := clampf(q.y - floor(q.y), 0.0, 1.0)
		var e := lerpf(lerpf(elev[z0 * n + x0], elev[z0 * n + x1], fx), lerpf(elev[z1 * n + x0], elev[z1 * n + x1], fx), fz)
		e += (vnoise_cpu(Vector2(x, z) * 2.1) - 0.5) * 0.045 + (vnoise_cpu(Vector2(x, z) * 6.3) - 0.5) * 0.014
		return e
	for j in range(g):
		for i in range(g):
			var x := float(i) / R
			var z := float(j) / R
			ys[j * g + i] = level_y(sample.call(x, z))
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
	var tm := ShaderMaterial.new()
	var ts := Shader.new()
	ts.code = TERRAIN_SHADER
	tm.shader = ts
	tm.set_shader_parameter("hmap", tex)
	tm.set_shader_parameter("N", float(n))
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = tm
	parent.add_child(mi)
	# Sea: one big plane at tide level (shader discards over dry ground)
	var wm := ShaderMaterial.new()
	var ws := Shader.new()
	ws.code = WATER_SHADER
	wm.shader = ws
	wm.set_shader_parameter("hmap", tex)
	wm.set_shader_parameter("N", float(n))
	var plane := PlaneMesh.new()
	plane.size = Vector2(220, 220)
	var wmi := MeshInstance3D.new()
	wmi.mesh = plane
	wmi.material_override = wm
	wmi.position = Vector3(n * 0.5, 0.0, n * 0.5)
	wmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(wmi)
	S.all_mats.append(tm)
	S.all_mats.append(wm)
	return {"terrain": mi, "terrain_mat": tm, "water": wmi, "water_mat": wm, "sample": sample}
