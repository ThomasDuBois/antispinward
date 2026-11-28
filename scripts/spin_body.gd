extends RefCounted
## A box that lives in the station's rotating frame and collides with the polar grid.
##
## Motion is integrated in the *inertial* frame for each small step (a straight line, which is exact),
## then rotated back by the station's rotation during the step. That reproduces centrifugal, Coriolis
## and Euler (spin-up) effects exactly, including while the spin rate changes. Collisions are then
## resolved in the body's local axes (right = tangential, up = toward the hub).

const PolarGrid = preload("res://scripts/polar_grid.gd")

const MAX_INC := 4.0        # largest collision-test increment, px
# Floor contact is debounced like a switch (hysteresis): within FLOOR_ON px of the floor you are
# on it, beyond FLOOR_OFF px you are airborne, and in between the state does not change. This stops
# on_floor flickering when you rest, run or hover right at the surface.
const FLOOR_ON := 0.5
const FLOOR_OFF := 2.0
const VERTICAL_SHRINK := 0.99
const PROBE_SHRINK := 0.95
const SIDE_CLEARANCE := 0.08  # sideways moves are tested with the bottom row raised this much
## A surface contact counts as continuing for this long after the last touch (the debounce for "a normal force is acting").
const CONTACT_HOLD := 0.03
## While in contact the velocity turns with the surface (a normal force does no work) as long as the surface direction changes by less than
## this per step (a smooth curve); a bigger change is an impact: the part of the velocity into the surface is lost.
const SMOOTH_TURN_MAX := 0.35
## Time constant (s) of the measured contact acceleration (the "weight" the surface supplies: gravity, Coriolis, thrusters, anything that presses).
const CONTACT_TAU := 0.08
## Faster than this (px/s) into a ramp you do not step onto it, you hit it (stepping would just lift you and lose the speed).
const FAST_RAMP := 500.0

var grid: PolarGrid
var pos := Vector2.ZERO     # station-frame position
var vel := Vector2.ZERO     # velocity relative to the station
var half := Vector2(10.0, 22.0)   # half extents along (right, up)
var half_scale_x := 1.0     # <1 narrows the hitbox (used while climbing a ladder)
var step_height := 31.0     # obstacles up to this tall are stepped over when on the floor
var ghost := false          # no collisions at all (the tip of a rope ignores everything): it just moves in the rotating frame
var on_floor := false
var blocked := false        # set when the last step ran into something
var omega := 0.0           # the station's spin at the last step (rad/s)
var caps_solid := true      # the tops of poles are floors (not while climbing: you climb up through them, see PlayerCtl)
var bridges: Array = []     # ropes you can stand on (RopeCtl with walkable), set by Entities
var bridge_mass := 1.0      # the mass the bridge carries when this body stands on it
var _bridge_d := -1.0
var omega_dot := 0.0       # how fast it was changing over that step (rad/s^2): the Euler force
var normal_accel := 0.0     # = contact_accel while on the floor (kept for readers of the old name)
var contact_accel := 0.0    # recent acceleration the contact (floor, ramp, wall) supplies along its normal: what presses you into it. Friction scales with it
var contact_grip := 1.0     # grip of the surface of the latest contact (ice < 1)
var floor_grip := 1.0       # grip of the surface underfoot (ice < 1)
var last_impact := 0.0      # speed (px/s) of the most recent landing
var air_peak := 0.0         # the hardest hit of the surface (floor or ramp) since the last landing was reported
var side_accel := 0.0       # recent push into a wall at the side (Coriolis, a spring, the player leaning on it)
var wall_side := 0          # +1: touching a wall on the right, -1: on the left (kept ~0.1 s after contact), 0: none
var ang_base := -1.0         # angular half-width of the box (radians), see overlaps
var _wall_age := 1.0
var contact_normal := Vector2.UP    # world direction of the latest surface contact (a floor, a curve, a wall), see note_contact
var contact_since := 10.0           # seconds since that contact
var _step_hit := -1.0
var _probe_q := Vector2.INF   # where the latest ramp/curve normal was found (see note_contact)
# Contacts are kept apart by kind, because leaning on a wall while standing touches both every step: "floor-like" (a floor or a slope up to
# 60 degrees) and "wall-like" (steeper). Each has its normal, the time since it was touched, its measured acceleration and its grip.
var fl_n := Vector2(0.0, 1.0)      # the normals of the floor-like and wall-like contacts, in the local axes (x right, y up)
var fl_since := 10.0
var fl_accel := 0.0
var fl_grip := 1.0
var wl_n := Vector2(0.0, 1.0)
var wl_since := 10.0
var wl_accel := 0.0
var wl_grip := 1.0
var fl_raw := 0.0      # the pressing acceleration of the latest step
var wl_raw := 0.0
var _fl_hit := -1.0
var _wl_hit := -1.0       # the normal speed lost to the latest contact this step (-1: no contact), see note_contact
var _floor_hit_speed := -1.0
var _side_hit_speed := -1.0


