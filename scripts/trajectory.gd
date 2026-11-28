extends RefCounted
## Pure helpers for the "explain the physics" mode: predict where a free body goes, and turn station-frame
## points into inertial-frame ones.
##
## The key fact the mode shows: in the INERTIAL frame a body in free flight moves in a straight line at constant
## speed (nothing pushes it), and in the rotating STATION frame the same path is a curve, because the frame turns
## under it. `to_inertial` is the whole difference.

const SpinBody = preload("res://scripts/spin_body.gd")
const PolarGrid = preload("res://scripts/polar_grid.gd")


## Station-frame point -> inertial-frame point, given the station angle theta (rad) at that moment.
static func to_inertial(p: Vector2, theta: float) -> Vector2:
	return p.rotated(theta)


## Simulate a body forward. `spin` = {"theta": PackedFloat64Array, "omega": PackedFloat64Array} for steps
## 0..n (as from Spin.predict); step k lasts dt. Returns [{t, pos, vel, theta}] starting with the state itself.
## Stops after the first step that lands (stop_on_floor, once `min_steps` have passed) or hits something
## (stop_on_block).
static func predict(grid: PolarGrid, half: Vector2, step_height: float, pos: Vector2, vel: Vector2, spin: Dictionary,
		dt: float, n: int, stop_on_floor: bool, stop_on_block: bool, min_steps := 6) -> Array:
	var b := SpinBody.new(grid, pos, half)
	b.step_height = step_height
	b.vel = vel
	var th: PackedFloat64Array = spin["theta"]
	var om: PackedFloat64Array = spin["omega"]
	var out: Array = [{"t": 0.0, "pos": pos, "vel": vel, "theta": th[0]}]
	for k in range(1, mini(n, om.size() - 1) + 1):
		b.step(dt, om[k - 1], om[k])
		out.append({"t": k * dt, "pos": b.pos, "vel": b.vel, "theta": th[k]})
		if stop_on_block and b.blocked:
			break
		if stop_on_floor and b.on_floor and k >= min_steps:
			break
	return out
