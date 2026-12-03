extends RefCounted
## Player movement rules on top of SpinBody: acceleration/friction limited by traction (which scales
## with how hard the floor is pressing on you), coyote time, jump buffering, variable jump height and
## ladders. No Node dependencies, so it is testable headless.

const PolarGrid = preload("res://scripts/polar_grid.gd")
const SpinBody = preload("res://scripts/spin_body.gd")
const CrateCtl = preload("res://scripts/crate_ctl.gd")
const RopeCtl = preload("res://scripts/rope_ctl.gd")
const Intent = preload("res://scripts/intent.gd")
const MoveParams = preload("res://scripts/move_params.gd")
const Legs = preload("res://scripts/legs.gd")

const RUN_SPEED := 320.0
## Pumping a swing: left and right push you sideways along the arc (a real person shifts their weight). The push is a fraction of the gravity here and falls
## off with the rope's length (a long swing is pumped more slowly).
const PUMP_G := 0.18
const PUMP_REF := 150.0         # px: the pump is at full strength on a rope this short or shorter
const ORIENT_DELAY := 0.05      # a normal force this long (s) turns you to the surface
const ORIENT_GAP := 0.06         # s: a break in the support shorter than this does not turn you back to down
const ORIENT_RELEASE := 25.0    # 1/s: how fast you turn back to "down" in the air
const RUN_REFERENCE_MULT := 1.8 # the run speed multiplier (the Run power uses the same number)
## The legs (legs.gd) push along whatever surface holds you: floor, slope, curve or wall, one rule. The stumble speed is 1.5 x a full run:
## faster than that you stumble and slide (feet first, on your back) until slower than a full run.
const STUMBLE_SPEED := RUN_SPEED * RUN_REFERENCE_MULT * 1.5
const STAND_SPEED := RUN_SPEED * RUN_REFERENCE_MULT
const LADDER_GRAB_MAX_SPEED := 450.0   # flying past a pole faster than this you do not grab it
const JUMP_SPEED := 560.0
const MICRO_START := 0.2        # the first micro-jump's size, as a fraction of a full jump (after that, the last one you set)
const MICRO_TURN := 1.6         # rad/s: left/right turn the aim while Ctrl is held
const MICRO_POWER_RATE := 0.5   # 1/s: up/down change the size
const JUMP_CUT := 0.45
const CLIMB_SPEED := 220.0
const COYOTE := 0.10
const JUMP_BUFFER := 0.12
const GRAB_LOCK := 0.25
const CLIMB_WIDTH := 0.4        # hitbox width factor while on a ladder
const SUBSTEPS := 2
const PLAYER_MASS := 1.0
const THROW_FACTOR := 1.1       # the thrown object's delta-v, as a multiple of the jump delta-v
const THROW_DEFAULT_ANGLE := deg_to_rad(30.0)
## A throw gives the object and the arm behind it the same energy: the object leaves at sqrt(2 E / (ARM_MASS + m)). E is set so that the light crate
## (1/4) keeps the old throw speed (616 px/s); heavier crates leave slower (1/2: 502, a full-mass one: 390) and push you back harder (momentum m v).
const ARM_MASS := 0.25
const THROW_ENERGY := 0.5 * (ARM_MASS + 0.25) * (560.0 * THROW_FACTOR) * (560.0 * THROW_FACTOR)


static func throw_speed(m: float) -> float:
	return sqrt(2.0 * THROW_ENERGY / (ARM_MASS + m))
const REACH_X := 16.0
const REACH_UP := 22.0