func _init(g: PolarGrid, p: Vector2, h := Vector2(10.0, 22.0)) -> void:
	grid = g
	pos = p
	half = h


# ---- local axes -----------------------------------------------------------------------------

static func down_dir(p: Vector2) -> Vector2:
	return p.normalized() if p.length_squared() > 1e-6 else Vector2.DOWN


func down_axis() -> Vector2:
	return down_dir(pos)


func up_axis() -> Vector2:
	return -down_dir(pos)


func right_axis() -> Vector2:
	var d := down_dir(pos)
	return Vector2(d.y, -d.x)


static func _perp(p: Vector2) -> Vector2:
	return Vector2(-p.y, p.x)


# ---- collision queries ----------------------------------------------------------------------

## The box is a polar rectangle: its sides are radial lines and its top/bottom are arcs, exactly like
## the grid's cell edges. (A straight-sided box wedges against radial walls: moving toward the hub
## squeezes the converging wall into its upper corners, so you could not jump while touching a wall.)
## `shrink` < 1 narrows the box slightly; vertical moves use it so that sliding along a wall never
## counts as touching it (moving toward the hub widens the box's angular footprint by ~0.01 px).
## `lift` raises only the bottom row of samples: sideways moves use it so the curve of the hull under
## the feet never reads as a wall, without pushing the head into a ceiling.
## The box's angular half-width is `ang_base` (set while standing: its width at the floor's radius) and stays the same while airborne
## or sliding along a wall, so a body does not widen as it climbs toward the hub and wedge itself into a tall radial wall.
func overlaps(p: Vector2, shrink := 1.0, lift := 0.0) -> bool:
	var r := maxf(p.length(), 1.0)
	var a := p.angle()
	var ha := ang_base * half_scale_x if ang_base > 0.0 else half.x * half_scale_x / r
	var caps := caps_solid and not grid.ladders.is_empty()
	for ix in 3:
		var dir := Vector2.from_angle(a - (ix - 1) * ha * shrink)   # right = decreasing angle
		for iy in 5:
			var rr := r - (iy - 2) * 0.5 * half.y                                   # up = toward the hub
			if iy == 0:
				rr -= lift
			if grid.is_solid_at(dir * rr) or (caps and grid.ladder_cap_at(dir * rr)):
				return true
	return false


## Is any part of the body (feet, middle, upper body, left to right) inside a spike cell?
func touching_spike() -> bool:
	var r := right_axis()
	var u := up_axis()
	for sx in [-0.8, 0.0, 0.8]:
		for sy in [-0.85, -0.2, 0.9]:          # feet, middle, head
			if grid.is_spike_at(pos + r * half.x * sx + u * half.y * sy):
				return true
	return false


func touching_ladder() -> bool:
	var up := up_axis()
	return grid.is_ladder_at(pos) \
		or grid.is_ladder_at(pos + up * half.y * 0.5) \
		or grid.is_ladder_at(pos - up * half.y * 0.5)


# ---- stepping -------------------------------------------------------------------------------

## Advance one step of length dt while the station's spin goes from w0 to w1 (rad/s).
func step(dt: float, w0: float, w1: float) -> void:
	_unstick()
	var old := pos
	omega = w1
	omega_dot = (w1 - w0) / maxf(dt, 1e-6)
	var vin := vel + w0 * _perp(old)                 # velocity in the inertial frame
	var newp := (old + vin * dt).rotated(-0.5 * (w0 + w1) * dt)
	vel = vin.rotated(-0.5 * (w0 + w1) * dt) - w1 * _perp(newp)
	if ghost:
		pos = newp
		return
	_chamber_push(old, dt)
	_floor_hit_speed = -1.0
	_side_hit_speed = -1.0
	_step_hit = -1.0
	_fl_hit = -1.0
	_wl_hit = -1.0
	blocked = false
	_move(newp - old)
	_bridge_support(dt)
	_update_floor(dt)


