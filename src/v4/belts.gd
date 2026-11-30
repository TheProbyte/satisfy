extends Node
## Conveyor belts as free curves between two ends (Satisfactory-style), and a
## mobile drawing tool that follows the placer's rules: trackpad drag, tap to
## jump, snap to machine ports, green/yellow/red, nothing built until ✓.

const Kit = preload("res://src/v4/kit.gd")
const P4 = preload("res://src/v4/props4.gd")

const STEP := 0.14          # sample spacing along a belt (tiles)
const SNAP_PORT := 0.55     # how close an end must be to latch onto a port
const MIN_LEN := 0.5
const MAX_TURN := 2.9       # radians per tile of travel (tighter = red)
const CORNER_R := 0.45      # right-angle corner radius (tiles)
const MIN_R := 0.36         # smallest corner we'll make before falling back to a curve
const BELT := Color("#4a5660")
const RAIL := Color("#9a6c46")

# ---------------------------------------------------------------------------
# Geometry helpers (static)
# ---------------------------------------------------------------------------

## Cubic curve from a (travelling da) to b (arriving travelling db), sampled
## evenly. Heights blend between ya and yb but never dip into the ground.
static func sample(game, a: Vector2, da: Vector2, ya: float, b: Vector2, db: Vector2, yb: float, step: float = STEP) -> Array:
	var L := a.distance_to(b)
	# longer handles when the ends disagree, so the fallback curve swings wide instead of kinking
	var disagree := 1.0 - da.normalized().dot(db.normalized())
	var k := clampf(L * (0.4 + 0.25 * disagree), 0.6, 3.0)
	var p1 := a + da.normalized() * k
	var p2 := b - db.normalized() * k
	var dense := []
	var n := maxi(8, int(L / 0.05))
	for i in range(n + 1):
		var t := float(i) / n
		var u := 1.0 - t
		dense.append(a * u * u * u + p1 * 3.0 * u * u * t + p2 * 3.0 * u * t * t + b * t * t * t)
	# resample by arc length
	var out := []
	var acc := 0.0
	var next := 0.0
	out.append(dense[0])
	for i in range(1, dense.size()):
		var seg: float = (dense[i] - dense[i - 1]).length()
		while acc + seg >= next + step and seg > 0.0:
			next += step
			var f := (next - acc) / seg
			out.append((dense[i - 1] as Vector2).lerp(dense[i], f))
		acc += seg
	# never leave a sliver of a last segment (it reads as a sharp kink)
	if (out[out.size() - 1] as Vector2).distance_to(b) > step * 0.5 or out.size() < 2:
		out.append(b)
	else:
		out[out.size() - 1] = b
	var pts := []
	for i in range(out.size()):
		var t2 := float(i) / maxf(1.0, out.size() - 1.0)
		var q: Vector2 = out[i]
		var yy := lerpf(ya, yb, t2)
		yy = maxf(yy, game.gy(q.x, q.y))
		pts.append(Vector3(q.x, yy, q.y))
	return pts


## The one router used by drawing, starting belts and re-routing.
## square: leave straight along the start direction, turn 90 degrees with rounded
## corners (L / Z / U shapes), arrive straight. Falls back to a smooth curve when
## right angles can't fit (e.g. ports 15 degrees apart), so it always returns a path.
## Returns {pts, db, mode} where db is the travel direction on arrival.
static func route(game, a: Vector2, da: Vector2, ya: float, b: Vector2, db: Vector2, yb: float, square: bool, b_is_port: bool) -> Dictionary:
	if square:
		var wp = _square_waypoints(a, da.normalized(), b, db.normalized(), b_is_port)
		if wp != null:
			var poly = _fillet(wp)
			if poly != null:
				var last: Vector2 = wp[wp.size() - 1] - wp[wp.size() - 2]
				return {"pts": _heights(game, _resample(poly, STEP), ya, yb), "db": last.normalized(), "mode": "square"}
	var arrive := db
	if not b_is_port:
		var d := b - a
		arrive = (d.normalized() * 2.0 - da.normalized()).normalized() if d.length() > 0.01 else da
	if square:
		# ports not at right angles (e.g. a 15 degree turn): shortest smooth path
		# made of fixed-radius turns and straights, so it can never kink
		var dp = dubins(a, da.normalized(), b, arrive.normalized(), 0.5)
		if dp != null:
			return {"pts": _heights(game, _resample(dp, STEP), ya, yb), "db": arrive.normalized(), "mode": "dubins"}
	return {"pts": sample(game, a, da, ya, b, arrive, yb), "db": arrive.normalized(), "mode": "curve"}


