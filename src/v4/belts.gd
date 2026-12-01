extends Node
## Conveyor belts (right-angled by default, Satisfactory-style) and the mobile
## drawing tool: drag from port to port, adjust either end, flip the corner,
## green/yellow/red like placing, nothing built until the check.

const Kit = preload("res://src/v4/kit.gd")
const P4 = preload("res://src/v4/props4.gd")
const IL = preload("res://src/v4/island.gd")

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
# Drawing tool: drag from an output (or anywhere) to where the belt should go.
# Lifting leaves a preview with a round handle on each end: drag either one to
# adjust, tap the belt to flip its corner, then the check builds it. Dragging
# from an input draws backwards. Loose belt ends work as starts, so a line can
# be continued. Two fingers always move the camera and never draw.
# ---------------------------------------------------------------------------
const HANDLE_PX := 34.0      # how close (screen px) a touch must be to grab an end
const FINGER_PX := 24.0      # ports latch from at least this far on screen, at any zoom

var game
var active := false
var phase := "idle"          # idle (nothing drawn) | drawing (finger down) | edit (preview waits for the check)
var drag := ""               # "" | pending | a | b | pan
var multi := false
var _moved := 0.0
var _down := Vector2.ZERO
var _saved := {}

# The two ends. *_fix is the heading a port or loose belt end forces (zero = free).
var a := Vector2.ZERO
var a_y := 0.0
var a_fix := Vector2.ZERO
var a_link = null            # {id, port} of a machine output
var a_from = null            # the belt this one continues from
var b := Vector2.ZERO
var b_y := 0.0
var b_fix := Vector2.ZERO
var b_link = null            # {id, port} of a machine input
var a_split := {}            # starting on another belt's middle: {bl, s, c, y, dir} (a splitter goes there)
var b_merge := {}            # ending on another belt's middle (a merger goes there)
const JHALF := 0.35          # a junction's half size: its ports sit this far from its centre
var jghost_a: MeshInstance3D
var jghost_b: MeshInstance3D
var _rerouting := {}         # a built belt lifted off to be re-routed (put back on cancel)
# the chosen route
var a_dir := Vector2(1, 0)
var b_dir := Vector2(1, 0)
var pts := []
var route_mode := "square"
var options := []            # every right-angle shape that fits, best first
var opt_i := 0
var pref := []               # [da, db] the player flipped to (kept while adjusting)
var state := 0               # 0 ok, 1 touching, 2 blocked
var clears := []             # trees/bushes/rocks this belt would clear
var cost := {}               # what this belt costs (by length)
var why := ""
var square := true           # right-angle routing (Satisfactory-style); off = smooth curve
var snap_grid := true

var preview: MeshInstance3D
var preview_mesh: ImmediateMesh
var preview_mat: StandardMaterial3D
var marker_a: MeshInstance3D
var marker_b: MeshInstance3D
var port_markers := []
var bar: Control
var close_btn: Button
var snap_btn: Button
var flip_btn: Button
var build_btn: Button
var hint: Label
var overlay: Control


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
	marker_a = _ring(Color("#5fd3a0"), 0.2)
	marker_b = _ring(Color("#ffd166"), 0.2)
	jghost_a = _jghost()
	jghost_b = _jghost()
	_build_ui()


## A see-through block where a splitter or merger will go.
func _jghost() -> MeshInstance3D:
	var m := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(0.72, 0.26, 0.72)
	m.mesh = bm
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_color = Color(0.55, 1.0, 0.85, 0.5)
	m.material_override = mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	game.world.add_child(m)
	return m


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
	_discard()
	bar.visible = true
	hint.visible = true
	overlay.visible = true
	_show_ports(true)
	_refresh_ui()


## Re-route a built belt: it's lifted off and its ends become the handles. Check
## builds the new route (paying the difference); X puts the old one back.
func reroute(bl: Dictionary) -> void:
	begin()
	_rerouting = game.lift_belt(bl)
	var snap: Dictionary = _rerouting
	a = snap["a"]
	a_y = snap["ya"]
	a_link = snap["la"]
	a_from = game._belt_by_id(int(snap["from"])) if int(snap["from"]) != -1 else null
	a_fix = snap["da"] if (a_link != null or a_from != null) else Vector2.ZERO
	b = snap["b"]
	b_y = snap["yb"]
	b_link = snap["lb"]
	b_fix = snap["db"] if b_link != null else Vector2.ZERO
	a_split = {}
	b_merge = {}
	phase = "edit"
	_recompute()


