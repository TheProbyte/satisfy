extends RefCounted
## Cozy, painterly shading. Props are baked into one mesh each where every
## vertex carries its own colour (COLOR.rgb, sRGB), ambient occlusion (COLOR.a),
## part-local position (UV, UV2.x) and a surface style id (UV2.y):
##   0 plain   1 planks   2 shingles   3 stone   4 brass bands   5 stripes
##   6 foliage 7 metal    8 glass (glows at night)   9 plaster/timber

const COMMON := """
uniform float rain = 0.0;
uniform float glow = 0.0;
float hash12(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}
float fbm(vec2 p) { return vnoise(p) * 0.55 + vnoise(p * 2.13) * 0.3 + vnoise(p * 4.7) * 0.15; }
vec3 lin(vec3 c) { return pow(c, vec3(2.2)); }
// 16-bit heightmap (R = high byte, G = low byte) with exact manual bilinear,
// so gentle slopes never band into stair steps.
float h16(sampler2D tex, ivec2 p, int n) {
	vec4 t = texelFetch(tex, clamp(p, ivec2(0), ivec2(n - 1)), 0);
	return (floor(t.r * 255.0 + 0.5) * 256.0 + floor(t.g * 255.0 + 0.5)) / 65535.0;
}
float hsample(sampler2D tex, vec2 q, float nf) {
	int n = int(nf);
	vec2 g = q - 0.5;
	vec2 i = floor(g);
	vec2 f = g - i;
	ivec2 ii = ivec2(i);
	float a = h16(tex, ii, n);
	float b = h16(tex, ii + ivec2(1, 0), n);
	float c = h16(tex, ii + ivec2(0, 1), n);
	float d = h16(tex, ii + ivec2(1, 1), n);
	return mix(mix(a, b, f.x), mix(c, d, f.x), f.y);
}
"""

const PROP := """
shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap, specular_schlick_ggx;
""" + COMMON + """
varying vec3 wpos;
varying vec3 wn;
varying vec3 lp;
varying float style;
varying vec4 vc;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wn = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lp = vec3(UV.x, UV.y, UV2.x);
	style = UV2.y;
	vc = COLOR;
}
void fragment() {
	vec3 c = vc.rgb;
	float rough = 0.85;
	float metal = 0.0;
	float s = floor(style + 0.5);
	bool side = abs(wn.y) < 0.6;
	float hor = (lp.x + lp.z);
	if (s == 1.0) {            // planks
		float seam = side ? fract(lp.y * 7.0) : fract((wn.y > 0.0 ? lp.z : lp.x) * 7.0);
		c *= 0.9 + 0.1 * smoothstep(0.0, 0.12, seam) + (vnoise(vec2(hor, lp.y) * vec2(3.0, 40.0)) - 0.5) * 0.12;
	} else if (s == 2.0) {     // roof shingles
		float row = floor(lp.y * 9.0);
		float sh = fract(lp.y * 9.0);
		float col = fract(hor * 6.0 + row * 0.5);
		c *= 0.82 + 0.18 * smoothstep(0.0, 0.35, sh) - 0.08 * step(col, 0.06) + (hash12(vec2(floor(hor * 6.0 + row * 0.5), row)) - 0.5) * 0.14;
	} else if (s == 3.0) {     // stone blocks, soft and irregular
		float row = floor(lp.y * 5.0);
		float bx = fract(hor * 3.2 + row * 0.37);
		float by = fract(lp.y * 5.0);
		float edge = min(min(bx, 1.0 - bx) * 2.2, min(by, 1.0 - by) * 3.0);
		c *= 0.8 + 0.2 * smoothstep(0.0, 0.25, edge) + (hash12(vec2(floor(hor * 3.2 + row * 0.37), row)) - 0.5) * 0.16;
		if (!side) c *= 0.92 + vnoise(wpos.xz * 6.0) * 0.12;
	} else if (s == 4.0) {     // brass with darker bands
		metal = 0.75; rough = 0.35;
		float b = fract(lp.y * 4.0);
		if (side && b < 0.12) c *= 0.7;
	} else if (s == 5.0) {     // painted stripes
		if (fract(lp.y * 2.6) < 0.5) c = mix(c, vec3(0.95, 0.93, 0.86), 0.85);
	} else if (s == 6.0) {     // foliage
		c *= 0.82 + fbm(wpos.xz * 7.0 + wpos.y * 3.0) * 0.36;
		rough = 0.95;
	} else if (s == 7.0) {     // metal (copper/iron)
		metal = 0.55; rough = 0.42;
		c *= 0.92 + vnoise(vec2(hor, lp.y) * 9.0) * 0.14;
	} else if (s == 10.0) {    // conveyor rubber, scrolling along local +x
		float st = fract(lp.x * 9.0 - TIME * 1.1 * 9.0);
		c *= 0.8 + 0.35 * step(st, 0.22);
		rough = 0.6;
	} else if (s == 9.0) {     // plaster with timber frame
		float fx = fract(hor * 2.0);
		float fy = fract(lp.y * 2.2);
		if (side && (fx < 0.09 || fy < 0.08 || abs(fx - fy) < 0.05)) c = vec3(0.45, 0.3, 0.2);
	}
	c *= 0.96 + (fbm(wpos.xz * 2.5 + wpos.y) - 0.5) * 0.12;   // painterly mottling
	float ao = vc.a;
	vec3 albedo = lin(c) * mix(0.62, 1.0, ao);
	if (rain > 0.0) {
		albedo *= 1.0 - 0.18 * rain;
		rough = mix(rough, 0.2, rain * 0.7);
	}
	ALBEDO = albedo;
	ROUGHNESS = rough;
	METALLIC = metal;
	AO = ao;
	float rim = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	EMISSION = albedo * rim * 0.12;
	if (s == 8.0) {
		ROUGHNESS = 0.1;
		EMISSION += lin(vec3(1.0, 0.72, 0.38)) * glow * 2.2;
	}
}
"""

