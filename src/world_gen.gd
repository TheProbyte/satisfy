extends RefCounted
## Island generator for Tidewater.

const Data = preload("res://src/data.gd")

const W := 72
const H := 72


static func generate(seed: int) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var noise := FastNoiseLite.new()
	noise.seed = seed
	noise.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	noise.frequency = 0.045
	noise.fractal_octaves = 4
	var detail := FastNoiseLite.new()
	detail.seed = seed + 99
	detail.frequency = 0.12

	var terr := PackedByteArray()
	terr.resize(W * H)
	var elev := PackedFloat32Array()
	elev.resize(W * H)
	var flood_at := PackedFloat32Array()
	flood_at.resize(W * H)

	var cx := W * 0.5
	var cy := H * 0.5
	for y in range(H):
		for x in range(W):
			var dx := (x - cx) / (W * 0.5)
			var dy := (y - cy) / (H * 0.5)
			var d := sqrt(dx * dx + dy * dy)
			var e := noise.get_noise_2d(x, y) * 0.65 + detail.get_noise_2d(x, y) * 0.12
			e += 0.32 - d * d * 1.15
			e += 0.38 * exp(-pow(d * 3.2, 2.0))  # guarantee a home island
			elev[y * W + x] = e
			var t := Data.DEEP
			if e < -0.18:
				t = Data.DEEP
			elif e < -0.04:
				t = Data.SHALLOW
			elif e < 0.06:
				t = Data.FLATS
			elif e < 0.13:
				t = Data.SAND
			elif e < 0.40:
				t = Data.GRASS
			else:
				t = Data.HIGH
			terr[y * W + x] = t
			# flats closer to the sea flood first
			flood_at[y * W + x] = clampf(remap(e, -0.04, 0.06, 0.3, 0.88), 0.3, 0.88)

	# --- hub site: nearest fully-dry 3x3 to the centre
	var hub := Vector2i(int(cx) - 1, int(cy) - 1)
	var best := 1e9
	for y in range(4, H - 6):
		for x in range(4, W - 6):
			var ok := true
			for j in range(3):
				for i in range(3):
					var t: int = terr[(y + j) * W + (x + i)]
					if t != Data.GRASS and t != Data.SAND:
						ok = false
			if ok:
				var dd := Vector2(x + 1.5 - cx, y + 1.5 - cy).length()
				if dd < best:
					best = dd
					hub = Vector2i(x, y)

	var nodes := {}   # Vector2i -> node kind
	var decor := {}   # Vector2i -> {kind, v}
	var hubc := Vector2(hub) + Vector2(1.5, 1.5)

	var near_hub := func(c: Vector2i, r: float) -> bool:
		return (Vector2(c) + Vector2(0.5, 0.5)).distance_to(hubc) < r

	var cells_of := func(types: Array, rmin: float, rmax: float) -> Array:
		var out := []
		for y in range(1, H - 1):
			for x in range(1, W - 1):
				var c := Vector2i(x, y)
				if not types.has(int(terr[y * W + x])):
					continue
				var dd := (Vector2(c) + Vector2(0.5, 0.5)).distance_to(hubc)
				if dd >= rmin and dd <= rmax:
					out.append(c)
		return out

	var place_cluster := func(kind: String, candidates: Array, clusters: int, per: int) -> void:
		if candidates.is_empty():
			return
		for k in range(clusters):
			var centre: Vector2i = candidates[rng.randi() % candidates.size()]
			var placed := 0
			var tries := 0
			while placed < per and tries < 40:
				tries += 1
				var c := centre + Vector2i(rng.randi_range(-2, 2), rng.randi_range(-2, 2))
				if nodes.has(c) or not candidates.has(c):
					continue
				if c.x >= hub.x - 1 and c.x <= hub.x + 3 and c.y >= hub.y - 1 and c.y <= hub.y + 3:
					continue
				nodes[c] = kind
				placed += 1

	# Iron: one guaranteed cluster close to the hub on dry beach/meadow, more out on the flats.
	place_cluster.call("ironsand", cells_of.call([Data.SAND, Data.GRASS], 4.0, 8.0), 1, 3)
	place_cluster.call("ironsand", cells_of.call([Data.FLATS], 5.0, 20.0), 3, 3)
	place_cluster.call("ironsand", cells_of.call([Data.SAND, Data.GRASS], 9.0, 24.0), 2, 2)
	var copper_cells: Array = cells_of.call([Data.HIGH], 5.0, 22.0)
	if copper_cells.size() < 8:
		copper_cells = cells_of.call([Data.GRASS, Data.HIGH], 7.0, 20.0)
	place_cluster.call("copper", copper_cells, 3, 3)
	place_cluster.call("kelp", cells_of.call([Data.SHALLOW], 6.0, 24.0), 3, 3)
	place_cluster.call("kelp", cells_of.call([Data.FLATS], 5.0, 20.0), 2, 3)

	# Decorations
	for y in range(H):
		for x in range(W):
			var c := Vector2i(x, y)
			if nodes.has(c) or near_hub.call(c, 3.6):
				continue
			var t: int = terr[y * W + x]
			var r := rng.randf()
			var kind := ""
			match t:
				Data.SAND:
					if r < 0.07:
						kind = "palm"
					elif r < 0.09:
						kind = "rock"
				Data.GRASS:
					if r < 0.05:
						kind = "palm"
					elif r < 0.12:
						kind = "bush"
					elif r < 0.14:
						kind = "rock"
				Data.HIGH:
					if r < 0.09:
						kind = "pine"
					elif r < 0.13:
						kind = "rock"
					elif r < 0.16:
						kind = "bush"
			if kind != "":
				decor[c] = {"kind": kind, "v": rng.randi() % 3}

	return {
		"seed": seed, "w": W, "h": H,
		"terr": terr, "elev": elev, "flood_at": flood_at,
		"hub": hub, "nodes": nodes, "decor": decor,
	}
