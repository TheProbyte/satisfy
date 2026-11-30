extends RefCounted
## Pixel-art 3D shading: banded toon light with dithered edges, hard pixel
## shadows, brass glints, rain wetness/splashes, and inverted-hull outlines.
## Materials are cached by their parameters so identical parts share one.

const PPU := 30.0  # screen pixels per world unit (one tile)

const COMMON := """
uniform float rain = 0.0;
uniform float shiny = 0.0;
varying vec3 wpos;
varying vec3 wnorm;
varying vec3 lpos;

float hash12(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float vnoise(vec2 p) {
	vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(hash12(i), hash12(i + vec2(1.0, 0.0)), f.x),
		mix(hash12(i + vec2(0.0, 1.0)), hash12(i + vec2(1.0, 1.0)), f.x), f.y);
}
float bayer4(vec2 fc) {
	ivec2 p = ivec2(mod(fc, 4.0));
	int i = p.x + p.y * 4;
	float m[16] = float[](0.0, 8.0, 2.0, 10.0, 12.0, 4.0, 14.0, 6.0, 3.0, 11.0, 1.0, 9.0, 15.0, 7.0, 13.0, 5.0);
	return m[i] / 16.0;
}
// Tiny rain splash crowns on upward-facing surfaces.
float splash(vec3 w, float t) {
	vec2 cell = floor(w.xz * 3.0);
	float h = hash12(cell);
	float ph = fract(t * 1.7 + h * 9.0);
	vec2 c = (cell + vec2(hash12(cell + 3.7), hash12(cell + 9.1))) / 3.0;
	vec2 d = (w.xz - c) * 30.0;
	float r = length(d);
	float ring = step(abs(r - 0.6 - ph * 2.2), 0.55) * step(ph, 0.35);
	float dot0 = step(r, 0.6) * step(ph, 0.08);
	return max(ring, dot0) * step(h, 0.85);
}
"""

const LIGHT_FN := """
void light() {
	float ndl = dot(NORMAL, LIGHT);
	float a = ATTENUATION;
	float l = clamp(ndl, 0.0, 1.0) * a;
	float d = (bayer4(FRAGCOORD.xy) - 0.5) * 0.16;
	float band = (l + d) > 0.5 ? 1.0 : ((l + d) > 0.1 ? 0.55 : 0.0);
	DIFFUSE_LIGHT += LIGHT_COLOR * band / PI;
	if (shiny > 0.0 || rain > 0.0) {
		float s = dot(reflect(-LIGHT, NORMAL), VIEW);
		float g = step(0.94 - rain * 0.04, s) * step(0.5, a);
		SPECULAR_LIGHT += LIGHT_COLOR * g * (shiny + rain * 0.25) / PI;
	}
}
"""