const GROUND := """
shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap;
uniform sampler2D hmap : filter_nearest, repeat_disable;
uniform float N = 24.0;
uniform float water = 0.46;
uniform bool grid_on = false;
uniform float grid_step = 0.25;
uniform vec2 grid_centre = vec2(0.0);
""" + COMMON + """
varying vec3 wpos;
void vertex() { wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
float elev(vec2 q) {
	return hsample(hmap, q, N) + (vnoise(q * 1.7) - 0.5) * 0.035;
}
void fragment() {
	vec2 q = wpos.xz;
	float e = elev(q);
	float n = fbm(q * 0.9);
	vec3 grass_a = vec3(0.47, 0.70, 0.32);
	vec3 grass_b = vec3(0.60, 0.78, 0.36);
	vec3 grass = mix(grass_a, grass_b, smoothstep(0.3, 0.75, n));
	grass = mix(grass, vec3(0.72, 0.80, 0.40), smoothstep(0.7, 0.95, fbm(q * 0.35 + 9.0)) * 0.5);
	vec3 sand = mix(vec3(0.93, 0.84, 0.64), vec3(0.97, 0.89, 0.70), fbm(q * 1.3));
	vec3 wet = vec3(0.78, 0.68, 0.52);
	float gs = smoothstep(0.545, 0.575, e + (n - 0.5) * 0.03);
	vec3 c = mix(sand, grass, gs);
	float damp = 1.0 - smoothstep(0.0, 0.03, e - water);
	c = mix(c, wet, damp * (1.0 - gs));
	float rough = 0.95;
	if (rain > 0.0) {
		c *= 1.0 - 0.2 * rain;
		rough = mix(0.95, 0.35, rain);
		float pd = smoothstep(0.72, 0.78, fbm(q * 0.8 + 31.0)) * rain;
		vec2 cell = floor(q * 4.0);
		float ph = fract(TIME * 1.2 + hash12(cell) * 5.0);
		float r = length(q - (cell + 0.5) / 4.0) * 30.0;
		float ring = (1.0 - smoothstep(0.0, 0.8, abs(r - ph * 3.5))) * (1.0 - ph);
		c = mix(c, vec3(0.55, 0.64, 0.72), pd * 0.7);
		c = mix(c, vec3(0.9, 0.95, 1.0), pd * ring * 0.5);
		rough = mix(rough, 0.08, pd);
	}
	if (grid_on) {
		// placement grid painted straight onto the terrain, so it follows every slope
		vec2 g = abs(fract(q / grid_step + 0.5) - 0.5) * grid_step;
		float w = max(fwidth(q.x), 0.008);
		float line = 1.0 - smoothstep(0.0, w, min(g.x, g.y));
		vec2 gt = abs(fract(q + 0.5) - 0.5);
		float major = 1.0 - smoothstep(0.0, w * 1.6, min(gt.x, gt.y));
		float fade = 1.0 - smoothstep(1.2, 3.8, length(q - grid_centre));
		c = mix(c, vec3(1.0), max(line * 0.32, major * 0.55) * fade);
	}
	ALBEDO = lin(c);
	ROUGHNESS = rough;
}
"""