## Dubins path: the shortest route from (a, heading da) to (b, heading db)
## using turns of radius r and straight lines. Returns a dense polyline or null.
static func dubins(a: Vector2, da: Vector2, b: Vector2, db: Vector2, r: float) -> Variant:
	var dv := b - a
	var D := dv.length() / r
	if D < 1e-6:
		return null
	var phi := atan2(dv.y, dv.x)
	var al := fposmod(atan2(da.y, da.x) - phi, TAU)
	var be := fposmod(atan2(db.y, db.x) - phi, TAU)
	var sa := sin(al)
	var sb := sin(be)
	var ca := cos(al)
	var cb := cos(be)
	var cab := cos(al - be)
	var best = null
	var best_len := 1e9
	var cands := []
	# LSL
	var p2 := 2.0 + D * D - 2.0 * cab + 2.0 * D * (sa - sb)
	if p2 >= 0.0:
		var t1 := atan2(cb - ca, D + sa - sb)
		cands.append(["LSL", fposmod(-al + t1, TAU), sqrt(p2), fposmod(be - t1, TAU)])
	# RSR
	p2 = 2.0 + D * D - 2.0 * cab + 2.0 * D * (sb - sa)
	if p2 >= 0.0:
		var t2 := atan2(ca - cb, D - sa + sb)
		cands.append(["RSR", fposmod(al - t2, TAU), sqrt(p2), fposmod(-be + t2, TAU)])
	# LSR
	p2 = -2.0 + D * D + 2.0 * cab + 2.0 * D * (sa + sb)
	if p2 >= 0.0:
		var pp := sqrt(p2)
		var t3 := atan2(-ca - cb, D + sa + sb) - atan2(-2.0, pp)
		cands.append(["LSR", fposmod(-al + t3, TAU), pp, fposmod(-be + t3, TAU)])
	# RSL
	p2 = -2.0 + D * D + 2.0 * cab - 2.0 * D * (sa + sb)
	if p2 >= 0.0:
		var pp2 := sqrt(p2)
		var t4 := atan2(ca + cb, D - sa - sb) - atan2(2.0, pp2)
		cands.append(["RSL", fposmod(al - t4, TAU), pp2, fposmod(be - t4, TAU)])
	# RLR
	var tr := (6.0 - D * D + 2.0 * cab + 2.0 * D * (sa - sb)) / 8.0
	if absf(tr) <= 1.0:
		var pr := fposmod(TAU - acos(tr), TAU)
		var tt := fposmod(al - atan2(ca - cb, D - sa + sb) + pr * 0.5, TAU)
		cands.append(["RLR", tt, pr, fposmod(al - be - tt + pr, TAU)])
	# LRL
	var tl := (6.0 - D * D + 2.0 * cab + 2.0 * D * (sb - sa)) / 8.0
	if absf(tl) <= 1.0:
		var pl := fposmod(TAU - acos(tl), TAU)
		var tt2 := fposmod(-al - atan2(ca - cb, D + sa - sb) + pl * 0.5, TAU)
		cands.append(["LRL", tt2, pl, fposmod(be - al - tt2 + pl, TAU)])
	for c in cands:
		var L: float = c[1] + c[2] + c[3]
		if L < best_len:
			best_len = L
			best = c
	if best == null:
		return null
	# walk the three pieces
	var pts := [a]
	var pos := a
	var th := atan2(da.y, da.x)
	var kinds: String = best[0]
	var step := 0.04
	for i in range(3):
		var kind := kinds[i]
		var seg: float = best[i + 1] * r
		var n := maxi(1, int(ceil(seg / step)))
		var ds := seg / n
		for j in range(n):
			if kind == "S":
				pos += Vector2(cos(th), sin(th)) * ds
			else:
				var turn := ds / r * (1.0 if kind == "L" else -1.0)
				var mid := th + turn * 0.5
				pos += Vector2(cos(mid), sin(mid)) * ds * (sin(turn * 0.5) / (turn * 0.5) if absf(turn) > 1e-6 else 1.0)
				th += turn
			pts.append(pos)
	if (pts[pts.size() - 1] as Vector2).distance_to(b) > 0.05:
		return null
	pts[pts.size() - 1] = b
	return pts