## A soft bridge (a walkable rope) under the feet holds the body up like a floor that moves: the feet are put on the rope, the speed into it (relative to it) is lost, and
## the impulse that took is handed to the rope. Counts as a floor contact (walking, jumping, friction work as usual).
func _bridge_support(dt: float) -> void:
	_bridge_d = -1.0
	if bridges.is_empty():
		return
	var up := up_axis()
	var right := right_axis()
	var feet := pos - up * half.y
	for r in bridges:
		var h: Dictionary = r.surface_below(feet, right, up)
		if h.is_empty():
			continue
		var nrm: Vector2 = h["n"]
		var vrel := vel - (h["v"] as Vector2)
		if vrel.dot(nrm) > 60.0:
			continue                                   # (leaving it: a jump)
		if float(h["y"]) > 0.0:
			pos += up * float(h["y"])
		var vn := vrel.dot(nrm)
		var hit := 0.0
		if vn < 0.0:
			# a collision of the body with the rope's two nodes there that does not bounce: both end up with the same speed along the normal (momentum is kept)
			var t: float = h["t"]
			var w: float = ((1.0 - t) * (1.0 - t) + t * t) / r.node_mass()
			var jimp: float = -vn / (1.0 / bridge_mass + w)
			vel += nrm * (jimp / bridge_mass)
			r.add_impulse(int(h["i"]), t, -nrm * jimp)
			hit = -vn
		note_contact(nrm, hit)
		fl_grip = 1.0
		contact_grip = 1.0
		_bridge_d = 0.0
		return


## An acceleration chamber pushes whatever is inside along its arrow, drawing on its capacitor: it only starts when the capacitor is full, and
## drains by the energy it gives (work = force x speed along the arrow). Empty, it stops and refills (grid.tick_chambers).
func _chamber_push(p: Vector2, dt: float) -> void:
	var ci := grid.chamber_at(p)
	if ci < 0:
		return
	var ch: Dictionary = grid.chambers[ci]
	if not ch["active"] and float(ch["charge"]) >= 1.0:
		ch["active"] = true
	if not ch["active"]:
		return
	var dirw := right_axis() * float(ch["dir"])
	if ch.has("angle"):                                   # a launcher: along its angle from the route direction (xdir: -1 = left), up from the floor
		dirw = right_axis() * (float(ch["xdir"]) * cos(float(ch["angle"]))) + up_axis() * sin(float(ch["angle"]))
	vel += dirw * (float(ch["accel"]) * dt)
	var work: float = float(ch["accel"]) * dt * maxf(vel.dot(dirw), 0.0)       # energy per unit mass handed over this step
	ch["charge"] = maxf(float(ch["charge"]) - work / float(ch["capacity"]), 0.0)
	ch["drew"] = true
	if float(ch["charge"]) <= 0.0:
		ch["active"] = false


## Move without applying spin dynamics (used for ladder climbing, which is attached to the station).
func move_kinematic(delta: Vector2, dt: float) -> void:
	_unstick()
	_step_hit = -1.0
	_fl_hit = -1.0
	_wl_hit = -1.0
	_floor_hit_speed = -1.0
	_move(delta)
	_update_floor(dt)


## The box's actual half-width in px at the current radius (it can differ from half.x while airborne, see overlaps).
func eff_half_x() -> float:
	var r := maxf(pos.length(), 1.0)
	return (ang_base * half_scale_x * r) if ang_base > 0.0 else half.x * half_scale_x


