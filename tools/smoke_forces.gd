extends SceneTree
## The real scene: the force bookkeeping behind the arrows. Standing, the floor push cancels the apparent gravity;
## in free flight there is no real force at all; held thrusters and blaster fire show up as thrust and recoil.
const PolarGrid = preload("res://scripts/polar_grid.gd")
var frames := 0
var step := 0
var world: Node
var results := []
var samples := []
var t0 := 0
var worst_contact := 0.0

func check(name: String, ok: bool, detail := "") -> void:
	print(("  PASS  " if ok else "  FAIL  "), name, "  ", detail)
	results.append(ok)

func _process(_d: float) -> bool:
	frames += 1
	if frames == 1:
		root.get_node("Powers").set_dev_mode(true)
		root.get_node("Powers").set_infinite_thrusters(true)
		root.get_node("Game").started = true
		world = load("res://World.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		return false
	var pm = world.physics_mode
	match step:
		0:
			if pm.hist.total < 60:
				return false
			var last: int = pm.hist.last_index()
			var snap: Dictionary = pm.hist.get_snap(last)
			var p: Vector2 = snap["player"]["pos"]
			var cf: Vector2 = p * snap["omega"] * snap["omega"]
			var sm: Dictionary = pm._smoothed(last)
			var err: float = (sm["contact"] + cf).length() / cf.length()
			check("standing: the floor push is minus the centrifugal, to within 10%", err < 0.1, "floor %.0f vs centrifugal %.0f px/s^2 (error %.1f%%)" % [sm["contact"].length(), cf.length(), err * 100.0])
			check("standing: no thrust, no recoil", sm["thrust"].length() < 1.0 and sm["recoil"].length() < 1.0)
			# into the air, at rest
			var pb = world.player.ctl.body
			pb.pos = Vector2.from_angle(PolarGrid.design_to_angle(0.0)) * (world.grid.floor_radius - 800.0)
			pb.vel = Vector2.ZERO
			world.player._sync()
			step = 1
			t0 = pm.hist.total
		1:
			if pm.hist.total < t0 + 40:
				return false
			var sm2: Dictionary = pm._smoothed(pm.hist.last_index())
			check("free flight: no real force on the player (< 40 px/s^2)", sm2["contact"].length() < 40.0 and sm2["thrust"].length() < 1.0, "%.1f px/s^2" % sm2["contact"].length())
			Input.action_press("move_right")
			step = 2
			t0 = pm.hist.total
		2:
			if pm.hist.total < t0 + 40:
				return false
			var sm3: Dictionary = pm._smoothed(pm.hist.last_index())
			check("held thrusters: a push of about 90 px/s^2", absf(sm3["thrust"].length() - 90.0) < 15.0 and sm3["contact"].length() < 40.0,
				"thrust %.0f, floor %.1f" % [sm3["thrust"].length(), sm3["contact"].length()])
			Input.action_release("move_right")
			Input.action_press("fire")
			step = 3
			t0 = pm.hist.total
		3:
			samples.append(pm._smoothed(pm.hist.last_index())["recoil"].length())
			worst_contact = maxf(worst_contact, pm._smoothed(pm.hist.last_index())["contact"].length())
			if pm.hist.total < t0 + 100:
				return false
			Input.action_release("fire")
			var mean := 0.0
			for x in samples:
				mean += x
			mean /= samples.size()
			check("blaster held: the smoothed recoil averages about 240 px/s^2", mean > 150.0 and mean < 330.0, "mean %.0f px/s^2" % mean)
			check("...and the floor push stays near zero in the air while firing (before it hits the hull)", worst_contact < 80.0, "worst %.1f px/s^2" % worst_contact)
			print("")
			print("ALL FORCE CHECKS PASSED" if results.all(func(r): return r) else "SOME CHECKS FAILED")
			quit(0 if results.all(func(r): return r) else 1)
	return false