static func _square_waypoints(a: Vector2, X: Vector2, b: Vector2, db: Vector2, b_is_port: bool) -> Variant:
	var Y := Vector2(-X.y, X.x)
	var rel := b - a
	var bx := rel.dot(X)
	var by := rel.dot(Y)
	var w := func(lx: float, ly: float) -> Vector2: return a + X * lx + Y * ly
	var tol := 0.03
	if not b_is_port:
		if absf(by) < tol and bx > 0.0:
			return [a, b]
		if bx > MIN_R:
			return [a, w.call(bx, 0.0), b]
		return [a, w.call(0.6, 0.0), w.call(0.6, by), b] if absf(by) > MIN_R * 2.0 else null
	var dbx := db.dot(X)
	var dby := db.dot(Y)
	if dbx > 0.99:                       # arrive the same way we left
		if absf(by) < tol and bx > 0.0:
			return [a, b]
		if bx > MIN_R * 2.0 and absf(by) > MIN_R * 2.0:
			return [a, w.call(bx * 0.5, 0.0), w.call(bx * 0.5, by), b]
		return null
	if dbx < -0.99:                      # come back the other way (U)
		var xm := maxf(bx, 0.0) + 0.7
		if absf(by) > MIN_R * 2.0:
			return [a, w.call(xm, 0.0), w.call(xm, by), b]
		return null
	if absf(dby) > 0.99:                 # one 90 degree turn (L)
		if bx > MIN_R and absf(by) > MIN_R and signf(by) == signf(dby):
			return [a, w.call(bx, 0.0), b]
		return null
	return null                          # ports not at right angles: use a curve


## Round the corners of a right-angle polyline. Null if a corner gets too tight.
static func _fillet(wp: Array) -> Variant:
	if wp.size() == 2:
		return wp
	var out := [wp[0]]
	var n := wp.size()
	for i in range(1, n - 1):
		var p: Vector2 = wp[i]
		var lin: float = (p - wp[i - 1]).length()
		var lout: float = (wp[i + 1] - p).length()
		var r := CORNER_R
		r = minf(r, lin if i == 1 else lin * 0.5)
		r = minf(r, lout if i == n - 2 else lout * 0.5)
		if r < MIN_R:
			return null
		var u: Vector2 = (p - wp[i - 1]).normalized()
		var v: Vector2 = (wp[i + 1] - p).normalized()
		var c := p - u * r + v * r
		var s0 := (p - u * r) - c
		var s1 := (p + v * r) - c
		var a0 := atan2(s0.y, s0.x)
		var da := wrapf(atan2(s1.y, s1.x) - a0, -PI, PI)
		for k in range(9):
			var ang := a0 + da * k / 8.0
			out.append(c + Vector2(cos(ang), sin(ang)) * r)
	out.append(wp[n - 1])
	return out


static func _resample(poly: Array, step: float) -> Array:
	var out := [poly[0]]
	var acc := 0.0
	var next := step
	for i in range(1, poly.size()):
		var a: Vector2 = poly[i - 1]
		var b: Vector2 = poly[i]
		var seg := a.distance_to(b)
		while seg > 0.0 and acc + seg >= next:
			out.append(a.lerp(b, (next - acc) / seg))
			next += step
		acc += seg
	var last: Vector2 = poly[poly.size() - 1]
	if (out[out.size() - 1] as Vector2).distance_to(last) > step * 0.5 or out.size() < 2:
		out.append(last)
	else:
		out[out.size() - 1] = last
	return out