var body: SpinBody
var coyote := 0.0
var buffer := 0.0
var grab_lock := 0.0
var climbing := false
var jumping := false
var micro_on := false             # Ctrl is held: the other controls rest, left/right turn the aim, up/down set the size, and letting go jumps
var micro_charge := MICRO_START   # 0..1: the size of the micro-jump as a fraction of a full jump
var micro_angle := 0.0            # its direction: radians from straight up, toward the right
var facing := 1.0
var carried: CrateCtl = null
var abilities: Array = []         # Ability objects (see abilities/ability.gd); shared with Powers in the game
var impact := 0.0                 # speed of the latest landing, until Entities has shown it (see take_impact)
var wall_mode := false           # standing on a steep surface (a wall) in the air; derived from the contact, for the readers of the old flag
var wall_dir := 0                 # +1 the wall is on the right, -1 on the left
var rope: RopeCtl = null          # the rope in your hands (see rope_ctl.gd): it pulls on you; F lets go; a jump does not
var legs := Legs.new()           # the leg spring and the push along the surface
var sliding := false              # stumbled or slipping: sliding on the back feet first, keys do nothing (see legs.gd); mirrors legs.sliding
## Orientation: with a normal force for more than an instant (ORIENT_DELAY) the body is turned to stand on that surface (suddenly: a ramp or a
## curve is followed exactly); without one it turns quickly back to "down" (the local up). tilt is the rotation from the local up, radians
## (clockwise positive on screen); contact_n is the last floor normal in the local axes (x right, y up): jumps push along it.
var tilt := 0.0
var contact_n := Vector2(0.0, 1.0)
var _contact_time := 0.0
var _lost_time := 0.0
var _jump_dir := Vector2.ZERO
var _move_y := 0.0
var recoil_dv := Vector2.ZERO    # velocity change from blaster/throw recoil (and the jump cut when you let go of jump early) since the last tick began (for the force arrows)
var spawns: Array = []            # things abilities want created this tick, e.g. {"kind": "bullet", "pos", "vel"}
var mp := MoveParams.new()
var _was_on_floor := false
var throw_flash := 0.0          # >0 for a moment after a throw (animation)


func _init(b: SpinBody, abilities_in: Array = []) -> void:
	body = b
	abilities = abilities_in


## The latest landing speed, once (0 if none since the last call).
func take_impact() -> float:
	var v := impact
	impact = 0.0
	return v


## The ability with this id (active or not), or null.
func ab(id: String):
	for a in abilities:
		if a.id == id:
			return a
	return null


func _emit(event: String, data := {}) -> void:
	for a in abilities:
		if a.active():
			a.on_event(self, event, data)


## move_x: +1 = right (against the spin at the bottom of the screen), move_y: +1 = up toward the hub.
## Convenience for tests and simple callers; the game builds an Intent and calls tick_intent.
func tick(dt: float, move_x: float, move_y: float, jump_pressed: bool, jump_held: bool,
		w0: float, w1: float, run := false) -> void:
	var it := Intent.new()
	it.move = Vector2(move_x, move_y)
	it.jump_pressed = jump_pressed
	it.jump_held = jump_held
	it.run = run
	tick_intent(dt, it, w0, w1)


