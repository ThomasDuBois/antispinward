extends RefCounted
## A rope: a chain of `segments` equal pieces joined at point masses (nodes). Each piece is a spring that pulls only when stretched (a rope can be shorter than its
## base length only by going slack), so a loose rope sags, curls and carries waves; the rope is drawn through its nodes. One end is a pin at the centre of a round
## anchor block (free to swivel); the other end hangs free, or is pinned at a second anchor (a string).
##
## Parameters: base length L, spring coefficient k (the stiffness of the whole rope: acceleration per px of stretch for a mass of 1), total mass, and `decay` (the
## time constant, in seconds, of the slowest wave on the rope: the string's fundamental). Every piece has stiffness k N and the nodes have mass M / N, so the rope's
## behaviour does not depend on how many pieces it is cut into (more pieces = a finer string, and more work: the cost grows as N squared).
##
## Integration: the nodes are moved in the INERTIAL frame, where nothing (centrifugal, Coriolis, Euler) acts on them and only the springs and the anchors matter, with a
## second-order symplectic scheme (kick-drift-kick leapfrog: no energy drift) and as many micro steps as the stiffest piece needs (steps shorter than 1.2 / its natural
## frequency). The anchors move on their circles. Damping is of two kinds, both measured against the rotating frame so that a rope hanging at rest feels nothing:
##   - a viscosity between neighbouring nodes (force D (v[i+1] - 2 v[i] + v[i-1]); the decay of a wave grows with the square of its frequency, so the fundamental lasts
##     longest, as in a real string; D = 2 N M / (pi^2 decay) makes the rope independent of N),
##   - a light drag against the air, which turns with the station.
##
## A player can grab a rope at a node. The node then follows the player and carries the player's mass: the two pieces on either side of it pull on the player when
## stretched (the hold splits the rope in two, as before). Letting go frees the node with the player's velocity.
##
## The nodes collide with the level's blocks (a point against the cells: it stops on the surface it hit and slides along it with a little friction), so a rope lies on
## a roof, drapes over an edge and folds round a corner. They do not collide with each other, with their own anchor block or with the player or crates. A rope can start
## folded up (all its nodes in the anchor block): it falls out of the block the first time it is simulated and settles on whatever is underneath.

const PolarGrid = preload("res://scripts/polar_grid.gd")

const REACH := 18.0             # px from the rope within which a player can grab it (besides half the player's width)
## In the browser build ropes are made of at most this many pieces (the heavy part of the game); 0 = no cap. Set to something else to try the web build on the desktop.
static var max_segments := 8 if OS.has_feature("web") else 0
const MAX_MICRO := 160          # most micro steps in one step
const DEFAULT_MASS := 0.1       # of the whole rope, in units of the player's mass
const OMEGA_STEP := 1.2         # the micro step is at most this over the highest natural frequency
const CONTACT_FRICTION := 10.0  # 1/s: the tangential speed a node loses on a surface it rests on (per second)

var grid: PolarGrid
var folded := false             # starts folded up in its anchor block (it falls out on the first steps) instead of hanging straight
var collide := true             # the nodes collide with the blocks
var anchor: Vector2
var anchor2 := Vector2.ZERO
var two_ended := false
var length: float
var k: float
var n: int
var mass: float
var decay: float
var held := false
var s := 0.5                    # the hold, as a fraction along the rope from the first anchor
var node := -1                  # the held node
var strain := 0.0               # the most stretched piece, as a fraction of its base length (for drawing)
var extra_drag := 0.0           # (while settling)
var tip_crate = null            # a CrateCtl tied to the free end (it is the end's mass; a crate resting on a ledge holds the rope up)
var awake := true               # (set each frame: a rope far from the player sleeps, and so does its crate)
var tip_imp := Vector2.ZERO     # the rope's impulse on the tip crate while the player's own substeps advanced it (the crate takes it on its next tick)
var drag := 0.5                 # 1/s: the rope against the air (turning with the station)

var px := PackedFloat64Array()  # positions in the rotating frame (the station), at the end of each step
var py := PackedFloat64Array()
var vx := PackedFloat64Array()
var vy := PackedFloat64Array()

