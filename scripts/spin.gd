extends Node
## Station spin state (autoload "Spin"). Runs before the world in the tree, so everything that reads
## it during a physics tick sees a consistent omega_prev -> omega interval.

const MAX_OMEGA := 2.0

var theta := 0.0            # accumulated station angle, rad
var omega := 0.0            # current angular velocity, rad/s
var omega_prev := 0.0       # omega at the start of this physics tick
var target_omega := 0.0
var max_alpha := 0.12       # spin-up/down rate limit, rad/s^2
var nominal_omega := 0.67   # spin that gives rim gravity = the design value
var started := false        # the station's spin is set up once and then carries over between levels

const WARN_LEAD := 1.0      # seconds of warning (red light) before a requested change begins
var warn := 0.0             # seconds of warning left
var _pending := 0.0
var alpha := 0.0            # angular acceleration over the last tick, rad/s^2 (what the rim thrusters are doing)


func configure(outer_radius: float, rim_gravity: float) -> void:
	nominal_omega = sqrt(rim_gravity / outer_radius)


func reset_to_nominal() -> void:
	omega = nominal_omega
	omega_prev = omega
	target_omega = omega
	warn = 0.0


## Set up the station's spin the first time a level loads; later level loads keep the spin as it is.
func ensure_started(ref_radius: float, rim_gravity: float) -> void:
	if not started:
		started = true
		configure(ref_radius, rim_gravity)
		reset_to_nominal()


## True from the moment a change is requested until it has finished: the red warning light runs.
func alert() -> bool:
	return warn > 0.0 or absf(omega - target_omega) > 0.002


## The spin over the next n steps of dt from the current state (without changing it): {"theta": [...], "omega": [...]},
## each of length n + 1 (index 0 = now). For trajectory previews.
func predict(n: int, dt: float) -> Dictionary:
	var th := PackedFloat64Array()
	var om := PackedFloat64Array()
	var w := omega
	var t := theta
	var wr := warn
	var tg := target_omega
	th.append(t)
	om.append(w)
	for i in n:
		var w0 := w
		if wr > 0.0:
			wr -= dt
			if wr <= 0.0:
				wr = 0.0
				tg = _pending
		w = move_toward(w, tg, max_alpha * dt)
		t += 0.5 * (w0 + w) * dt
		th.append(t)
		om.append(w)
	return {"theta": th, "omega": om}


## Which way the next change will push the spin: +1 speeding up (omega rising), -1 slowing, 0 none. The rim
## thrusters swing into position for it during the warning, before it begins.
func pending_direction() -> int:
	if warn > 0.0:
		return int(signf(_pending - omega))
	return int(signf(target_omega - omega)) if absf(omega - target_omega) > 0.002 else 0


## Ask for a new target spin. A change that is not already under way waits WARN_LEAD seconds first.
func request(t: float) -> void:
	t = clampf(t, -MAX_OMEGA, MAX_OMEGA)
	if warn > 0.0:
		_pending = t
	elif absf(omega - target_omega) > 0.002:
		target_omega = t                       # already changing: just steer it
	elif absf(t - target_omega) > 1e-4:
		_pending = t
		warn = WARN_LEAD


## Preset k (0-9) targets rim gravity of k/5 of nominal: 0 = stopped, 5 = nominal, 9 = 1.8x.
func set_gravity_preset(k: int) -> void:
	request(nominal_omega * sqrt(float(k) / 5.0))


## Set the target spin at once, with no warning light (fine control in the drift room: tiny changes, made often).
func direct(t: float) -> void:
	warn = 0.0
	target_omega = clampf(t, -MAX_OMEGA, MAX_OMEGA)


func nudge(d: float) -> void:
	request((_pending if warn > 0.0 else target_omega) + d)


func _physics_process(dt: float) -> void:
	omega_prev = omega
	if warn > 0.0:
		warn -= dt
		if warn <= 0.0:
			warn = 0.0
			target_omega = _pending
	omega = move_toward(omega, target_omega, max_alpha * dt)
	alpha = (omega - omega_prev) / dt
	theta += 0.5 * (omega_prev + omega) * dt