func _put_back() -> void:
	if not _rerouting.is_empty():
		game.restore_belt(_rerouting)
		_rerouting = {}


func end() -> void:
	_put_back()
	active = false
	phase = "idle"
	drag = ""
	preview.visible = false
	marker_a.visible = false
	marker_b.visible = false
	bar.visible = false
	hint.visible = false
	overlay.visible = false
	_show_ports(false)
	game._placing_changed(false)


## Throw the preview away and wait for the next drag.
func _discard() -> void:
	_put_back()
	phase = "idle"
	drag = ""
	pts = []
	options = []
	pref = []
	a_link = null
	a_from = null
	b_link = null
	a_split = {}
	b_merge = {}
	preview.visible = false
	marker_a.visible = false
	marker_b.visible = false
	jghost_a.visible = false
	jghost_b.visible = false
	_refresh_ui()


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
	for bl in loose_ends():
		var m2 := _ring(Color("#5fd3a0"), 0.16)
		m2.position = Vector3(bl["b"].x, bl["yb"] + 0.16, bl["b"].y)
		m2.visible = true
		port_markers.append(m2)


## Belts whose end is in the open and that nothing continues from yet.
func loose_ends() -> Array:
	var out := []
	for bl in game.belts:
		if bl["lb"] != null:
			continue
		var cont := false
		for o in game.belts:
			if o.get("from", -1) == bl.get("id", -2):
				cont = true
				break
		if not cont:
			out.append(bl)
	return out


func _snap_radius() -> float:
	return maxf(SNAP_PORT, FINGER_PX * game._world_per_px())


## What an end latches onto at p: a free port of the right kind, a loose belt
## end (starts only), or else the quarter-tile grid.
func _snap_end(p: Vector2, which: String) -> Dictionary:
	var best := _snap_radius()
	var hit := {}
	var want := "out" if which == "a" else "in"
	for e in game.placed:
		var ports: Array = game.ports_of(e)
		for i in range(ports.size()):
			var pw: Dictionary = ports[i]
			if pw["kind"] != want or game.port_taken(e, i):
				continue
			var d: float = (pw["pos"] as Vector2).distance_to(p)
			if d < best:
				best = d
				var dir: Vector2 = pw["dir"] if which == "a" else -(pw["dir"] as Vector2)
				hit = {"pos": pw["pos"], "y": pw["y"], "dir": dir, "link": {"id": e["id"], "port": i}, "from": null}
	if which == "a":
		for bl in loose_ends():
			var d2: float = (bl["b"] as Vector2).distance_to(p)
			if d2 < best:
				best = d2
				hit = {"pos": bl["b"], "y": bl["yb"], "dir": (bl["db"] as Vector2).normalized(), "link": null, "from": bl}
	if hit.is_empty():
		# the middle of another belt: branch off it (start) or join it (end)
		var other: Dictionary = b_merge if which == "a" else a_split
		# only when the finger is on the belt itself (a near miss still starts a free belt)
		var sp: Dictionary = game.belt_spot(p, maxf(0.3, 10.0 * game._world_per_px()), other.get("bl"))
		if sp.has("c"):
			hit = {"pos": sp["c"], "y": sp["y"], "dir": Vector2.ZERO, "link": null, "from": null, "spot": sp}
	if hit.is_empty():
		var g: Vector2 = (p / 0.25).round() * 0.25 if snap_grid else p
		hit = {"pos": g, "y": game.gy(g.x, g.y), "dir": Vector2.ZERO, "link": null, "from": null}
	return hit


func _set_end(which: String, s: Dictionary) -> void:
	if which == "a":
		a = s["pos"]
		a_y = s["y"]
		a_fix = s["dir"]
		a_link = s["link"]
		a_from = s["from"]
		a_split = s.get("spot", {})
	else:
		b = s["pos"]
		b_y = s["y"]
		b_fix = s["dir"]
		b_link = s["link"]
		b_merge = s.get("spot", {})