static func _heights(game, pts2: Array, ya: float, yb: float) -> Array:
	var out := []
	for i in range(pts2.size()):
		var t := float(i) / maxf(1.0, pts2.size() - 1.0)
		var q: Vector2 = pts2[i]
		out.append(Vector3(q.x, maxf(lerpf(ya, yb, t), game.gy(q.x, q.y)), q.y))
	return out


static func length_of(pts: Array) -> float:
	var L := 0.0
	for i in range(1, pts.size()):
		L += (pts[i] - pts[i - 1]).length()
	return L


## Worst turn rate (radians per tile) along the polyline.
static func max_turn(pts: Array) -> float:
	var worst := 0.0
	for i in range(1, pts.size() - 1):
		var d0 := Vector2(pts[i].x - pts[i - 1].x, pts[i].z - pts[i - 1].z)
		var d1 := Vector2(pts[i + 1].x - pts[i].x, pts[i + 1].z - pts[i].z)
		if d0.length() < 1e-4 or d1.length() < 1e-4:
			continue
		var turn := absf(d0.angle_to(d1)) / ((d0.length() + d1.length()) * 0.5)
		worst = maxf(worst, turn)
	return worst


## Build the conveyor mesh along the polyline.
static func build_mesh(parent: Node3D, pts: Array, base_y: float) -> MeshInstance3D:
	var k := Kit.new()
	k.base_y = base_y - 0.15
	var n := pts.size()
	var vs := PackedVector3Array()
	var ns := PackedVector3Array()
	var lps := PackedVector3Array()
	var ids := PackedInt32Array()
	var along := 0.0
	var rail_l := []
	var rail_r := []
	var cap_l := []
	var cap_r := []
	for i in range(n):
		var p: Vector3 = pts[i]
		if i > 0:
			along += p.distance_to(pts[i - 1])
		var tg: Vector3 = (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)])
		tg.y = 0.0
		tg = tg.normalized()
		var side := tg.cross(Vector3.UP).normalized()
		vs.append(p + side * 0.25 + Vector3(0, 0.088, 0))
		vs.append(p - side * 0.25 + Vector3(0, 0.088, 0))
		ns.append(Vector3.UP)
		ns.append(Vector3.UP)
		lps.append(Vector3(along, 0, 0.25))
		lps.append(Vector3(along, 0, -0.25))
		rail_l.append(p + side * 0.29 + Vector3(0, 0.06, 0))
		rail_r.append(p - side * 0.29 + Vector3(0, 0.06, 0))
		cap_l.append(p + side * 0.29 + Vector3(0, 0.115, 0))
		cap_r.append(p - side * 0.29 + Vector3(0, 0.115, 0))
	for i in range(n - 1):
		var a := i * 2
		ids.append_array([a, a + 1, a + 2, a + 1, a + 3, a + 2])
	k.add_raw(vs, ns, lps, ids, BELT, 10)
	# solid sides so it never looks hollow
	var sv := PackedVector3Array()
	var sn := PackedVector3Array()
	var sl := PackedVector3Array()
	var si := PackedInt32Array()
	along = 0.0
	for i in range(n):
		var p2: Vector3 = pts[i]
		if i > 0:
			along += p2.distance_to(pts[i - 1])
		var tg2: Vector3 = (pts[mini(i + 1, n - 1)] - pts[maxi(i - 1, 0)])
		tg2.y = 0.0
		tg2 = tg2.normalized()
		var side2 := tg2.cross(Vector3.UP).normalized()
		for s in [1.0, -1.0]:
			sv.append(p2 + side2 * 0.3 * s + Vector3(0, 0.09, 0))
			sv.append(p2 + side2 * 0.3 * s + Vector3(0, -0.06, 0))
			sn.append(side2 * s)
			sn.append(side2 * s)
			sl.append(Vector3(along, 0.09, 0))
			sl.append(Vector3(along, -0.06, 0))
	for i in range(n - 1):
		var a2 := i * 4
		var b2 := a2 + 4
		si.append_array([a2, a2 + 1, b2, b2, a2 + 1, b2 + 1])
		si.append_array([a2 + 2, b2 + 2, a2 + 3, a2 + 3, b2 + 2, b2 + 3])
	k.add_raw(sv, sn, sl, si, RAIL.darkened(0.15), 1)
	k.tube(rail_l, [0.04], RAIL, 1, 6, false)
	k.tube(rail_r, [0.04], RAIL, 1, 6, false)
	k.tube(cap_l, [0.014], Color("#dcab52"), 4, 5, false)
	k.tube(cap_r, [0.014], Color("#dcab52"), 4, 5, false)
	# little legs every ~0.8 tiles
	var next_leg := 0.25
	along = 0.0
	for i in range(1, n):
		along += (pts[i] - pts[i - 1]).length()
		if along >= next_leg:
			next_leg += 0.8
			var lp: Vector3 = pts[i]
			k.box(Vector3(lp.x, lp.y - 0.12, lp.z), Vector3(0.08, 0.08, 0.08), Color("#805638"), 0, 0.01)
	return k.commit(parent)