var _l0: float                  # base length of one piece
var _kseg: float
var _m: float                   # mass of a node
var _damp: float                # D
var _hmax: float                # the longest micro step that is stable and accurate
# work arrays (inertial frame)
var _X := PackedFloat64Array()
var _Y := PackedFloat64Array()
var _VX := PackedFloat64Array()
var _VY := PackedFloat64Array()
var _FX := PackedFloat64Array()
var _FY := PackedFloat64Array()
var _RX := PackedFloat64Array()
var _RY := PackedFloat64Array()
var _IM := PackedFloat64Array() # 1 / mass per node (0 = pinned)
var _tip_on := false            # this advance has the tip pinned to a body (the tip crate): its position, velocity (rotating frame), mass
var _tp := Vector2.ZERO
var _tv := Vector2.ZERO
var _tm := 1.0
var _pin2 := -1
var _pin1 := -1
var _own_cells: Array[int] = []   # the cells of the rope's own anchors: not obstacles for it
var _QX := PackedFloat64Array()   # the nodes' positions in the rotating frame at the end of the last micro step (collisions)
var _QY := PackedFloat64Array()
## A rope on a track: the anchor is a trolley running round the station on its circle (the anchor's radius). Pulling the rope sideways sets it off toward the
## puller for `track_time` seconds at `track_speed` px/s (getting up to speed and stopping in a split second), then it stops until the rope has been let go and grabbed again.
## A retracting rope (an elevator): while it is held its base length shrinks at `retract_speed` px/s down to `retract_min`, pulling the holder up toward the anchor; let
## go and it grows back to its full length. 0 = an ordinary rope.
var retract_speed := 0.0
var retract_min := 0.0
var length_full := 0.0
## A rope you can stand on (a soft bridge): the player's feet rest on its segments (see SpinBody._bridge_support), which carry the player's weight: the impulses
## handed to add_impulse are applied to the nodes at the start of the next step.
var walkable := false
var _jx := PackedFloat64Array()
var _jy := PackedFloat64Array()
var track_time := 0.0           # 0 = an ordinary fixed anchor
var track_speed := 0.0
var track_ease := 0.12         # s: the trolley gets up to speed (and stops) in this time: a hard jerk on the rope
var track_w := 0.0              # the trolley's angular speed now, in the rotating frame (rad/s)
var _tl := 0.0
var _tage := 0.0
var _tdir := 0.0
var _armed := true
var _nc := PackedByteArray()      # per node: 1 = nothing near it this step, so no collision tests
var resting := false             # a free rope that has come to rest in a steady spin is not simulated until something wakes it
var _rest_t := 0.0
var _imp2 := Vector2.ZERO       # the impulse on that body (rotating frame)


func _init(_grid: PolarGrid, anchor_pos: Vector2, length_px: float, k_coef: float, segments := 16, rope_mass := DEFAULT_MASS, decay_s := 1.5, anchor_end := Vector2.INF, start_folded := false) -> void:
	grid = _grid
	folded = start_folded
	anchor = anchor_pos
	length = length_px
	length_full = length_px
	k = k_coef
	n = maxi(segments, 2)
	if max_segments > 0:
		n = mini(n, maxi(max_segments, 2))
	mass = rope_mass
	decay = decay_s
	if anchor_end.x < 1e17:
		two_ended = true
		anchor2 = anchor_end
	_l0 = length / n
	_kseg = k * n
	_m = mass / n
	_damp = 2.0 * n * mass / (PI * PI * maxf(decay, 0.05))
	var w_k := 2.0 * sqrt(_kseg / _m)
	var w_d := 4.0 * _damp / _m + 2.0 * (drag + 6.0)
	_hmax = minf(OMEGA_STEP / w_k, 1.5 / w_d)
	px.resize(n + 1)
	py.resize(n + 1)
	vx.resize(n + 1)
	vy.resize(n + 1)
	_X.resize(n + 1)
	_Y.resize(n + 1)
	_VX.resize(n + 1)
	_VY.resize(n + 1)
	_FX.resize(n + 1)
	_FY.resize(n + 1)
	_RX.resize(n + 1)
	_RY.resize(n + 1)
	_IM.resize(n + 1)
	_QX.resize(n + 1)
	_QY.resize(n + 1)
	_nc.resize(n + 1)
	_jx.resize(n + 1)
	_jy.resize(n + 1)
	_own_cells.append(grid.cell_index_at(anchor))
	if two_ended:
		_own_cells.append(grid.cell_index_at(anchor2))
	place()