func _snapshot() -> Dictionary:
	return {"a": a, "a_y": a_y, "a_fix": a_fix, "a_link": a_link, "a_from": a_from,
		"b": b, "b_y": b_y, "b_fix": b_fix, "b_link": b_link, "a_split": a_split, "b_merge": b_merge}


func _restore(s: Dictionary) -> void:
	if s.is_empty():
		return
	a = s["a"]
	a_y = s["a_y"]
	a_fix = s["a_fix"]
	a_link = s["a_link"]
	a_from = s["a_from"]
	b = s["b"]
	b_y = s["b_y"]
	b_fix = s["b_fix"]
	b_link = s["b_link"]
	a_split = s.get("a_split", {})
	b_merge = s.get("b_merge", {})


## Start drawing at ground point p. On an input, the finger moves the start
## instead (drawing backwards); otherwise the start stays and the finger is the end.
func _start_draw(p: Vector2) -> void:
	var sa := _snap_end(p, "a")
	var sb := _snap_end(p, "b")
	var da := INF if (sa["link"] == null and sa["from"] == null) else (sa["pos"] as Vector2).distance_to(p)
	var db := INF if sb["link"] == null else (sb["pos"] as Vector2).distance_to(p)
	pref = []
	opt_i = 0
	if db < da:
		_set_end("b", sb)
		_set_end("a", {"pos": sb["pos"], "y": sb["y"], "dir": Vector2.ZERO, "link": null, "from": null})
		drag = "a"
	else:
		_set_end("a", sa)
		_set_end("b", {"pos": sa["pos"], "y": sa["y"], "dir": Vector2.ZERO, "link": null, "from": null})
		drag = "b"
		if sa["link"] == null and sa["from"] == null and _near_taken(p, "out"):
			game._toast("That output already has a belt - tap the belt to remove it first")
	phase = "drawing"
	_recompute()


func _move_end(which: String, p: Vector2) -> void:
	_set_end(which, _snap_end(p, which))
	_recompute()


## Draw a belt from p to q in one go (same rules as a finger drag), leaving the preview.
func draw_between(p: Vector2, q: Vector2) -> void:
	_start_draw(p)
	_move_end(drag, q)
	drag = ""
	if pts.size() < 2 or length_of(pts) < MIN_LEN:
		_discard()
	else:
		phase = "edit"
	_refresh_ui()


# ---------------------------------------------------------------------------
# Routing choices
# ---------------------------------------------------------------------------
static func _axes(f: Vector2) -> Array:
	var n := f.normalized()
	return [n, Vector2(-n.y, n.x), -n, Vector2(n.y, -n.x)]


## The two axes pointing most toward `to`.
static func _toward(axes: Array, to: Vector2) -> Array:
	var s := axes.duplicate()
	s.sort_custom(func(x, y): return (x as Vector2).dot(to) > (y as Vector2).dot(to))
	return [s[0], s[1]]


## Every right-angle shape between the ends (L, Z, U, straight), best first.
## Free ends try both sensible headings, which is what flipping cycles through.
## Falls back to one smooth path when right angles can't fit.
func _route_options() -> Array:
	var to := b - a
	var free_a := a_fix == Vector2.ZERO
	var free_b := b_fix == Vector2.ZERO
	if not square:
		var da0 := to.normalized() if free_a else a_fix
		var r0 := route(game, a, da0, a_y, b, da0 if free_b else b_fix, b_y, false, not free_b)
		return [{"da": da0, "db": r0["db"], "pts": r0["pts"], "mode": r0["mode"]}]
	var frame: Vector2 = a_fix if not free_a else (b_fix if not free_b else Vector2(1, 0))
	var das: Array = _toward(_axes(frame), to) if free_a else [a_fix]
	var out := []
	for da in das:
		var dbs: Array = _toward(_axes(da), to) if free_b else [b_fix]
		for db in dbs:
			var wp = _square_waypoints(a, (da as Vector2).normalized(), b, (db as Vector2).normalized(), true)
			if wp == null:
				continue
			var poly = _fillet(wp)
			if poly == null:
				continue
			var p3 := _heights(game, _resample(poly, STEP), a_y, b_y)
			# fewer corners first; on a tie, leave along the longer way
			var sc: float = length_of(p3) + 0.4 * (wp.size() - 2) - 0.01 * (da as Vector2).dot(to.normalized())
			out.append({"da": da, "db": db, "pts": p3, "mode": "square", "score": sc})
	if out.is_empty():
		var da1: Vector2 = das[0]
		var r1 := route(game, a, da1, a_y, b, da1 if free_b else b_fix, b_y, true, not free_b)
		return [{"da": da1, "db": r1["db"], "pts": r1["pts"], "mode": r1["mode"]}]
	out.sort_custom(func(x, y): return x["score"] < y["score"])
	# flipping swaps between the best shape and the best one that bends the other way
	var best: Dictionary = out[0]
	for o in out.slice(1):
		var differs: bool = (o["da"] as Vector2).dot(best["da"]) < 0.99 if free_a else (o["db"] as Vector2).dot(best["db"]) < 0.99
		if differs:
			return [best, o]
	return [best]