## Small rotated boxes along the belt for hit tests / grass clearing.
static func obstacles_for(pts: Array) -> Array:
	var out := []
	var i := 0
	while i < pts.size() - 1:
		var j := mini(i + 3, pts.size() - 1)
		var a: Vector3 = pts[i]
		var b: Vector3 = pts[j]
		var c := Vector2((a.x + b.x) * 0.5, (a.z + b.z) * 0.5)
		var d := Vector2(b.x - a.x, b.z - a.z)
		out.append({"pos": c, "half": Vector2(d.length() * 0.5 + 0.02, 0.31), "rot": atan2(d.y, d.x), "kind": "belt", "top": a.y})
		i = j
	return out


# ---------------------------------------------------------------------------
# Drawing tool
# ---------------------------------------------------------------------------
var game
var active := false
var step := "start"           # "start" then "end"
var a := Vector2.ZERO         # start (snapped)
var a_raw := Vector2.ZERO
var a_dir := Vector2(1, 0)
var a_y := 0.0
var a_link = null             # {entry, port}
var b := Vector2.ZERO
var b_raw := Vector2.ZERO
var b_dir := Vector2(1, 0)
var b_y := 0.0
var b_link = null
var state := 0                # 0 ok, 1 touching, 2 blocked
var why := ""
var snap_grid := true
var square := true            # right-angle routing (Satisfactory-style); off = smooth curve
var pts := []
var route_mode := "square"
var multi := false
var _drag_moved := 0.0
var _raw_at_touch := Vector2.ZERO
var chain_continue := false   # the next start continues from the last belt end
var last_belt = null          # the belt this segment continues from (not an obstacle to itself)

var preview: MeshInstance3D
var preview_mesh: ImmediateMesh
var preview_mat: StandardMaterial3D
var marker_a: MeshInstance3D
var marker_b: MeshInstance3D
var port_markers := []
var bar: Control
var next_btn: Button
var snap_btn: Button
var hint: Label


func setup(g) -> void:
	game = g
	preview_mesh = ImmediateMesh.new()
	preview = MeshInstance3D.new()
	preview.mesh = preview_mesh
	preview_mat = StandardMaterial3D.new()
	preview_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	preview_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	preview_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	preview_mat.vertex_color_use_as_albedo = true
	preview.material_override = preview_mat
	preview.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	preview.visible = false
	game.world.add_child(preview)
	marker_a = _ring(Color("#5fd3a0"), 0.22)
	marker_b = _ring(Color("#ffd166"), 0.22)
	_build_ui()


func _ring(col: Color, r: float) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var tm := TorusMesh.new()
	tm.inner_radius = r * 0.7
	tm.outer_radius = r
	tm.rings = 18
	tm.ring_segments = 6
	m.mesh = tm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = col
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	game.world.add_child(m)
	return m


