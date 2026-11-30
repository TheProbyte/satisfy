extends Node2D
## Terrain + sea, rendered by a fragment shader that ray-marches a smooth
## heightmap through the current projection. One quad covers the whole view.

var proj
var hmap: ImageTexture
var n := 24
var water := 0.45
var rain := 0.0

const SHADER := """
shader_type canvas_item;
uniform sampler2D hmap : filter_linear, repeat_disable;
uniform vec2 U = vec2(24.0, 12.0);
uniform vec2 V = vec2(-24.0, 12.0);
uniform float zs = 1.0;
uniform float N = 24.0;
uniform float water = 0.45;
uniform float rain = 0.0;
varying vec2 wpos;

void vertex() { wpos = VERTEX; }

float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash(i), hash(i + vec2(1.0, 0.0)), f.x),
		mix(hash(i + vec2(0.0, 1.0)), hash(i + vec2(1.0, 1.0)), f.x), f.y);
}
vec2 ground(vec2 p, float z) {
	vec2 q = p + vec2(0.0, z * zs);
	float det = U.x * V.y - V.x * U.y;
	return vec2((q.x * V.y - V.x * q.y) / det, (U.x * q.y - q.x * U.y) / det);
}
float elev(vec2 q) {
	float e = texture(hmap, q / N).r;
	e += (vnoise(q * 2.1) - 0.5) * 0.045 + (vnoise(q * 6.3) - 0.5) * 0.014;
	return e;
}
float hgt(float e) { return e < 0.50 ? 0.0 : (e < 0.565 ? 3.0 : 6.0); }

vec3 grass(vec2 q, vec2 p, float e) {
	float n1 = vnoise(q * 1.3);
	vec3 c = mix(vec3(0.38, 0.73, 0.27), vec3(0.50, 0.82, 0.31), smoothstep(0.35, 0.7, n1));
	float h = hash(p);
	float tuft = vnoise(q * 9.0);
	if (tuft > 0.72) c = mix(c, vec3(0.62, 0.89, 0.37), 0.7);
	if (tuft < 0.22) c *= 0.9;
	float fl = vnoise(q * 0.9 + 17.0);
	if (fl > 0.62 && h > 0.985) c = vec3(1.0, 0.56, 0.69);
	else if (fl < 0.3 && h > 0.988) c = vec3(1.0, 0.88, 0.42);
	else if (h > 0.997) c = vec3(0.97, 0.97, 1.0);
	if (e < 0.575) c = mix(c, vec3(0.66, 0.9, 0.42), 0.55);
	return c;
}
vec3 sand(vec2 q, vec2 p, float e) {
	vec3 c = mix(vec3(0.96, 0.85, 0.6), vec3(0.99, 0.9, 0.68), vnoise(q * 1.7));
	float h = hash(p);
	if (h > 0.97) c *= 0.9;
	if (h < 0.012) c = vec3(0.95, 0.72, 0.78);
	if (e < 0.508) c *= 0.93;
	return c;
}
vec3 sea(vec2 q, vec2 p, float e) {
	float depth = water - e;
	float t = TIME;
	vec3 shallow = vec3(0.30, 0.82, 0.80);
	vec3 mid = vec3(0.16, 0.62, 0.74);
	vec3 deep = vec3(0.10, 0.40, 0.66);
	vec3 c = mix(shallow, mid, smoothstep(0.0, 0.06, depth));
	c = mix(c, deep, smoothstep(0.06, 0.18, depth));
	// gentle caustic ripples in the shallows
	float ca = vnoise(q * 3.0 + vec2(t * 0.25, t * 0.18)) + vnoise(q * 3.7 - vec2(t * 0.2, -t * 0.15));
	if (depth < 0.08 && abs(ca - 1.0) < 0.06) c = mix(c, vec3(0.75, 1.0, 0.95), 0.55);
	// slow glints on open water
	float g = sin(q.x * 2.3 + q.y * 1.1 + t * 0.9) + sin(q.y * 3.1 - t * 0.7) + vnoise(q * 1.5 + t * 0.1) * 1.4;
	float row = mod(p.y, 4.0);
	if (depth > 0.06 && g > 2.6 && row < 1.0 && fract(p.x * 0.17 + floor(p.y / 4.0) * 0.31) < 0.55) c = mix(c, vec3(0.85, 0.97, 1.0), 0.55);
	else if (depth > 0.06 && g > 2.2 && row < 1.0) c = mix(c, vec3(0.6, 0.85, 0.95), 0.25);
	// soft foam that breathes with the tide
	float fw = 0.010 + 0.004 * sin(t * 1.3 + q.x * 0.9 + q.y * 0.7);
	if (depth < fw) c = mix(c, vec3(0.97, 1.0, 1.0), 0.85);
	else if (depth < fw + 0.012 && vnoise(q * 5.0 + t * 0.3) > 0.55) c = mix(c, vec3(0.9, 1.0, 1.0), 0.45);
	// rain rings
	if (rain > 0.0) {
		vec2 cell = floor(p / 9.0);
		float ph = fract(t * 0.9 + hash(cell) * 7.0);
		vec2 ctr = (cell + vec2(hash(cell + 3.1), hash(cell + 7.7))) * 9.0;
		float r = length((p - ctr) * vec2(1.0, 2.0));
		if (hash(cell + 1.3) < rain && abs(r - ph * 6.0) < 0.6) c = mix(c, vec3(0.9, 0.97, 1.0), 0.5 * (1.0 - ph));
	}
	return c;
}
vec3 flats(vec2 q, vec2 p, float e) {
	vec3 c = mix(vec3(0.80, 0.69, 0.52), vec3(0.85, 0.74, 0.56), vnoise(q * 2.0));
	float rip = sin((q.x * 0.7 + q.y) * 9.0 + vnoise(q * 2.0) * 3.0);
	if (rip > 0.75) c *= 0.94;
	if (vnoise(q * 2.6 + 5.0) > 0.7) c = mix(c, vec3(0.55, 0.8, 0.82), 0.7);
	// darker damp band just above the waterline
	float dry = e - water;
	c = mix(c * 0.86, c, smoothstep(0.0, 0.025, dry));
	return c;
}

void fragment() {
	vec2 p = floor(wpos) + 0.5;
	vec3 col = vec3(0.0);
	for (int zi = 6; zi >= 0; zi--) {
		float z = float(zi);
		vec2 q = ground(p, z);
		float e = elev(q);
		float h = hgt(e);
		if (h >= z) {
			if (h == z) {
				if (h >= 6.0) col = grass(q, p, e);
				else if (h >= 3.0) col = sand(q, p, e);
				else if (e < water) col = sea(q, p, e);
				else col = flats(q, p, e);
			} else {
				// cliff face
				if (h >= 6.0) {
					col = (z >= 5.0) ? vec3(0.32, 0.6, 0.24) : mix(vec3(0.55, 0.38, 0.25), vec3(0.66, 0.47, 0.3), z / 5.0);
					if (hash(vec2(p.x, z)) > 0.85) col *= 0.9;
				} else {
					col = mix(vec3(0.78, 0.6, 0.38), vec3(0.9, 0.74, 0.5), z / 3.0);
				}
			}
			break;
		}
	}
	COLOR = vec4(col, 1.0);
}
"""


func setup(p, heightmap: Image) -> void:
	n = heightmap.get_width()
	hmap = ImageTexture.create_from_image(heightmap)
	var mat := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	mat.shader = sh
	material = mat
	set_projection(p)


func set_projection(p) -> void:
	proj = p
	var m: ShaderMaterial = material
	m.set_shader_parameter("hmap", hmap)
	m.set_shader_parameter("U", p.U)
	m.set_shader_parameter("V", p.V)
	m.set_shader_parameter("zs", p.zs)
	m.set_shader_parameter("N", float(n))
	queue_redraw()


func _process(_dt: float) -> void:
	var m: ShaderMaterial = material
	m.set_shader_parameter("water", water)
	m.set_shader_parameter("rain", rain)


func _draw() -> void:
	# Cover the whole map plus a generous sea margin.
	var pts := [proj.scr(0, 0), proj.scr(n, 0), proj.scr(0, n), proj.scr(n, n)]
	var mn := Vector2(1e9, 1e9)
	var mx := Vector2(-1e9, -1e9)
	for q in pts:
		mn = mn.min(q)
		mx = mx.max(q)
	var r := Rect2(mn, mx - mn).grow(900)
	draw_rect(r, Color.WHITE)
