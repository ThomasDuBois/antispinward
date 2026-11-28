extends RefCounted
## Which view the player is looking through, and the blend between them:
##   STATION-LOCKED: the station holds still on screen and the camera turns so "up" is toward the hub.
##   INERTIAL: the camera holds still and the station turns under it.
## Every quantity here is kept as an unwrapped, continuous number (the rotor angle is integrated, the
## player's angle is unwrapped), because blending wrapped angles flips sign when the difference passes
## pi and the view would jump.
##
## Output is in the STATION frame, ready for CameraRig; the screen pose is
##   camera position = rotor transform * rig.pos,   camera rotation = rotor_rot + rig.rot.

const BLEND_TIME := 1.0

var inertial := false
var blend := 0.0              # raw 0..1 progress toward the target view
var rho := 0.0                # rotor rotation on screen, integrated (grows only while blending/inertial)
var alpha_ref := 0.0          # on-screen camera angle held by the inertial view
var p_ang := 0.0              # player's polar angle, unwrapped
var _last_theta := 0.0
var _started := false


func toggle(omega: float) -> void:
	inertial = not inertial
	if inertial and blend < 0.001:
		# Hold the screen angle the camera has right now (so nothing snaps).
		alpha_ref = p_ang - PI / 2.0 + rho
	elif not inertial and blend > 0.999:
		# Going back to station-locked after the view has been fully inertial: the gap between the
		# inertial camera angle and the locked one has piled up many whole turns. Drop whole turns so
		# the camera takes the SHORTEST way back (never more than half a turn). Whole turns are the
		# same orientation, so this changes nothing visible right now. The station keeps turning on
		# screen during the blend (rho grows by about omega * BLEND_TIME / 2), so aim for the gap as it
		# will be at the end of the blend.
		var gap := (rho + p_ang - PI / 2.0) - alpha_ref
		var gap_end := gap + omega * BLEND_TIME * 0.5
		alpha_ref += TAU * round(gap_end / TAU)


func update(dt: float, p: Vector2, v: Vector2, theta: float, omega: float) -> Dictionary:
	if not _started:
		p_ang = p.angle()
		_last_theta = theta
		_started = true
	p_ang += wrapf(p.angle() - p_ang, -PI, PI)
	blend = move_toward(blend, 1.0 if inertial else 0.0, dt / BLEND_TIME)
	var s := smoothstep(0.0, 1.0, blend)
	rho += s * (theta - _last_theta)                  # the station turns on screen in proportion to s
	_last_theta = theta
	var beta_locked := p_ang - PI / 2.0               # camera angle relative to the station, per view
	var beta_inertial := alpha_ref - rho
	var angle_rate := (p.x * v.y - p.y * v.x) / maxf(p.length_squared(), 1.0)
	return {
		"s": s,
		"rotor_rot": fposmod(rho, TAU),
		"pos": p,
		"vel": v,
		"rot": beta_locked + s * (beta_inertial - beta_locked),
		"rot_vel": (1.0 - s) * angle_rate - s * s * omega,
	}