const WATER := """
shader_type spatial;
render_mode cull_back, diffuse_lambert_wrap, specular_schlick_ggx;
uniform sampler2D hmap : filter_nearest, repeat_disable;
uniform float N = 24.0;
uniform float water = 0.46;
""" + COMMON + """
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
float elev(vec2 q) {
	vec2 cq = clamp(q, vec2(0.0), vec2(N));
	float outside = length(q - cq);
	return hsample(hmap, cq, N) + (vnoise(q * 1.7) - 0.5) * 0.035 - outside * 0.02;
}
void fragment() {
	vec2 q = wpos.xz;
	float t = TIME;
	float depth = water - elev(q);
	vec3 shallow = vec3(0.45, 0.86, 0.82);
	vec3 mid = vec3(0.24, 0.68, 0.78);
	vec3 deep = vec3(0.16, 0.48, 0.70);
	vec3 c = mix(shallow, mid, smoothstep(0.0, 0.08, depth));
	c = mix(c, deep, smoothstep(0.08, 0.25, depth));
	// gentle caustic shimmer in the shallows
	float ca = fbm(q * 1.6 + vec2(t * 0.12, t * 0.08)) + fbm(q * 1.9 - vec2(t * 0.1, -t * 0.07));
	c += vec3(0.08, 0.12, 0.1) * smoothstep(0.92, 1.08, ca) * (1.0 - smoothstep(0.02, 0.12, depth));
	// thin, soft foam line that breathes with the waves, plus lace a little further out
	float fw = 0.007 + 0.004 * sin(t * 1.1 + q.x * 0.7 + q.y * 0.5);
	float foam = (1.0 - smoothstep(0.0, fw, depth)) * 0.8;
	float band = smoothstep(fw * 1.5, fw * 2.5, depth) * (1.0 - smoothstep(fw * 3.0, fw * 4.5, depth));
	float lace = smoothstep(0.55, 0.72, fbm(q * 3.0 + t * 0.15)) * band;
	c = mix(c, vec3(0.98, 1.0, 1.0), clamp(foam + lace * 0.55, 0.0, 1.0));
	// small wave normals for sun glints
	vec2 g = vec2(sin(q.x * 3.1 + t * 1.3) + sin(q.y * 2.3 - t * 0.9), cos(q.y * 2.9 + t * 1.1) + cos(q.x * 2.1 - t * 0.7));
	float far = smoothstep(18.0, 60.0, length(wpos - CAMERA_POSITION_WORLD));
	vec3 nrm = normalize(vec3(g.x * 0.05 * (1.0 - far), 1.0, g.y * 0.05 * (1.0 - far)));
	if (rain > 0.0) {
		vec2 cell = floor(q * 2.5);
		float ph = fract(t * 0.9 + hash12(cell) * 7.0);
		vec2 ctr = (cell + vec2(hash12(cell + 3.1), hash12(cell + 7.7))) / 2.5;
		float r = length(q - ctr) * 30.0;
		c = mix(c, vec3(0.9, 0.97, 1.0), (1.0 - smoothstep(0.0, 0.9, abs(r - ph * 6.0))) * (1.0 - ph) * 0.5 * rain);
		c *= 1.0 - 0.1 * rain;
	}
	if (depth < -0.004) discard;
	NORMAL = (VIEW_MATRIX * vec4(nrm, 0.0)).xyz;
	ALBEDO = lin(c);
	ROUGHNESS = 0.18 + foam * 0.6 + far * 0.25;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
"""