## A branch leaves (or a join enters) the junction by the side facing the other end.
func _junction_ends() -> void:
	if not a_split.is_empty():
		var c: Vector2 = a_split["c"]
		var n := Vector2(-a_split["dir"].y, a_split["dir"].x)
		var side := 1.0 if n.dot(b - c) >= 0.0 else -1.0
		a = c + n * side * JHALF
		a_fix = n * side
		a_y = a_split["y"]
	if not b_merge.is_empty():
		var c2: Vector2 = b_merge["c"]
		var n2 := Vector2(-b_merge["dir"].y, b_merge["dir"].x)
		var side2 := 1.0 if n2.dot(a - c2) >= 0.0 else -1.0
		b = c2 + n2 * side2 * JHALF
		b_fix = -n2 * side2
		b_y = b_merge["y"]


## Which side port (2 = left, 3 = right) a junction end uses.
func _side_port(spot: Dictionary, end: Vector2) -> int:
	var n := Vector2(-spot["dir"].y, spot["dir"].x)
	return 3 if n.dot(end - (spot["c"] as Vector2)) > 0.0 else 2


func _recompute() -> void:
	_junction_ends()
	options = []
	pts = []
	if a.distance_to(b) < 0.3:
		state = 2
		why = "Too short"
		_draw_preview()
		_refresh_ui()
		return
	options = _route_options()
	opt_i = 0
	if pref.size() == 2:
		for i in range(options.size()):
			var o: Dictionary = options[i]
			if (o["da"] as Vector2).dot(pref[0]) > 0.99 and (o["db"] as Vector2).dot(pref[1]) > 0.99:
				opt_i = i
	var pick: Dictionary = options[opt_i]
	a_dir = pick["da"]
	b_dir = pick["db"]
	pts = pick["pts"]
	route_mode = pick["mode"]
	_validate()
	_draw_preview()
	_refresh_ui()


## Swap to the other corner shape (e.g. across-then-up instead of up-then-across).
func flip_corner() -> void:
	if options.size() < 2:
		return
	var o: Dictionary = options[(opt_i + 1) % options.size()]
	pref = [o["da"], o["db"]]
	_recompute()


func _validate() -> void:
	state = 0
	why = ""
	clears = []
	cost = {}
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
		if game.sample.call(p.x, p.z) < IL.HIGH_WATER + 0.005:
			state = 2
			why = "Belts can't cross water (or where the tide comes in)"
			return
	var mine := obstacles_for(pts)
	var box := Rect2(Vector2(pts[0].x, pts[0].z), Vector2.ZERO)
	for p in pts:
		box = box.expand(Vector2(p.x, p.z))
	box = box.grow(0.4)
	for o in game.obstacles:
		if o["kind"] == "foundation" or o["kind"] == "shaft":
			continue   # shafts ride above conveyors
		var reach: float = (o["half"] as Vector2).length()
		if not box.grow(reach).has_point(o["pos"]):
			continue
		if a_from != null and o.get("belt") == a_from:
			continue
		if (not a_split.is_empty() and o.get("belt") == a_split["bl"]) or (not b_merge.is_empty() and o.get("belt") == b_merge["bl"]):
			continue
		var rec = o.get("rec")
		if rec != null and ((a_link != null and rec["id"] == a_link["id"]) or (b_link != null and rec["id"] == b_link["id"])):
			continue
		if o.has("node") and _drill_node_of(a_link, o):
			continue   # the node its drill stands on
		for m in mine:
			if game.placer.obb_overlap(m["pos"], m["half"], m["rot"], o["pos"], o["half"], o["rot"]):
				state = 1
				if o["kind"] == "nature" and not clears.has(rec):
					clears.append(rec)   # belts clear trees and rocks in their way
				break
	if not a_split.is_empty() and not b_merge.is_empty() and a_split["bl"] == b_merge["bl"]:
		state = 2
		why = "Can't branch off and join the same belt"
		return
	cost = game.factory.belt_cost(L)
	for jc in [a_split, b_merge]:
		if not jc.is_empty():
			var jk := "splitter" if jc == a_split else "merger"
			var add: Dictionary = game.factory.cost_of(jk)
			for it in add:
				cost[it] = int(cost.get(it, 0)) + int(add[it])
	var miss: Dictionary = game.factory.missing(cost)
	if not miss.is_empty():
		state = 2
		why = game.short_text(miss)