func _move(delta: Vector2) -> void:
	var up := up_axis()
	var hx := eff_half_x()
	var right := right_axis()
	var rhs := delta.dot(right)
	if _move_axis(right, rhs, on_floor, up, SIDE_CLEARANCE, 1.0):
		blocked = true
		var sgn := signf(rhs)
		var n := _ramp_normal_world(_side_probes(right * sgn, hx, up))
		if n != Vector2.ZERO:
			var hit_s := _slide(n)
			note_contact(n, hit_s, _probe_q)
		else:
			note_contact(-right * sgn, absf(vel.dot(right)))
			_side_hit_speed = absf(vel.dot(right))
			wall_side = int(sgn)
			_wall_age = 0.0
			vel -= right * vel.dot(right)
	var dy := delta.dot(up)
	if _move_axis(up, dy, false, up, 0.0, VERTICAL_SHRINK):
		blocked = true
		var vu := vel.dot(up)
		var n2 := Vector2.ZERO
		if dy < 0.0:
			var pts := []
			for depth in [1.5, 5.0]:                  # (the deeper row finds a curve that only the very corner of the feet touches)
				var fy: Vector2 = pos - up * (half.y + depth)
				pts.append_array([fy, fy + right * hx * 0.7, fy - right * hx * 0.7, fy + right * hx * 0.97, fy - right * hx * 0.97])
			n2 = _ramp_normal_world(pts)
		else:
			n2 = _ramp_normal_world([pos + up * (half.y + 1.5), pos + up * (half.y + 1.5) + right * hx * 0.7])
		if n2 != Vector2.ZERO:
			var hit := _slide(n2)
			if dy < 0.0:
				_floor_hit_speed = hit
			note_contact(n2, hit, _probe_q)
		else:
			if dy < 0.0:
				note_contact(up, maxf(-vu, 0.0))
				_floor_hit_speed = maxf(-vu, 0.0)
			if dy >= 0.0:
				note_contact(-up, maxf(vu, 0.0))                 # a head against the roof: a glancing blow
			vel -= up * vu


## Would an object at rest in the station at this spot be pushed INTO the surface (a floor under it) or kept off it (a surface facing away from
## the hub, which it would drift away from)? Contacts that would push it away are glancing blows: they stop the motion into the surface and
## nothing else. The rest are sustained: something presses you onto the surface, so it can hold you up, give friction and turn you to it.
## A surface the object would only slide along (a radial wall) counts as sustained.
const SUSTAIN_TOL := 0.15
## A wall-like contact (steeper than 60 degrees) only counts as something to stand on when pressed this hard (px/s^2): a brush while jumping past it
## is not a grip.
const WALL_PRESS_MIN := 1100.0


func is_sustained(n: Vector2) -> bool:
	var a_stat := pos * omega * omega               # what a station-stationary object feels here: the centrifugal acceleration
	return n.dot(a_stat) <= SUSTAIN_TOL * a_stat.length() or a_stat.length() < 1.0


func note_contact(n: Vector2, hit := 0.0, q := Vector2.INF) -> void:
	contact_normal = n
	contact_since = 0.0
	_step_hit = hit
	if not is_sustained(n):
		return                                       # a glancing blow
	var ext := lerpf(eff_half_x(), half.y, absf(n.dot(up_axis())))        # how far the body reaches toward the surface
	contact_grip = grid.grip_at(q) if q != Vector2.INF else grid.grip_at(pos - n * (ext + 2.0))
	var nl := Vector2(n.dot(right_axis()), n.dot(up_axis()))          # (kept in the local axes: they turn as you move around the station)
	if n.dot(up_axis()) >= 0.5:
		fl_n = nl
		fl_since = 0.0
		fl_grip = contact_grip
		_fl_hit = hit
	else:
		wl_n = nl
		wl_since = 0.0
		wl_grip = contact_grip
		_wl_hit = hit


## The sustained contact that holds you up or that you lean on, as {n, N, N_raw, grip}: a floor-like contact if there is one (standing next to a
## wall is standing on the floor, and your own push into the wall is no support), else a wall-like contact pressed on hard enough
## (Coriolis, a spring, thrusters). N is the smoothed pressing
## acceleration, N_raw the last step's (the legs smooth it: see legs.gd). {} if there is none right now.
func support() -> Dictionary:
	var fl_ok := fl_since < CONTACT_HOLD or (on_floor and fl_since < 0.25)       # (resting on a slope touches only every few steps)
	var wl_ok := wl_since < CONTACT_HOLD and wl_accel >= WALL_PRESS_MIN
	if fl_ok:
		return {"n": right_axis() * fl_n.x + up_axis() * fl_n.y, "N": fl_accel, "N_raw": fl_raw, "grip": fl_grip}
	if wl_ok:
		return {"n": right_axis() * wl_n.x + up_axis() * wl_n.y, "N": wl_accel, "N_raw": wl_raw, "grip": wl_grip}
	return {}