func begin() -> void:
	active = true
	step = "start"
	chain_continue = false
	last_belt = null
	a_link = null
	b_link = null
	var hit: Vector3 = game._screen_to_ground(game.get_viewport().get_visible_rect().size * Vector2(0.5, 0.45))
	a_raw = Vector2(hit.x, hit.z)
	a_dir = Vector2(1, 0)
	bar.visible = true
	hint.visible = true
	marker_a.visible = true
	_show_ports(true)
	_update()


func end() -> void:
	active = false
	preview.visible = false
	marker_a.visible = false
	marker_b.visible = false
	bar.visible = false
	hint.visible = false
	_show_ports(false)
	game._placing_changed(false)


func _show_ports(on: bool) -> void:
	for m in port_markers:
		m.queue_free()
	port_markers.clear()
	if not on:
		return
	for e in game.placed:
		var ports: Array = game.ports_of(e)
		for i in range(ports.size()):
			var pw: Dictionary = ports[i]
			if game.port_taken(e, i):
				continue   # only advertise ports a new belt can actually use
			var col := Color("#5fd3a0") if pw["kind"] == "out" else Color("#7ab4ff")
			var m := _ring(col, 0.16)
			m.position = Vector3(pw["pos"].x, pw["y"] + 0.13, pw["pos"].y)
			m.visible = true
			port_markers.append(m)


## Nearest port of the wanted kind within reach, as {pos, dir, y, link}.
func _snap_port(p: Vector2, want: String) -> Variant:
	var best := SNAP_PORT
	var hit = null
	for e in game.placed:
		var ports: Array = game.ports_of(e)
		for i in range(ports.size()):
			var pw: Dictionary = ports[i]
			if pw["kind"] != want:
				continue
			if game.port_taken(e, i):
				continue
			var d: float = (pw["pos"] as Vector2).distance_to(p)
			if d < best:
				best = d
				hit = {"pos": pw["pos"], "dir": pw["dir"], "y": pw["y"], "link": {"id": e["id"], "port": i}}
	return hit


func _update() -> void:
	if not active:
		return
	# start
	if step == "start":
		var sp = _snap_port(a_raw, "out")
		if sp != null:
			a = sp["pos"]
			a_dir = sp["dir"]
			a_y = sp["y"]
			a_link = sp["link"]
		elif not chain_continue:
			a = (a_raw / 0.25).round() * 0.25 if snap_grid else a_raw
			a_y = game.gy(a.x, a.y)
			a_link = null
		marker_a.position = Vector3(a.x, a_y + 0.14, a.y)
		preview.visible = false
		marker_b.visible = false
		hint.text = "Slide to where the belt starts, then tap Next" if sp == null else "Starts at a machine output"
		if sp == null and _near_taken(a_raw, "out"):
			hint.text = "That output already has a belt - tap the belt to remove it first"
		next_btn.get_meta("icon").queue_redraw()
		return
	# end
	var ep = _snap_port(b_raw, "in")
	if a_link == null and not chain_continue:
		# a free start picks its heading: square mode lines up with the end
		# port (or the world grid); curve mode just points at the end
		var target_p: Vector2 = ep["pos"] if ep != null else b_raw
		var to_end := target_p - a
		if to_end.length() > 0.05:
			if square:
				var axes := [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]
				if ep != null:
					var dd: Vector2 = -(ep["dir"] as Vector2)
					axes = [dd, Vector2(-dd.y, dd.x), -dd, Vector2(dd.y, -dd.x)]
				var best := -2.0
				for ax in axes:
					var sc: float = (ax as Vector2).dot(to_end.normalized())
					if sc > best:
						best = sc
						a_dir = ax
			else:
				a_dir = to_end.normalized()
	if ep != null:
		b = ep["pos"]
		b_dir = -(ep["dir"] as Vector2)
		b_y = ep["y"]
		b_link = ep["link"]
	else:
		b = (b_raw / 0.25).round() * 0.25 if snap_grid else b_raw
		b_y = game.gy(b.x, b.y)
		b_link = null
	marker_b.visible = true
	marker_b.position = Vector3(b.x, b_y + 0.14, b.y)
	var r := route(game, a, a_dir, a_y, b, b_dir, b_y, square, b_link != null)
	pts = r["pts"]
	b_dir = r["db"]
	route_mode = r["mode"]
	_validate()
	_draw_preview()
	var msgs := ["Tap the check to build", "Crosses something - you can still build it", why]
	hint.text = ("Connects to a machine input. " if b_link != null else "") + msgs[state]
	next_btn.get_meta("icon").queue_redraw()