const TOON := """
shader_type spatial;
render_mode cull_back;
uniform vec3 base : source_color = vec3(0.8);
uniform vec3 alt : source_color = vec3(0.5);
uniform int pattern = 0;
uniform vec4 pa = vec4(0.0);
uniform vec3 emit : source_color = vec3(0.0);
uniform float glow = 0.0;
uniform bool baked = false;
""" + COMMON + """
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
	wnorm = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz);
	lpos = baked ? vec3(UV.x, UV.y, UV2.x) : VERTEX;
}
void fragment() {
	vec3 c = base;
	vec3 q = floor(wpos * 30.0) / 30.0;
	vec3 lq = floor(lpos * 30.0) / 30.0;
	bool side = abs(wnorm.y) < 0.6;
	if (pattern == 1) {            // planks (along x), seams every pa.x units
		if (fract(q.z / pa.x) < 0.14 || (side && fract(q.y / pa.x) < 0.14)) c = alt;
	} else if (pattern == 2) {     // horizontal stripes on local y
		if (fract((lq.y + pa.y) / pa.x) < 0.5) c = alt;
	} else if (pattern == 3) {     // riveted bands at local y in [pa.x, pa.y] and [pa.z, pa.w]
		bool b1 = lq.y >= pa.x && lq.y < pa.y;
		bool b2 = lq.y >= pa.z && lq.y < pa.w;
		if (side && (b1 || b2)) {
			c = alt;
			float hor = (q.x + q.z) * 30.0;
			float mid = b1 ? (pa.x + pa.y) * 0.5 : (pa.z + pa.w) * 0.5;
			if (mod(floor(hor), 5.0) == 2.0 && abs(lq.y - mid) < 0.034) c = alt * 1.35;
		}
	} else if (pattern == 4) {     // brick
		float row = floor(lq.y * 30.0 / 3.0);
		float hor = (q.x + q.z) * 30.0 + (mod(row, 2.0) * 3.0);
		if (side && (mod(lq.y * 30.0, 3.0) < 1.0 || mod(floor(hor), 7.0) == 0.0)) c = alt;
	} else if (pattern == 5) {     // hazard stripes
		if (side && mod(floor((q.x + q.z) * 30.0 / 3.0 + lq.y * 10.0), 2.0) == 0.0) c = alt;
	} else if (pattern == 6) {     // panel seams
		if (side && (mod(floor((q.x + q.z) * 30.0), 9.0) == 0.0)) c = alt;
	}
	if (rain > 0.0) {
		c *= 1.0 - 0.16 * rain;
		if (wnorm.y > 0.7 && splash(wpos, TIME) > 0.5) c = mix(c, vec3(0.9, 0.95, 1.0), 0.8 * rain);
	}
	ALBEDO = c;
	EMISSION = emit * glow;
}
""" + LIGHT_FN

const HULL := """
shader_type spatial;
render_mode unshaded, cull_front;
uniform vec3 col : source_color = vec3(0.1);
uniform float w = 0.034;
uniform bool baked = false;
void vertex() { if (!baked) { VERTEX += sign(VERTEX) * w; } }
void fragment() { ALBEDO = col; }
"""

static var _toon: Shader
static var _hull: Shader
static var _cache := {}
static var all_mats: Array = []


static func toon_shader() -> Shader:
	if _toon == null:
		_toon = Shader.new()
		_toon.code = TOON
	return _toon


static func mat(base: Color, opts: Dictionary = {}) -> ShaderMaterial:
	var key := str(base.to_html()) + str(opts)
	if _cache.has(key):
		return _cache[key]
	var m := ShaderMaterial.new()
	m.shader = toon_shader()
	m.set_shader_parameter("base", base)
	m.set_shader_parameter("alt", opts.get("alt", base.darkened(0.2)))
	m.set_shader_parameter("pattern", opts.get("pattern", 0))
	m.set_shader_parameter("pa", opts.get("pa", Vector4.ZERO))
	m.set_shader_parameter("shiny", opts.get("shiny", 0.0))
	m.set_shader_parameter("emit", opts.get("emit", Color.BLACK))
	m.set_shader_parameter("glow", opts.get("glow", 0.0))
	_cache[key] = m
	all_mats.append(m)
	return m


static func hull(col: Color) -> ShaderMaterial:
	var key := "hull" + col.to_html()
	if _cache.has(key):
		return _cache[key]
	if _hull == null:
		_hull = Shader.new()
		_hull.code = HULL
	var m := ShaderMaterial.new()
	m.shader = _hull
	m.set_shader_parameter("col", col)
	_cache[key] = m
	return m


## Darker, cool-shifted outline colour for a surface colour.
static func outline_of(c: Color) -> Color:
	return c.darkened(0.62).lerp(Color("#1c1230"), 0.4)


static func set_rain(r: float) -> void:
	for m in all_mats:
		m.set_shader_parameter("rain", r)


static func set_glow(g: float) -> void:
	for m in all_mats:
		m.set_shader_parameter("glow", g)


static var _baked := {}


## A copy of a toon/hull material for merged static geometry.
static func baked_of(m: ShaderMaterial) -> ShaderMaterial:
	if _baked.has(m):
		return _baked[m]
	var b: ShaderMaterial = m.duplicate()
	b.set_shader_parameter("baked", true)
	_baked[m] = b
	if all_mats.has(m):
		all_mats.append(b)
	return b
