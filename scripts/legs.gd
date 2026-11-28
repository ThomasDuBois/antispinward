extends RefCounted
## The legs: what lets the player push along a surface. No dependencies, so a bench can run them on a plain 1-D slope.
##
## Two things act together each step.
##  1. A spring-damper in the legs (compression x, 0 .. X_MAX_FRAC of the body height: about how far a head bobs). It is driven by the load
##     pressing the body onto the surface (the surface's normal acceleration, one noisy value per step), so it also smooths it. What the
##     surface can transmit is the spring force k x (the damper only settles it), and it saturates at full compression (the character does not keep compressing
##     under extreme load: a cheat that is also the fall-damage cheat). Legs that are fully extended can hardly push; they push harder the
##     more they are compressed.
##  2. The push along the surface: the player wants a speed v_des along it; the legs command a force toward it, limited by the
##     friction the surface can give (MU x grip x the spring's normal force) and by physiology (F0 scaled by the compression, and, when
##     speeding up, falling to nothing at the stumble speed: the effort goes into keeping up, not into propulsion).
## If even full friction cannot hold the load along the surface (a slope past atan MU, a wall nothing presses you onto), or you are faster than
## the stumble speed, you slip: you slide on your back, the keys do nothing and only kinetic friction acts, until you are slow enough and
## the surface is shallow enough to stand again.

const MU_S := 1.2               # static friction of boots (times the surface's grip)
const MU_K := 0.9               # kinetic friction (sliding)
const F0 := 7000.0              # the legs' push at full compression, px/s^2 (per unit mass)
const CAP_MIN := 0.25           # the share of it left with the legs fully extended
const X_MAX_FRAC := 0.03        # full compression, as a share of the body height (a head bobs 2-4%)
const N_FULL := 4000.0          # the load that compresses the legs fully, px/s^2 (about 3 g at the rim)
const ZETA := 1.0               # damping ratio of the legs: critical, so they settle to a balance point without bouncing
const LEG_MASS := 4.0           # effective mass on the spring: it averages the one-per-few-steps contact impulses (rest compression is steady to ~2%)
const SLIP_DELAY := 0.08        # s: the load must beat the friction this long before you slip
const MIN_SLIDE := 0.35         # s: once you have slipped you stay down at least this long (no flicker between sliding and standing)

var height := 44.0
var zeta := ZETA
var mass := LEG_MASS
var x := 0.0                    # compression, px
var xv := 0.0
var sliding := false
var _slip_t := 0.0
var _slid_for := 0.0


func x_max() -> float:
	return height * X_MAX_FRAC


func spring_k() -> float:
	return N_FULL / x_max()


func spring_c() -> float:
	return 2.0 * zeta * sqrt(spring_k() * mass)


## Advance the leg spring one step, loaded by n_raw (px/s^2 pressing the body onto the surface this step; 0 if nothing is).
func settle(dt: float, n_raw: float) -> void:
	xv += (n_raw - spring_k() * x - spring_c() * xv) / mass * dt
	x += xv * dt
	if x < 0.0:
		x = 0.0
		xv = maxf(xv, 0.0)
	elif x > x_max():
		x = x_max()                                   # fully compressed: the rest of the load is absorbed (the cheat)
		xv = 0.0


## What the surface can transmit to the body along its normal: the spring's force (0 .. a little over N_FULL).
func normal_eff() -> float:
	return clampf(spring_k() * x, 0.0, N_FULL)


## The most the legs can push (px/s^2) at this compression.
func capacity() -> float:
	return F0 * (CAP_MIN + (1.0 - CAP_MIN) * x / x_max())


## Do the legs hold you? True when the surface could not hold you still against a tangential load a_t.
func can_hold(a_t: float, grip: float) -> bool:
	return absf(a_t) <= MU_S * grip * normal_eff()


## One step along a surface. s: your speed along its tangent, v_des: the speed you want, a_t: the tangential acceleration from everything
## but the contact (gravity down a slope, the spin), n_raw: this step's load, grip: the surface (ice < 1), push: scales the legs' push
## (carrying a crate, powers), v_stumble / v_stand: the stumble speed and the speed below which you stand up again.
## Returns the new speed along the tangent (the load a_t is applied by the physics, not here).
func step(dt: float, s: float, v_des: float, a_t: float, n_raw: float, grip: float, push: float, v_stumble: float, v_stand: float) -> float:
	settle(dt, n_raw)
	var n_eff := normal_eff()
	var hold := MU_S * grip * n_eff
	if sliding:
		_slid_for += dt
		if _slid_for >= MIN_SLIDE and absf(s) < v_stand and absf(a_t) < 0.8 * hold:
			sliding = false
			_slip_t = 0.0
	else:
		_slid_for = 0.0
		if absf(s) > v_stumble:
			sliding = true
		elif absf(a_t) > hold:
			_slip_t += dt
			if _slip_t > SLIP_DELAY:
				sliding = true
		else:
			_slip_t = 0.0
	if sliding:
		# kinetic friction slows the slide (as if standing with no keys: toward rest)
		return move_toward(s, 0.0, MU_K * grip * n_eff * dt)
	var speeding_up := absf(v_des) > absf(s) and (is_zero_approx(s) or signf(v_des) == signf(s))
	var push_cap := capacity() * push
	if speeding_up:
		push_cap *= clampf(1.0 - absf(s) / v_stumble, 0.0, 1.0)
	var limit := minf(hold, push_cap)
	# the legs feel the load along the surface (gravity down a slope, the spin) and counter it, then push toward the speed they want: the step
	# that would land exactly on v_des after the load has acted, as much of it as the friction and the legs allow
	var want := (v_des - s) - a_t * dt
	return s + clampf(want, -limit * dt, limit * dt)