func _validate() -> void:
	state = 0
	why = ""
	var L := length_of(pts)
	if L < MIN_LEN:
		state = 2
		why = "Too short"
		return
	if max_turn(pts) > MAX_TURN:
		state = 2
		why = "Too tight a bend"
		return
	for p in pts:
		if game.sample.call(p.x, p.z) < game.water + 0.005:
			state = 2
			why = "Belts can't cross water"
			return
	var mine := []
	for o in obstacles_for(pts):
		mine.append(o)
	for o in game.obstacles:
		if o["kind"] == "foundation":
			continue
		if last_belt != null and o.get("belt") == last_belt:
			continue
		var rec = o.get("rec")
		if rec != null and ((a_link != null and rec["id"] == a_link["id"]) or (b_link != null and rec["id"] == b_link["id"])):
			continue
		for m in mine:
			if game.placer.obb_overlap(m["pos"], m["half"], m["rot"], o["pos"], o["half"], o["rot"]):
				state = 1
				break


func _draw_preview() -> void:
	preview_mesh.clear_surfaces()
	if pts.size() < 2:
		preview.visible = false
		return
	var cols := [Color(0.45, 1.0, 0.75, 0.6), Color(1.0, 0.85, 0.3, 0.6), Color(1.0, 0.45, 0.4, 0.6)]
	var col: Color = cols[state]
	preview_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in range(pts.size()):
		var p: Vector3 = pts[i]
		var tg: Vector3 = pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
		tg.y = 0.0
		var side := tg.normalized().cross(Vector3.UP) * 0.28
		var c2 := col
		if int(i / 2) % 2 == 0:
			c2 = col.lightened(0.25)
		preview_mesh.surface_set_color(c2)
		preview_mesh.surface_add_vertex(p + side + Vector3(0, 0.1, 0))
		preview_mesh.surface_set_color(c2)
		preview_mesh.surface_add_vertex(p - side + Vector3(0, 0.1, 0))
	preview_mesh.surface_end()
	preview.visible = true


func next_or_build() -> void:
	if step == "start":
		step = "end"
		var d := a_dir if a_dir.length() > 0.01 else Vector2(1, 0)
		b_raw = a + d.normalized() * 2.0
		_update()
		return
	if state == 2:
		game._toast(why)
		return
	var link_b = b_link
	var carry := ""
	if last_belt != null:
		carry = game.belt_item(last_belt)
	var nb: Dictionary = game._build_belt(a, a_dir, a_y, a_link, b, b_dir, b_y, b_link, pts, carry, square)
	last_belt = nb
	if link_b != null:
		end()
		game._toast("Connected!")
		return
	# keep drawing from where this belt ended
	chain_continue = true
	a = b
	a_dir = b_dir
	a_y = b_y
	a_link = null
	b_raw = a + a_dir * 2.0
	_update()


func back() -> void:
	if step == "end":
		step = "start"
		chain_continue = false
		a_raw = a
		_update()
	else:
		end()


# input (routed here by the game while active)
func touch_down(_screen: Vector2) -> void:
	_drag_moved = 0.0
	multi = false
	_raw_at_touch = a_raw if step == "start" else b_raw


func second_finger() -> void:
	if not multi:
		multi = true
		if step == "start":
			a_raw = _raw_at_touch
		else:
			b_raw = _raw_at_touch
		_update()


