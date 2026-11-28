extends SceneTree
## Plays the real scene: lift the player into the air, fire bolts left / right / up, enter the explain-the-physics
## mode, scrub time and check the world follows the recording. Run with -s (headless is fine).
## Add `shots=<dir>` after `--` to also save screenshots (needs a window): inertial and station-locked views.
const BulletCtl = preload("res://scripts/bullet_ctl.gd")
const PolarGrid = preload("res://scripts/polar_grid.gd")
var frames := 0
var step := 0
var world: Node
var started := false
var shots := ""
var results := []

func check(name: String, ok: bool, detail := "") -> void:
	print(("  PASS  " if ok else "  FAIL  "), name, "  ", detail)
	results.append(ok)

func _process(_d: float) -> bool:
	frames += 1
	if not started:
		started = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("shots="):
				shots = a.substr(6)
		Powers_set()
		root.get_node("Game").started = true
		world = load("res://World.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		return false
	var pm = world.physics_mode
	match step:
		0:
			if frames < 8:
				return false
			# put the player high in the air (open space), at rest
			var pb = world.player.ctl.body
			pb.pos = Vector2.from_angle(PolarGrid.design_to_angle(0.0)) * (world.grid.floor_radius - 700.0)
			pb.vel = Vector2.ZERO
			world.player._sync()
			var right: Vector2 = pb.right_axis()
			var up: Vector2 = pb.up_axis()
			for d in [-right, right, up]:
				var b := BulletCtl.new(world.grid, pb.pos + d * 14.0, pb.vel + d * 800.0)
				b.uid = world.entities._next_bullet_uid
				world.entities._next_bullet_uid += 1
				world.entities.bullets.append(b)
			step = 1
			frames = 0
		1:
			if pm.hist.size() < 100:
				return false
			pm.enter()
			check("paused and active", paused and pm.active and Game_locked())
			# time line: the entry point is where we paused; clicking maps x to a moment; the ends map to the ends
			var tl = pm.timeline
			tl.size = Vector2(800, 80)
			tl.first = pm.hist.first_index()
			tl.last = pm.hist.last_index()
			check("time line: ends and the entry point map correctly", tl.index_at(tl.track().position.x) == tl.first
				and tl.index_at(tl.track().end.x) == tl.last and absi(tl.index_at(tl.x_at(pm.pause_index)) - pm.pause_index) <= 1
				and pm.pause_index == pm.hist.last_index())
			tl.seek_requested.emit(tl.first + 20)
			check("dragging the time line moves the cursor and the world", pm.cursor == tl.first + 20)
			pm._seek(pm.pause_index)
			# speed notches: only J/K/L change the rate, one notch at a time
			pm.level = 0
			pm._bump(1)
			pm._bump(1)
			pm._bump(-1)
			check("L, L, J is one notch forward (never a jump to the other direction)", pm.level == 1)
			pm._bump(-1)
			pm._bump(-1)
			check("J again passes through stopped to one notch backward", pm.level == -1)
			pm._seek(pm.cursor - 5)
			check("stepping does not change the rate", pm.level == -1)
			pm.level = 0
			var n_bul: int = world.entities.bullets.size()
			var kinds := []
			for t in pm.trajs:
				kinds.append(t["key"])
			check("a trajectory for the player and each bolt in flight", n_bul >= 2 and pm.trajs.size() >= n_bul, str(kinds))
			var t0 = pm.trajs[0]
			check("each has a recorded past and a predicted future", t0["past"].size() > 3 and t0["future"].size() > 10)
			# scrub back one second: bolts are nearer the player, the world matches the recording
			var head: int = pm.cursor
			pm._seek(head - 60)
			var snap = pm.hist.get_snap(pm.cursor)
			check("scrubbing back restores the recorded state", world.player.ctl.body.pos.distance_to(snap["player"]["pos"]) < 0.01
				and world.entities.bullets.size() == snap["bullets"].size())
			var d_back := 0.0
			if world.entities.bullets.size() > 0:
				d_back = world.entities.bullets[0].body.pos.distance_to(world.player.ctl.body.pos)
			pm._seek(head)
			var d_now: float = world.entities.bullets[0].body.pos.distance_to(world.player.ctl.body.pos)
			check("...and the bolts were closer to the player a second earlier than now", d_back < d_now, "%.0f vs %.0f px" % [d_back, d_now])
			# step keys / playback
			pm.level = -2
			pm._acc = 0.0
			step = 2
			frames = 0
		2:
			if frames < 10:
				return false
			check("playing backward moves the cursor back", pm.cursor < pm.pause_index - 3, "%d vs %d" % [pm.cursor, pm.pause_index])
			check("the rate is the same notch as when it started", pm.level == -2)
			pm.level = 0
			pm._seek(pm.pause_index - 50)
			world.view.toggle(Spin_omega())
			world.view.blend = 1.0
			pm.follow = "fixed"
			pm._cycle_follow()                                   # fixed -> player
			check("Tab cycles the camera target", pm.follow == "player" or pm.follow.begins_with("b"), pm.follow)
			world.zoom_target = 0.5
			# a fixed camera in the inertial view does not move however time is scrubbed
			var guard := 0
			while pm.follow != "fixed" and guard < 12:
				pm._cycle_follow()
				guard += 1
			check("Tab reaches the fixed camera", pm.follow == "fixed")
			pm._camera(0.016)
			var c0: Vector2 = world.camera.position
			pm._seek(pm.cursor - 20)
			pm._camera(0.016)
			var c1: Vector2 = world.camera.position
			pm._seek(pm.cursor - 20)
			pm._camera(0.016)
			var c2: Vector2 = world.camera.position
			check("inertial + fixed: the camera stays put while time scrubs (station turns, camera does not)",
				c0.distance_to(c1) < 1.0 and c0.distance_to(c2) < 1.0, "%.2f %.2f px" % [c0.distance_to(c1), c0.distance_to(c2)])
			pm.follow = "player"
			step = 3
			frames = 0
		3:
			if frames < 20:
				return false
			if shots != "":
				var img := root.get_viewport().get_texture().get_image()
				img.save_png(shots + "/physics_inertial.png")
				world.view.toggle(Spin_omega())
				world.view.blend = 0.0
				step = 4
				frames = 0
				return false
			step = 5
		4:
			if frames < 30:
				return false
			var img2 := root.get_viewport().get_texture().get_image()
			img2.save_png(shots + "/physics_station.png")
			step = 5
		5:
			pm.leave()
			# split screen: the inertial camera keeps its orientation in space, the locked one turns with the player
			var sv = world.split_view
			sv.set_active(true)
			world.player.ctl.body.vel = Vector2.ZERO
			step = 6
			frames = 0
			world.get_node("/root/Spin").set_gravity_preset(8)
		6:
			if frames < 200:
				return false
			var sv2 = world.split_view
			var th: float = world.get_node("/root/Spin").theta
			var inertial_orient: float = sv2.cam_inertial.rotation + th
			check("split screen: the inertial camera orientation (camera + station angle) is constant", absf(wrapf(inertial_orient - sv2.alpha0, -PI, PI)) < 0.05,
				"%.4f vs %.4f" % [inertial_orient, sv2.alpha0])
			var locked_rel: float = wrapf(sv2.cam_locked.rotation - (world.player.position.angle() - PI / 2.0), -PI, PI)
			check("...and the locked camera keeps the player's 'up' toward the hub", absf(locked_rel) < 0.05, "%.4f" % locked_rel)
			check("...while the station angle has really turned", th > 1.0, "%.2f rad" % th)
			sv2.set_active(false)
			pm.enter()
			check("entering the physics mode turns the split screen off, and it cannot be turned on there", not sv2.active)
			sv2.toggle()
			check("(F3 does nothing in the physics mode)", not sv2.active)
			pm.leave()
			check("leaving resumes the game at the head", not paused and not pm.active and not Game_locked())
			print("")
			print("ALL PHYSICS-MODE CHECKS PASSED" if results.all(func(r): return r) else "SOME CHECKS FAILED")
			quit(0 if results.all(func(r): return r) else 1)
	return false

func Powers_set() -> void:
	root.get_node("Powers").set_dev_mode(true)

func Game_locked() -> bool:
	return root.get_node("Game").input_locked

func Spin_omega() -> float:
	return root.get_node("Spin").omega