func _drill_node_of(link, o: Dictionary) -> bool:
	if link == null:
		return false
	var e = game._entry_by_id(link["id"])
	return e != null and e["key"] == "miner" and (e["pos"] as Vector2).distance_to(o["pos"]) < 0.3


func _draw_preview() -> void:
	preview_mesh.clear_surfaces()
	if pts.size() < 2:
		preview.visible = false
		marker_a.visible = phase != "idle"
		marker_b.visible = false
		marker_a.position = Vector3(a.x, a_y + 0.14, a.y)
		return
	var cols := [Color(0.4, 0.95, 0.7, 0.7), Color(1.0, 0.82, 0.25, 0.72), Color(1.0, 0.42, 0.38, 0.72)]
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
	marker_a.visible = true
	marker_b.visible = true
	marker_a.position = Vector3(a.x, a_y + 0.14, a.y)
	marker_b.position = Vector3(b.x, b_y + 0.14, b.y)
	for pair in [[jghost_a, a_split], [jghost_b, b_merge]]:
		var g: MeshInstance3D = pair[0]
		var sp: Dictionary = pair[1]
		g.visible = not sp.is_empty()
		if g.visible:
			g.position = Vector3(sp["c"].x, sp["y"] + 0.13, sp["c"].y)
			g.rotation = Vector3(0, -(sp["dir"] as Vector2).angle(), 0)


# ---------------------------------------------------------------------------
# Building
# ---------------------------------------------------------------------------
func build() -> void:
	if phase != "edit":
		return
	if state == 2:
		game._toast(why)
		return
	var carry := ""
	if a_from != null:
		carry = game.belt_item(a_from)
	var price := cost.duplicate()
	var old: Dictionary = _rerouting
	if not old.is_empty():
		game.factory.refund(old["paid"])   # re-routing: the old belt's cost counts towards the new
	if not game.factory.pay(price):
		if not old.is_empty():
			game.factory.pay(old["paid"])
		game._toast(game.short_text(game.factory.missing(price)))
		return
	game._clear_many(clears.duplicate())
	var belt_paid := price.duplicate()
	var made_junctions := []
	if not a_split.is_empty():
		var je = game._cut_belt(a_split, "splitter")
		if je == null:
			game.factory.refund(price)
			game._toast("Can't branch there - try a straight stretch")
			return
		je["paid"] = _take_cost(belt_paid, game.factory.cost_of("splitter"))
		made_junctions.append(je["id"])
		a_link = {"id": je["id"], "port": _side_port(a_split, a)}
		carry = ""
	if not b_merge.is_empty():
		var je2 = game._cut_belt(b_merge, "merger")
		if je2 == null:
			game.factory.refund(belt_paid)
			game._toast("Can't join there - try a straight stretch")
			return
		je2["paid"] = _take_cost(belt_paid, game.factory.cost_of("merger"))
		made_junctions.append(je2["id"])
		b_link = {"id": je2["id"], "port": _side_port(b_merge, b)}
	var nb: Dictionary = game._build_belt(a, a_dir, a_y, a_link, b, b_dir, b_y, b_link, pts, carry, square)
	nb["paid"] = belt_paid
	if a_from != null:
		nb["from"] = a_from["id"]
	if not old.is_empty():
		# the same belt, newly routed: it keeps its id; what rode it goes to the stores
		nb["id"] = old["id"]
		if (old["b"] as Vector2).distance_to(b) > 0.05:
			for o in game.belts:
				if o != nb and o.get("from", -1) == nb["id"]:
					o["from"] = -1
		for it in old["items"]:
			game._add_inv(it[0], 1)
		_rerouting = {}
		game.remember({"t": "reroute", "id": nb["id"], "before": old, "what": "re-routing the conveyor"})
	else:
		game.remember({"t": "belt", "id": nb["id"], "junctions": made_junctions, "what": "Conveyor"})
	game._changed()
	var connected := b_link != null
	if game.sound:
		game.sound.play("belt", -3.0)
	_discard()
	game._toast("Connected!" if connected else "Built - pick Conveyor again to carry on from its end")
	if game.desktop and Input.is_key_pressed(KEY_SHIFT):
		_show_ports(true)   # a PC with Shift held keeps drawing
	else:
		end()               # the check builds it and ends the tool


