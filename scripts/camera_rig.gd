extends RefCounted
## Camera with translational and rotational inertia. The caller supplies where the camera WANTS to be
## each frame (which may jump: stairs, camera-mode flips, teleports) plus how fast that target is
## really moving; the rig chases it with a damped spring, so every visible camera movement is smooth.
##
## Because the spring is also pulled toward the target's velocity, the camera lags while the target
## is accelerating (you start running, you jump) but matches a steady speed instead of trailing it
## by a constant distance. A sudden jump in target position (a stair step) has no velocity change,
## so it is simply absorbed by the spring over ~0.3 s.
##
## FRAME: the rig's state lives in the STATION frame, not on the screen. A camera that is at rest on
## the rotating station is really moving at omega x r in the inertial view, and which view you are in
## changes gradually; keeping the state in the station frame makes toggling the view carry the
## camera's motion across automatically (the camera never "forgets" it was moving). The screen pose
## is then: position = rotor transform * rig.pos, rotation = rotor rotation + rig.rot.

var pos := Vector2.ZERO
var vel := Vector2.ZERO
var rot := 0.0
var rot_vel := 0.0

var pos_freq := 9.0        # natural frequency of the position spring, rad/s (higher = stiffer)
var rot_freq := 6.0
var damping := 0.9         # 1 = critically damped; below 1 overshoots slightly

var started := false


func snap(p: Vector2, r: float) -> void:
	pos = p
	rot = r
	vel = Vector2.ZERO
	rot_vel = 0.0
	started = true


func update(delta: float, target_pos: Vector2, target_vel: Vector2, target_rot: float,
		target_rot_vel: float) -> void:
	if not started:
		snap(target_pos, target_rot)
		return
	var n := maxi(1, ceili(delta * 120.0))
	var h := delta / n
	var kp := pos_freq * pos_freq
	var cp := 2.0 * damping * pos_freq
	var kr := rot_freq * rot_freq
	var cr := 2.0 * damping * rot_freq
	for i in n:
		# The target is sampled once per frame; extrapolate it within the frame so a steadily moving
		# target does not leave a constant half-frame offset.
		var back := delta - i * h
		var tp := target_pos - target_vel * back
		var tr := target_rot - target_rot_vel * back
		vel += (kp * (tp - pos) + cp * (target_vel - vel)) * h
		pos += vel * h
		rot_vel += (kr * wrapf(tr - rot, -PI, PI) + cr * (target_rot_vel - rot_vel)) * h
		rot += rot_vel * h
	rot = wrapf(rot, -PI, PI)