func tick_intent(dt: float, intent: Intent, w0: float, w1: float) -> void:
	var move_x := intent.move.x
	var move_y := intent.move.y
	var jump_pressed := intent.jump_pressed
	var jump_held := intent.jump_held
	mp = MoveParams.new()
	mp.speed_mult = body.grid.walk_scale
	mp.jump_mult = body.grid.jump_scale
	recoil_dv = Vector2.ZERO
	for a in abilities:
		if a.active():
			a.modify_move(self, intent, mp)
	_check_stumble()
	sliding = legs.sliding                     # (decided before anything else: a jump is ignored while sliding)
	buffer = JUMP_BUFFER if jump_pressed and not sliding else maxf(buffer - dt, 0.0)
	coyote = COYOTE if body.on_floor else maxf(coyote - dt, 0.0)
	grab_lock = maxf(grab_lock - dt, 0.0)
	throw_flash = maxf(throw_flash - dt, 0.0)
	if absf(move_x) > 0.1:
		facing = signf(move_x)
	var up := body.up_axis()
	var right := body.right_axis()

	# Micro-jump: hold Ctrl and the other controls rest: left/right turn the aim, up/down set the size (a fraction of a full jump); letting go jumps that
	# way, from any surface you are touching (a floor, a wall, the ceiling).
	if intent.micro and not climbing:
		micro_on = true
		micro_angle = wrapf(micro_angle + intent.move.x * MICRO_TURN * dt, -PI, PI)
		micro_charge = clampf(micro_charge + intent.move.y * MICRO_POWER_RATE * dt, 0.0, 1.0)
		move_x = 0.0
		move_y = 0.0
		buffer = 0.0
		intent.fire = false
		intent.run = false
	elif micro_on:
		micro_on = false
		if micro_touching() and micro_charge > 0.02:
			var jd2 := (right * sin(micro_angle) + up * cos(micro_angle)).normalized()
			body.vel += jd2 * jump_speed() * micro_charge
			jumping = false
			body.on_floor = false
			body.contact_since = 10.0
			body.fl_since = 10.0
			body.wl_since = 10.0
			_emit("jump")

	# Ladder grab / release.
	if not climbing:
		if grab_lock <= 0.0 and not sliding and body.touching_ladder() and body.vel.length() < LADDER_GRAB_MAX_SPEED \
				and (move_y > 0.5 or (move_y < -0.5 and not body.on_floor)):
			climbing = true
			jumping = false
			body.vel = Vector2.ZERO
			body.half_scale_x = CLIMB_WIDTH
			_snap_to_ladder()
		elif grab_lock <= 0.0 and not sliding and move_y < -0.5 and body.on_floor and body.grid.ladder_cap_at(body.pos + body.down_axis() * (body.half.y + 2.0)):
			# standing on top of a pole and pushing down: start climbing down
			var li := body.grid.ladder_at(body.pos + body.down_axis() * (body.half.y + 6.0))
			if li >= 0:
				var pdir := Vector2.from_angle(body.grid.ladders[li]["ang"])
				climbing = true
				jumping = false
				body.caps_solid = false
				body.vel = Vector2.ZERO
				body.half_scale_x = CLIMB_WIDTH
				body.pos = pdir * (float(body.grid.ladders[li]["r_lo"]) + 4.0)
	else:
		if not body.touching_ladder():
			climbing = false
		elif absf(move_x) > 0.5:
			climbing = false
			grab_lock = GRAB_LOCK
			body.vel = right * move_x * RUN_SPEED * 0.5
		elif move_y < -0.5 and body.on_floor:
			climbing = false

	# Jumping.
	if climbing:
		if buffer > 0.0:
			climbing = false
			grab_lock = GRAB_LOCK
			buffer = 0.0
			jumping = true
			body.vel = right * move_x * RUN_SPEED * 0.6 + up * jump_speed() * 0.7
			_emit("jump")
	elif buffer > 0.0 and not sliding and (body.on_floor or coyote > 0.0 or _on_steep_surface()):
		var jn: Vector2 = (right * contact_n.x + up * contact_n.y).normalized()       # push off the surface you stand on
		if not (body.on_floor or coyote > 0.0):
			jn = right * body.wl_n.x + up * body.wl_n.y                                 # (a wall pressed on by Coriolis, say)
		var vn := body.vel.dot(jn)
		if vn < jump_speed():
			body.vel += jn * (jump_speed() - vn)
		_jump_dir = jn
		jumping = true
		buffer = 0.0
		coyote = 0.0
		body.on_floor = false
		body.contact_since = 10.0                     # you left the surface: no more push from it
		body.fl_since = 10.0
		body.wl_since = 10.0
		_emit("jump")
	if jumping:
		var jd := _jump_dir if _jump_dir != Vector2.ZERO else up
		var vu2 := body.vel.dot(jd)
		if vu2 <= 0.0:
			jumping = false
		elif not jump_held:
			var cut: Vector2 = -jd * vu2 * (1.0 - JUMP_CUT)
			body.vel += cut
			recoil_dv += cut                      # (an impulse from the suit, not the floor: the force arrows show it with the recoil)
			jumping = false

	if not climbing:
		body.half_scale_x = 1.0
	body.caps_solid = not climbing                       # (you climb up through the top of a pole and then stand on it)
	for a in abilities:
		if a.active():
			a.pre_move(self, intent, dt)
	_move_y = move_y
	wall_mode = _on_steep_surface() and not body.on_floor
	wall_dir = (1 if body.wl_n.x < 0.0 else -1) if wall_mode else 0
	var speed := RUN_SPEED * mp.speed_mult
	var sd := dt / SUBSTEPS
	for i in SUBSTEPS:
		var a := lerpf(w0, w1, float(i) / SUBSTEPS)
		var b := lerpf(w0, w1, float(i + 1) / SUBSTEPS)
		if climbing:
			_climb_substep(sd, move_y)
		else:
			_move_substep(sd, Vector2(move_x, move_y), speed, a, b)
	if body.on_floor and not _was_on_floor:
		impact = body.air_peak
		body.air_peak = 0.0
		_emit("land", {"speed": impact})
	_was_on_floor = body.on_floor
	_update_orientation(dt)