## Move `part` of a combined price out of `total` (what a junction cost) and return it.
func _take_cost(total: Dictionary, part: Dictionary) -> Dictionary:
	var out := {}
	for it in part:
		var n := mini(int(part[it]), int(total.get(it, 0)))
		if n > 0:
			out[it] = n
			total[it] = int(total[it]) - n
			if int(total[it]) == 0:
				total.erase(it)
	return out


# ---------------------------------------------------------------------------
# Input (routed here by the game while active)
# ---------------------------------------------------------------------------
func _ground(screen: Vector2) -> Variant:
	var d: Vector3 = game.cam.project_ray_normal(screen)
	if d.y > -0.04:
		return null   # at the horizon or above it: no ground under the finger
	var h: Vector3 = game._screen_to_ground(screen)
	var n: float = game.N
	return Vector2(clampf(h.x, 0.3, n - 0.3), clampf(h.z, 0.3, n - 0.3))


func _end_screen(which: String) -> Variant:
	var p := a if which == "a" else b
	var yy := a_y if which == "a" else b_y
	var p3 := Vector3(p.x, yy + 0.12, p.y)
	if game.cam.is_position_behind(p3):
		return null
	return game.cam.unproject_position(p3)


func _handle_dist(screen: Vector2, which: String) -> float:
	var sp = _end_screen(which)
	return INF if sp == null else (sp as Vector2).distance_to(screen)


func touch_down(screen: Vector2) -> void:
	multi = false
	_moved = 0.0
	_down = screen
	drag = "pending"
	if phase == "edit":
		var ha := _handle_dist(screen, "a")
		var hb := _handle_dist(screen, "b")
		if minf(ha, hb) < HANDLE_PX:
			drag = "a" if ha <= hb else "b"
			_saved = _snapshot()
		elif not _on_free_port(screen):
			drag = "pan"   # a drag that starts on a free port draws a new belt instead


## A second finger joined: that gesture is for the camera, so undo what this one started.
func second_finger() -> void:
	if multi:
		return
	multi = true
	if phase == "drawing":
		_discard()
	elif drag == "a" or drag == "b":
		_restore(_saved)
		_recompute()
	drag = ""


func touch_drag(screen: Vector2, rel: Vector2) -> void:
	if multi or drag == "":
		return
	_moved += rel.length()
	if drag == "pan":
		game.target += game._pan_by(rel)
		return
	if _moved < 6.0:
		return
	if drag == "pending":
		var g0 = _ground(_down)
		if g0 == null:
			drag = ""
			return
		if phase == "edit":
			_discard()
		_start_draw(g0)
		game._tick()   # a belt begins
		_feel_len = int(length_of(pts))
	var g = _ground(screen)
	if g != null:
		var was_link = a_link if drag == "a" else b_link
		_move_end(drag, g)
		_feel(was_link, a_link if drag == "a" else b_link)


## Haptics while drawing: a firm tick when an end clicks onto a port, a light
## one for every whole tile the belt grows or shrinks.
var _feel_len := 0


func _feel(was, now) -> void:
	var latched: bool = now != null and (was == null or was["id"] != now["id"] or was["port"] != now["port"])
	if latched:
		game._tick_strong()
	var L := int(length_of(pts)) if pts.size() > 1 else 0
	if L != _feel_len:
		_feel_len = L
		if not latched:
			game._tick()


