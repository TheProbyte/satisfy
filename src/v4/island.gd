extends RefCounted
## The 64x64 island: its shape, biomes, where nature grows and where the
## resource nodes are. Everything is deterministic (same island every time),
## so a save only has to store what the player changed.
##
##   north-west  forest (wood)          north-east  highlands (copper, stone)
##   centre      meadow + start pad     south-east  lagoon with tidal flats
##   south-west  rocky headland         offshore    two small islets

const N := 64
const MAP_VERSION := 1
const PAD := Rect2i(24, 34, 13, 10)   # flat start meadow (the lighthouse stands on it)
const PAD_E := 0.68
# The tide swings the sea between these. Nothing is ever built or grows below
# HIGH_WATER, so the tide can never flood what the player made.
const LOW_WATER := 0.43
const HIGH_WATER := 0.49

const FOREST := Vector2(17, 21)
const HIGHLANDS := Vector2(46, 15)
const LAGOON := Vector2(48, 41)
const HEADLAND := Vector2(11, 44)

# Resource nodes: [type, position, rich]. Positions are nudged onto suitable ground.
const NODES := [
	["ironsand", Vector2(20.5, 38.5), false],
	["ironsand", Vector2(29.5, 47.0), false],
	["ironsand", Vector2(43.0, 35.5), true],
	["ironsand", Vector2(55.0, 35.5), false],
	["copper", Vector2(40.0, 30.5), false],
	["copper", Vector2(45.5, 13.0), true],
	["copper", Vector2(52.5, 19.0), false],
	["copper", Vector2(37.5, 9.5), false],
	["clay", Vector2(42.0, 47.0), false],
	["clay", Vector2(50.0, 33.0), true],
	["stone", Vector2(11.0, 41.5), true],
	["stone", Vector2(16.0, 47.0), false],
	["stone", Vector2(8.5, 36.0), false],
	["stone", Vector2(49.0, 10.0), false],
]
const NODE_NAMES := {"ironsand": "Ironsand", "copper": "Copper ore", "clay": "Clay bank", "stone": "Stone quarry"}


static func _smooth(a: float, b: float, x: float) -> float:
	if a == b:
		return 0.0 if x < a else 1.0
	var t := clampf((x - a) / (b - a), 0.0, 1.0)
	return t * t * (3.0 - 2.0 * t)


static func _noise(seed: int, freq: float, octaves: int = 3) -> FastNoiseLite:
	var nz := FastNoiseLite.new()
	nz.seed = seed
	nz.frequency = freq
	nz.fractal_octaves = octaves
	nz.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	return nz


## Elevation 0..1 per tile (0.46 = sea level at mid tide).
static func elevation() -> PackedFloat32Array:
	var elev := PackedFloat32Array()
	elev.resize(N * N)
	var warp := _noise(31, 0.045)
	var warp2 := _noise(47, 0.045)
	var roll := _noise(5, 0.07)
	var ridge := _noise(12, 0.11)
	var fine := _noise(77, 0.2, 2)
	for y in range(N):
		for x in range(N):
			var p := Vector2(x + 0.5, y + 0.5)
			# island body: a soft ellipse with a wobbly, warped coast
			var q := (p - Vector2(32, 28)) / Vector2(27.0, 23.0)
			q += Vector2(warp.get_noise_2dv(p), warp2.get_noise_2dv(p)) * 0.2
			var d := q.length()
			var e := 0.40 + 0.32 * _smooth(1.06, 0.78, d)
			e -= 0.12 * _smooth(1.06, 1.45, d)
			var inland := _smooth(0.95, 0.7, d)
			e += roll.get_noise_2dv(p) * 0.07 * inland
			# highlands: a raised, ridged north-east
			var dh := p.distance_to(HIGHLANDS) / 12.0
			e += (0.2 + absf(ridge.get_noise_2dv(p)) * 0.12) * _smooth(1.0, 0.25, dh)
			# rocky headland reaching south-west
			var dr := p.distance_to(HEADLAND) / 8.5
			e = maxf(e, 0.42 + (0.26 + fine.get_noise_2dv(p) * 0.06) * _smooth(1.0, 0.45, dr))
			# lagoon: a shallow basin in the south-east, ringed by tidal flats,
			# opening to the sea through a channel
			var ql := (p - LAGOON) / Vector2(8.5, 6.5)
			var dl := ql.length()
			var basin := 0.425 + fine.get_noise_2dv(p) * 0.012
			e = lerpf(e, basin, _smooth(1.25, 0.7, dl))
			var ch := _seg_dist(p, Vector2(52, 44), Vector2(61, 53))
			e = lerpf(e, 0.41, _smooth(2.6, 1.2, ch))
			# two small islets offshore
			for isl in [[Vector2(59, 24), 3.2], [Vector2(6.5, 11.5), 2.6]]:
				var di: float = p.distance_to(isl[0]) / float(isl[1])
				e = maxf(e, 0.38 + 0.3 * _smooth(1.0, 0.35, di))
			# the start meadow is flat (and blends smoothly into its surroundings)
			var dp := _rect_dist(p, Rect2(PAD.position, PAD.size))
			e = lerpf(e, PAD_E, _smooth(3.0, 0.0, dp))
			elev[y * N + x] = clampf(e, 0.0, 1.0)
	return elev


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
	return p.distance_to(a + ab * t)