## The micro-jump's aim as a vector in the local axes (x right, y up).
func micro_aim() -> Vector2:
	return Vector2(sin(micro_angle), cos(micro_angle))


## Is the body against something (so that it can push off): on a floor, or a block touching it on any side?
func micro_touching() -> bool:
	if body.on_floor or body.in_contact():
		return true
	var up := body.up_axis()
	var right := body.right_axis()
	var gx := body.eff_half_x() + 3.0
	var gy := body.half.y + 3.0
	for o in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1), Vector2(1, 1), Vector2(-1, 1), Vector2(1, -1), Vector2(-1, -1)]:
		if body.grid.is_solid_at(body.pos + right * o.x * gx + up * o.y * gy):
			return true
	return false


func _update_orientation(dt: float) -> void:
	var n := Vector2(0.0, 1.0)
	var touching := false
	var sup := {} if climbing else body.support()
	if not sup.is_empty():
		var wn: Vector2 = sup["n"]
		n = Vector2(wn.dot(body.right_axis()), wn.dot(body.up_axis()))
		touching = true
	if body.on_floor and not climbing:
		contact_n = body.floor_normal_local()                 # (what a jump pushes off: the floor, never a wall you lean on)
	# (a gap of a few steps between two supports, as when a curve gets too steep to count as a floor, does not undo the turn)
	_lost_time = 0.0 if touching else _lost_time + dt
	if touching:
		_contact_time += dt
	elif _lost_time > ORIENT_GAP:
		_contact_time = 0.0
	if touching and _contact_time >= ORIENT_DELAY:
		tilt = atan2(n.x, n.y)
	elif _lost_time > ORIENT_GAP or _contact_time < ORIENT_DELAY:
		tilt = lerp_angle(tilt, 0.0, 1.0 - exp(-ORIENT_RELEASE * dt))


func _climb_substep(sd: float, move_y: float) -> void:
	var up := body.up_axis()
	var vy := move_y * CLIMB_SPEED
	if vy > 0.0 and not body.grid.is_ladder_at(body.pos + up * (vy * sd + 1.0)):
		vy = 0.0
		if move_y > 0.5:
			# the top of the pole: up and over, to stand on it (its cap is level with the platform beside it)
			var li := body.grid.ladder_at(body.pos)
			if li >= 0:
				var pdir := Vector2.from_angle(body.grid.ladders[li]["ang"])
				var np := pdir * (float(body.grid.ladders[li]["r_lo"]) - body.half.y - 0.5)
				body.caps_solid = true
				if not body.overlaps(np):
					body.pos = np
					body.vel = Vector2.ZERO
					climbing = false
					grab_lock = GRAB_LOCK
					body.half_scale_x = 1.0
	body.vel = up * vy
	body.move_kinematic(body.vel * sd, sd)