func touch_up(screen: Vector2) -> void:
	if multi:
		return
	var was := drag
	drag = ""
	if phase == "drawing":
		if pts.size() < 2 or length_of(pts) < MIN_LEN:
			_discard()
			game._toast("Drag a bit further to draw a belt")
			return
		phase = "edit"
		_refresh_ui()
		return
	if was == "a" or was == "b":
		_refresh_ui()
		return
	if _moved < 8.0:
		_tap(screen)


func _tap(screen: Vector2) -> void:
	if phase == "edit":
		if options.size() > 1 and _near_preview(screen):
			flip_corner()
		return
	var g = _ground(screen)
	if g == null:
		return
	var s := _snap_end(g, "a")
	if s["link"] != null or s["from"] != null:
		game._toast("Drag from here to draw a belt")
	elif _near_taken(g, "out"):
		game._toast("That output already has a belt - tap the belt to remove it first")


## A free port (or loose belt end) under the finger, other than the ones this
## preview is already plugged into (a near-miss on a handle must not redraw).
func _on_free_port(screen: Vector2) -> bool:
	var g = _ground(screen)
	if g == null:
		return false
	var sa := _snap_end(g, "a")
	if sa["from"] != null and sa["from"] != a_from:
		return true
	if sa["link"] != null and not _same_link(sa["link"], a_link):
		return true
	var sb := _snap_end(g, "b")
	return sb["link"] != null and not _same_link(sb["link"], b_link)


static func _same_link(x, y) -> bool:
	return x != null and y != null and x["id"] == y["id"] and x["port"] == y["port"]


func _near_preview(screen: Vector2) -> bool:
	var prev = null
	for i in range(pts.size()):
		var p3: Vector3 = pts[i] + Vector3(0, 0.1, 0)
		if game.cam.is_position_behind(p3):
			prev = null
			continue
		var sp: Vector2 = game.cam.unproject_position(p3)
		if prev != null and Geometry2D.get_closest_point_to_segment(screen, prev, sp).distance_to(screen) < 22.0:
			return true
		if sp.distance_to(screen) < 22.0:
			return true
		prev = sp
	return false


func _process(_dt: float) -> void:
	if active and phase != "idle":
		overlay.queue_redraw()


# ---------------------------------------------------------------------------
# UI
# ---------------------------------------------------------------------------
func _refresh_ui() -> void:
	if bar == null:
		return
	var shown := phase != "idle"
	build_btn.visible = shown
	flip_btn.visible = phase == "edit" and options.size() > 1
	build_btn.get_meta("icon").queue_redraw()
	close_btn.get_meta("icon").queue_redraw()
	hint.text = game.say(_hint_text())
	overlay.queue_redraw()


func _hint_text() -> String:
	if phase == "idle":
		var any := false
		for e in game.placed:
			var ports: Array = game.ports_of(e)
			for i in range(ports.size()):
				if ports[i]["kind"] == "out" and not game.port_taken(e, i):
					any = true
		if any or not loose_ends().is_empty():
			return "Drag from a green ring to where the belt goes"
		return "Drag anywhere to draw a belt"
	if pts.size() < 2:
		return "Keep dragging"
	if state == 2:
		return why
	if phase == "drawing":
		if not b_merge.is_empty():
			return "Joins that belt - lift your finger"
		if not a_split.is_empty():
			return "Branches off that belt - lift your finger to check it"
		return "Plugs into that input - lift your finger" if b_link != null else "Lift your finger to check it"
	var price: String = (" - costs " + game.factory.cost_text(cost)) if not cost.is_empty() else ""
	if state == 1:
		if not clears.is_empty():
			return "Clears %s%s" % [game._clear_summary(clears), price]
		return "Crosses something - you can still build it" + price
	if not a_split.is_empty() or not b_merge.is_empty():
		return ("A splitter shares the belt between both ways" if not a_split.is_empty() else "A merger joins this belt onto that one") + price
	return "Adjust the round ends, then tap the check" + price