static func _rect_dist(p: Vector2, r: Rect2) -> float:
	var dx := maxf(maxf(r.position.x - p.x, 0.0), p.x - r.end.x)
	var dy := maxf(maxf(r.position.y - p.y, 0.0), p.y - r.end.y)
	return Vector2(dx, dy).length()


## Which part of the island p is in.
static func biome(p: Vector2, e: float) -> String:
	if e < 0.585:
		return "beach"
	var wob := sin(p.x * 0.37) * 1.6 + cos(p.y * 0.29) * 1.6
	if p.distance_to(FOREST) < 13.0 + wob:
		return "forest"
	if p.distance_to(HEADLAND) < 9.0:
		return "headland"
	if e > 0.84 or p.distance_to(HIGHLANDS) < 9.0:
		return "highlands"
	return "meadow"


## Resource nodes nudged onto dry ground of the right kind: [{type, pos, rich}].
static func nodes(sample: Callable) -> Array:
	var out := []
	for nd in NODES:
		var want_beach: bool = nd[0] == "ironsand"
		var best: Vector2 = nd[1]
		var best_score := INF
		for dy in range(-6, 7):
			for dx in range(-6, 7):
				var p: Vector2 = nd[1] + Vector2(dx, dy) * 0.5
				var e: float = sample.call(p.x, p.y)
				var ok := e > HIGH_WATER + 0.03
				# a whole 1.5-tile disc of dry ground around it
				for a in range(6):
					var r := Vector2.from_angle(a * TAU / 6.0) * 0.75
					ok = ok and sample.call(p.x + r.x, p.y + r.y) > HIGH_WATER + 0.02
				# and dry ground on at least one side for the drill's conveyor
				var side_ok := false
				for a2 in range(4):
					var q := p + Vector2.from_angle(a2 * PI / 2.0) * 1.9
					side_ok = side_ok or sample.call(q.x, q.y) > HIGH_WATER + 0.02
				if not ok or not side_ok:
					continue
				var score := p.distance_to(nd[1])
				if want_beach and e > 0.62:
					score += 3.0
				if not want_beach and e < 0.58:
					score += 3.0
				if _rect_dist(p, Rect2(PAD.position, PAD.size)) < 2.0:
					score += 50.0
				if score < best_score:
					best_score = score
					best = p
		out.append({"type": nd[0], "pos": (best / 0.5).round() * 0.5, "rich": nd[2]})
	return out


## Where trees, bushes, palms and rocks grow: [[key, pos, variant]].
static func nature(sample: Callable, avoid: Array) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var out := []
	var taken := []   # [pos, radius]
	var pad := Rect2(PAD.position, PAD.size).grow(2.0)
	for y in range(1, N - 1):
		for x in range(1, N - 1):
			for k in range(2):
				var p := Vector2(x + rng.randf(), y + rng.randf())
				var e: float = sample.call(p.x, p.y)
				var r := rng.randf()
				if e < HIGH_WATER + 0.025 or pad.has_point(p):
					continue
				var b := biome(p, e)
				var key := ""
				match b:
					"beach":
						if e > 0.5 and r < 0.05:
							key = "palm"
						elif r < 0.058:
							key = "rock"
					"forest":
						if r < 0.17:
							key = "tree"
						elif r < 0.19:
							key = "palm"
						elif r < 0.245:
							key = "bush"
						elif r < 0.252:
							key = "rock"
					"meadow":
						if r < 0.016:
							key = "tree"
						elif r < 0.04:
							key = "bush"
						elif r < 0.048:
							key = "rock"
						elif r < 0.054:
							key = "palm"
					"highlands":
						if r < 0.05:
							key = "rock"
						elif r < 0.07:
							key = "bush"
						elif r < 0.082:
							key = "tree"
					"headland":
						if r < 0.06:
							key = "rock"
						elif r < 0.085:
							key = "bush"
						elif r < 0.095:
							key = "palm"
				if key == "":
					continue
				var rad := 0.55 if key == "tree" else 0.42
				var ok := true
				for t in taken:
					if p.distance_to(t[0]) < rad + float(t[1]):
						ok = false
						break
				if ok:
					for a in avoid:
						if p.distance_to(a[0]) < float(a[1]):
							ok = false
							break
				if not ok:
					continue
				taken.append([p, rad])
				out.append([key, (p / 0.05).round() * 0.05, rng.randi() % 3])
	return out


## A spot for the pier: walking south from the pad until the sea is deep enough.
static func pier_spot(sample: Callable) -> Vector2:
	var x := PAD.position.x + PAD.size.x * 0.5 - 0.5
	var y := float(PAD.end.y)
	while y < N - 2 and sample.call(x + 0.5, y) > 0.47:
		y += 0.25
	return Vector2(x, y - 1.2)
