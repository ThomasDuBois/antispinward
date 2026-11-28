extends RefCounted
## A carryable crate: a SpinBody with floor friction. Its mass is CRATE_MASS (player = 1.0), which is
## what makes it light to throw and gives the thrower recoil in mid-air.

const PolarGrid = preload("res://scripts/polar_grid.gd")
const SpinBody = preload("res://scripts/spin_body.gd")

const MASS := 0.25
const FRICTION_MU := 1.2

const RESPAWN_TIME := 2.0         # s after a crate is destroyed before a new one appears at its home

var body: SpinBody
var held := false
var mass := MASS                  # light 0.25 (the default), medium 0.5, heavy 1.0: heavier ones are bigger
var home := Vector2.ZERO          # where it came from, and where a new one appears
var rope = null                   # the rope tied to this crate (RopeCtl) or null: see rope_ctl.gd
var sleeping := false             # at rest on the floor in a steady spin: not simulated until something wakes it (the spin changes, a hit, a gate moves)
var _still := 0.0
var supported := false            # resting on another crate (set by collide): it gets floor friction too
var dead := false                 # destroyed (it touched spikes): not drawn, not touched, until it comes back
var _dead_t := 0.0


func _init(g: PolarGrid, p: Vector2, m := MASS) -> void:
	mass = m
	var half := 10.0 * clampf(sqrt(m / MASS), 1.0, 2.0)
	body = SpinBody.new(g, p, Vector2(half, half))
	body.step_height = 0.0
	home = p


## A crate that touches spikes is destroyed; a new one appears at its home after RESPAWN_TIME (so a misthrown crate is never lost).
func destroy() -> void:
	dead = true
	_dead_t = 0.0
	held = false


func respawn() -> void:
	body.pos = home
	body.vel = Vector2.ZERO
	dead = false
	held = false
	if rope != null:
		if rope.held:
			rope.sync_tip()
		else:
			rope.place()


func wake() -> void:
	sleeping = false
	_still = 0.0


func tick(dt: float, w0: float, w1: float) -> void:
	if sleeping:
		if w0 == w1 and not held and not dead and body.vel.length() < 12.0:
			return
		wake()
	if dead:
		_dead_t += dt
		if _dead_t >= RESPAWN_TIME:
			respawn()
		return
	if held:
		return
	if rope != null:
		if not rope.awake:
			return                                  # (it sleeps with its rope)
		if rope.held:
			body.vel += rope.tip_imp / mass         # (the player's substeps advanced the rope: its pull on us)
			rope.tip_imp = Vector2.ZERO
	var sd := dt / 2.0
	for i in 2:
		if rope != null and not rope.held:
			rope.substep_tip(sd, lerpf(w0, w1, i / 2.0), lerpf(w0, w1, (i + 1) / 2.0))
		if body.on_floor or supported:
			var right := body.right_axis()
			var vt := body.vel.dot(right)
			var acc: float = body.contact_accel if body.on_floor else maxf(body.contact_accel, body.pos.length() * w1 * w1)
			var grip: float = body.floor_grip if body.on_floor else 1.0
			body.vel += right * (move_toward(vt, 0.0, FRICTION_MU * acc * grip * sd) - vt)
		body.step(sd, lerpf(w0, w1, i / 2.0), lerpf(w0, w1, (i + 1) / 2.0))
		if rope != null:
			rope.sync_tip()
	supported = false
	if body.touching_spike():
		destroy()
	elif rope == null and w0 == w1 and (body.on_floor or body.fl_since < 0.3) and body.vel.length() < 12.0:
		_still += dt
		sleeping = _still > 0.4
	else:
		_still = 0.0


const CONTACT_MU := 0.8        # friction between two crates (and so the stability of a tower)
const REST_SPEED := 120.0       # px/s: slower than this along the contact is resting, not a bounce
const STICK_SPEED := 40.0       # px/s: resting contacts slower than this along the surface do not slide at all
const BOUNCE := 0.2             # how much of the speed two crates in a collision give back

## Crates push each other: a pair that overlaps is moved apart along the shorter way out (the lighter one more) and trades momentum along that axis. A held or
## destroyed crate takes no part. Call once per tick after the crates have moved.
static func collide(list: Array) -> void:
	for i in list.size():
		var a = list[i]
		if a.dead:
			continue
		if a.held:
			for j in list.size():                                   # a crate in the hand wakes the sleepers it is near (they may have stood on it, or it hits them)
				var o = list[j]
				if j != i and o.sleeping and a.body.pos.distance_squared_to(o.body.pos) < 6400.0:
					o.wake()
			continue
		for j in range(i + 1, list.size()):
			var b = list[j]
			if b.held or b.dead:
				continue
			var d: Vector2 = b.body.pos - a.body.pos
			if d.length_squared() > 4900.0:
				continue
			var right: Vector2 = a.body.right_axis()
			var up: Vector2 = a.body.up_axis()
			var dx := d.dot(right)
			var dy := d.dot(up)
			var ox: float = a.body.half.x + b.body.half.x - absf(dx)
			var oy: float = a.body.half.y + b.body.half.y - absf(dy)
			if ox <= 0.0 or oy <= 0.0:
				continue
			var n: Vector2 = right * signf(dx if dx != 0.0 else 1.0) if ox < oy else up * signf(dy if dy != 0.0 else 1.0)
			var pen := minf(ox, oy)
			var ma: float = a.mass
			var mb: float = b.mass
			a.body.pos -= n * pen * (mb / (ma + mb))
			b.body.pos += n * pen * (ma / (ma + mb))
			var vrel: float = (b.body.vel - a.body.vel).dot(n)
			if vrel < -3.0 or pen > 2.0:
				a.wake()                                                          # (a real hit wakes both; the settling of a resting stack does not)
				b.wake()
			var invm: float = 1.0 / ma + 1.0 / mb
			if absf(n.dot(up)) > 0.7:                                             # one on top of the other: the upper one stands on the lower
				if n.dot(up) > 0.0:
					b.supported = true
				else:
					a.supported = true
			var jn := 0.0
			if vrel < 0.0:
				var bounce := BOUNCE if vrel < -REST_SPEED else 0.0                # (a crate at rest on another does not jitter)
				jn = -(1.0 + bounce) * vrel / invm
				a.body.vel -= n * (jn / ma)
				b.body.vel += n * (jn / mb)
			var t: Vector2 = n.rotated(PI / 2.0)                                  # friction between them along the contact
			var vt: float = (b.body.vel - a.body.vel).dot(t)
			var jt: float = clampf(-vt / invm, -CONTACT_MU * jn, CONTACT_MU * jn)
			if absf(vrel) < REST_SPEED and absf(vt) < STICK_SPEED:
				jt = -vt / invm                                                    # resting and barely sliding: it sticks
			a.body.vel -= t * (jt / ma)
			b.body.vel += t * (jt / mb)
