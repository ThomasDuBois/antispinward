extends RefCounted
## Pressure plates and their gates. The load on a plate is the sum, over what stands on it, of mass x the acceleration pressing it onto the plate
## (the legs' spring force for the player, with what it carries; the measured contact acceleration for a crate), in units of (player mass x the
## nominal rim gravity). At or above the threshold the gate opens; below 90% of it the gate closes again (unless the plate latches).
## So a plate answers to physics: a heavier crate, a heavier player (carrying), or a higher spin (everything weighs more) all press it harder.

const PolarGrid = preload("res://scripts/polar_grid.gd")


const LIFT_TIME := 1.2          # s for a door to retract fully (and to come back down)


static func update(grid: PolarGrid, ctl, crates: Array, dt := 1.0 / 60.0) -> void:
	for p in grid.plates:
		var load := 0.0
		var pb = ctl.body
		if pb.on_floor and on_plate(pb, p):
			load += ctl.total_mass() * ctl.legs.normal_eff() / PolarGrid.NOMINAL_G
		for cr in crates:
			if not cr.held and not cr.dead and cr.body.on_floor and on_plate(cr.body, p):
				load += cr.mass * cr.body.fl_accel / PolarGrid.NOMINAL_G
		p["load"] = lerpf(float(p["load"]), load, 0.25)
		var was_open := false
		for gt in grid.gates:
			if gt["id"] == p["gate"]:
				was_open = gt["open"]
		var pressed: bool = float(p["load"]) >= float(p["threshold"]) * (0.9 if was_open else 1.0)
		if bool(p["latched"]) and was_open:
			pressed = true
		for gt in grid.gates:
			if gt["id"] == p["gate"]:
				gt["open"] = pressed
	for gt in grid.gates:
		var target := 1.0 if gt["open"] else 0.0
		if target < float(gt["lift"]) and gate_occupied(gt, ctl.body, crates):
			continue                                      # a door never comes down on the player or a crate
		var was_lift: float = gt["lift"]
		gt["lift"] = move_toward(was_lift, target, dt / LIFT_TIME)
		if float(gt["lift"]) != was_lift:
			for cr in crates:
				cr.wake()                                 # (a door or bridge moved: a crate at rest may have lost its floor)


static func on_plate(b, p: Dictionary) -> bool:
	var d: Vector2 = b.pos - (p["pos"] as Vector2)
	return absf(d.dot(b.right_axis())) < float(p["half_w"]) + 0.5 * b.half.x and absf(d.dot(b.up_axis())) < b.half.y + 8.0 and d.dot(b.up_axis()) > 0.0


## Crate pads: standing on one brings its crate back home (unless you are carrying it, or it is already home).
static func update_pads(grid: PolarGrid, pb, crates: Array, dt: float) -> void:
	for pd in grid.crate_pads:
		pd["cd"] = maxf(float(pd["cd"]) - dt, 0.0)
		var i: int = pd["crate"]
		if i >= crates.size() or float(pd["cd"]) > 0.0 or not pb.on_floor or not on_plate(pb, {"pos": pd["pos"], "half_w": pd["half_w"]}):
			continue
		var cr = crates[i]
		if not cr.held and (cr.dead or cr.body.pos.distance_to(cr.home) > 40.0):
			cr.respawn()
			pd["cd"] = 1.5


## Is the player or a crate standing in the gate's doorway (its angle range, between its top and the floor)?
static func gate_occupied(gt: Dictionary, pb, crates: Array) -> bool:
	if gt["bridge"]:
		return false
	var bodies: Array = [pb]
	for cr in crates:
		if not cr.held and not cr.dead:
			bodies.append(cr.body)
	for b in bodies:
		var r: float = b.pos.length()
		if r < float(gt["r_in"]) - b.half.y or r > float(gt["r_out"]) + b.half.y:
			continue
		var da := absf(wrapf(b.pos.angle() - float(gt["ang"]), -PI, PI))
		if da <= float(gt["half_ang"]) + b.half.x / maxf(r, 1.0) + 0.002:
			return true
	return false