## Put the rope at rest in its starting shape: hanging straight toward the rim from a single anchor, or between two anchors as a parabola that has the right length
## (straight when the anchors are farther apart than the rope is long).
func place() -> void:
	wake()
	held = false
	node = -1
	var end := anchor2 if two_ended else Vector2.INF
	if tip_crate != null and not two_ended:
		end = tip_crate.body.pos                    # the end lies on the crate: slack rope draped between the anchor and the crate
	if end.x < 1e17:
		var chord := end - anchor
		var d := maxf(chord.length(), 1e-3)
		var u := chord / d
		var down := ((anchor + end) * 0.5).normalized()
		var nrm := (down - u * down.dot(u)).normalized()
		var sag := sqrt(3.0 * d * maxf(length - d, 0.0) / 8.0)
		for i in n + 1:
			var t := float(i) / n
			var p := anchor + chord * t + nrm * (4.0 * sag * t * (1.0 - t))
			px[i] = p.x
			py[i] = p.y
	else:
		var dn := anchor.normalized()
		for i in n + 1:
			var p := anchor + dn * (0.0 if folded else length * float(i) / n)
			px[i] = p.x
			py[i] = p.y
	vx.fill(0.0)
	vy.fill(0.0)
	strain = 0.0


func reset() -> void:
	place()


## Let the rope sag and settle under the spin `omega` (with strong drag, off screen).
func settle(omega: float, seconds := 1.2) -> void:
	wake()
	extra_drag = 6.0
	var dt := 1.0 / 60.0
	var had_tip: bool = tip_crate != null and not two_ended
	if had_tip:                                          # (the tip crate holds the end still while it settles)
		two_ended = true
		anchor2 = tip_crate.body.pos
	for i in int(seconds / dt):
		_advance(dt, omega, omega)
	if had_tip:
		two_ended = false
		anchor2 = Vector2.ZERO
	extra_drag = 0.0
	for i in n + 1:
		vx[i] = 0.0
		vy[i] = 0.0


func tip_pos() -> Vector2:
	return Vector2(px[n], py[n])


func point(i: int) -> Vector2:
	return Vector2(px[i], py[i])


func points() -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in n + 1:
		out.append(Vector2(px[i], py[i]))
	return out


## Is q within `r` px of the rope (roughly)? Ropes far from the player are not simulated.
func near(q: Vector2, r: float) -> bool:
	var c := (anchor + anchor2) * 0.5 if two_ended else anchor
	return c.distance_to(q) < r + length


func distance_to(q: Vector2) -> float:
	var best := 1e18
	for i in n:
		var a := Vector2(px[i], py[i])
		var ab := Vector2(px[i + 1], py[i + 1]) - a
		var l2 := maxf(ab.length_squared(), 1e-9)
		var t := clampf((q - a).dot(ab) / l2, 0.0, 1.0)
		best = minf(best, (a + ab * t).distance_to(q))
	return best


## Is the rope's free end (a plain end: not at an anchor, not tied to a crate) within the player's reach?
func end_in_reach(pb) -> bool:
	return not held and not two_ended and not live_tip() and tip_pos().distance_to(pb.pos) <= REACH + pb.half.x


## Grab the rope at the node nearest the player, if the player's body touches the rope; the free end if that is within reach.
func try_grab(pb) -> bool:
	if held or distance_to(pb.pos) > REACH + pb.half.x:
		return false
	wake()
	if end_in_reach(pb):
		node = n
		s = 1.0
		held = true
		return true
	var best := 1
	var best_d := 1e18
	var last := n - 1 if (two_ended or live_tip()) else n
	for i in range(1, last + 1):
		var dd: float = (Vector2(px[i], py[i]) - pb.pos).length_squared()
		if dd < best_d:
			best_d = dd
			best = i
	node = best
	s = float(best) / n
	held = true
	return true


func release() -> void:
	wake()
	held = false
	node = -1