## The surface you are in contact with, or {} (in the air, on a ladder, under a ceiling): its normal n and tangent t (world axes; t points
## to the right on floor-like surfaces and up on wall-like ones), the normal acceleration N and the grip.
## Pressed onto a wall hard enough to stand on it (see SpinBody.WALL_PRESS_MIN), with no floor under you.
func _on_steep_surface() -> bool:
	if climbing:
		return false
	var sup := body.support()
	return not sup.is_empty() and (sup["n"] as Vector2).dot(body.up_axis()) < 0.5


## The surface the legs work on, or {}: the support, once it has turned you to it (floors at once, a wall after ORIENT_DELAY).
func _oriented_support() -> Dictionary:
	if climbing:
		return {}
	var sup := body.support()
	if sup.is_empty():
		return {}
	if (sup["n"] as Vector2).dot(body.up_axis()) < 0.5 and _contact_time < ORIENT_DELAY:
		return {}
	return sup


## The sideways pump while hanging from a rope.
func _pump(sd: float, input: Vector2) -> void:
	if absf(input.x) < 0.1:
		return
	var u := (body.pos - rope.anchor).normalized()
	var right := body.right_axis()
	var tang := right - u * right.dot(u)
	if tang.length() < 0.1:
		return
	var g_eff := body.pos.length() * body.omega * body.omega
	var l_a := (body.pos - rope.anchor).length()
	body.vel += tang.normalized() * (clampf(input.x, -1.0, 1.0) * PUMP_G * g_eff * clampf(PUMP_REF / maxf(l_a, 1.0), 0.2, 1.0) * sd)


## Too fast along the surface that holds you: you stumble now, before the keys (or a jump) can do anything.
func _check_stumble() -> void:
	var S := _oriented_support()
	if S.is_empty():
		return
	var n: Vector2 = S["n"]
	var t: Vector2 = body.right_axis() * n.dot(body.up_axis()) - body.up_axis() * n.dot(body.right_axis())
	if absf(body.vel.dot(t)) > STUMBLE_SPEED:
		legs.sliding = true


## One substep of walking, running, climbing a wall or slowing down: one rule along whatever surface holds you (legs.gd). left and right are the
## CHARACTER's: along the surface, in the direction its right hand points when it stands on it.
func _move_substep(sd: float, input: Vector2, speed: float, a: float, b: float) -> void:
	var S := _oriented_support()
	if not S.is_empty():
		var n: Vector2 = S["n"]
		var t: Vector2 = body.right_axis() * n.dot(body.up_axis()) - body.up_axis() * n.dot(body.right_axis())
		var s := body.vel.dot(t)
		var a_t := body.external_accel().dot(t)
		var v_des := clampf(input.x, -1.0, 1.0) * speed
		var s_new := legs.step(sd, s, v_des, a_t, float(S["N_raw"]), float(S["grip"]) * mp.traction_mult, mp.accel_mult * accel_scale(), STUMBLE_SPEED, STAND_SPEED)
		body.vel += t * (s_new - s)
		sliding = legs.sliding
	else:
		legs.settle(sd, 0.0)
	# Airborne: no steering. Once you leave the ground only a thrown crate, the blaster or thrusters can change your motion.
	if rope != null:
		rope.substep_held(sd, a, b, body, total_mass())
		if not body.on_floor:
			_pump(sd, input)
	body.step(sd, a, b)


func _snap_to_ladder() -> void:
	var i := body.grid.ladder_at(body.pos)
	if i < 0:
		return
	var dir := Vector2.from_angle(body.grid.ladders[i]["ang"])
	var np := dir * body.pos.dot(dir)             # onto the pole's centre line
	if not body.overlaps(np):
		body.pos = np


# ---- carrying and throwing ---------------------------------------------------------------------