const GRASS := """
shader_type spatial;
render_mode cull_disabled, diffuse_lambert_wrap;
uniform float wind = 1.0;
uniform sampler2D occ : filter_linear, repeat_disable;
uniform float occ_n = 24.0;
uniform bool use_occ = false;
uniform sampler2D hmap : filter_nearest, repeat_disable;
uniform float N = 24.0;
uniform vec2 centre = vec2(12.0);
uniform float field = 22.0;
uniform float min_e = 0.575;
uniform bool flowers = false;
""" + COMMON + """
varying float hgt;
void vertex() {
	hgt = VERTEX.y;
	// every blade lives in a square around the camera: wrap it into the square,
	// stand it on the terrain there, and hide it where it shouldn't grow
	vec3 root = MODEL_MATRIX[3].xyz;
	vec2 lo = centre - vec2(field * 0.5);
	vec2 wr = lo + mod(root.xz - lo, vec2(field));
	float e = hsample(hmap, wr, N) + (vnoise(wr * 1.7) - 0.5) * 0.035;
	float keep = step(min_e + hash12(root.xz) * 0.02, e);
	if (flowers) keep *= step(0.55, vnoise(wr * 0.6 + vec2(5.0)));
	if (use_occ && textureLod(occ, wr / occ_n, 0.0).r > 0.5) keep = 0.0;
	if (wr.x < 0.0 || wr.y < 0.0 || wr.x > N || wr.y > N) keep = 0.0;
	float edge = max(abs(wr.x - centre.x), abs(wr.y - centre.y)) / (field * 0.5);
	keep *= 1.0 - smoothstep(0.72, 1.0, edge);
	vec3 shift = vec3(wr.x - root.x, e - 0.46, wr.y - root.z);
	vec3 v = VERTEX * keep;
	float sway = sin(TIME * 1.6 + wr.x * 0.9 + wr.y * 0.6) * 0.5 + sin(TIME * 2.7 + wr.x * 2.0) * 0.2;
	v.x += sway * hgt * hgt * 0.9 * wind * keep;
	v.z += sway * hgt * hgt * 0.4 * wind * keep;
	VERTEX = v + inverse(mat3(MODEL_MATRIX)) * shift;
	NORMAL = vec3(0.0, 1.0, 0.0);
}
void fragment() {
	vec3 base = COLOR.rgb;
	float k = wind > 0.0 ? clamp(hgt / 0.16, 0.0, 1.0) : 1.0;
	vec3 c = mix(base * 0.86, base * 1.1, k);
	if (rain > 0.0) c *= 1.0 - 0.15 * rain;
	ALBEDO = lin(c);
	ROUGHNESS = 0.9;
	AO = mix(0.8, 1.0, k);
}
"""

const PUFF := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled;
uniform sampler2D tex : filter_linear;
void vertex() {
	MODELVIEW_MATRIX = VIEW_MATRIX * mat4(INV_VIEW_MATRIX[0], INV_VIEW_MATRIX[1], INV_VIEW_MATRIX[2], MODEL_MATRIX[3]);
	MODELVIEW_MATRIX = MODELVIEW_MATRIX * mat4(vec4(length(MODEL_MATRIX[0].xyz), 0.0, 0.0, 0.0), vec4(0.0, length(MODEL_MATRIX[1].xyz), 0.0, 0.0), vec4(0.0, 0.0, length(MODEL_MATRIX[2].xyz), 0.0), vec4(0.0, 0.0, 0.0, 1.0));
}
void fragment() {
	vec4 t = texture(tex, UV);
	ALBEDO = COLOR.rgb * t.rgb;
	ALPHA = t.a * COLOR.a;
}
"""

static var _prop: ShaderMaterial
static var all_mats: Array = []


static func prop_material() -> ShaderMaterial:
	if _prop == null:
		_prop = _make(PROP)
	return _prop


static func _make(code: String) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = code
	m.shader = sh
	all_mats.append(m)
	return m


static func make(code: String) -> ShaderMaterial:
	return _make(code)


static func set_all(param: String, v) -> void:
	for m in all_mats:
		m.set_shader_parameter(param, v)