## One time step with nobody holding the rope.
func step_free(dt: float, w0: float, w1: float) -> void:
	if resting:
		if w0 == w1 and track_w == 0.0:
			return
		resting = false
	_advance(dt, w0, w1)
	if w0 == w1 and track_w == 0.0:
		var v2 := 0.0
		for i in range(1, n + 1):
			v2 = maxf(v2, vx[i] * vx[i] + vy[i] * vy[i])
		_rest_t = _rest_t + dt if v2 < 1.0 else 0.0
		resting = _rest_t > 0.5
	else:
		_rest_t = 0.0


## Run the trolley of a rope on a track (every physics tick, before the rope is stepped). pb: the player's body.
func track_update(dt: float, pb) -> void:
	if track_time <= 0.0:
		return
	if not held:
		_armed = true
	elif _armed and _tl <= 0.0:
		var t := Vector2(-anchor.y, anchor.x).normalized()
		var d: float = (pb.pos - anchor).dot(t)
		if absf(d) > 14.0:
			_tdir = signf(d)
			_tl = track_time
			_tage = 0.0
			_armed = false
	if _tl > 0.0:
		_tage += dt
		var ease_k := clampf(minf(_tage, _tl) / track_ease, 0.0, 1.0)
		track_w = _tdir * track_speed * ease_k / maxf(anchor.length(), 1.0)
		_tl -= dt
		wake()
	else:
		track_w = 0.0


## Shrink the rope while it is held, let it out again when it is not (every physics tick, before the rope is stepped).
func retract_update(dt: float) -> void:
	if retract_speed <= 0.0:
		return
	var target := retract_min if held else length_full
	var L := move_toward(length, target, retract_speed * dt)
	if L != length:
		length = L
		_l0 = L / n
		wake()


## The rope's surface under `feet`: the segment that crosses the vertical line through them (axes `right` and `up`) at a height within a few px of the feet.
## {} if none, else {y: how far above the feet the surface is, n: unit normal (up-ish), v: the surface's velocity there (rotating frame), i: the segment, t: where along it}.
func surface_below(feet: Vector2, right: Vector2, up: Vector2, below := 5.0, above := 14.0) -> Dictionary:
	var best := {}
	var best_d := 1e18
	for i in n:
		var d0 := Vector2(px[i], py[i]) - feet
		var d1 := Vector2(px[i + 1], py[i + 1]) - feet
		var x0 := d0.dot(right)
		var x1 := d1.dot(right)
		if (x0 > 0.0 and x1 > 0.0) or (x0 < 0.0 and x1 < 0.0) or x0 == x1:
			continue
		var t := x0 / (x0 - x1)
		var y := lerpf(d0.dot(up), d1.dot(up), t)
		if y < -below or y > above or absf(y) >= best_d:
			continue
		var sdir := (d1 - d0).normalized()
		var nrm := Vector2(-sdir.y, sdir.x)
		if nrm.dot(up) < 0.0:
			nrm = -nrm
		best_d = absf(y)
		best = {"y": y, "n": nrm, "v": Vector2(lerpf(vx[i], vx[i + 1], t), lerpf(vy[i], vy[i + 1], t)), "i": i, "t": t}
	return best


func node_mass() -> float:
	return _m


## An impulse (rotating-frame velocity change times mass) handed to the rope at segment i, a fraction t along it: shared between the two nodes, applied at the
## next step. Wakes the rope.
func add_impulse(i: int, t: float, j: Vector2) -> void:
	_jx[i] += j.x * (1.0 - t)
	_jy[i] += j.y * (1.0 - t)
	_jx[i + 1] += j.x * t
	_jy[i + 1] += j.y * t
	wake()


## Something touched the rope: simulate it again.
func wake() -> void:
	resting = false
	_rest_t = 0.0


## One substep with a player (mass pmass, state in pb) holding the rope: the pinned node is the player, free to move for this step, and the force on it changes the
## player's velocity. The caller then does the player's own step (with collisions).
func substep_held(sd: float, w0: float, w1: float, pb, pmass: float) -> void:
	_tip_on = live_tip() and node != n
	if _tip_on:
		_tp = tip_crate.body.pos
		_tv = tip_crate.body.vel
		_tm = tip_crate.mass
		_imp2 = Vector2.ZERO
	var imp := _advance(sd, w0, w1, node, pb.pos, pb.vel, pmass)
	if _tip_on:
		tip_imp += _imp2
		px[n] = _tp.x
		py[n] = _tp.y
		vx[n] = _tv.x
		vy[n] = _tv.y
	_tip_on = false
	pb.vel += imp / pmass
	px[node] = pb.pos.x
	py[node] = pb.pos.y
	vx[node] = pb.vel.x
	vy[node] = pb.vel.y