## The acceleration of the station frame on a body here, from the spin alone (centrifugal, Coriolis and the Euler force while the spin changes):
## the "gravity" that is not a contact.
func external_accel() -> Vector2:
	return pos * omega * omega - 2.0 * omega * _perp(vel) - omega_dot * _perp(pos)


## A normal force acts on the body right now (it touched a surface in the last few steps): see PlayerCtl._update_orientation.
func in_contact() -> bool:
	return contact_since < CONTACT_HOLD


## The surface normal under the feet in the player's local axes (x right, y up): (0, 1) on a flat floor, tilted on a ramp or a curve (the
## average over a few probes just under the feet).
func floor_normal_local() -> Vector2:
	var up := up_axis()
	var right := right_axis()
	var hx := eff_half_x()
	var sum := Vector2.ZERO
	var n := 0
	for ox in [0.0, -0.6, 0.6]:
		var q: Vector2 = pos - up * (half.y + 2.0) + right * hx * ox
		var nl: Vector2 = grid.ramp_normal_at(q)
		if nl != Vector2.ZERO:
			sum += nl
			n += 1
	if n == 0:
		return Vector2(0.0, 1.0)
	return (sum / n + Vector2(0.0, 0.0)).normalized()


## Where to look for a ramp or curve that blocked a sideways move: just beyond the leading edge, from the feet (a curve's low start is only
## a pixel or two high) up to mid-body.
func _side_probes(dir: Vector2, hx: float, up: Vector2) -> Array:
	var pts := []
	for off in [1.5, 4.0]:
		for h in [half.y + 1.0, half.y - 0.5, half.y - 3.0, half.y * 0.5, 0.0]:
			pts.append(pos + dir * (hx + off) - up * h)
	return pts


## Contact with a surface of outward normal n (world axes). In sustained contact the velocity first turns with the surface as its direction
## changes (a normal force does no work, so a curve conserves your speed: no tuning), then the part still going into the surface is removed.
## A new contact, or a sudden change of direction, is an impact and loses the part into the surface (inelastic). Returns the speed that
## went into the surface.
func _slide(n: Vector2) -> float:
	if in_contact():
		var dth := contact_normal.angle_to(n)
		if absf(dth) < SMOOTH_TURN_MAX:
			vel = vel.rotated(dth)
	var vn := vel.dot(n)
	if vn >= 0.0:
		return 0.0
	vel -= n * vn
	return -vn


func _ramp_normal_world(points: Array) -> Vector2:
	_probe_q = Vector2.INF
	for q in points:
		var n: Vector2 = grid.ramp_normal_at(q)
		if n != Vector2.ZERO:
			_probe_q = q                                  # a point inside that ramp or curve: its grip is the surface's grip
			return right_axis() * n.x + up_axis() * n.y
	return Vector2.ZERO


## Returns true if blocked.
func _move_axis(axis: Vector2, dist: float, allow_step: bool, up: Vector2, lift: float, shrink: float) -> bool:
	if absf(dist) < 1e-7:
		return false
	var d := axis * signf(dist)
	var remaining := absf(dist)
	while remaining > 0.0:
		var inc := minf(remaining, MAX_INC)
		var np := pos + d * inc
		if not overlaps(np, shrink, lift):
			pos = np
			if lift > 0.0 and overlaps(pos):
				pos += up * lift      # tolerated micro-overlap under the feet: nudge back out
			remaining -= inc
			continue
		if allow_step and not (absf(vel.dot(axis)) > FAST_RAMP and _ramp_normal_world(_side_probes(d, eff_half_x(), up)) != Vector2.ZERO):
			var rise := _step_lift(np, up)
			if rise >= 0.0:
				pos = np + up * rise
				remaining -= inc
				continue
		var lo := 0.0
		var hi := inc
		for i in 8:
			var mid := 0.5 * (lo + hi)
			if overlaps(pos + d * mid, shrink, lift):
				hi = mid
			else:
				lo = mid
		pos += d * lo
		if lift > 0.0 and overlaps(pos):
			pos += up * lift
		return true
	return false


