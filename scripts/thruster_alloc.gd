extends RefCounted
## Thrust allocation for the station's rim thrusters (pure math, no scene).
##
## `angles` are the thrusters' polar angles (radians, station frame); each sits on the rim and can swivel its
## nozzle to fire in any direction (the exhaust never has to go through the hull). To push the station in
## direction `u` the exhaust goes the other way, so only the thrusters whose outward side faces -u can fire:
## two or three of six. Their thrusts are chosen so the net torque about the centre is zero: the forces are
## parallel to u, so the torque is sum(w_i * cross(r_i, u)), and we want it to vanish with sum(w_i) = 1.
## Among the solutions we take the smallest sum of squares (the most even split), and drop any thruster that
## would have to fire backwards.

const FACING_LIMIT := 0.4       # a thruster can fire if its outward normal . (-u) is above this


## Weights per thruster (they sum to 1 for a unit push, 0 for thrusters that stay idle).
static func translation(angles: Array, u: Vector2) -> Array:
	var n := angles.size()
	var w: Array = []
	w.resize(n)
	w.fill(0.0)
	if u.length() < 1e-6:
		return w
	u = u.normalized()
	var use: Array[int] = []
	for i in n:
		if Vector2.from_angle(angles[i]).dot(-u) > FACING_LIMIT:
			use.append(i)
	for attempt in 4:
		if use.is_empty():
			return w
		var m := float(use.size())
		var sy := 0.0
		var syy := 0.0
		for i in use:
			var y := Vector2.from_angle(angles[i]).cross(u)
			sy += y
			syy += y * y
		var det := m * syy - sy * sy
		if absf(det) < 1e-9:
			for i in use:
				w[i] = 1.0 / m
			return w
		# solve [[m, sy], [sy, syy]] (l0, l1) = (1, 0); then w_i = l0 + l1 * y_i
		var l0 := syy / det
		var l1 := -sy / det
		var neg: Array[int] = []
		for i in use:
			var y2 := Vector2.from_angle(angles[i]).cross(u)
			w[i] = l0 + l1 * y2
			if w[i] < -1e-9:
				neg.append(i)
		if neg.is_empty():
			return w
		for i in neg:
			use.erase(i)
			w[i] = 0.0
	return w


## Net torque (about the centre, per unit of push) of an allocation: should be 0 for pure translation.
static func torque(angles: Array, u: Vector2, w: Array) -> float:
	var t := 0.0
	for i in angles.size():
		t += w[i] * Vector2.from_angle(angles[i]).cross(u.normalized())
	return t