## Is there a tip crate that is loose (neither destroyed nor in the player's hands)?
func live_tip() -> bool:
	return tip_crate != null and not tip_crate.dead and not tip_crate.held


## One substep with nobody holding the rope and the tip crate loose: the tip is the crate, and the rope's impulse on it goes to the crate. The crate then steps (with
## its collisions) and calls sync_tip.
func substep_tip(sd: float, w0: float, w1: float) -> void:
	_tip_on = true
	_tp = tip_crate.body.pos
	_tv = tip_crate.body.vel
	_tm = tip_crate.mass
	_imp2 = Vector2.ZERO
	_advance(sd, w0, w1)
	_tip_on = false
	tip_crate.body.vel += _imp2 / tip_crate.mass


## The tip node is where the crate is.
func sync_tip() -> void:
	px[n] = tip_crate.body.pos.x
	py[n] = tip_crate.body.pos.y
	vx[n] = tip_crate.body.vel.x
	vy[n] = tip_crate.body.vel.y


## One time step with the player carrying the tip crate: the tip is held in the player's hand, and the rope pulls on the player (mass pmass, with the crate).
func step_carried(dt: float, w0: float, w1: float, pb, pmass: float) -> void:
	var sd := dt / 2.0
	for i in 2:
		_tip_on = true
		_tp = tip_crate.body.pos
		_tv = pb.vel
		_tm = pmass
		_imp2 = Vector2.ZERO
		_advance(sd, lerpf(w0, w1, i / 2.0), lerpf(w0, w1, (i + 1) / 2.0))
		_tip_on = false
		pb.vel += _imp2 / pmass
		px[n] = _tp.x
		py[n] = _tp.y
		vx[n] = pb.vel.x
		vy[n] = pb.vel.y


## Advance by dt while the station's spin goes from w0 to w1. If `pin` >= 0 that node is a body of mass pmass starting at (pp, pv) in the rotating frame, and the
## rope's impulse on it (rotating frame) is returned. Returns Vector2.ZERO otherwise.
func _advance(dt: float, w0: float, w1: float, pin := -1, pp := Vector2.ZERO, pv := Vector2.ZERO, pmass := 1.0) -> Vector2:
	var N := n
	var M := clampi(ceili(dt / _hmax), 1, MAX_MICRO)
	var h := dt / M
	var fixed_last := two_ended
	for i in range(1, (N if two_ended else N + 1)):
		if _jx[i] != 0.0 or _jy[i] != 0.0:
			vx[i] += _jx[i] / _m
			vy[i] += _jy[i] / _m
			_jx[i] = 0.0
			_jy[i] = 0.0
	# to the inertial frame (the frames coincide at the start of the step)
	for i in N + 1:
		_X[i] = px[i]
		_Y[i] = py[i]
		_VX[i] = vx[i] - w0 * py[i]
		_VY[i] = vy[i] + w0 * px[i]
		_IM[i] = 1.0 / _m
	_IM[0] = 0.0
	if fixed_last:
		_IM[N] = 0.0
	if pin >= 0:
		_X[pin] = pp.x
		_Y[pin] = pp.y
		_VX[pin] = pv.x - w0 * pp.y
		_VY[pin] = pv.y + w0 * pp.x
		_IM[pin] = 1.0 / pmass
	_pin1 = pin
	_pin2 = -1
	if collide:
		var lim := 0.5 * grid.tile
		for i in N + 1:
			var vv := sqrt(vx[i] * vx[i] + vy[i] * vy[i])
			_nc[i] = 1 if ((vv * 3.0 * dt + 4.0) < lim and not grid.near_solid(Vector2(px[i], py[i]))) else 0
	if _tip_on and not two_ended and pin != N:
		_pin2 = N
		_X[N] = _tp.x
		_Y[N] = _tp.y
		_VX[N] = _tv.x - w0 * _tp.y
		_VY[N] = _tv.y + w0 * _tp.x
		_IM[N] = 1.0 / _tm
	for i in N + 1:
		_QX[i] = px[i]
		_QY[i] = py[i]
	var imp := Vector2.ZERO
	var t := 0.0
	var dw := w1 - w0
	var phi := 0.0
	var wt := w0
	_pin_anchors(phi, wt)
	_forces(wt, pin)
	imp += _kick(0.5 * h, pin, phi)
	for m in M:
		for i in N + 1:
			var im := _IM[i]
			if im > 0.0:
				_X[i] += _VX[i] * h
				_Y[i] += _VY[i] * h
		t += h
		wt = w0 + dw * t / dt
		phi = w0 * t + 0.5 * dw * t * t / dt
		if collide:
			_collide(phi, wt, h)
		_pin_anchors(phi, wt, t)
		_forces(wt, pin)
		imp += _kick(h if m < M - 1 else 0.5 * h, pin, phi)
	# back to the rotating frame
	var c := cos(phi)
	var sn := sin(phi)
	var worst := 0.0
	for i in N + 1:
		var x := c * _X[i] + sn * _Y[i]                 # rotate by -phi
		var y := -sn * _X[i] + c * _Y[i]
		var wx := c * _VX[i] + sn * _VY[i]
		var wy := -sn * _VX[i] + c * _VY[i]
		px[i] = x
		py[i] = y
		vx[i] = wx + w1 * y                             # v_rot = V - w x P  (rotated), and (w x P) = w (-y, x)
		vy[i] = wy - w1 * x
	if two_ended:
		px[N] = anchor2.x
		py[N] = anchor2.y
		vx[N] = 0.0
		vy[N] = 0.0
	if track_w != 0.0:
		anchor = anchor.rotated(track_w * dt)
	px[0] = anchor.x
	py[0] = anchor.y
	vx[0] = -track_w * anchor.y
	vy[0] = track_w * anchor.x
	for i in N:
		var dx := px[i + 1] - px[i]
		var dy := py[i + 1] - py[i]
		worst = maxf(worst, sqrt(dx * dx + dy * dy) / _l0 - 1.0)
	strain = maxf(worst, 0.0)
	return imp