func total_mass() -> float:
	return PLAYER_MASS + (carried.mass if carried != null else 0.0)


## Carrying adds mass: the same push (jump impulse, thrust) gives proportionally less speed
## (4/5 with a 1/4-mass crate).
func accel_scale() -> float:
	return PLAYER_MASS / total_mass()


func jump_speed() -> float:
	return JUMP_SPEED * accel_scale() * mp.jump_mult


func hand_pos(crate: CrateCtl) -> Vector2:
	return body.pos + body.up_axis() * (body.half.y + crate.body.half.y + 1.0)


func can_reach(crate: CrateCtl) -> bool:
	if crate.held or crate.dead or climbing:
		return false
	var d := crate.body.pos - body.pos
	return absf(d.dot(body.right_axis())) < body.half.x + crate.body.half.x + REACH_X \
		and d.dot(body.up_axis()) > -body.half.y - 4.0 and d.dot(body.up_axis()) < body.half.y + REACH_UP


## Pick a crate up over the head. Inelastic merge: momentum is conserved, so you and the crate
## continue at the mass-weighted average velocity.
func pickup(crate: CrateCtl) -> bool:
	if carried != null or not can_reach(crate) or crate.body.overlaps(hand_pos(crate)):
		return false
	body.vel = (PLAYER_MASS * body.vel + crate.mass * crate.body.vel) / (PLAYER_MASS + crate.mass)
	crate.held = true
	crate.wake()
	crate.body.vel = body.vel
	carried = crate
	return true


## Set it down in front of you.
func put_down() -> bool:
	if carried == null:
		return false
	var c := carried
	var down := body.down_axis()
	var level := down * (body.half.y - c.body.half.y - 0.5)
	var p := body.pos + body.right_axis() * facing * (body.half.x + c.body.half.x + 2.0) + level
	if c.body.overlaps(p):
		p = body.pos + level
	c.body.pos = p
	c.body.vel = body.vel
	c.held = false
	c.wake()
	carried = null
	return true


## Apply a push between the thrower and a thrown/fired mass. `d` is a unit direction; the object's
## delta-v is `dv`; the thrower gets the opposite impulse (conservation of momentum). Only while
## airborne: standing or climbing, the station takes the recoil. (The same call serves the blaster,
## whose ammunition has mass only for this calculation.)
func push_off(obj_mass: float, d: Vector2, dv: float) -> Vector2:
	var recoil := Vector2.ZERO
	if not body.on_floor and not climbing:
		recoil = -d * dv * (obj_mass / PLAYER_MASS)
		body.vel += recoil
		recoil_dv += recoil
		jumping = false
	return recoil


## Direction for a throw/shot. dir_in: x = right(+)/left(-), y = up(+)/down(-), each -1/0/1; (0,0)
## means "forward and 30 degrees up". Eight directions otherwise.
func aim(dir_in: Vector2) -> Vector2:
	var right := body.right_axis()
	var up := body.up_axis()
	if dir_in.length() < 0.5:
		return right * facing * cos(THROW_DEFAULT_ANGLE) + up * sin(THROW_DEFAULT_ANGLE)
	var n := dir_in.normalized()
	return right * n.x + up * n.y


func throw_crate(dir_in: Vector2) -> bool:
	if carried == null:
		return false
	var c := carried
	var d := aim(dir_in)
	var dv := throw_speed(c.mass)
	var p := hand_pos(c)
	c.body.pos = body.pos if c.body.overlaps(p) else p
	c.body.vel = body.vel + d * dv
	c.held = false
	c.wake()
	carried = null
	push_off(c.mass, d, dv)
	throw_flash = 0.25
	if dir_in.x != 0.0:
		facing = signf(dir_in.x)
	return true


## Fire the blaster once if the player has one (see abilities/blaster.gd).
func try_fire(dir_in: Vector2) -> Dictionary:
	var b = ab("blaster")
	return b.try_fire(self, dir_in) if b != null and b.active() else {}