## Smallest lift (<= step_height) that clears the obstacle at np, or -1 if there is none.
func _step_lift(np: Vector2, up: Vector2) -> float:
	if overlaps(np + up * step_height) or overlaps(pos + up * step_height):
		return -1.0
	var lo := 0.0
	var hi := step_height
	for i in 8:
		var mid := 0.5 * (lo + hi)
		if overlaps(np + up * mid):
			lo = mid
		else:
			hi = mid
	return hi + 0.05


## Distance from the feet down to the floor, in px (a bit over FLOOR_OFF means "far").
func floor_distance() -> float:
	var down := down_axis()
	# the probes are a little narrower than the body (PROBE_SHRINK): rubbing a wall at the side must not read as floor
	if not overlaps(pos + down * (FLOOR_OFF + 0.01), PROBE_SHRINK):
		return FLOOR_OFF + 1.0
	if overlaps(pos, PROBE_SHRINK):
		return 0.0
	var lo := 0.0
	var hi := FLOOR_OFF + 0.01
	for i in 7:
		var mid := 0.5 * (lo + hi)
		if overlaps(pos + down * mid, PROBE_SHRINK):
			hi = mid
		else:
			lo = mid
	return hi


func _update_floor(dt: float) -> void:
	var down := down_axis()
	if vel.dot(-down) >= 30.0:
		on_floor = false                            # leaving the ground (a jump): no waiting
	else:
		var d := floor_distance() if _bridge_d < 0.0 else 0.0
		if d <= FLOOR_ON:
			on_floor = true
		elif d > FLOOR_OFF:
			on_floor = false
	if on_floor:
		floor_grip = grid.grip_at(pos + down * (half.y + 2.0))
		var ab := half.x / maxf(pos.length(), 1.0)
		if ang_base < 0.0 or absf(ab - ang_base) > 0.002 * ang_base:       # (not every tiny change of radius: the width would jitter at a wall)
			ang_base = ab
	elif ang_base < 0.0 or _wall_age > 0.25:          # in the air, away from walls: the box is half.x wide in px where it is
		ang_base = half.x / maxf(pos.length(), 1.0)
	contact_since += dt
	fl_since += dt
	wl_since += dt
	var ka := 1.0 - exp(-dt / CONTACT_TAU)
	fl_accel = lerpf(fl_accel, minf(maxf(_fl_hit, 0.0) / dt, 20000.0), ka)
	wl_accel = lerpf(wl_accel, minf(maxf(_wl_hit, 0.0) / dt, 20000.0), ka)
	fl_raw = minf(maxf(_fl_hit, 0.0) / dt, 20000.0)
	wl_raw = minf(maxf(_wl_hit, 0.0) / dt, 20000.0)
	contact_accel = lerpf(contact_accel, minf(maxf(_step_hit, 0.0) / dt, 20000.0), ka)
	normal_accel = contact_accel
	if _side_hit_speed >= 0.0:
		side_accel = lerpf(side_accel, minf(_side_hit_speed / dt, 8000.0), 0.3)
	else:
		side_accel = lerpf(side_accel, 0.0, 0.3)
		_wall_age += dt
		if _wall_age > 0.1:
			wall_side = 0
	if _floor_hit_speed >= 20.0:
		last_impact = _floor_hit_speed
		air_peak = maxf(air_peak, _floor_hit_speed)


func _unstick() -> void:
	if not overlaps(pos, VERTICAL_SHRINK):
		if overlaps(pos):                              # a sliver (less than 1% of the width) into a wall: ease out of it
			var r0 := right_axis()
			for k in [0.05, 0.1, 0.2, 0.4]:
				for sgn in [1.0, -1.0]:
					var np: Vector2 = pos + r0 * (k * sgn)
					if not overlaps(np):
						pos = np
						return
		return
	# Usually the body is only a sliver into a wall at its side (the polar walls are radial, the box is straight):
	# step sideways out of it. Lifting it instead would carry it up the whole wall, one tick after another.
	var right := right_axis()
	for k in range(1, 13):
		for sgn in [1.0, -1.0]:
			var np: Vector2 = pos + right * (k * sgn)
			if not overlaps(np, VERTICAL_SHRINK):
				pos = np
				return
	var up := up_axis()
	for i in 80:
		pos += up
		if not overlaps(pos, VERTICAL_SHRINK):
			return