## Is the point q (rotating frame) clear for a rope node: not inside a block, except the rope's own anchor block?
func _clear(q: Vector2) -> bool:
	if not grid.is_solid_at(q):
		return true
	return grid.cell_index_at(q) in _own_cells


## The nodes against the blocks. A node that has moved into a block is put back on the surface it hit: first try keeping its old angle and its new radius (a wall of
## the block was in the way), then its new angle and old radius (the floor or the roof was), else the old place. Its velocity into the surface goes (against the station);
## resting on a floor or roof it also loses some of its sliding speed.
func _collide(phi: float, w: float, h: float) -> void:
	var c := cos(phi)
	var sn := sin(phi)
	for i in range(1, n + 1):
		if _IM[i] <= 0.0 or i == _pin1 or i == _pin2:
			_QX[i] = c * _X[i] + sn * _Y[i]
			_QY[i] = -sn * _X[i] + c * _Y[i]
			continue
		var q := Vector2(c * _X[i] + sn * _Y[i], -sn * _X[i] + c * _Y[i])
		if _nc[i] == 1 or _clear(q):
			_QX[i] = q.x
			_QY[i] = q.y
			continue
		var p0 := Vector2(_QX[i], _QY[i])
		if not _clear(p0):                             # (it was already inside a block, from its starting shape: let it find its own way out)
			_QX[i] = q.x
			_QY[i] = q.y
			continue
		var r0 := p0.length()
		var a0 := p0.angle()
		var r1 := q.length()
		var a1 := q.angle()
		var pa := Vector2.from_angle(a0) * r1          # the radius changed, the angle did not
		var pb := Vector2.from_angle(a1) * r0          # the angle changed, the radius did not
		var fa := _clear(pa)
		var fb := _clear(pb)
		var res := p0
		var wall := false                              # blocked sideways (a sector boundary)
		var deck := false                              # blocked radially (a floor or a roof)
		if fa and fb:
			if pa.distance_squared_to(q) <= pb.distance_squared_to(q):
				res = pa
				wall = true
			else:
				res = pb
				deck = true
		elif fa:
			res = pa
			wall = true
		elif fb:
			res = pb
			deck = true
		var er := res.normalized() if res.length() > 1e-6 else Vector2.RIGHT
		var et := Vector2(-er.y, er.x)
		var vrot := Vector2(c * _VX[i] + sn * _VY[i], -sn * _VX[i] + c * _VY[i])
		var vrel := vrot - w * Vector2(-res.y, res.x)
		var vr := vrel.dot(er)
		var vt := vrel.dot(et)
		if deck:
			vr = minf(vr, 0.0) if r1 > r0 else maxf(vr, 0.0)
			vt *= maxf(0.0, 1.0 - CONTACT_FRICTION * h)
		elif wall:
			var da := wrapf(a1 - a0, -PI, PI)
			vt = minf(vt, 0.0) if da > 0.0 else maxf(vt, 0.0)
			vr *= maxf(0.0, 1.0 - CONTACT_FRICTION * h)
		else:
			vr = 0.0
			vt = 0.0
		vrot = er * vr + et * vt + w * Vector2(-res.y, res.x)
		_X[i] = c * res.x - sn * res.y
		_Y[i] = sn * res.x + c * res.y
		_VX[i] = c * vrot.x - sn * vrot.y
		_VY[i] = sn * vrot.x + c * vrot.y
		_QX[i] = res.x
		_QY[i] = res.y