func touch_drag(_screen: Vector2, rel: Vector2) -> void:
	if multi:
		return
	_drag_moved += rel.length()
	if _drag_moved < 6.0:
		return
	var d: Vector3 = -game._pan_by(rel)
	if step == "start":
		chain_continue = false
		a_raw += Vector2(d.x, d.z)
	else:
		b_raw += Vector2(d.x, d.z)
	_update()


func touch_up(screen: Vector2) -> void:
	if multi:
		return
	if _drag_moved < 8.0:
		var hit: Vector3 = game._screen_to_ground(screen)
		if step == "start":
			chain_continue = false
			a_raw = Vector2(hit.x, hit.z)
		else:
			b_raw = Vector2(hit.x, hit.z)
		_update()


func _build_ui() -> void:
	bar = HBoxContainer.new()
	bar.anchor_top = 1.0
	bar.anchor_bottom = 1.0
	bar.anchor_right = 1.0
	bar.offset_top = -66
	bar.offset_bottom = -12
	bar.alignment = BoxContainer.ALIGNMENT_CENTER
	bar.add_theme_constant_override("separation", 8)
	bar.visible = false
	game.ui.add_child(bar)
	bar.add_child(game._round_button(44, game.placer._ic_x, end))
	bar.add_child(game._round_button(44, _ic_back, back))
	snap_btn = Button.new()
	snap_btn.text = "Square"
	snap_btn.focus_mode = Control.FOCUS_NONE
	snap_btn.custom_minimum_size = Vector2(86, 44)
	snap_btn.add_theme_font_override("font", game.font_b)
	snap_btn.add_theme_font_size_override("font_size", 12)
	for k in ["font_color", "font_pressed_color", "font_hover_color"]:
		snap_btn.add_theme_color_override(k, Color("#2f6f6a"))
	for st in ["normal", "hover", "pressed"]:
		snap_btn.add_theme_stylebox_override(st, game._soft(Color(1, 1, 1, 0.85), 22))
	snap_btn.pressed.connect(func():
		square = not square
		snap_btn.text = "Square" if square else "Curved"
		_update())
	bar.add_child(snap_btn)
	next_btn = game._round_button(52, _ic_next, next_or_build)
	bar.add_child(next_btn)
	hint = game._label("", 11, Color("#2f6f6a"), true)
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -92
	hint.offset_bottom = -72
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.9))
	hint.add_theme_constant_override("outline_size", 6)
	hint.visible = false
	game.ui.add_child(hint)


func _ic_next(ci: Control, c: Vector2, r: float) -> void:
	if step == "start":
		var col := Color("#3d6a6a")
		ci.draw_line(c + Vector2(-r * 0.6, 0), c + Vector2(r * 0.4, 0), col, r * 0.26, true)
		ci.draw_colored_polygon(PackedVector2Array([c + Vector2(r * 0.85, 0), c + Vector2(r * 0.2, -r * 0.55), c + Vector2(r * 0.2, r * 0.55)]), col)
	else:
		var cols := [Color("#3aa58f"), Color("#e0a92e"), Color("#b8c0c0")]
		ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.7, 0), c + Vector2(-r * 0.15, r * 0.55), c + Vector2(r * 0.8, -r * 0.55)]), cols[state], r * 0.3, true)


func _ic_back(ci: Control, c: Vector2, r: float) -> void:
	var col := Color("#3d6a6a")
	ci.draw_line(c + Vector2(r * 0.6, 0), c + Vector2(-r * 0.4, 0), col, r * 0.26, true)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-r * 0.85, 0), c + Vector2(-r * 0.2, -r * 0.55), c + Vector2(-r * 0.2, r * 0.55)]), col)


func _near_taken(p: Vector2, want: String) -> bool:
	for e in game.placed:
		var ports: Array = game.ports_of(e)
		for i in range(ports.size()):
			if ports[i]["kind"] == want and game.port_taken(e, i) and (ports[i]["pos"] as Vector2).distance_to(p) < SNAP_PORT:
				return true
	return false