func _build_ui() -> void:
	# end handles are drawn, not buttons, so a finger on one still counts for pinch/twist
	overlay = Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	overlay.draw.connect(_draw_handles)
	overlay.visible = false
	game.ui.add_child(overlay)
	var bp: Array = game._bar_panel()
	bar = bp[0]
	var row: HBoxContainer = bp[1]
	close_btn = game._round_button(44, _ic_close, func():
		if phase == "idle":
			end()
		else:
			_discard())
	row.add_child(close_btn)
	snap_btn = Button.new()
	snap_btn.text = "Square"
	snap_btn.focus_mode = Control.FOCUS_NONE
	snap_btn.custom_minimum_size = Vector2(86, 44)
	game._btn_text(snap_btn)
	snap_btn.button_down.connect(game._tick)
	for st in ["normal", "hover", "pressed"]:
		snap_btn.add_theme_stylebox_override(st, game._soft(Color(1, 1, 1, 0.85), 22))
	snap_btn.pressed.connect(func():
		square = not square
		snap_btn.text = "Square" if square else "Curved"
		if phase != "idle":
			_recompute())
	row.add_child(snap_btn)
	flip_btn = game._round_button(44, _ic_flip, flip_corner)
	row.add_child(flip_btn)
	build_btn = game._round_button(52, _ic_build, build)
	row.add_child(build_btn)
	hint = game._t("hint")
	hint.anchor_right = 1.0
	hint.anchor_top = 1.0
	hint.anchor_bottom = 1.0
	hint.offset_top = -(game.BAR_TOP + 26)
	hint.offset_bottom = -(game.BAR_TOP + 6)
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_outline_color", Color(1, 1, 1, 0.9))
	hint.add_theme_constant_override("outline_size", 6)
	hint.visible = false
	game.ui.add_child(hint)
	_refresh_ui()


func _draw_handles() -> void:
	if not active or phase == "idle":
		return
	for which in ["a", "b"]:
		if which == "b" and pts.size() < 2:
			continue
		var sp = _end_screen(which)
		if sp == null:
			continue
		var col := Color("#3fbf8f") if which == "a" else Color("#f0b429")
		var linked: bool = (a_link != null or a_from != null) if which == "a" else b_link != null
		var r := 15.0 if drag == which else 12.0
		overlay.draw_circle(sp, r + 3.0, Color(0.1, 0.2, 0.2, 0.18))
		overlay.draw_circle(sp, r, Color(1, 1, 1, 0.95))
		overlay.draw_arc(sp, r - 1.5, 0.0, TAU, 28, col, 3.0, true)
		overlay.draw_circle(sp, r * 0.42, col if linked else col.lightened(0.5))


func _ic_close(ci: Control, c: Vector2, r: float) -> void:
	if phase == "idle":
		game.placer._ic_x(ci, c, r)
		return
	# discard the preview: a small bin
	game.placer._ic_trash(ci, c, r)


func _ic_build(ci: Control, c: Vector2, r: float) -> void:
	var cols := [Color("#3aa58f"), Color("#e0a92e"), Color("#b8c0c0")]
	var col: Color = cols[state] if phase == "edit" else Color("#b8c0c0")
	ci.draw_polyline(PackedVector2Array([c + Vector2(-r * 0.7, 0), c + Vector2(-r * 0.15, r * 0.55), c + Vector2(r * 0.8, -r * 0.55)]), col, r * 0.3, true)


func _ic_flip(ci: Control, c: Vector2, r: float) -> void:
	# two corner shapes between the same two dots: the faint one is what you flip to
	var ink := Color("#3d6a6a")
	var faint := Color(0.24, 0.42, 0.42, 0.35)
	var p0 := c + Vector2(-r * 0.6, r * 0.55)
	var p1 := c + Vector2(r * 0.6, -r * 0.55)
	ci.draw_polyline(PackedVector2Array([p0, c + Vector2(-r * 0.6, -r * 0.55), p1]), faint, r * 0.18, true)
	ci.draw_polyline(PackedVector2Array([p0, c + Vector2(r * 0.6, r * 0.55), p1]), ink, r * 0.22, true)
	ci.draw_circle(p0, r * 0.2, Color("#3fbf8f"))
	ci.draw_circle(p1, r * 0.2, Color("#f0b429"))


func _near_taken(p: Vector2, want: String) -> bool:
	for e in game.placed:
		var ports: Array = game.ports_of(e)
		for i in range(ports.size()):
			if ports[i]["kind"] == want and game.port_taken(e, i) and (ports[i]["pos"] as Vector2).distance_to(p) < SNAP_PORT:
				return true
	return false