## The anchors are carried round by the station.
func _pin_anchors(phi: float, w: float, t := 0.0) -> void:
	var ph := phi + track_w * t                         # (a trolley on a track also runs round the station)
	var c := cos(ph)
	var sn := sin(ph)
	_X[0] = c * anchor.x - sn * anchor.y
	_Y[0] = sn * anchor.x + c * anchor.y
	_VX[0] = -(w + track_w) * _Y[0]
	_VY[0] = (w + track_w) * _X[0]
	c = cos(phi)
	sn = sin(phi)
	if two_ended:
		_X[n] = c * anchor2.x - sn * anchor2.y
		_Y[n] = sn * anchor2.x + c * anchor2.y
		_VX[n] = -w * _Y[n]
		_VY[n] = w * _X[n]


## The forces on all nodes (inertial frame) from the springs, the viscosity and the air drag. Velocities relative to the rotating frame: V - w x P = (VX + w Y, VY - w X).
func _forces(w: float, pin: int) -> void:
	var N := n
	var drag_c := (drag + extra_drag) * _m
	for i in N + 1:
		_FX[i] = 0.0
		_FY[i] = 0.0
		_RX[i] = _VX[i] + w * _Y[i]
		_RY[i] = _VY[i] - w * _X[i]
	var kseg := _kseg
	var l0 := _l0
	var dmp := _damp
	for i in N:
		var dx := _X[i + 1] - _X[i]
		var dy := _Y[i + 1] - _Y[i]
		var fx := dmp * (_RX[i + 1] - _RX[i])
		var fy := dmp * (_RY[i + 1] - _RY[i])
		var l2 := dx * dx + dy * dy
		if l2 > l0 * l0:
			var l := sqrt(l2)
			var f := kseg * (l - l0) / l
			fx += f * dx
			fy += f * dy
		_FX[i] += fx
		_FY[i] += fy
		_FX[i + 1] -= fx
		_FY[i + 1] -= fy
	for i in range(1, N):
		if i != pin:
			_FX[i] -= drag_c * _RX[i]
			_FY[i] -= drag_c * _RY[i]
	if not two_ended and pin != N and _pin2 != N:
		_FX[N] -= drag_c * _RX[N]
		_FY[N] -= drag_c * _RY[N]


## Kick every free node by a step `hk` of its force, and return the impulse on the pinned node (rotating frame).
func _kick(hk: float, pin: int, phi: float) -> Vector2:
	for i in n + 1:
		var im := _IM[i]
		if im > 0.0:
			_VX[i] += _FX[i] * im * hk
			_VY[i] += _FY[i] * im * hk
	var c := cos(phi)
	var sn := sin(phi)
	if _pin2 >= 0:
		_imp2 += Vector2(c * _FX[_pin2] + sn * _FY[_pin2], -sn * _FX[_pin2] + c * _FY[_pin2]) * hk
	if pin < 0:
		return Vector2.ZERO
	return Vector2(c * _FX[pin] + sn * _FY[pin], -sn * _FX[pin] + c * _FY[pin]) * hk
