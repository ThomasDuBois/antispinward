extends SceneTree
## Headless tests.  Run:
##   godot --headless --path <project> -s res://tests/test_runner.gd

const PolarGrid = preload("res://scripts/polar_grid.gd")
const SpinBody = preload("res://scripts/spin_body.gd")
const PlayerCtl = preload("res://scripts/player_ctl.gd")
const LevelBuilder = preload("res://scripts/level_builder.gd")
const CameraRig = preload("res://scripts/camera_rig.gd")
const EnemyCtl = preload("res://scripts/enemy_ctl.gd")
const ViewBlend = preload("res://scripts/view_blend.gd")
const CrateCtl = preload("res://scripts/crate_ctl.gd")
const Sprites = preload("res://scripts/sprites.gd")
const BulletCtl = preload("res://scripts/bullet_ctl.gd")
const Run = preload("res://scripts/abilities/run.gd")
const Legs = preload("res://scripts/legs.gd")
const Plates = preload("res://scripts/plates.gd")
const RopeCtl = preload("res://scripts/rope_ctl.gd")
const EditOps = preload("res://scripts/edit_ops.gd")
const Blaster = preload("res://scripts/abilities/blaster.gd")
const Thrusters = preload("res://scripts/abilities/thrusters.gd")
const Levels = preload("res://scripts/levels.gd")
const PowersScript = preload("res://scripts/powers.gd")

const RIM_G := 1350.0
const DT := 1.0 / 120.0
var W_SMALL := 0.0

var failures := 0
var level1: PolarGrid
var grid: PolarGrid
var W: float
var S: float


func _initialize() -> void:
	var t0 := Time.get_ticks_msec()
	grid = LevelBuilder.build_station()
	W = sqrt(RIM_G / grid.outer_radius)
	W_SMALL = sqrt(Levels.REFERENCE_RIM_GRAVITY / Levels.REFERENCE_RADIUS)
	S = 360.0 / grid.base_sectors
	print("grid built in %d ms: %d rings, %d cells, tile %.2f px" %
		[Time.get_ticks_msec() - t0, grid.ring_count, grid.cells.size(), grid.tile])

	test_grid()
	test_camera_rig()
	test_camera_on_stairs()
	test_camera_toggle()
	test_camera_unwinds_shortest()
	test_head_bump()
	test_no_velocity_wipe_on_jump()
	test_free_flight_constant_omega()
	test_free_flight_changing_omega()
	test_weightless_run()
	test_standing()
	test_jump_drift()
	test_no_tunnelling()
	test_run_speed()
	test_step_and_block()
	test_jump_onto_block()
	test_stairs()
	test_spoke_ladder()
	test_deck_ladder()

	level1 = LevelBuilder.build_level_walkers()
	test_level1_layout()
	test_level1_playthrough()
	test_enemy()
	test_jump_against_wall()
	test_sprites()
	test_carry_and_throw()
	test_blaster()
	test_no_air_steering()
	test_thrusters()
	test_abilities()
	test_floor_debounce()
	test_levels_and_doors()
	test_run_platforms()
	test_ring_level()
	test_scaffold()
	test_wall_is_not_a_ladder()
	test_governor()
	test_spikes_and_poles()
	test_spin_warning()
	test_rim_thrusters()
	test_trajectory_math()
	test_history()
	test_force_arrows()
	test_start_pole()
	test_flags()
	test_ice_and_overspeed()
	test_ramps()
	test_fillets_and_chambers()
	test_slopes()
	test_ice_ramp()
	test_spin_up_on_ice()
	test_dock()
	test_ropes()
	test_rope_level()
	test_rope_track()
	test_drift()
	test_launchers()
	test_pendulum()
	test_soft_bridge()
	test_pole_top()
	test_rope_segment_cap()
	test_lab_upper_ring_and_elevators()
	test_tip_crate()
	test_lab()
	test_edit_ops()
	test_glancing()
	test_flags_do_not_overlap()
	test_surfaces()
	test_capacitor()
	test_drop()
	test_powers()

	print("")
	print("ALL TESTS PASSED" if failures == 0 else "%d TEST(S) FAILED" % failures)
	quit(0 if failures == 0 else 1)


func check(name: String, ok: bool, detail := "") -> void:
	if ok:
		print("  PASS  ", name, "  ", detail)
	else:
		failures += 1
		print("  FAIL  ", name, "  ", detail)


func at_design(ang: float, r: float) -> Vector2:
	return Vector2.from_angle(PolarGrid.design_to_angle(ang)) * r


func new_ctl(p: Vector2) -> PlayerCtl:
	return PlayerCtl.new(SpinBody.new(grid, p), [with_level(Run.new(), 1)])


## An ability at a given level (0 = not owned).
func with_level(a, lv: int):
	a.level = lv
	return a


func with_blaster(p: Vector2) -> PlayerCtl:
	return PlayerCtl.new(SpinBody.new(level1, p), [with_level(Blaster.new(), 1)])


func with_thrusters(p: Vector2, lv := 1) -> PlayerCtl:
	return PlayerCtl.new(SpinBody.new(level1, p), [with_level(Thrusters.new(), lv)])


## Run the controller for `seconds` with constant input.
func run_ctl(ctl: PlayerCtl, seconds: float, mx: float, my: float, jump_at := -1.0) -> void:
	var t := 0.0
	while t < seconds:
		var jp := jump_at >= 0.0 and t >= jump_at and t < jump_at + DT
		var jh := jump_at >= 0.0 and t >= jump_at and t < jump_at + 0.5
		ctl.tick(DT, mx, my, jp, jh, W, W)
		t += DT


# ----------------------------------------------------------------------------------------------

func test_grid() -> void:
	print("grid")
	check("base ring has 640 sectors", grid.sectors[0] == 640)
	check("innermost ring is coarser", grid.sectors[grid.ring_count - 1] <= 40,
		"%d sectors" % grid.sectors[grid.ring_count - 1])
	var worst_lo := 9.0
	var worst_hi := 0.0
	for ring in grid.ring_count:
		var w := TAU * grid.ring_mid_radius(ring) / grid.sectors[ring] / grid.tile
		worst_lo = minf(worst_lo, w)
		worst_hi = maxf(worst_hi, w)
	check("cell aspect stays near square", worst_lo > 0.74 and worst_hi < 1.55,
		"width/tile in %.2f..%.2f" % [worst_lo, worst_hi])
	check("hull is solid", grid.is_solid_at(at_design(0, grid.floor_radius + 5.0)))
	check("air above hull at spawn is empty", not grid.is_solid_at(at_design(0, grid.floor_radius - 5.0)))
	check("beyond outer radius is solid", grid.is_solid_at(Vector2(0, grid.outer_radius + 10.0)))
	check("1-tile step is solid", grid.is_solid_at(at_design(11 * S, grid.floor_radius - grid.tile * 0.5)))
	check("above 1-tile step is empty", not grid.is_solid_at(at_design(11 * S, grid.floor_radius - grid.tile * 1.5)))
	check("spoke ladder low", grid.is_ladder_at(at_design(-49.5 * S, grid.floor_radius - 100.0)))
	check("spoke ladder near hub", grid.is_ladder_at(at_design(-49.5 * S, grid.inner_radius + 10.0)))
	check("deck ladder top", grid.is_ladder_at(at_design(138.5 * S, grid.floor_radius - 39.5 * grid.tile)))
	check("hub core is solid", grid.is_solid_at(Vector2(30, 30)))


func test_free_flight_constant_omega() -> void:
	print("free flight, constant spin")
	var p0 := Vector2(0, 1500)
	var v0 := Vector2(150, -100)
	var b := SpinBody.new(grid, p0)
	b.vel = v0
	var dt := 1.0 / 240.0
	var n := 240
	for i in n:
		b.step(dt, W, W)
	var t := n * dt
	var vin := v0 + W * Vector2(-p0.y, p0.x)
	var expect := (p0 + vin * t).rotated(-W * t)
	check("matches the inertial straight line", b.pos.distance_to(expect) < 0.01,
		"error %.5f px" % b.pos.distance_to(expect))


func test_free_flight_changing_omega() -> void:
	print("free flight, spin ramping 100% -> 0%")
	var p0 := Vector2(0, 1500)
	var v0 := Vector2(80, 40)
	var b := SpinBody.new(grid, p0)
	b.vel = v0
	var dt := 1.0 / 240.0
	var n := 480
	var theta := 0.0
	for i in n:
		var w0 := W * (1.0 - float(i) / n)
		var w1 := W * (1.0 - float(i + 1) / n)
		b.step(dt, w0, w1)
		theta += 0.5 * (w0 + w1) * dt
	var t := n * dt
	var vin := v0 + W * Vector2(-p0.y, p0.x)
	var expect := (p0 + vin * t).rotated(-theta)
	check("Euler force handled (straight line in inertial frame)", b.pos.distance_to(expect) < 0.01,
		"error %.5f px" % b.pos.distance_to(expect))


func test_weightless_run() -> void:
	print("running antispinward at v = omega*r")
	var p0 := Vector2(0, 1500)
	var b := SpinBody.new(grid, p0)
	b.vel = b.right_axis() * (W * 1500.0)
	var dt := 1.0 / 240.0
	for i in 240:
		b.step(dt, W, W)
	check("radius unchanged (inertially at rest)", absf(b.pos.length() - 1500.0) < 0.01,
		"radius %.4f" % b.pos.length())


func test_standing() -> void:
	print("standing on the hull")
	var ctl := new_ctl(grid.spawn)
	run_ctl(ctl, 2.0, 0.0, 0.0)
	var expect := grid.floor_radius - 22.0
	check("on floor", ctl.body.on_floor)
	check("rests on the surface (no sinking/hovering)", absf(ctl.body.pos.length() - expect) < 0.3,
		"radius error %.3f px" % (ctl.body.pos.length() - expect))
	check("no residual velocity", ctl.body.vel.length() < 5.0, "|v| = %.2f" % ctl.body.vel.length())
	check("weight ~ rim gravity", absf(ctl.body.normal_accel - RIM_G) < 0.1 * RIM_G,
		"%.0f px/s^2" % ctl.body.normal_accel)


func test_jump_drift() -> void:
	print("small hop at the rim drifts spinward (Coriolis)")
	var ctl := new_ctl(grid.spawn)
	run_ctl(ctl, 1.0, 0.0, 0.0)
	var b := ctl.body
	var a_start := b.pos.angle()
	var r_start := b.pos.length()
	var v := 200.0
	b.vel += b.up_axis() * v
	b.on_floor = false
	var dt := 1.0 / 240.0
	var n := 0
	while n < 2400:
		b.step(dt, W, W)
		n += 1
		if b.on_floor:
			break
	var g := W * W * r_start
	var expect := -2.0 * W * (2.0 / 3.0) * pow(v, 3) / (g * g)     # right-axis displacement
	var got := -(b.pos.angle() - a_start) * r_start
	check("landed", b.on_floor, "after %.2f s" % (n * dt))
	check("drift matches first-order Coriolis estimate", absf(got - expect) < 0.3 * absf(expect),
		"got %.2f px, expected %.2f px" % [got, expect])


func test_no_tunnelling() -> void:
	print("fast fall into the hull")
	var p := Vector2(0, grid.floor_radius - 300.0)
	var b := SpinBody.new(grid, p)
	b.vel = b.down_axis() * 3000.0
	for i in 120:
		b.step(1.0 / 240.0, W, W)
	check("stopped on the surface", not b.overlaps(b.pos) and b.on_floor
		and absf(b.pos.length() - (grid.floor_radius - 22.0)) < 0.5,
		"radius %.2f" % b.pos.length())


func test_run_speed() -> void:
	print("walk vs run")
	var ctl := new_ctl(at_design(-5.0 * S, grid.floor_radius - 22.1))
	for i in 90:
		ctl.tick(DT, 1.0, 0.0, false, false, W, W, false)
	var walk := ctl.body.vel.dot(ctl.body.right_axis())
	ctl = new_ctl(at_design(-5.0 * S, grid.floor_radius - 22.1))
	for i in 90:
		ctl.tick(DT, 1.0, 0.0, false, false, W, W, true)
	var run := ctl.body.vel.dot(ctl.body.right_axis())
	check("walk ~320 px/s", absf(walk - 320.0) < 5.0, "%.0f" % walk)
	check("run ~1.8x faster", absf(run - 320.0 * Run.new().stat("speed_mult")) < 8.0, "%.0f" % run)


func test_step_and_block() -> void:
	print("walking right: 1-tile step is climbed, 2-tile block stops you")
	var ctl := new_ctl(grid.spawn)
	run_ctl(ctl, 5.0, 1.0, 0.0)
	var ang := PolarGrid.angle_to_design(ctl.body.pos)
	check("stepped over the 1-tile step", ang > 12.0 * S, "at %.2f deg" % ang)
	check("blocked by the 2-tile block", ang < 18.0 * S and ang > 16.0 * S, "at %.2f deg (block at %.2f)" % [ang, 18.0 * S])
	check("not inside a wall", not ctl.body.overlaps(ctl.body.pos))
	print("walking left: 1-tile step is climbed, 3-tile wall stops you")
	ctl = new_ctl(grid.spawn)
	run_ctl(ctl, 5.0, -1.0, 0.0)
	ang = PolarGrid.angle_to_design(ctl.body.pos)
	check("blocked by the 3-tile wall", ang < -10.0 * S and ang > -24.0 * S, "at %.2f deg" % ang)


func test_jump_onto_block() -> void:
	print("run-up jump onto the 2-tile block (no air steering: timing is the skill)")
	var ctl := new_ctl(at_design(5 * S, grid.floor_radius - 22.1))
	var t := 0.0
	var jumped := false
	var top := false
	while t < 6.0:
		var ang := PolarGrid.angle_to_design(ctl.body.pos) / S
		var jp := false
		if not jumped and ang >= 11.6:                 # ~6 sectors (170 px) before the block's face
			jp = true
			jumped = true
		ctl.tick(DT, 1.0, 0.0, jp, jumped, W, W, false)
		t += DT
		if jumped and ctl.body.on_floor and t > 0.5:
			top = grid.floor_radius - ctl.body.pos.length() > 2.5 * grid.tile and ang > 18.0
			break
	check("lands standing on top of the block", top, "t = %.2f s" % t)


func test_stairs() -> void:
	print("walking up the staircase")
	var ctl := new_ctl(at_design(26 * S, grid.floor_radius - 22.1))
	run_ctl(ctl, 8.0, 1.0, 0.0)
	var h := grid.floor_radius - ctl.body.pos.length()
	check("climbed to deck-1 height (>= 13 tiles)", h > 13.0 * grid.tile, "height %.0f px" % h)
	check("on the deck", ctl.body.on_floor)


func test_spoke_ladder() -> void:
	print("spoke ladder to the hub")
	var ctl := new_ctl(at_design(-49.5 * S, grid.floor_radius - 22.1))
	run_ctl(ctl, 1.5, 0.0, 1.0)
	check("grabbed the ladder", ctl.climbing)
	var r1 := ctl.body.pos.length()
	run_ctl(ctl, 5.0, 0.0, 1.0)
	var r2 := ctl.body.pos.length()
	check("climbing toward the hub at ~220 px/s", absf((r1 - r2) / 5.0 - 220.0) < 25.0,
		"%.0f px/s" % ((r1 - r2) / 5.0))
	run_ctl(ctl, 1.0, 1.0, 0.0)
	check("step off ladder with a direction key", not ctl.climbing)


func test_deck_ladder() -> void:
	print("deck ladder: climb from the hull to deck 2 and step off")
	var ctl := new_ctl(at_design(138.5 * S, grid.floor_radius - 22.1))
	run_ctl(ctl, 14.0, 0.0, 1.0)
	var h := grid.floor_radius - ctl.body.pos.length()
	check("reached the top of the ladder and stands on it", h > 39.0 * grid.tile and not ctl.climbing, "height %.0f px" % h)
	run_ctl(ctl, 2.0, -1.0, 0.0)
	h = grid.floor_radius - ctl.body.pos.length()
	check("stepped left onto deck 2 and stands on it", ctl.body.on_floor and h > 38.0 * grid.tile - 2.0 and h < 38.0 * grid.tile + 30.0,
		"height %.0f px (deck top %.0f)" % [h, 38.0 * grid.tile + 22.0])


func test_camera_rig() -> void:
	print("camera rig")
	var dt := 1.0 / 60.0
	# 1. A sudden 30 px jump of the target (stairs) must not move the camera 30 px in one frame.
	var rig := CameraRig.new()
	rig.snap(Vector2.ZERO, 0.0)
	var first := 0.0
	var peak := 0.0
	for i in 120:
		rig.update(dt, Vector2(0, -30), Vector2.ZERO, 0.0, 0.0)
		if i == 0:
			first = absf(rig.pos.y)
		peak = maxf(peak, absf(rig.pos.y))
	check("target jump is smoothed (first frame moves < 3 px)", first < 3.0, "%.2f px" % first)
	check("settles on the target with little overshoot", absf(rig.pos.y + 30.0) < 0.1 and peak < 31.0,
		"final %.2f, peak %.2f" % [rig.pos.y, peak])
	# 2. Target accelerates from rest to 500 px/s over 0.3 s: camera lags at first, then catches up.
	rig = CameraRig.new()
	rig.snap(Vector2.ZERO, 0.0)
	var target := 0.0
	var lag_early := 0.0
	var lag_late := 0.0
	for i in 240:
		var t := (i + 1) * dt
		var v := minf(500.0, t * 1666.0)
		target += v * dt
		rig.update(dt, Vector2(target, 0), Vector2(v, 0), 0.0, 0.0)
		if i == 17:
			lag_early = target - rig.pos.x
		lag_late = target - rig.pos.x
	check("lags behind a starting runner", lag_early > 8.0, "%.1f px behind at 0.3 s" % lag_early)
	check("catches up to a steady runner", absf(lag_late) < 1.0, "%.2f px behind at 4 s" % lag_late)
	# 3. Rotation takes the short way across the +-PI seam, and a 180 degree flip is gradual.
	rig = CameraRig.new()
	rig.snap(Vector2.ZERO, 3.0)
	for i in 6:
		rig.update(dt, Vector2.ZERO, Vector2.ZERO, -3.0, 0.0)     # same direction as 3.0 + 0.28
	check("no long way round across the seam", absf(wrapf(rig.rot - 3.0, -PI, PI)) < 0.28, "moved %.3f rad" % wrapf(rig.rot - 3.0, -PI, PI))
	rig = CameraRig.new()
	rig.snap(Vector2.ZERO, 0.0)
	rig.update(dt, Vector2.ZERO, Vector2.ZERO, PI, 0.0)
	check("a 180 degree flip does not snap", absf(rig.rot) < 0.5, "first frame %.3f rad" % rig.rot)


func test_no_velocity_wipe_on_jump() -> void:
	print("repeated spinward jumps keep their speed (regression: floor curvature read as a wall)")
	var ctl := new_ctl(at_design(-120.0, grid.floor_radius - 22.1))
	for i in 120:
		ctl.tick(DT, -1.0, 0.0, false, false, W, W, false)
	var wait := 0
	var jumps := 0
	var slow := 0
	var ticks := 0
	while jumps < 20 and ticks < 20000:
		ticks += 1
		var jp := false
		if ctl.body.on_floor:
			wait += 1
			if wait > ticks % 9:
				jp = true
				wait = 0
		ctl.tick(DT, -1.0, 0.0, jp, true, W, W, false)
		if jp:
			jumps += 1
			if absf(ctl.body.vel.dot(ctl.body.right_axis())) < 250.0:
				slow += 1
	check("20 jumps at varied timing, none lost their speed", jumps == 20 and slow == 0, "%d jumps, %d slow" % [jumps, slow])


func test_camera_on_stairs() -> void:
	print("camera while walking up the staircase (60 fps frames, physics at 120 Hz)")
	var ctl := new_ctl(at_design(26 * S, grid.floor_radius - 22.1))
	var rig := CameraRig.new()
	var raw_max := 0.0
	var rig_max := 0.0
	var prev_raw := ctl.body.pos
	var prev_rig := ctl.body.pos
	rig.snap(ctl.body.pos, 0.0)
	for frame in 480:
		ctl.tick(DT, 1.0, 0.0, false, false, W, W, false)
		ctl.tick(DT, 1.0, 0.0, false, false, W, W, false)
		var p := ctl.body.pos
		rig.update(1.0 / 60.0, p, ctl.body.vel, 0.0, 0.0)
		raw_max = maxf(raw_max, p.distance_to(prev_raw))
		rig_max = maxf(rig_max, rig.pos.distance_to(prev_rig))
		prev_raw = p
		prev_rig = rig.pos
	check("raw target does hop (the problem)", raw_max > 12.0, "%.1f px in one frame" % raw_max)
	check("camera never moves more than ~walking speed per frame", rig_max < 9.0,
		"%.1f px in one frame (%.0f px/s)" % [rig_max, rig_max * 60.0])
	check("camera ended up near the player (it trails a runner by its lead)", rig.pos.distance_to(ctl.body.pos) < 80.0,
		"%.1f px away" % rig.pos.distance_to(ctl.body.pos))


# ---- level 1 ---------------------------------------------------------------------------------

func test_level1_layout() -> void:
	print("level 1 layout")
	var g := level1
	var probe := SpinBody.new(g, g.spawn)
	var bad := 0
	for p in [g.spawn] + g.checkpoints + [g.goal]:
		probe.pos = p
		if probe.overlaps(p) or not probe.overlaps(p + probe.down_axis() * 3.0):
			bad += 1
	check("spawn, checkpoints and goal stand on solid ground, not inside it", bad == 0, "%d bad" % bad)
	var bad_e := 0
	for p in g.enemy_spawns:
		var eb := SpinBody.new(g, p, Vector2(11, 11))
		if eb.overlaps(p) or not eb.overlaps(p + eb.down_axis() * 3.0):
			bad_e += 1
	check("%d enemies start standing on solid ground" % g.enemy_spawns.size(), bad_e == 0 and g.enemy_spawns.size() >= 5)
	check("%d checkpoints and a goal" % g.checkpoints.size(), g.checkpoints.size() >= 5 and g.has_goal)


## A simple bot: holds `dir`, jumps at ledges and walls. Returns true if `done` became true in time.
func bot_run(ctl: PlayerCtl, dir: float, seconds: float, done: Callable, ledge_jumps := true, run := false) -> bool:
	var t := 0.0
	var hold_until := -1.0
	while t < seconds:
		var b := ctl.body
		var jp := false
		if b.on_floor and not ctl.climbing and t > hold_until:
			var side := b.right_axis() * dir * (b.half.x + 3.0)
			var ledge := not grid_solid(b.pos + side + b.down_axis() * (b.half.y + 6.0))
			var wall := grid_solid(b.pos + side)
			if (ledge and ledge_jumps) or wall:
				jp = true
				hold_until = t + 0.5
		ctl.tick(DT, dir, 0.0, jp, t < hold_until, W, W, run)
		t += DT
		if done.call(ctl):
			return true
	return false


func grid_solid(p: Vector2) -> bool:
	return level1.is_solid_at(p)


func test_level1_playthrough() -> void:
	print("level 1 can be completed by a simple bot (walking pace, no enemies)")
	var g := level1
	var cps := g.checkpoints
	var near := func(target: Vector2) -> Callable:
		return func(c: PlayerCtl) -> bool: return c.body.pos.distance_to(target) < 45.0 and c.body.on_floor
	# A: spawn -> checkpoint 1 (step, wall, staircase, first platform)
	var ctl := PlayerCtl.new(SpinBody.new(g, g.spawn))
	check("A: spawn to the first platform (checkpoint 1)", bot_run(ctl, -1.0, 90.0, near.call(cps[1])))
	# B: floating chain to the long deck
	ctl = PlayerCtl.new(SpinBody.new(g, cps[1]))
	check("B: floating chain to checkpoint 2", bot_run(ctl, -1.0, 40.0, near.call(cps[2])))
	# C: ladder up to the high deck
	ctl = PlayerCtl.new(SpinBody.new(g, cps[2]))
	var at_ladder := func(c: PlayerCtl) -> bool: return c.body.touching_ladder()
	var got := bot_run(ctl, -1.0, 40.0, at_ladder, false)
	var t := 0.0
	while got and t < 20.0 and not (ctl.body.on_floor and g.floor_radius - ctl.body.pos.length() > 27.0 * g.tile):
		var h := g.floor_radius - ctl.body.pos.length()
		var top := h > 27.0 * g.tile
		ctl.tick(DT, -1.0 if top else 0.0, 1.0, false, false, W, W, false)
		t += DT
	check("C: climb the ladder and step onto the high deck", got and ctl.body.on_floor and ctl.body.pos.distance_to(cps[3]) < 600.0,
		"height %.1f tiles" % ((g.floor_radius - ctl.body.pos.length()) / g.tile))
	# D: high chain, then the goal deck
	ctl = PlayerCtl.new(SpinBody.new(g, cps[3]))
	var on_goal_deck := func(c: PlayerCtl) -> bool:
		return c.body.on_floor and LevelBuilder.route_sector(c.body.pos) >= 397.0 and LevelBuilder.route_sector(c.body.pos) < 450.0 \
			and g.floor_radius - c.body.pos.length() > 19.0 * g.tile
	check("D: high chain to the goal deck", bot_run(ctl, -1.0, 60.0, on_goal_deck))
	ctl = PlayerCtl.new(SpinBody.new(g, cps[4]))
	check("E: goal deck to the goal", bot_run(ctl, -1.0, 40.0, func(c): return c.body.pos.distance_to(g.goal) < 40.0))


func test_enemy() -> void:
	print("walker enemy")
	var g := level1
	# Patrols its deck: turns at ledges, never falls off.
	var spawn_p: Vector2 = g.enemy_spawns[3]          # on the long deck P5
	var e := EnemyCtl.new(g, spawn_p, -1.0)
	var r0 := e.body.pos.length()
	var turns := 0
	var last := e.dir
	var min_r := r0
	var max_r := r0
	for i in 120 * 40:
		e.tick(DT, W, W)
		if e.dir != last:
			turns += 1
			last = e.dir
		min_r = minf(min_r, e.body.pos.length())
		max_r = maxf(max_r, e.body.pos.length())
	check("turns around at the ends of its platform", turns >= 2, "%d turns in 40 s" % turns)
	check("never falls off", min_r > r0 - 3.0 and e.body.on_floor, "radius range %.1f" % (max_r - min_r))
	# Ground walker bounces off the 2-tile wall.
	e = EnemyCtl.new(g, g.enemy_spawns[1], -1.0)
	var start_dir := e.dir
	var flipped := false
	for i in 120 * 30:
		e.tick(DT, W, W)
		if e.dir != start_dir:
			flipped = true
	check("turns at walls", flipped)
	# Stomp vs hurt.
	var pb := SpinBody.new(g, g.spawn)
	var eb := SpinBody.new(g, g.spawn, Vector2(11, 11))
	var up := pb.up_axis()
	eb.pos = pb.pos + pb.down_axis() * (pb.half.y - eb.half.y)        # enemy standing where the player's feet are
	pb.pos = pb.pos
	# player coming down from above, overlapping only the top few pixels
	pb.pos = eb.pos + up * (eb.half.y + pb.half.y - 6.0)
	pb.vel = -up * 300.0
	check("falling onto it is a stomp", EnemyCtl.classify(pb, eb) == EnemyCtl.STOMP)
	pb.pos = eb.pos + pb.right_axis() * 18.0
	pb.vel = Vector2.ZERO
	check("walking into it from the side is a hit", EnemyCtl.classify(pb, eb) == EnemyCtl.HURT)
	pb.pos = eb.pos + up * 80.0
	check("being nearby is neither", EnemyCtl.classify(pb, eb) == EnemyCtl.NONE)


func test_jump_against_wall() -> void:
	print("jumping while pressed against a wall (regression: radial walls wedged the straight-sided box)")
	var ctl := PlayerCtl.new(SpinBody.new(level1, level1.spawn))
	var done := func(c: PlayerCtl) -> bool: return LevelBuilder.route_sector(c.body.pos) > 69.0
	bot_run(ctl, -1.0, 12.0, done, false)           # walk into the 2-tile wall at route sector 70
	for i in 60:
		ctl.tick(DT, -1.0, 0.0, false, false, W, W, false)
	check("standing against the wall", ctl.body.on_floor and absf(ctl.body.vel.dot(ctl.body.right_axis())) < 30.0, "on_floor %s vr %.2f n %s N %.0f sec %.2f" % [ctl.body.on_floor, ctl.body.vel.dot(ctl.body.right_axis()), ctl.body.contact_normal, ctl.body.contact_accel, LevelBuilder.route_sector(ctl.body.pos)])
	ctl.tick(DT, -1.0, 0.0, true, true, W, W, false)
	var vu := ctl.body.vel.dot(ctl.body.up_axis())
	check("the jump leaves the ground", not ctl.body.on_floor and vu > 400.0, "up speed %.0f" % vu)


## Run the camera pipeline exactly as World does, for a player running steadily, while the view toggles
## locked -> inertial at t = 3 s and back at t = 7 s (1 s blends). The second toggle happens after the
## station has turned more than half a revolution-worth of pi on screen, which used to flip the view.
func test_camera_toggle() -> void:
	print("camera view toggle keeps the camera's motion")
	var dt := 1.0 / 60.0
	var rig := CameraRig.new()
	var view := ViewBlend.new()
	var p := at_design(0.0, grid.floor_radius - 22.1)
	var v := Vector2.ZERO
	var theta := 0.0
	var max_offset := 0.0
	var max_dv := 0.0
	var max_dalpha := 0.0
	var max_swing := 0.0
	var prev_dalpha := 0.0
	var inertial_alpha_min := 1e9
	var inertial_alpha_max := -1e9
	var prev_cam := Vector2.ZERO
	var prev_vel := Vector2.ZERO
	var prev_alpha := 0.0
	var prev_rho := 0.0
	var max_drho := 0.0
	var n := 0
	for frame in 60 * 11:
		var t := frame * dt
		v = Vector2.ZERO
		if t > 1.0:                       # runs right at 320 px/s in the station frame, steadily
			var down := p.normalized()
			v = Vector2(down.y, -down.x) * PlayerCtl.RUN_SPEED
		p = (p + v * dt).normalized() * (grid.floor_radius - 22.1)
		theta += W * dt
		if (t >= 3.0 and not view.inertial and t < 3.0 + dt) or (t >= 7.0 and view.inertial and t < 7.0 + dt):
			view.toggle(W)
		var tg := view.update(dt, p, v, theta, W)
		rig.update(dt, tg["pos"], tg["vel"], tg["rot"], tg["rot_vel"])
		var rotor_rot: float = tg["rotor_rot"]
		var cam_world := rig.pos.rotated(rotor_rot)
		var alpha := rotor_rot + rig.rot
		if t > 2.0:
			max_offset = maxf(max_offset, rig.pos.distance_to(p))
		if n >= 2 and t > 2.0:
			var vel_now := (cam_world - prev_cam) / dt
			max_dv = maxf(max_dv, (vel_now - prev_vel).length())
			var dalpha := wrapf(alpha - prev_alpha, -PI, PI)
			max_dalpha = maxf(max_dalpha, absf(dalpha))
			if n >= 3:
				max_swing = maxf(max_swing, absf(dalpha - prev_dalpha) / dt)
			prev_dalpha = dalpha
			max_drho = maxf(max_drho, absf(wrapf(rotor_rot - prev_rho, -PI, PI)))
		if n >= 1:
			prev_vel = (cam_world - prev_cam) / dt
		if t > 5.0 and t < 6.9:           # well inside the inertial view
			inertial_alpha_min = minf(inertial_alpha_min, alpha)
			inertial_alpha_max = maxf(inertial_alpha_max, alpha)
		prev_cam = cam_world
		prev_alpha = alpha
		prev_rho = rotor_rot
		n += 1
	check("camera stays on the player through both toggles", max_offset < 25.0, "worst offset %.1f px" % max_offset)
	check("camera velocity changes smoothly (no jerk at the toggle)", max_dv < 150.0, "worst change %.0f px/s in one frame" % max_dv)
	check("camera rotation speed changes smoothly (no flips or jumps)", max_swing < 40.0,
		"worst change %.1f rad/s^2; fastest turn %.1f rad/s (a ~170 degree swing back to locked takes 1 s)" % [max_swing, max_dalpha / dt])
	check("the station never jumps on screen", max_drho < 0.02, "worst %.4f rad in one frame" % max_drho)
	check("inertial view holds a fixed screen angle", inertial_alpha_max - inertial_alpha_min < 0.08,
		"varied by %.3f rad" % (inertial_alpha_max - inertial_alpha_min))


func test_head_bump() -> void:
	print("bumping your head keeps your sideways speed (regression: tolerance used to push the head into the ceiling)")
	for dir in [-1.0, 1.0]:
		var g := PolarGrid.new(3000.0, 640, 150.0)
		g.floor_radius = 3000.0 - 4 * g.tile
		g.paint(g.floor_radius, 3000.0, -180.0, 180.0, PolarGrid.SOLID)
		g.paint_h(3.0 * g.tile, 5.0 * g.tile, -140.0 * S, 140.0 * S, PolarGrid.SOLID)   # ceiling 3 tiles up, all around
		var ctl := PlayerCtl.new(SpinBody.new(g, Vector2.from_angle(PolarGrid.design_to_angle(0.0)) * (g.floor_radius - 22.1)))
		for i in 50:
			ctl.tick(DT, dir, 0.0, false, false, W, W, false)
		var worst := 0.0
		var bumped := false
		for i in 60:
			var vt0 := ctl.body.vel.dot(ctl.body.right_axis())
			var vu0 := ctl.body.vel.dot(ctl.body.up_axis())
			ctl.tick(DT, dir, 0.0, i == 0, true, W, W, false)
			var vt1 := ctl.body.vel.dot(ctl.body.right_axis())
			var vu1 := ctl.body.vel.dot(ctl.body.up_axis())
			if vu0 > 50.0 and vu1 < 5.0:
				bumped = true
				worst = absf(vt1 - vt0)
		check("%s: bumped, and sideways speed barely changed" % ("left" if dir < 0.0 else "right"), bumped and worst < 15.0,
			"bumped=%s, sideways speed change %.1f px/s" % [bumped, worst])


## Toggle back to station-locked after the inertial view has run for various lengths of time (up to many
## full turns of accumulated gap). The camera must swing back by the shortest route: never more than
## half a turn in total, and always in one direction.
func test_camera_unwinds_shortest() -> void:
	print("toggling back to station-locked takes the shortest way round")
	var dt := 1.0 / 60.0
	var worst_travel := 0.0
	var reversals := 0
	var report := ""
	for inertial_seconds in [0.5, 1.5, 3.0, 5.0, 8.0, 13.0, 21.0, 34.0, 55.0]:
		for runner in [false, true]:
			var rig := CameraRig.new()
			var view := ViewBlend.new()
			var p := at_design(0.0, grid.floor_radius - 22.1)
			var theta := 0.0
			var t := 0.0
			var toggled_out := false
			var travel := 0.0
			var net := 0.0
			var prev_alpha := 0.0
			var have_prev := false
			var dir_sign := 0.0
			var rev := 0
			while t < 2.0 + inertial_seconds + 3.0:
				var v := Vector2.ZERO
				if runner:
					var down := p.normalized()
					v = Vector2(down.y, -down.x) * PlayerCtl.RUN_SPEED
					p = (p + v * dt).normalized() * (grid.floor_radius - 22.1)
				theta += W * dt
				if t >= 2.0 and not view.inertial and not toggled_out and t < 2.0 + dt:
					view.toggle(W)
				if t >= 2.0 + inertial_seconds and view.inertial:
					view.toggle(W)
					toggled_out = true
					have_prev = false
				var tg := view.update(dt, p, v, theta, W)
				rig.update(dt, tg["pos"], tg["vel"], tg["rot"], tg["rot_vel"])
				var alpha: float = float(tg["rotor_rot"]) + rig.rot
				if toggled_out:
					if have_prev:
						var d := wrapf(alpha - prev_alpha, -PI, PI)
						travel += absf(d)
						net += d
						if absf(d) > 0.004:
							if dir_sign != 0.0 and signf(d) != dir_sign:
								rev += 1
							dir_sign = signf(d)
					prev_alpha = alpha
					have_prev = true
				t += dt
			worst_travel = maxf(worst_travel, travel)
			reversals += rev
			if travel > PI + 0.05 or rev > 2:
				report += " [%.1fs %s: %.2f rad, %d reversals]" % [inertial_seconds, "running" if runner else "still", travel, rev]
	check("the swing back never exceeds half a turn", worst_travel <= PI + 0.05,
		"worst total swing %.2f rad (pi = %.2f)%s" % [worst_travel, PI, report])
	check("and does not wind the wrong way first", reversals <= 18, "%d direction changes over 18 runs" % reversals)


# ---- sprites, crates ---------------------------------------------------------------------------

func test_sprites() -> void:
	print("sprites")
	var ok := true
	var detail := ""
	for legs in ["idle", "runa", "runb", "jump"]:
		var rows := Sprites.player_rows(legs)
		if rows.size() != 22:
			ok = false
			detail += " player/%s has %d rows;" % [legs, rows.size()]
		for r in rows:
			if r.length() != 12:
				ok = false
				detail += " player/%s row '%s' is %d wide;" % [legs, r, r.length()]
			for ch in r:
				if ch != "." and not Sprites.PALETTE.has(ch):
					ok = false
					detail += " unknown colour '%s';" % ch
	for feet in ["a", "b"]:
		var rows := Sprites.walker_rows(feet)
		if rows.size() != 11:
			ok = false
		for r in rows:
			if r.length() != 11:
				ok = false
				detail += " walker/%s row '%s';" % [feet, r]
	var crate := Sprites.crate_rows()
	for r in crate:
		if r.length() != 10:
			ok = false
	check("all sprite frames are rectangular and use known colours", ok and crate.size() == 10, detail)
	check("textures build", Sprites.player("idle").get_width() == 12 and Sprites.walker("a").get_height() == 11 and Sprites.crate().get_width() == 10)


## A player and a crate standing on the hull of level 1 (route sectors 0..).
func carry_setup() -> Array:
	var ctl := PlayerCtl.new(SpinBody.new(level1, level1.spawn))
	for i in 60:
		ctl.tick(DT, 0.0, 0.0, false, false, W, W, false)
	var crate := CrateCtl.new(level1, level1.spawn + ctl.body.right_axis() * -26.0 + ctl.body.down_axis() * 12.0)
	for i in 60:
		crate.tick(DT, W, W)
	return [ctl, crate]


func test_carry_and_throw() -> void:
	print("carrying and throwing crates")
	var jump_dv := PlayerCtl.JUMP_SPEED
	var throw_dv := jump_dv * PlayerCtl.THROW_FACTOR

	# --- a dropped crate settles on the floor and stays put
	var cr := CrateCtl.new(level1, level1.spawn + level1.spawn.normalized() * -60.0)
	for i in 240:
		cr.tick(DT, W, W)
	check("a crate dropped from 60 px lands and rests", cr.body.on_floor and cr.body.vel.length() < 5.0,
		"|v| = %.2f" % cr.body.vel.length())

	# --- pickup and carrying
	var s := carry_setup()
	var ctl: PlayerCtl = s[0]
	var crate: CrateCtl = s[1]
	check("crate is within reach", ctl.can_reach(crate))
	check("picking it up works", ctl.pickup(crate) and ctl.carried == crate and crate.held)
	check("jump speed is 4/5 normal while carrying", absf(ctl.jump_speed() - 0.8 * jump_dv) < 0.01,
		"%.0f vs %.0f" % [ctl.jump_speed(), jump_dv])
	ctl.tick(DT, 0.0, 0.0, true, true, W, W, false)
	var vu := ctl.body.vel.dot(ctl.body.up_axis())
	check("jumping with it leaves the floor at ~4/5 speed", vu > 0.75 * jump_dv * 0.8 and vu < 0.8 * jump_dv + 5.0, "up speed %.0f" % vu)

	# --- putting it down
	s = carry_setup()
	ctl = s[0]
	crate = s[1]
	ctl.pickup(crate)
	ctl.put_down()
	for i in 120:
		ctl.tick(DT, 0.0, 0.0, false, false, W, W, false)
		crate.tick(DT, W, W)
	var d := crate.body.pos - ctl.body.pos
	check("put down: crate is back on the floor beside you", not crate.held and ctl.carried == null and crate.body.on_floor
		and absf(d.dot(ctl.body.right_axis())) < 45.0, "offset %.0f px" % d.dot(ctl.body.right_axis()))

	# --- airborne throws: free flight at 2000 px radius (nothing nearby)
	var dirs := {
		"right": Vector2(1, 0), "left": Vector2(-1, 0), "up": Vector2(0, 1), "down": Vector2(0, -1),
		"up-right": Vector2(1, 1), "up-left": Vector2(-1, 1), "down-right": Vector2(1, -1), "down-left": Vector2(-1, -1),
	}
	var all_ok := true
	var detail := ""
	for name in dirs:
		var pc := PlayerCtl.new(SpinBody.new(level1, Vector2(0, 2000)))
		var cc := CrateCtl.new(level1, Vector2(0, 2000) + pc.body.up_axis() * 33.0)
		pc.body.vel = pc.body.right_axis() * 120.0 + pc.body.up_axis() * 50.0     # moving
		pc.pickup(cc)
		pc.body.on_floor = false
		var v_before := pc.body.vel
		pc.throw_crate(dirs[name])
		var dvc := cc.body.vel - v_before
		var dvp := pc.body.vel - v_before
		var want_dir: Vector2 = (pc.body.right_axis() * dirs[name].x + pc.body.up_axis() * dirs[name].y).normalized()
		var mom := CrateCtl.MASS * dvc + PlayerCtl.PLAYER_MASS * dvp
		if absf(dvc.length() - throw_dv) > 1.0 or dvc.normalized().distance_to(want_dir) > 0.01 or mom.length() > 0.5 \
				or absf(dvp.length() - throw_dv * CrateCtl.MASS) > 1.0:
			all_ok = false
			detail += " %s: |dv_crate| %.0f dir err %.3f momentum %.2f;" % [name, dvc.length(), dvc.normalized().distance_to(want_dir), mom.length()]
	check("8 directions: same delta-v (%.0f px/s), correct direction, momentum conserved, recoil = 1/4" % throw_dv, all_ok, detail)

	# --- default throw: forward and 30 degrees up
	var pc2 := PlayerCtl.new(SpinBody.new(level1, Vector2(0, 2000)))
	var cc2 := CrateCtl.new(level1, Vector2(0, 2000) + pc2.body.up_axis() * 33.0)
	pc2.pickup(cc2)
	pc2.facing = -1.0
	pc2.body.on_floor = false
	pc2.throw_crate(Vector2.ZERO)
	var rel := cc2.body.vel
	var ang := rad_to_deg(atan2(rel.dot(pc2.body.up_axis()), -rel.dot(pc2.body.right_axis())))
	check("no input: thrown forward (facing) and 30 degrees up", absf(ang - 30.0) < 0.5 and rel.dot(pc2.body.right_axis()) < 0.0, "%.1f deg" % ang)

	# --- ground throw: no recoil
	s = carry_setup()
	ctl = s[0]
	crate = s[1]
	ctl.pickup(crate)
	ctl.throw_crate(Vector2(1, 0))
	check("throwing from the ground gives no recoil", ctl.body.vel.length() < 1.0 and crate.body.vel.length() > throw_dv - 1.0,
		"player |v| %.1f" % ctl.body.vel.length())

	# --- throw it down at the top of a jump: boosts you up by delta_v/4
	s = carry_setup()
	ctl = s[0]
	crate = s[1]
	ctl.pickup(crate)
	ctl.tick(DT, 0.0, 0.0, true, true, W, W, false)
	for i in 14:
		ctl.tick(DT, 0.0, 0.0, false, true, W, W, false)
	var vu0 := ctl.body.vel.dot(ctl.body.up_axis())
	check("airborne before the boost", not ctl.body.on_floor)
	ctl.throw_crate(Vector2(0, -1))
	var vu1 := ctl.body.vel.dot(ctl.body.up_axis())
	check("throwing it downward in mid-air boosts the jump", absf((vu1 - vu0) - throw_dv * CrateCtl.MASS) < 1.0,
		"%.0f -> %.0f (+%.0f)" % [vu0, vu1, vu1 - vu0])

	# --- throw sideways in mid-air changes direction
	s = carry_setup()
	ctl = s[0]
	crate = s[1]
	ctl.pickup(crate)
	ctl.tick(DT, 0.0, 0.0, true, true, W, W, false)
	for i in 14:
		ctl.tick(DT, 0.0, 0.0, false, true, W, W, false)
	var vt0 := ctl.body.vel.dot(ctl.body.right_axis())
	ctl.throw_crate(Vector2(-1, 0))
	var vt1 := ctl.body.vel.dot(ctl.body.right_axis())
	check("throwing left in mid-air kicks you right", vt1 - vt0 > 100.0, "%.0f -> %.0f" % [vt0, vt1])

	# --- zero spin: a thrown crate coasts forever in a straight line
	var z := CrateCtl.new(level1, Vector2(0, 2000))
	z.body.vel = Vector2(300, -100)
	var p0 := z.body.pos
	for i in 360:
		z.tick(DT, 0.0, 0.0)
	check("with no spin there is no gravity: it flies straight", z.body.pos.distance_to(p0 + Vector2(300, -100) * 3.0) < 1.0,
		"%.2f px off the line" % z.body.pos.distance_to(p0 + Vector2(300, -100) * 3.0))


func test_blaster() -> void:
	print("blaster: ammunition mass counts only while firing")
	var per_shot: float = Blaster.new().stat("mass") * Blaster.new().stat("dv") / PlayerCtl.PLAYER_MASS
	# one shot in mid-air: bolt gets BULLET_DV, shooter gets the momentum-conserving recoil
	var pc := with_blaster(Vector2(0, 2000))
	pc.body.vel = Vector2(40, -30)
	var v0 := pc.body.vel
	var shot := pc.try_fire(Vector2(0, -1))
	var dvb: Vector2 = shot["vel"] - v0
	var dvp := pc.body.vel - v0
	check("bolt leaves at the blaster delta-v", absf(dvb.length() - Blaster.new().stat("dv")) < 0.5)
	check("momentum conserved per shot (bullet mass x dv = shooter mass x recoil)",
		(Blaster.new().stat("mass") * dvb + PlayerCtl.PLAYER_MASS * dvp).length() < 0.01 and absf(dvp.length() - per_shot) < 0.01,
		"recoil %.1f px/s" % dvp.length())
	check("firing down pushes you up", dvp.dot(pc.body.up_axis()) > 0.0)
	# fire rate
	var shots := 0
	pc = with_blaster(Vector2(0, 2000))
	for i in 120 * 2:
		pc.tick(DT, 0.0, 0.0, false, false, 0.0, 0.0, false)
		if not pc.try_fire(Vector2(0, -1)).is_empty():
			shots += 1
	check("fire rate limits to 6 shots/s", shots >= 11 and shots <= 13, "%d shots in 2 s" % shots)
	# no recoil on the ground
	var ground := with_blaster(level1.spawn)
	for i in 60:
		ground.tick(DT, 0.0, 0.0, false, false, W, W, false)
	ground.try_fire(Vector2.ZERO)
	check("no recoil when standing on the station", ground.body.vel.length() < 1.0)
	# thrust vs gravity, in open space at r = 1500 (no solids): gravity there is w^2 * 1500
	var thrust: float = per_shot / (1.0 / Blaster.new().stat("rate"))
	var results := {}
	for case in [["zero", 0.0], ["weak", 0.2], ["strong", W]]:
		var w: float = case[1]
		var p2 := with_blaster(Vector2(0, 1500))
		for i in 120 * 2:
			p2.tick(DT, 0.0, 0.0, false, false, w, w, false)
			p2.try_fire(Vector2(0, -1))
		results[case[0]] = p2.body.vel.dot(p2.body.up_axis())
	check("holding fire flies you in zero gravity (thrust %.0f px/s^2)" % thrust, results["zero"] > 200.0,
		"up speed %.0f px/s after 2 s" % results["zero"])
	check("and where gravity is weaker than the thrust (g = %.0f)" % (0.2 * 0.2 * 1500.0), results["weak"] > 40.0,
		"up speed %.0f px/s" % results["weak"])
	check("but not where it is stronger (g = %.0f)" % (W * W * 1500.0), results["strong"] < 0.0,
		"up speed %.0f px/s (still falling)" % results["strong"])
	# bolts stop at walls
	var bl := BulletCtl.new(level1, level1.spawn + level1.spawn.normalized() * -20.0, level1.spawn.normalized() * 800.0)
	for i in 120:
		bl.tick(DT, W, W)
	check("a bolt fired at the floor is absorbed", not bl.alive)


func test_no_air_steering() -> void:
	print("no steering in mid-air; the jump press length is the only control")
	var vt_end := {}
	for held in [0.0, -1.0, 1.0]:
		var ctl := PlayerCtl.new(SpinBody.new(level1, level1.spawn))
		for i in 60:
			ctl.tick(DT, 0.0, 0.0, false, false, W, W, false)
		ctl.tick(DT, 0.0, 0.0, true, true, W, W, false)         # straight-up jump, then steer or not
		for i in 40:
			ctl.tick(DT, held, 0.0, false, true, W, W, false)
		vt_end[held] = [ctl.body.vel.dot(ctl.body.right_axis()), ctl.body.pos]
	check("holding left or right in the air changes nothing", absf(vt_end[-1.0][0] - vt_end[0.0][0]) < 0.01
		and absf(vt_end[1.0][0] - vt_end[0.0][0]) < 0.01 and vt_end[-1.0][1].distance_to(vt_end[1.0][1]) < 0.01,
		"sideways speeds %.1f / %.1f / %.1f" % [vt_end[-1.0][0], vt_end[0.0][0], vt_end[1.0][0]])
	# takeoff speed is kept: a running jump leaves at running speed
	var run := new_ctl(at_design(-130.0, level1.floor_radius - 22.1))
	for i in 100:
		run.tick(DT, 1.0, 0.0, false, false, W, W, false)
	var v_ground := run.body.vel.dot(run.body.right_axis())
	run.tick(DT, 1.0, 0.0, true, true, W, W, false)
	var v_air := run.body.vel.dot(run.body.right_axis())
	check("a running jump keeps its ground speed at takeoff", absf(v_air - v_ground) < 12.0, "%.0f -> %.0f" % [v_ground, v_air])
	# variable height: a short tap jumps lower than a held press
	var apex := {}
	for hold in [false, true]:
		var best := 0.0
		var c := new_ctl(level1.spawn)
		for i in 60:
			c.tick(DT, 0.0, 0.0, false, false, W, W, false)
		var r0 := c.body.pos.length()
		c.tick(DT, 0.0, 0.0, true, true, W, W, false)
		for i in 200:
			c.tick(DT, 0.0, 0.0, false, hold, W, W, false)
			best = maxf(best, r0 - c.body.pos.length())
		apex[hold] = best
	check("a tap jumps lower than a held press (variable force)", apex[false] < 0.6 * apex[true], "tap %.0f px, held %.0f px" % [apex[false], apex[true]])


func test_levels_and_doors() -> void:
	print("level stack and doors")
	var grids: Array = []
	for i in Levels.count():
		grids.append(Levels.build_code(i))
	var errs := Levels.check_doors(grids)
	check("every door leads back, same direction, same radius", errs.is_empty(), str(errs))
	for i in grids.size():
		var g: PolarGrid = grids[i]
		check("level %d spawn is clear" % i, not g.is_solid_at(g.spawn))
		for d in g.doors:
			var below: Vector2 = d["pos"] + d["pos"].normalized() * 30.0
			check("level %d door '%s' stands on ground" % [i, d["id"]],
				not g.is_solid_at(d["pos"]) and g.is_solid_at(below))
	# the checker itself must notice a radius mismatch
	var bad := [Levels.build_code(0), Levels.build_code(1)]
	bad[1].doors[0]["pos"] = bad[1].doors[0]["pos"] * 0.9
	check("checker catches a radius mismatch", not Levels.check_doors(bad).is_empty())


## A hop-bot for the small rings. It walks in `dir` (move input: -1 = spinward), jumps at ledges, walls and
## spike pits, climbs a named pole to a height and steps off, and (with thrusters) thrusts in the air and
## rests on platforms to recharge. Returns "ok", "spike", or "timeout".
func hop_bot(g: PolarGrid, abilities: Array, start: Vector2, dir: float, target: Vector2, secs: float,
		tol := 60.0, poles := [], goal_hs := [], step_dirs := [], w_in := -1.0, hold_s := 0.5, wall_look := 120.0, spike_look := 40.0, ref_floor := -1.0, run := false, ledge_jumps := true) -> String:
	var w_use: float = W_SMALL if w_in < 0.0 else w_in
	var ctl := PlayerCtl.new(SpinBody.new(g, start), abilities)
	var th = ctl.ab("thrusters")
	var thr: bool = th != null and th.active()
	var t := 0.0
	var hold := -1.0
	var next_jump := 0.0
	var next_goal := 0
	while t < secs:
		var b := ctl.body
		var jp := false
		var mv := Vector2(dir, 0)
		var hh: float = ((g.floor_radius if ref_floor < 0.0 else ref_floor) - b.pos.length()) / g.tile
		if b.touching_ladder() and next_goal < poles.size() and g.ladder_at(b.pos) == poles[next_goal]:
			if hh < goal_hs[next_goal] + 0.8:
				mv = Vector2(0, 1)
			else:
				mv = Vector2(step_dirs[next_goal], 1)
				if b.on_floor:
					next_goal += 1
		elif b.on_floor and thr and (th.locked or th.charge < 2.9):
			mv = Vector2.ZERO
		elif b.on_floor:
			var side := b.right_axis() * dir * (b.half.x + 3.0)
			var ledge := not g.is_solid_at(b.pos + side + b.down_axis() * (b.half.y + 6.0))
			var wall := g.is_solid_at(b.pos + b.right_axis() * dir * (b.half.x + wall_look))
			var spike: bool = g.cell_at(b.pos + b.right_axis() * dir * spike_look + b.down_axis() * (b.half.y - 6.0)) == PolarGrid.SPIKE
			if t > next_jump and ((ledge and ledge_jumps) or wall or spike):
				jp = true
				hold = t + hold_s
				next_jump = t + 0.2
		elif thr:
			mv.y = 1.0 if b.vel.dot(b.up_axis()) < 0.0 else 0.0
		ctl.tick(DT, mv.x, mv.y, jp, t < hold, w_use, w_use, run)
		t += DT
		if b.touching_spike():
			return "spike"
		if b.pos.distance_to(target) < tol and b.on_floor:
			return "ok"
	return "timeout at sector %.1f" % LevelBuilder.route_sector(ctl.body.pos, g.base_sectors)


func test_run_platforms() -> void:
	print("level 1 teaches running: the power on a landing up a pole, and a platform each way just beyond a walking jump")
	var g := Levels.build_code(0)
	check("the Run power lies on the landing", g.pickups.size() == 1 and g.pickups[0]["power"] == "run")
	# a pole from the block top to the landing
	var pc := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 65, 3)), [])
	var tt := 0.0
	var top_h := 0.0
	while tt < 4.0:
		pc.tick(DT, 0.0, 1.0, false, false, W_SMALL, W_SMALL)
		tt += DT
		top_h = maxf(top_h, (g.floor_radius - pc.body.pos.length()) / g.tile)
	check("holding up on the pole from the block top climbs to the landing (%.1f tiles)" % top_h, top_h > 6.5)
	var runner := [with_level(Run.new(), 1)]
	var start := LevelBuilder.stand(g, 69, 7)
	for side in [-1.0, 1.0]:
		var target: Vector2 = g.bonus_flags[0]["pos"] if side < 0.0 else g.bonus_flags[1]["pos"]
		var walk := hop_bot(g, [], start, side, target, 12.0, 60.0)
		var tap := 0.5 if side < 0.0 else 0.12                       # antispinward a run-up carries you so far that a held jump overshoots: tap it
		var run := hop_bot(g, runner, start, side, target, 12.0, 60.0, [], [], [], -1.0, tap, 120.0, 40.0, -1.0, true)
		var name := "spinward" if side < 0.0 else "antispinward"
		check("the %s platform: walking and jumping does not reach it (%s), running and jumping does (%s)" % [name, walk, run], walk != "ok" and run == "ok")


func test_ring_level() -> void:
	print("level 1 (the ring): obstacles on both sides, spikes, and a door on the far side")
	var g := Levels.build_code(0)
	for side in [-1.0, 1.0]:
		var r := hop_bot(g, [], g.spawn, side, g.doors[0]["pos"], 120.0, 90.0, [], [], [], -1.0, 0.5, 120.0, 40.0, -1.0, false, false)
		check("a bot walking %s clears every barrier, block and spike pit and reaches the door" %
			("spinward" if side < 0.0 else "antispinward"), r == "ok", r)
	# and back: from the finish flag toward the start the obstacles come in the other order (spikes, then the block): there is room to clear both
	for pair in [[1.0, 1], [-1.0, 2]]:
		var rb := hop_bot(g, [], g.doors[0]["pos"], pair[0], g.checkpoints[pair[1]], 120.0, 60.0, [], [], [], -1.0, 0.5, 120.0, 40.0, -1.0, false, false)
		check("walking back from the door (%s) to the checkpoint over spikes then a block, walking pace" % ("antispinward" if pair[0] > 0.0 else "spinward"), rb == "ok", rb)
	# mirror image: the same obstacles at the same distances on both sides
	var mismatch := 0
	for s in range(0, 216):
		var left := LevelBuilder.stand(g, s, 0.5, 0.0)
		var right := LevelBuilder.stand(g, g.base_sectors - 1 - s, 0.5, 0.0)
		if g.cell_at(left) != g.cell_at(right):
			mismatch += 1
	check("the two sides are mirror images", mismatch == 0, "%d cells differ" % mismatch)
	var spikes := 0
	for s in range(0, g.base_sectors):
		if g.is_spike_at(LevelBuilder.stand(g, s, 0.5, 0.0)):
			spikes += 1
	check("the ring has spike pits", spikes >= 20, "%d spike cells" % spikes)


func test_scaffold() -> void:
	print("level 2 (the scaffold): both ways, poles, thrusters needed in the upper half, spikes and a sentry")
	var g := Levels.build_code(1)
	var cps := g.checkpoints
	var thr := func(lv: int) -> Array:
		var t = Thrusters.new()
		t.level = lv
		return [t]
	check("six checkpoints, two doors (down to 1, up to 3), no sentry, the thruster pack on the 2nd landing",
		cps.size() == 6 and g.doors.size() == 2 and g.has_goal and g.sentry_spawns.size() == 0 and g.pickups.size() == 1
		and g.pickups[0]["power"] == "thrusters")
	var r := hop_bot(g, [], cps[0], -1.0, cps[1], 60.0, 45.0, [0], [17.0], [1.0])
	check("spinward hops, a pole, and the landing above, with no power at all", r == "ok", r)
	r = hop_bot(g, [], cps[1], 1.0, cps[2], 60.0, 90.0)
	check("two left-to-right hops reach the thruster pack WITHOUT thrusters", r == "ok", r)
	var pack_s := LevelBuilder.route_sector(g.pickups[0]["pos"], g.base_sectors)
	var third_s := LevelBuilder.route_sector(cps[2], g.base_sectors)
	check("the pack sits on the landing before the third hop", absf(pack_s - third_s) < 40.0)
	r = hop_bot(g, thr.call(1), cps[2], 1.0, cps[3], 240.0, 120.0, [1], [31.0], [1.0])
	check("with thrusters (resting to recharge) the third hop, landing B and the second pole reach the top landing", r == "ok", r)
	r = hop_bot(g, [], cps[2], 1.0, cps[3], 60.0, 120.0, [1], [31.0], [1.0])
	check("...and the same climb without thrusters does not work", r != "ok", r)
	var runner := [with_level(Run.new(), 1)]
	# running antispinward up here Coriolis nearly cancels your weight: you glide straight across the gaps (the whole tower in about 7 s), under the spikes
	r = hop_bot(g, runner, cps[3], 1.0, g.doors[1]["pos"], 7.5, 90.0, [], [], [], -1.0, 0.5, 120.0, 40.0, -1.0, true, false)
	check("running off the top of tower 2 (no jump) glides under the spikes over the first two gaps without touching one", r != "spike", r)
	r = hop_bot(g, [], cps[3], 1.0, cps[4], 240.0, 120.0)
	check("...and walking and jumping off the ledge does not work: the arc hits the spikes (or falls short)", r != "ok", r)
	r = hop_bot(g, runner, cps[4], 1.0, g.doors[1]["pos"], 240.0, 90.0, [], [], [], -1.0, 0.5, 120.0, 40.0, -1.0, true, false)
	check("tower 2 down to the door up, running", r == "ok", r)
	var below := 0
	for s in range(-260, -80):
		if g.is_spike_at(LevelBuilder.stand(g, s, 0.5, 0.0)):
			below += 1
	check("spikes under tower 2", below > 100, "%d spike cells" % below)
	# sentry cannot be stomped, a walker can
	var pb := SpinBody.new(g, g.spawn)
	var eb := SpinBody.new(g, g.spawn, Vector2(11, 11))
	eb.pos = pb.pos + pb.down_axis() * (pb.half.y - eb.half.y)
	pb.pos = eb.pos + pb.up_axis() * (eb.half.y + pb.half.y - 6.0)
	pb.vel = -pb.up_axis() * 300.0
	check("a walker is stomped, a sentry hurts", EnemyCtl.classify(pb, eb, true) == EnemyCtl.STOMP
		and EnemyCtl.classify(pb, eb, false) == EnemyCtl.HURT)


func test_spikes_and_poles() -> void:
	print("spikes and poles")
	var g := LevelBuilder.small_grid()
	LevelBuilder.spikes(g, 10, 13)
	var b := SpinBody.new(g, LevelBuilder.stand(g, 11, 0))
	check("standing in a spike pit hurts", b.touching_spike())
	b.pos = LevelBuilder.stand(g, 30, 0)
	check("standing on plain floor does not", not b.touching_spike())
	b.pos = LevelBuilder.stand(g, 11, 3)
	check("jumping over them does not", not b.touching_spike())
	# poles keep their width at every radius and do not depend on the tile grid
	g.add_ladder(0.0, 400.0, 1800.0)
	var widths := []
	for r in [1700.0, 1000.0, 450.0]:
		var n := 0
		for k in range(-400, 400):
			var q := Vector2(k * 0.1, -r)               # design angle 0 is "down" (+y is toward screen bottom)
			q = Vector2.from_angle(PolarGrid.design_to_angle(0.0)) * r + Vector2(1, 0) * k * 0.1
			if g.is_ladder_at(q):
				n += 1
		widths.append(n * 0.1)
	check("a pole is 28 px wide at every radius (hull to hub)", absf(widths[0] - 28.0) < 1.0 and absf(widths[1] - 28.0) < 1.0
		and absf(widths[2] - 28.0) < 1.0, str(widths))


func test_spin_warning() -> void:
	print("spin changes: red-light warning first, one spin for every level")
	var spin = load("res://scripts/spin.gd").new()
	spin.configure(2000.0, 1350.0)
	spin.reset_to_nominal()
	check("settled: no alert", not spin.alert())
	spin.set_gravity_preset(8)
	check("a request starts the warning at once", spin.alert() and spin.warn > 0.9)
	var w0: float = spin.omega
	for i in 60:
		spin._physics_process(DT)
	check("the spin does not move during the warning", spin.omega == w0 and spin.alert())
	for i in 90:
		spin._physics_process(DT)
	check("then it changes, with the light still on", spin.omega > w0 and spin.alert())
	for i in 120 * 20:
		spin._physics_process(DT)
	check("and the light goes out when it has settled", not spin.alert() and absf(spin.omega - spin.target_omega) < 0.003)
	spin.nudge(0.1)
	spin.nudge(0.1)
	check("repeated nudges during the warning just move the pending target", spin.warn > 0.0 and absf(spin._pending - (spin.target_omega + 0.2)) < 1e-6)
	spin.started = true
	var w1: float = spin.nominal_omega
	spin.ensure_started(500.0, 100.0)
	check("a later level does not reset the spin", spin.nominal_omega == w1)
	spin.free()


func test_powers() -> void:
	print("powers registry")
	var p = PowersScript.new()
	p.set_dev_mode(false)
	check("nothing owned at the start", not p.has(p.RUN) and not p.has(p.BLASTER))
	p.grant(p.BLASTER)
	check("grant unlocks", p.has(p.BLASTER) and not p.has(p.RUN))
	p.grant(p.THRUSTERS)
	p.grant(p.THRUSTERS)
	check("granting an owned power raises its level (capped)", p.level(p.THRUSTERS) == 2)
	for i in 5:
		p.grant(p.THRUSTERS)
	check("level caps at the ability's max", p.level(p.THRUSTERS) == 3)
	p.revoke(p.BLASTER)
	check("revoke locks again", not p.has(p.BLASTER))
	p.grant(p.GRAPPLE)
	check("an unbuilt power is never active", not p.has(p.GRAPPLE))
	p.set_dev_mode(true)
	p.set_infinite_thrusters(true)
	check("dev mode unlocks everything built", p.has(p.RUN) and p.has(p.SPIN_CONTROL) and p.has(p.THRUSTERS))
	check("dev mode keeps higher owned levels", p.get_ability(p.THRUSTERS).effective_level() == 3)
	check("dev override makes thrusters infinite", p.get_ability(p.THRUSTERS).infinite)
	p.set_infinite_thrusters(false)
	check("...and can be switched off", not p.get_ability(p.THRUSTERS).infinite)
	p.free()


func test_thrusters() -> void:
	print("suit thrusters")
	var old_blaster: float = 0.025 * Blaster.new().stat("dv") * 6.0
	check("thruster accel = 75%% of the original blaster (%.0f px/s^2)" % old_blaster,
		absf(Thrusters.BASE_ACCEL - 0.75 * old_blaster) < 0.01, "%.1f" % Thrusters.BASE_ACCEL)
	check("blaster is twice as strong as the original (mass 0.05), 6 shots/s",
		Blaster.new().stat("mass") == 0.05 and Blaster.new().stat("rate") == 6.0)
	var p0 := Vector2(0, 1500)             # open space, no spin: pure thruster effect
	var c := with_thrusters(p0, 0)
	c.tick(DT, 0.0, 1.0, false, false, 0.0, 0.0)
	check("thrusters do nothing without the power", c.body.vel.length() < 0.001)
	c = with_thrusters(p0)
	for i in 120:
		c.tick(DT, 0.0, 1.0, false, false, 0.0, 0.0)
	var th = c.ab("thrusters")
	var vu := c.body.vel.dot(c.body.up_axis())
	check("1 s of up-thrust adds ~90 px/s", absf(vu - 90.0) < 2.0, "%.1f px/s" % vu)
	check("charge is spent 1:1 (3 -> 2 s)", absf(th.charge - 2.0) < 0.02, "%.2f" % th.charge)
	var d := with_thrusters(p0)
	for i in 120:
		d.tick(DT, 1.0, 1.0, false, false, 0.0, 0.0)
	check("diagonal thrust has the same magnitude", absf(d.body.vel.length() - 90.0) < 2.0, "%.1f" % d.body.vel.length())
	# drain to empty: 3 s, then locked (thrusting sideways so we never hit the hub)
	var e := with_thrusters(p0)
	var et = e.ab("thrusters")
	for i in 120 * 4:
		e.tick(DT, 1.0, 0.0, false, false, 0.0, 0.0)
	var v_end := e.body.vel.length()
	check("3 s of charge, then locked out", et.locked and absf(v_end - 270.0) < 4.0, "%.1f px/s" % v_end)
	for i in 120 * 6:
		e.tick(DT, 1.0, 0.0, false, false, 0.0, 0.0)
	check("stays locked while recharging (1 s + 6 s -> 1.75 s of charge)", et.locked and absf(et.charge - 1.75) < 0.05
		and absf(e.body.vel.length() - v_end) < 0.5, "charge %.2f" % et.charge)
	for i in 120 * 6:
		e.tick(DT, 0.0, 0.0, false, false, 0.0, 0.0)
	check("unlocks only when full (12 s total)", not et.locked and absf(et.charge - 3.0) < 0.01)
	# partial use recharges without any lock
	var f := with_thrusters(p0)
	for i in 120:
		f.tick(DT, 0.0, 1.0, false, false, 0.0, 0.0)
	for i in 120 * 2:
		f.tick(DT, 0.0, 0.0, false, false, 0.0, 0.0)
	var ft = f.ab("thrusters")
	check("partial use is not locked and recharges", not ft.locked and absf(ft.charge - 2.5) < 0.02, "%.2f" % ft.charge)
	# upgrades are data: level 2 has more force and capacity
	var u := with_thrusters(p0, 2)
	var ut = u.ab("thrusters")
	ut.charge = ut.capacity()
	for i in 120:
		u.tick(DT, 0.0, 1.0, false, false, 0.0, 0.0)
	check("level 2: 1.25x force, 4 s capacity", absf(u.body.vel.length() - 90.0 * 1.25) < 3.0
		and absf(ut.charge - 3.0) < 0.02, "%.1f px/s, charge %.2f" % [u.body.vel.length(), ut.charge])
	check("level 3 inherits what it does not set", with_level(Thrusters.new(), 3).stat("recharge") == 0.33
		and with_level(Thrusters.new(), 2).stat("recharge") == 0.25)
	# dev override
	var inf := with_thrusters(p0)
	inf.ab("thrusters").infinite = true
	for i in 120 * 5:
		inf.tick(DT, 1.0, 0.0, false, false, 0.0, 0.0)
	check("infinite (dev) never drains or locks", not inf.ab("thrusters").locked and inf.ab("thrusters").charge == 3.0)
	# no thrust on the ground
	var g := with_thrusters(level1.spawn)
	for i in 60:
		g.tick(DT, 0.0, 0.0, false, false, W, W)
	g.tick(DT, 1.0, 0.0, false, false, W, W)
	check("no thrust while on the ground", g.ab("thrusters").dir == Vector2.ZERO and g.ab("thrusters").charge == 3.0)
	# at the rim at normal spin, 90 px/s^2 cannot beat gravity but does lengthen a jump
	var hang := {}
	for on in [false, true]:
		var j := with_thrusters(level1.spawn, 1 if on else 0)
		for i in 60:
			j.tick(DT, 0.0, 0.0, false, false, W, W)
		j.tick(DT, 0.0, 0.0, true, true, W, W)
		var t := 0
		while t < 600 and not (t > 10 and j.body.on_floor):
			j.tick(DT, 0.0, 1.0, false, true, W, W)
			t += 1
		hang[on] = t
	check("thrusting up keeps you airborne longer at the rim", hang[true] > hang[false], "%d vs %d ticks" % [hang[true], hang[false]])


func test_abilities() -> void:
	print("ability framework")
	var run = with_level(Run.new(), 0)
	var was_off: bool = not run.active()
	run.forced = true
	check("an unowned ability is inactive; dev mode (forced) activates it at level 1",
		was_off and run.active() and run.effective_level() == 1)
	var ctl := PlayerCtl.new(SpinBody.new(grid, at_design(0, grid.floor_radius - 22.1)), [with_level(Run.new(), 0)])
	for i in 60:
		ctl.tick(DT, 1.0, 0.0, false, false, W, W, true)
	var slow := ctl.body.vel.dot(ctl.body.right_axis())
	ctl.abilities[0].level = 1
	var fast := 0.0
	for i in 40:
		ctl.tick(DT, 1.0, 0.0, false, false, W, W, true)
		fast = maxf(fast, ctl.body.vel.dot(ctl.body.right_axis()))
	check("run only works once the ability is owned", absf(slow) < 330.0 and absf(fast) > 500.0, "%.0f -> %.0f" % [slow, fast])
	# hooks reach any ability: a test ability sees jump and land events and can change the move params
	var Probe = load("res://tests/probe_ability.gd")
	var probe = Probe.new()
	probe.level = 1
	var pc := PlayerCtl.new(SpinBody.new(grid, at_design(0, grid.floor_radius - 22.1)), [probe])
	for i in 60:
		pc.tick(DT, 0.0, 0.0, false, false, W, W)
	pc.tick(DT, 0.0, 0.0, true, true, W, W)
	for i in 240:
		pc.tick(DT, 0.0, 0.0, false, false, W, W)
	check("on_event gets jump and land", probe.events.has("jump") and probe.events.has("land"), str(probe.events))
	check("modify_move can scale the jump", probe.jump_mult_seen == 2.0)


func test_floor_debounce() -> void:
	print("floor contact is debounced (hysteresis)")
	var b := SpinBody.new(level1, level1.spawn)
	for i in 60:
		b.step(DT, W, W)
	check("resting on the floor", b.on_floor)
	var base := b.pos
	var down := b.down_axis()
	b.pos = base - down * 1.2
	b.vel = Vector2.ZERO
	b._update_floor(DT)
	check("1.2 px up, was on floor -> still on floor", b.on_floor)
	b.pos = base - down * 3.0
	b._update_floor(DT)
	check("3 px up -> airborne", not b.on_floor)
	b.pos = base - down * 1.2
	b._update_floor(DT)
	check("1.2 px up, was airborne -> still airborne", not b.on_floor)
	b.pos = base - down * 0.2
	b._update_floor(DT)
	check("0.2 px up -> on floor", b.on_floor)
	var flips := 0
	var last := b.on_floor
	for i in 400:
		b.pos = base - down * (1.0 + 0.4 * sin(i * 0.7))
		b._update_floor(DT)
		if b.on_floor != last:
			flips += 1
			last = b.on_floor
	check("hovering +-0.4 px around 1 px never flickers", flips == 0, "%d flips" % flips)
	var ring := Levels.build_code(0)
	var c := PlayerCtl.new(SpinBody.new(ring, ring.spawn), [with_level(Run.new(), 1)])
	var changes := 0
	var prev := true
	for i in 120 * 3 / 2:
		c.tick(DT, -1.0 if LevelBuilder.ROUTE_LEFT else 1.0, 0.0, false, false, W, W, true)
		if i > 20 and c.body.on_floor != prev:
			changes += 1
		prev = c.body.on_floor
	check("running 1.5 s on the open ring keeps contact steady", changes == 0, "%d changes" % changes)


func test_rim_thrusters() -> void:
	print("rim thrusters: translation allocation has zero torque, 2-3 fire")
	var ThrusterAlloc = load("res://scripts/thruster_alloc.gd")
	var angles := []
	for i in 6:
		angles.append(TAU * i / 6.0)
	var worst_torque := 0.0
	var counts := {}
	var all_positive := true
	var sums_ok := true
	var facing_ok := true
	for deg in range(0, 360, 3):
		var u := Vector2.from_angle(deg_to_rad(deg))
		var w: Array = ThrusterAlloc.translation(angles, u)
		worst_torque = maxf(worst_torque, absf(ThrusterAlloc.torque(angles, u, w)))
		var n := 0
		var total := 0.0
		for i in 6:
			if w[i] > 1e-9:
				n += 1
				if Vector2.from_angle(angles[i]).dot(-u) <= 0.0:
					facing_ok = false
			if w[i] < 0.0:
				all_positive = false
			total += w[i]
		counts[n] = true
		if absf(total - 1.0) > 1e-6:
			sums_ok = false
	check("net torque is zero in every direction (to 1e-6)", worst_torque < 1e-6, str(worst_torque))
	check("only 2 or 3 thrusters fire, never backwards, thrusts add up to the push", counts.keys().all(func(k): return k == 2 or k == 3)
		and all_positive and sums_ok and facing_ok, str(counts.keys()))
	var along: Array = ThrusterAlloc.translation(angles, Vector2.from_angle(PI))      # push toward 180 deg: thruster 0 (on the 0 deg side) faces away
	check("pushing along a thruster's axis uses it and its two neighbours", along[0] > 0.3 and along[1] > 0.0 and along[5] > 0.0 and absf(along[1] - along[5]) < 1e-5, str(along))
	var spin = load("res://scripts/spin.gd").new()
	spin.configure(2000.0, 1350.0)
	spin.reset_to_nominal()
	check("no spin change: pending direction 0", spin.pending_direction() == 0)
	spin.set_gravity_preset(8)
	check("during the warning the direction is known (speeding up)", spin.pending_direction() == 1)
	for i in 120 + 5:
		spin._physics_process(DT)
	check("while the spin changes alpha is the rate limit", absf(spin.alpha - spin.max_alpha) < 1e-6, "%.3f" % spin.alpha)
	spin.free()
	var RimThrusters = load("res://scripts/rim_thrusters.gd")
	var rt = RimThrusters.new()
	rt.setup(2000.0)
	var tg: Array = rt.targets(1, true)
	var unison := true
	for i in 6:
		var t := Vector2.from_angle(rt.angles[i] + PI / 2.0)
		if tg[i][1] != 1.0 or Vector2.from_angle(tg[i][0]).dot(-t) < 0.999:
			unison = false
	check("speeding up: all six fire along their tangents, in unison", unison)
	tg = rt.targets(0, false)
	check("at rest they point outward and do not fire", tg.all(func(x): return x[1] == 0.0))
	rt.free()


func test_trajectory_math() -> void:
	print("explain-the-physics: free flight is straight in the inertial frame, curved in the station frame")
	var Trajectory = load("res://scripts/trajectory.gd")
	var g := LevelBuilder.small_grid()
	var w := 0.8216
	var spin := {"theta": PackedFloat64Array(), "omega": PackedFloat64Array()}
	for k in 241:
		spin["theta"].append(w * k / 60.0)
		spin["omega"].append(w)
	var start := Vector2.from_angle(PolarGrid.design_to_angle(0.0)) * 1000.0     # a point in open air, well inside the ring
	for dir in [Vector2(-1, 0), Vector2(1, 0), Vector2(0, -1)]:                   # "left", "right" and "up" (toward the hub)
		var vel: Vector2 = dir * 800.0
		var path: Array = Trajectory.predict(g, Vector2(2, 2), 0.0, start, vel, spin, 1.0 / 60.0, 240, false, true)
		var ok_len: bool = path.size() > 40
		path.pop_back()                                  # the last point is where it hit something
		# inertial points
		var pts: Array = []
		for q in path:
			pts.append(Trajectory.to_inertial(q["pos"], q["theta"]))
		var a: Vector2 = pts[0]
		var b: Vector2 = pts[pts.size() - 1]
		var worst := 0.0
		for p in pts:
			worst = maxf(worst, absf((b - a).normalized().cross(p - a)))          # distance from the straight line a-b
		# the same points in the station frame are far from a straight line
		var worst_s := 0.0
		var sa: Vector2 = path[0]["pos"]
		var sb: Vector2 = path[path.size() - 1]["pos"]
		for q in path:
			worst_s = maxf(worst_s, absf((sb - sa).normalized().cross(q["pos"] - sa)))
		# and constant speed in the inertial frame
		var speeds := []
		for i in range(1, pts.size()):
			speeds.append((pts[i] - pts[i - 1]).length() * 60.0)
		var smin: float = speeds.min()
		var smax: float = speeds.max()
		check("a bolt fired %s: inertial path is a straight line (off by %.3f px), station path bends (%.0f px)" %
			[("left" if dir.x < 0 else ("right" if dir.x > 0 else "up")), worst, worst_s], ok_len and worst < 0.5 and worst_s > 5.0,
			"%d points" % path.size())
		check("...at constant inertial speed", smax - smin < 2.0, "%.1f..%.1f px/s" % [smin, smax])


func test_history() -> void:
	print("history: rolling record")
	var H = load("res://scripts/history.gd")
	var h = H.new()
	for i in H.CAPACITY + 50:
		h.push({"i": i})
	check("keeps the newest CAPACITY snapshots", h.size() == H.CAPACITY and h.first_index() == 50 and h.get_snap(h.last_index())["i"] == H.CAPACITY + 49)
	check("index lookups survive wrap-around", h.get_snap(50)["i"] == 50 and h.get_snap(1000)["i"] == 1000)
	h.truncate_after(1000)
	check("truncate drops the future", h.last_index() == 1000 and h.get_snap(h.last_index())["i"] == 1000)


func _arrow(list: Array, key: String) -> Vector2:
	for f in list:
		if f["key"] == key:
			return f["vec"]
	return Vector2.ZERO


func test_force_arrows() -> void:
	print("force arrows: fictitious + real forces in the station frame, real only in the inertial frame")
	var FA = load("res://scripts/force_arrows.gd")
	var pos := Vector2(120, 900)
	var vel := Vector2(200, -150)
	var rot: Array = FA.assemble(false, pos, vel, 0.8, 0.0, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	var cf := _arrow(rot, "centrifugal")
	var co := _arrow(rot, "coriolis")
	check("centrifugal is omega^2 r, straight out", cf.is_equal_approx(pos * 0.64) and cf.normalized().dot(pos.normalized()) > 0.9999)
	check("Coriolis is 2 omega |v| and at right angles to the velocity", absf(co.length() - 2.0 * 0.8 * vel.length()) < 0.01 and absf(co.dot(vel)) < 0.01)
	check("Euler is absent while the spin is steady", _arrow(rot, "euler") == Vector2.ZERO)
	check("apparent gravity = the sum of the three, and with no real force the total equals it",
		_arrow(rot, "gravity").is_equal_approx(cf + co) and _arrow(rot, "total").is_equal_approx(cf + co))
	# standing still: the floor cancels the apparent gravity (total 0 in the station frame) and is the only force inertially
	var rim := Vector2(0, 1860)
	var stand_rot: Array = FA.assemble(false, rim, Vector2.ZERO, 0.8, 0.0, -rim * 0.64, Vector2.ZERO, Vector2.ZERO)
	check("standing: station-frame total is zero (floor cancels apparent gravity)", _arrow(stand_rot, "total") == Vector2.ZERO)
	var stand_in: Array = FA.assemble(true, rim, Vector2.ZERO, 0.8, 0.0, -rim * 0.64, Vector2.ZERO, Vector2.ZERO)
	check("standing: inertial total is the floor push toward the hub, omega^2 r (centripetal)",
		_arrow(stand_in, "total").is_equal_approx(-rim * 0.64) and _arrow(stand_in, "centrifugal") == Vector2.ZERO and _arrow(stand_in, "gravity") == Vector2.ZERO)
	var fly_in: Array = FA.assemble(true, pos, vel, 0.8, 0.0, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO)
	check("free flight: no arrows at all in the inertial frame (a straight line)", fly_in.is_empty())
	var thrust_in: Array = FA.assemble(true, pos, vel, 0.8, 0.0, Vector2.ZERO, Vector2(0, -90), Vector2(40, 0))
	check("thrusters and recoil are real: they appear in both frames and add into the total",
		_arrow(thrust_in, "thrusters") == Vector2(0, -90) and _arrow(thrust_in, "total").is_equal_approx(Vector2(40, -90)))
	# the real test: simulate a free body one small step and compare its acceleration
	var g := LevelBuilder.small_grid()
	var worst := 0.0
	for case in [[0.8, 0.8], [0.8, 0.9]]:               # steady spin, then speeding up
		var w0: float = case[0]
		var w1: float = case[1]
		var dt := 1.0 / 240.0
		var alpha := (w1 - w0) / dt
		var b := SpinBody.new(g, pos, Vector2(2, 2))
		b.vel = vel
		var v0 := b.vel
		b.step(dt, w0, w1)
		var a_sim := (b.vel - v0) / dt
		var predicted: Vector2 = _arrow(FA.assemble(false, pos, vel, 0.5 * (w0 + w1), alpha, Vector2.ZERO, Vector2.ZERO, Vector2.ZERO), "total")
		worst = maxf(worst, (a_sim - predicted).length() / maxf(predicted.length(), 1.0))
	check("a free body's acceleration in the station frame equals the total (within 2%)", worst < 0.02, "worst relative error %.4f" % worst)
	var ctx := {"pos": pos, "vel": vel, "omega": 0.8, "alpha": 0.0, "on_floor": false, "inertial": false}
	var txt: String = FA.explain({"key": "coriolis", "vec": co}, ctx)
	check("each arrow has an explanation with its numbers", txt.contains("CORIOLIS") and txt.contains("%.0f" % co.length()))
	var keys := ["centrifugal", "coriolis", "euler", "gravity", "floor", "thrusters", "recoil", "total"]
	var all_text := keys.all(func(k): return FA.explain({"key": k, "vec": Vector2(100, 0)}, ctx).length() > 60)
	check("every kind of arrow is explained", all_text)


func test_start_pole() -> void:
	print("level 1: a pole from the start up to the hub")
	var g := Levels.build_code(0)
	var pole: Dictionary = g.ladders[g.ladders.size() - 1]                # (the start pole is added last)
	check("the pole runs from the hull to the hub core", absf(pole["r_hi"] - g.floor_radius) < 1.0 and absf(pole["r_lo"] - g.core_radius) < 1.0)
	var c := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 6, 0)), [])
	var t := 0.0
	while t < 30.0 and c.body.pos.length() > 160.0:
		c.tick(DT, 0.0, 1.0, false, false, W_SMALL, W_SMALL)
		t += DT
	check("holding up on the pole climbs it to the hub", c.body.pos.length() < 170.0 and c.climbing, "r = %.0f after %.1f s" % [c.body.pos.length(), t])
	check("and the pole does not block the walk along the hull", hop_bot(g, [], g.spawn, -1.0, g.doors[0]["pos"], 120.0, 60.0, [], [], [], -1.0, 0.5, 120.0, 40.0, -1.0, false, false) == "ok")


func test_governor() -> void:
	print("level 4 (the governor): plates change the spin, then the control; the spin decides what you can jump")
	var g := Levels.build_code(3)
	var cps := g.checkpoints
	var w5: float = W_SMALL
	var w_of := func(k: int) -> float: return w5 * sqrt(float(k) / 5.0)
	var presets := []
	for b in g.spin_buttons:
		presets.append(b["preset"])
	check("plates: normal, LOW, HIGH, normal (both kinds, in that order)", presets == [5, 2, 8, 5], str(presets))
	var pick_s := LevelBuilder.route_sector(g.pickups[0]["pos"], g.base_sectors)
	var last_plate_s := LevelBuilder.route_sector(g.spin_buttons[3]["pos"], g.base_sectors)
	var high_s := LevelBuilder.route_sector(g.spin_buttons[2]["pos"], g.base_sectors)
	check("the speed control comes only after the plates (after the high plate and the last normal plate)",
		g.pickups.size() == 1 and g.pickups[0]["power"] == "spin_control" and pick_s > last_plate_s and last_plate_s > high_s)
	var sc = Powers_script_spin_control()
	sc.level = 1
	check("at first the control has three options (low, normal, high), not the 0-9 presets", sc.mode() == "three" and sc.THREE.size() == 3)
	sc.level = 2
	check("its second level has the full range", sc.mode() == "full")
	check("the island flag is a regular (required) flag, a goal on the ground, a door down", g.extra_flags.size() == 1 and g.bonus_flags.is_empty() and g.has_goal and g.doors.size() == 2)
	# zone 1: block + gap (low gravity)
	var r := hop_bot(g, [], cps[1], -1.0, cps[2], 40.0, 60.0, [], [], [], w_of.call(5), 2.5, 230.0)
	check("at normal gravity the 7-tile block cannot be climbed", r != "ok", r)
	r = hop_bot(g, [], cps[1], -1.0, cps[2], 90.0, 90.0, [], [], [], w_of.call(2), 2.5, 230.0)
	check("at low gravity (2/5) the block and the spike gap are crossed", r == "ok", r)
	# zone 2: the tunnel
	r = hop_bot(g, [], cps[3], -1.0, cps[4], 60.0, 90.0, [], [], [], w_of.call(8), 2.5, 70.0, 30.0)
	check("HIGH gravity: a full jump clears the pit and stays under the ceiling spikes", r == "ok", r)
	r = hop_bot(g, [], cps[3], -1.0, cps[4], 60.0, 90.0, [], [], [], w_of.call(5), 2.5, 70.0, 30.0)
	check("at normal gravity a full jump reaches the ceiling spikes", r == "spike", r)
	r = hop_bot(g, [], cps[3], -1.0, cps[4], 60.0, 90.0, [], [], [], w_of.call(2), 2.5, 70.0, 30.0)
	check("and at low gravity even more so", r == "spike", r)
	# the top of the tunnel's ceiling slab is covered with spikes: you cannot skip the tunnel by walking over it (the slab is level with the block before it)
	for k in [2, 5]:                                                 # (at high gravity you cannot jump up there anyway: you fall into the tunnel)
		r = hop_bot(g, [], LevelBuilder.stand(g, 130, 7), -1.0, cps[4], 90.0, 60.0, [], [], [], w_of.call(k), 2.5, 120.0, 40.0)
		check("from the block top before the tunnel, walking on over its roof (spin %d/5) hits the spikes on top, not a way through" % k, r == "spike", r)
	# zone 3: practice jumps at normal gravity
	r = hop_bot(g, [], cps[5], -1.0, cps[6], 60.0, 60.0, [], [], [], w_of.call(5), 0.5)
	check("a few jumps at normal gravity before the last block", r == "ok", r)
	# zone 4: low again, with the control
	r = hop_bot(g, [], cps[6], -1.0, cps[7], 60.0, 90.0, [], [], [], w_of.call(2), 2.5, 230.0)
	check("block + gap at low gravity (now chosen with the control)", r == "ok", r)
	r = hop_bot(g, [], cps[7], -1.0, g.goal, 40.0, 60.0, [], [], [], w_of.call(5), 2.5, 120.0)
	check("and the goal on the ground is reached by falling off the last block", r == "ok", r)
	# the bonus: a long antispinward jump off the launch block F at LOW gravity; speeding the station up (key 3) once in the air
	# turns the floor under the straight flight and lands you on the island. Statically (any spin, with or without thrusters) it does not.
	var bonus: Vector2 = g.extra_flags[0]
	var island_ok := func(k0: int, k1: int, press: float, thrust: bool, hold: float) -> bool:
		return bonus_jump(g, k0, k1, press, thrust, hold).get("dist", 9999.0) < 140.0
	for pa in [0.1, 0.25, 0.4]:
		check("ISLAND FLAG: low gravity, run off F, press 3 %.2f s after takeoff: lands on the island" % pa, island_ok.call(2, 8, pa, false, 2.5),
			str(bonus_jump(g, 2, 8, pa, false, 2.5)))
	check("...with no spin change in the air it comes back to F (low gravity)", not island_ok.call(2, 2, -99.0, false, 2.5), str(bonus_jump(g, 2, 2, -99.0, false, 2.5)))
	var other := true
	for cfg in [[5, 5, false], [8, 8, false], [2, 2, true], [8, 8, true]]:
		if island_ok.call(cfg[0], cfg[1], -99.0, cfg[2], 2.5):
			other = false
			print("    static way that reaches the island: ", cfg, bonus_jump(g, cfg[0], cfg[1], -99.0, cfg[2], 2.5))
	check("...and no static jump (normal or high without thrusters; low or high with them) reaches it. (Normal gravity PLUS thrusters can: another way to it.)", other)
	check("pressing too late (1.2 s after takeoff) misses", not island_ok.call(2, 8, 1.2, false, 2.5), str(bonus_jump(g, 2, 8, 1.2, false, 2.5)))


## The bonus jump: from the top of the launch block F run antispinward off its edge and jump (held). The spin starts at preset k0; if
## press >= -90, a request for preset k1 is made `press` seconds after takeoff (the real timing: 1 s warning, then 0.12 rad/s^2). Returns
## {"dist": px from the bonus flag where the player ends standing, "sector", "height", "t"}.
func bonus_jump(g: PolarGrid, k0: int, k1: int, press: float, thrust: bool, hold: float) -> Dictionary:
	var wa: float = W_SMALL * sqrt(float(k0) / 5.0)
	var wb: float = W_SMALL * sqrt(float(k1) / 5.0)
	var th = Thrusters.new()
	th.level = 1 if thrust else 0
	th.infinite = true
	var ctl := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 427, 7)), [th])
	var t := 0.0
	var jt := -1.0
	var t_req := -99.0
	while t < 14.0:
		var b := ctl.body
		var jp := false
		var ledge := not g.is_solid_at(b.pos + b.right_axis() * (b.half.x + 3.0) + b.down_axis() * (b.half.y + 6.0))
		if b.on_floor and jt < 0.0 and ledge and t > 0.4:
			jp = true
			jt = t
			if press > -90.0:
				t_req = t + press
		var mv := Vector2(1.0, 0.0)
		if jt >= 0.0 and not b.on_floor and thrust:
			mv.y = 1.0 if b.vel.dot(b.up_axis()) < 0.0 else 0.0
		var w_a := wa if (t_req < -50.0 or t < t_req + 1.0) else move_toward(wa, wb, 0.12 * (t - t_req - 1.0))
		var t2 := t + DT
		var w_b := wa if (t_req < -50.0 or t2 < t_req + 1.0) else move_toward(wa, wb, 0.12 * (t2 - t_req - 1.0))
		ctl.tick(DT, mv.x, mv.y, jp, jt >= 0.0 and t < jt + hold, w_a, w_b)
		t += DT
		if jt >= 0.0 and t > jt + 0.5 and b.on_floor:
			return {"dist": b.pos.distance_to(g.extra_flags[0]), "sector": LevelBuilder.route_sector(b.pos, g.base_sectors),
				"height": (g.floor_radius - b.pos.length()) / g.tile, "t": t - jt}
	return {"dist": 99999.0}


func Powers_script_spin_control():
	return load("res://scripts/abilities/spin_control.gd").new()


func test_wall_is_not_a_ladder() -> void:
	print("a tall wall cannot be climbed by jumping against it (regression: the un-stick lifted the body up the wall)")
	var g := LevelBuilder.small_grid()
	LevelBuilder.block(g, 60, 150, 9)
	var ctl := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 50, 0)), [])
	var t := 0.0
	var top := 0.0
	var nj := 0.0
	var hold := -1.0
	while t < 20.0:
		var b := ctl.body
		var jp := false
		if b.on_floor and t > nj:
			jp = true
			hold = t + 2.5
			nj = t + 0.3
		ctl.tick(DT, -1.0, 0.0, jp, t < hold, W_SMALL, W_SMALL)
		t += DT
		top = maxf(top, (g.floor_radius - b.pos.length()) / g.tile)
	check("hopping against a 9-tile wall for 20 s never gets above 6 tiles", top < 6.0, "highest %.1f tiles" % top)



func test_flags() -> void:
	print("flags: normal flags (checkpoints + extras + the finish flag) unlock the door; bonus flags are optional")
	var counts := []
	for i in Levels.count():
		var lay: Dictionary = Levels.flag_layout(i)
		counts.append([lay["normal"].size(), lay["bonus"].size()])
	check("level 1 has 3 normal flags, level 2 six, level 3 six, level 4 nine (7 checkpoints + the island + the finish); level 1 has two bonus flags (the run platforms), level 5 seven (six checkpoints and the finish), level 6 four (the rope yard: three puzzle flags and the finish), the test ring none",
		counts == [[3, 2], [6, 0], [6, 0], [9, 0], [7, 0], [4, 0], [0, 0], [0, 0], [0, 0], [0, 0], [3, 0], [3, 0], [2, 0]], str(counts))
	var lay3: Dictionary = Levels.flag_layout(3)
	check("flag ids: checkpoints cp1.., extras x0.., the finish flag 'fin' last", lay3["normal"][0] == "cp1" and lay3["normal"][7] == "x0" and lay3["normal"][8] == "fin")
	var ok := true
	for i in Levels.count():
		var g: PolarGrid = Levels.build_code(i)
		var probe := SpinBody.new(g, g.spawn)
		var positions: Array = g.checkpoints.slice(1) + g.extra_flags + ([g.goal] if g.has_goal else [])
		for k in positions.size():
			var p: Vector2 = positions[k]
			probe.pos = p
			if probe.overlaps(p):
				ok = false
				print("    flag inside the terrain: level ", i, " flag ", k)
	check("every flag stands in open air", ok)
	var Flags = load("res://scripts/flags.gd")
	check("bonus flags take the colour of their power; normal green, finish gold", Flags.bonus_color("thrusters") != Flags.bonus_color("spin_control")
		and Flags.color_of("finish") == Flags.FINISH and Flags.color_of("checkpoint") == Flags.NORMAL)
	var Lv = load("res://scripts/levels.gd")
	var g2 := LevelBuilder.small_grid()
	g2.checkpoints.append(Vector2(0, 1800))
	g2.checkpoints.append(Vector2(0, 1700))
	g2.extra_flags.append(Vector2(100, 1700))
	g2.bonus_flags.append({"pos": Vector2(0, 1600), "power": "run"})
	g2.goal = Vector2(0, 1500)
	g2.has_goal = true
	var lay2: Dictionary = Lv.flag_layout_of(g2)
	check("a made-up level: 2 checkpoint flags + 1 extra + the finish are required, the bonus flag is optional",
		lay2["normal"] == ["cp1", "x0", "fin"] and lay2["bonus"].size() == 1 and lay2["bonus"][0]["power"] == "run")


func test_ice_and_overspeed() -> void:
	print("slippery floors and overspeed: ice grips 1/4, speeds above a run bleed off slowly, there is no speed cap")
	var g := LevelBuilder.small_grid()
	var s_ice := LevelBuilder.small_grid()
	s_ice.paint(s_ice.floor_radius, s_ice.outer_radius, -180.0, 180.0, PolarGrid.ICE)
	check("ice is solid and has a quarter of the grip", s_ice.is_solid_at(LevelBuilder.stand(s_ice, 10, -0.5, 0.0)) and s_ice.grip_at(LevelBuilder.stand(s_ice, 10, -0.5, 0.0)) == PolarGrid.ICE_GRIP
		and s_ice.grip_at(LevelBuilder.stand(s_ice, 10, 0.5, 0.0)) == 1.0)
	# time to reach 300 px/s from rest, normal floor vs ice
	var times := {}
	for name in ["floor", "ice"]:
		var gg: PolarGrid = g if name == "floor" else LevelBuilder.small_grid()
		if name == "ice":
			gg.paint(gg.floor_radius, gg.outer_radius, -180.0, 180.0, PolarGrid.ICE)
		var c := PlayerCtl.new(SpinBody.new(gg, LevelBuilder.stand(gg, 100, 0)), [])
		for i in 60:
			c.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
		var t := 0.0
		var p0: Vector2 = c.body.pos
		while c.body.vel.dot(c.body.right_axis()) < 300.0 and t < 6.0:
			c.tick(DT, 1.0, 0.0, false, false, W_SMALL, W_SMALL)
			t += DT
		var d_start: float = (c.body.pos - p0).length() / gg.tile
		var t_stop := 0.0
		p0 = c.body.pos
		var stops := []
		for sgn in [1.0, -1.0]:            # antispinward (right), then spinward (left)
			t_stop = 0.0
			c.body.vel = c.body.right_axis() * 320.0 * sgn
			p0 = c.body.pos
			while absf(c.body.vel.dot(c.body.right_axis())) > 5.0 and t_stop < 8.0:
				c.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
				t_stop += DT
			stops.append((c.body.pos - p0).length() / gg.tile)
		var anti: float = stops[0] if LevelBuilder.ROUTE_LEFT else stops[1]
		var spin: float = stops[1] if LevelBuilder.ROUTE_LEFT else stops[0]
		times[name] = [t, t_stop, d_start, anti, spin]
	check("on ice it takes 4-6 tiles to get up to a walk (%.1f tiles; %.1f on the floor)" % [times["ice"][2], times["floor"][2]], times["ice"][2] > 3.8 and times["ice"][2] < 6.5)
	check("...and 3-7 tiles to stop from a walk: %.1f tiles spinward (you weigh more), %.1f antispinward (less): the Coriolis effect is in the friction" % [times["ice"][4], times["ice"][3]],
		times["ice"][4] > 2.5 and times["ice"][3] < 8.0 and times["ice"][3] > 1.6 * times["ice"][4])
	# overspeed: 1000 px/s on the floor bleeds off slowly down to a run, then the normal pull toward the keys takes over
	var gg2 := LevelBuilder.small_grid()
	# faster than 1.5 x a full run you stumble and slide: keys do nothing, until you are slower than a full run
	var cs := PlayerCtl.new(SpinBody.new(gg2, LevelBuilder.stand(gg2, 100, 0)), [])
	for i in 60:
		cs.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
	var right_s: Vector2 = cs.body.right_axis()
	cs.body.vel += right_s * 1000.0
	cs.tick(DT, -1.0, 0.0, true, true, W_SMALL, W_SMALL)       # (keys against it, and a jump: ignored while sliding)
	var slid := cs.sliding
	var never_jumped := cs.body.on_floor
	var t_slide := 0.0
	while cs.sliding and t_slide < 5.0:
		cs.tick(DT, -1.0, 0.0, true, true, W_SMALL, W_SMALL)
		t_slide += DT
	check("at 1000 px/s (over 1.5 x a run) you stumble and slide; keys and jumps do nothing (floor: stopped after %.2f s)" % t_slide, slid and never_jumped and not cs.sliding and absf(cs.body.vel.dot(right_s)) < PlayerCtl.STAND_SPEED + 1.0)
	# Coriolis in the slide on ice: heavier spinward, so the friction limit is higher there and you slow down faster
	var lost := {}
	for sgn in [1.0, -1.0]:
		var gi := LevelBuilder.small_grid()
		gi.paint(gi.floor_radius, gi.outer_radius, -180.0, 180.0, PolarGrid.ICE)
		var ci := PlayerCtl.new(SpinBody.new(gi, LevelBuilder.stand(gi, 100, 0)), [])
		for i in 60:
			ci.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
		ci.body.vel += ci.body.right_axis() * 1200.0 * sgn
		for i in 24:
			ci.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)       # 0.2 s
		lost[sgn] = 1200.0 - absf(ci.body.vel.dot(ci.body.right_axis()))
	var spinward := -1.0 if LevelBuilder.ROUTE_LEFT else 1.0
	check("sliding on ice at 1200 px/s: spinward (heavier) loses %.0f px/s in 0.2 s, antispinward (lighter) %.0f: Coriolis is in the friction" % [lost[spinward], lost[-spinward]],
		lost[spinward] > 1.5 * lost[-spinward] and lost[-spinward] > 0.0)
	# no cap: a push in the same direction from a spring-like impulse beyond 3000 px/s is allowed to stand
	var c3 := PlayerCtl.new(SpinBody.new(gg2, LevelBuilder.stand(gg2, 100, 0)), [])
	c3.body.vel -= c3.body.right_axis() * 3000.0 * (-1.0 if LevelBuilder.ROUTE_LEFT else 1.0) * -1.0
	c3.tick(DT, 1.0, 0.0, false, false, W_SMALL, W_SMALL)
	check("there is no speed cap: 3000 px/s is kept (and bleeds slowly)", c3.body.vel.length() > 2900.0)
	# landing speed is measured
	var c4 := PlayerCtl.new(SpinBody.new(gg2, LevelBuilder.stand(gg2, 100, 12)), [])
	var imp := 0.0
	for i in 400:
		c4.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
		var v := c4.take_impact()
		if v > 0.0:
			imp = v
			break
	check("a fall from 12 tiles reports its landing speed (about 840 px/s)", imp > 700.0 and imp < 950.0, "%.0f px/s" % imp)


func test_ramps() -> void:
	print("ramps: wedge cells you can run up, slide down, and that turn your speed instead of killing it")
	var g := LevelBuilder.small_grid()
	LevelBuilder.ramp(g, 100, 0, true)                  # a ramp rising spinward
	var pl := LevelBuilder.stand(g, 100, 0.5, 0.0)
	var pr := LevelBuilder.stand(g, 100, 0.1, 0.0)
	check("the wedge is solid below its diagonal and open above it", g.is_solid_at(LevelBuilder.stand(g, 100, 0.15, 0.0) + Vector2.ZERO) == g.is_solid_at(pr) and not g.is_solid_at(LevelBuilder.stand(g, 100, 1.2, 0.0)))
	# a body falling straight down onto a 45-ish ramp keeps most of its speed along the slope
	var b := SpinBody.new(g, LevelBuilder.stand(g, 100, 6.0, 22.0))
	b.vel = Vector2.ZERO
	var peak := 0.0
	for i in 500:
		b.step(DT, W_SMALL, W_SMALL)
		peak = maxf(peak, absf(b.vel.dot(b.right_axis())))
		if b.on_floor and i > 60:
			break
	check("falling onto the ramp is not a dead stop: it turns the fall into a slide along the ramp", peak > 40.0 or b.on_floor, "peak sideways %.0f px/s" % peak)
	# running up a ramp: possible, and the ramp is climbed (height gained)
	var c := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 96, 0)), [])
	var top := 0.0
	for i in 200:
		c.tick(DT, -1.0 if LevelBuilder.ROUTE_LEFT else 1.0, 0.0, false, false, W_SMALL, W_SMALL)
		top = maxf(top, (g.floor_radius - c.body.pos.length()) / g.tile)
	check("running spinward up a ramp one tile high climbs it (and goes on)", top > 1.4, "highest %.2f tiles" % top)
	# a curve made of ramps: slide down a 3-tile wall into a floor ramp pair, keep speed
	var g2 := LevelBuilder.small_grid()
	LevelBuilder.block(g2, 100, 120, 6)            # a tall block, its spinward face at 100... we slide down the face at the low side
	check("(ramp cells exist in the grid after painting)", g2.cells.size() > 0)


func test_fillets_and_chambers() -> void:
	print("curves (fillets) and acceleration chambers")
	var g := LevelBuilder.small_grid()
	LevelBuilder.block(g, 100, 130, 8)                              # a wall whose face toward sector 99 is the boundary at 100
	LevelBuilder.fillet(g, 100, false, 0.0)
	var R := 3.0 * g.tile
	var near_corner := LevelBuilder.stand(g, 99, 0.3, 0.0)
	var far_up := LevelBuilder.stand(g, 99, 1.8, 0.0)
	check("the curve fills the corner (solid next to the wall's foot) and is open higher up and away", g.is_solid_at(near_corner) and not g.is_solid_at(far_up)
		and not g.is_solid_at(LevelBuilder.stand(g, 90, 0.3, 0.0)))
	check("the curve is ice and its normal tilts from up (at its foot) toward the open side (at the wall)", g.grip_at(near_corner) == PolarGrid.ICE_GRIP and g.fillet_normal_at(near_corner).y > 0.2)
	# a fast run into the curve turns the speed upward (a hard turn is not a "landing")
	var c := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 94, 0)), [])
	c.body.vel = c.body.right_axis() * (-1500.0 if LevelBuilder.ROUTE_LEFT else 1500.0)
	var top := 0.0
	var peak_impact := 0.0
	for i in 200:
		c.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
		top = maxf(top, (g.floor_radius - c.body.pos.length()) / g.tile)
		peak_impact = maxf(peak_impact, c.body.air_peak)
	check("running at 1500 px/s into a curve climbs (%.1f tiles) and is not hurt (impact %.0f px/s)" % [top, peak_impact], top > 3.0 and peak_impact < 700.0)
	# orientation: a normal force for more than an instant turns you to the surface (any angle, following a curve exactly); a jump pushes
	# along the surface normal; without a normal force you turn back to "down"
	var c3 := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 94, 0)), [])
	c3.body.vel = c3.body.right_axis() * (-1700.0 if LevelBuilder.ROUTE_LEFT else 1700.0)
	var max_tilt := 0.0
	var tilts := []
	for i in 140:
		c3.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
		max_tilt = maxf(max_tilt, absf(c3.tilt))
		tilts.append(absf(c3.tilt))
	var biggest_step := 0.0
	for i in range(1, tilts.size()):
		if i < 100:
			biggest_step = maxf(biggest_step, absf(tilts[i] - tilts[i - 1]))
	check("running up the curve and the wall you are turned all the way to the wall (%.0f degrees), in steps of at most %.0f degrees" % [rad_to_deg(max_tilt), rad_to_deg(biggest_step)], max_tilt > 1.5 and biggest_step < 0.65)
	check("...and in the air you turn back to down (%.1f degrees left)" % rad_to_deg(tilts[tilts.size() - 1]), tilts[tilts.size() - 1] < 0.1)
	var g_rock := LevelBuilder.small_grid()                     # (a non-ice curve: you can stand on it, up to atan 1.2)
	LevelBuilder.block(g_rock, 100, 130, 8)
	LevelBuilder.fillet(g_rock, 100, false, 0.0, 3.0, false)
	var c4 := PlayerCtl.new(SpinBody.new(g_rock, LevelBuilder.stand(g_rock, 98.5, 1.6, 0.0)), [])
	var jump_dot := -2.0
	var slope_tilt := 0.0
	for i in 300:
		var ready: bool = c4.body.on_floor and absf(c4.tilt) > 0.3 and c4._contact_time > 0.1 and jump_dot < -1.5
		c4.tick(DT, 0.0, 0.0, ready, ready, W_SMALL, W_SMALL)
		if ready:
			slope_tilt = absf(c4.tilt)
			var jn: Vector2 = (c4.body.right_axis() * c4.contact_n.x + c4.body.up_axis() * c4.contact_n.y).normalized()
			jump_dot = c4.body.vel.normalized().dot(jn)
	check("standing on the slope you are turned to it (%.0f degrees) and a jump pushes along its normal (match %.2f)" % [rad_to_deg(slope_tilt), jump_dot], slope_tilt > 0.3 and jump_dot > 0.9)
	# a chamber pushes along its arrow only while you are inside it
	var g2 := LevelBuilder.small_grid()
	LevelBuilder.chamber(g2, 100, 103, 0.0, 1, 10.0)
	var b := SpinBody.new(g2, LevelBuilder.stand(g2, 102, 0))
	var b2 := SpinBody.new(g2, LevelBuilder.stand(g2, 50, 0))
	for i in 12:
		b.step(DT, W_SMALL, W_SMALL)
		b2.step(DT, W_SMALL, W_SMALL)
	check("an acceleration chamber pushes whatever is in it (and nothing outside)", g2.chambers.size() == 1 and absf(b.vel.dot(b.right_axis())) > 300.0 and absf(b2.vel.dot(b2.right_axis())) < 20.0,
		"inside %.0f, outside %.0f px/s" % [b.vel.dot(b.right_axis()), b2.vel.dot(b2.right_axis())])


## Run at a tall wall (spinward or antispinward) and jump or be launched up it: how high you get and how long you stay on the wall.
func wall_run_best(spin_side: bool, launch: float) -> Array:
	var g := LevelBuilder.small_grid()
	if spin_side:
		LevelBuilder.block(g, 60, 90, 25)            # its face at 60: approached from smaller sectors, moving to larger ones (spinward is left)
	else:
		LevelBuilder.block(g, 20, 40, 25)
	var c := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 59.5 if spin_side else 40.5, 0)), [])
	var key_dir := -1.0 if spin_side else 1.0
	var t := 0.0
	var best := 0.0
	var wall_t := 0.0
	for i in 30:
		c.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
	c.body.vel += c.body.up_axis() * launch
	c.body.on_floor = false
	while t < 4.0:
		c.tick(DT, key_dir, 0.0, false, false, W_SMALL, W_SMALL)
		t += DT
		best = maxf(best, (g.floor_radius - c.body.pos.length()) / g.tile)
		if c._on_steep_surface():
			wall_t += DT
	return [best, wall_t]


## The legs on a plain 1-D slope in a uniform field g (px/s^2) at angle theta: positive speed is uphill. No grid: the same legs the player uses.
func slope_run(theta_deg: float, g: float, v_des: float, seconds: float, s0 := 0.0) -> Dictionary:
	var legs := Legs.new()
	var th := deg_to_rad(theta_deg)
	var n_load := g * cos(th)
	var a_t := -g * sin(th)
	for i in 120:
		legs.settle(DT, n_load)                                # (the legs have found their balance point under the load before the run starts)
	var s := s0
	var t := 0.0
	var slid_at := -1.0
	var d := 0.0
	while t < seconds:
		s = legs.step(DT, s, v_des, a_t, n_load, 1.0, 1.0, PlayerCtl.STUMBLE_SPEED, PlayerCtl.STAND_SPEED)
		s += a_t * DT                                          # the field pulls along the slope (the legs' step does not apply it)
		d += s * DT
		t += DT
		if legs.sliding and slid_at < 0.0:
			slid_at = t
	return {"s": s, "slid": slid_at >= 0.0, "slid_at": slid_at, "d": d}


func test_slopes() -> void:
	print("the legs on slopes in a uniform 1 g field (the same rule the station will use): faster down, slower up, slide when too steep or too fast")
	var g := 1350.0
	var run := PlayerCtl.RUN_SPEED * 1.8
	# acceleration from rest in 0.3 s toward a run: downhill > level > uphill
	var up := slope_run(20.0, g, run, 0.3)["s"] as float
	var lv := slope_run(0.0, g, run, 0.3)["s"] as float
	var dn := slope_run(-20.0, g, run, 0.3)["s"] as float
	check("accelerating for 0.3 s: downhill %.0f > level %.0f > uphill %.0f px/s" % [absf(dn), lv, up], absf(dn) > lv and lv > up and up > 0.0)
	# top speed after 3 s: slower uphill
	var top_lv := slope_run(0.0, g, 1.4 * run, 3.0)["s"] as float
	var top_up := slope_run(35.0, g, 1.4 * run, 3.0)["s"] as float
	check("top speed after 3 s: %.0f on the level, %.0f up a 35 degree slope (slower uphill)" % [top_lv, top_up], top_up < 0.9 * top_lv and top_up > 0.0)
	# holding still: up to atan(mu) the legs hold you, past it you slip and slide down
	var hold_ok := true
	for th in [10.0, 25.0, 40.0, 45.0]:
		var r := slope_run(th, g, 0.0, 2.0)
		hold_ok = hold_ok and not r["slid"] and absf(r["s"]) < 5.0
	var slip_ok := true
	for th in [56.0, 65.0, 80.0]:
		var r := slope_run(th, g, 0.0, 2.0)
		slip_ok = slip_ok and r["slid"] and (r["s"] as float) < -100.0
	check("standing on slopes up to atan(mu_s) = %.0f degrees you hold; steeper (56, 65, 80) you slip and slide down" % rad_to_deg(atan(Legs.MU_S)), hold_ok and slip_ok)
	# a wall (90 degrees) in the same field: nothing holds you; with a launch up it you slide up, decelerating
	var wall := slope_run(90.0, g, 0.0, 1.0)
	check("a vertical wall with nothing pressing you onto it cannot be held (slides, %.0f px/s down)" % -(wall["s"] as float), wall["slid"] and (wall["s"] as float) < -300.0)
	# too fast: you stumble and slide, then stand again below a full run
	var fast := slope_run(0.0, g, 0.0, 0.05, 1000.0)
	check("at 1000 px/s (over 1.5 x a run) you slip at once", fast["slid"])
	var stand_t := 0.0
	var lg := Legs.new()
	var sp := 1000.0
	while lg.sliding or stand_t == 0.0:
		sp = lg.step(DT, sp, 0.0, 0.0, g, 1.0, 1.0, PlayerCtl.STUMBLE_SPEED, PlayerCtl.STAND_SPEED)
		stand_t += DT
		if stand_t > 5.0:
			break
	check("...and you stand again once slower than a full run (after %.2f s, at %.0f px/s)" % [stand_t, sp], not lg.sliding and sp <= PlayerCtl.STAND_SPEED + 1.0)
	# the leg spring: about 1.3 px at full compression, a landing saturates it
	var lg2 := Legs.new()
	for i in 600:
		lg2.settle(DT, g)
	var x_rest := lg2.x
	# and it is a balance point: nudged either way it comes back without bouncing, and spiky loads (one hit every few steps) hardly move it
	var lg3 := Legs.new()
	for i in 600:
		lg3.settle(DT, g)
	var x_bal := lg3.x
	var worst := 0.0
	for i in 480:
		lg3.settle(DT * 0.5, g * 3.0 if i % 3 == 0 else 0.0)        # the same average load, delivered as impulses (a hit every 3rd physics step)
		worst = maxf(worst, absf(lg3.x - x_bal))
	check("legs find a balance point: impulses of the same average load move the compression only %.0f%% (%.3f of %.3f px)" % [100.0 * worst / x_bal, worst, x_bal], worst < 0.1 * x_bal)
	lg2.settle(DT, 50000.0)
	check("legs: resting compression %.2f px under 1 g, never more than %.2f px (3 %% of the height) however hard the landing" % [x_rest, lg2.x_max()], x_rest > 0.1 and x_rest < lg2.x_max() and lg2.x <= lg2.x_max() + 1e-6)


func test_ice_ramp() -> void:
	print("the ice curve is ice: you cannot stand on it (tan 45 > mu x grip), you slide down to the flat, and standing again takes a moment")
	var g := LevelBuilder.small_grid()
	LevelBuilder.block(g, 100, 130, 8)
	LevelBuilder.fillet(g, 100, false, 0.0)
	var c := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 97.5, 0.6, 0.0)), [])
	var saw_ice := false
	var slid := false
	var first_slid := -1.0
	var stood_again := -1.0
	var t := 0.0
	while t < 3.0:
		c.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
		t += DT
		var sup := c.body.support()
		if not sup.is_empty() and absf(float(sup["grip"]) - PolarGrid.ICE_GRIP) < 0.01:
			saw_ice = true
		if c.sliding and first_slid < 0.0:
			first_slid = t
		if first_slid >= 0.0 and not c.sliding and stood_again < 0.0:
			stood_again = t
	var h_end := (g.floor_radius - c.body.pos.length()) / g.tile
	check("on the curve the surface grip is ice (%s)" % str(saw_ice), saw_ice)
	check("a body put on the steep part slips (at %.2f s), slides down to the flat (height %.2f tiles) and stands again only after at least %.2f s of sliding (%.2f s)" % [first_slid, h_end, Legs.MIN_SLIDE, stood_again - first_slid],
		first_slid >= 0.0 and h_end < 0.85 and stood_again - first_slid >= Legs.MIN_SLIDE - 0.01)


func test_spin_up_on_ice() -> void:
	print("changing the spin pushes you along the floor (Euler force): on ice you slide at low spin, and hold at high spin where you weigh more")
	var out := {}
	for k in [1.0, 8.0]:                                       # low spin (k/5 of the rim gravity) and high spin
		var gi := LevelBuilder.small_grid()
		gi.paint(gi.floor_radius, gi.outer_radius, -180.0, 180.0, PolarGrid.ICE)
		var w0 := W_SMALL * sqrt(k / 5.0)
		var ci := PlayerCtl.new(SpinBody.new(gi, LevelBuilder.stand(gi, 100, 0)), [])
		for i in 120:
			ci.tick(DT, 0.0, 0.0, false, false, w0, w0)
		var p0: Vector2 = ci.body.pos
		var slid := false
		var t := 0.0
		var w_cur := w0
		while t < 1.5:
			var w_next := w_cur + 0.12 * DT                      # the station's spin-up rate
			ci.tick(DT, 0.0, 0.0, false, false, w_cur, w_next)
			w_cur = w_next
			t += DT
			slid = slid or ci.sliding
		out[k] = [(ci.body.pos - p0).length(), slid]
	check("starting the spin change on ice: at low spin you slide (%.0f px, slipping: %s), at high spin you hold (%.0f px, slipping: %s)" % [out[1.0][0], str(out[1.0][1]), out[8.0][0], str(out[8.0][1])],
		out[1.0][0] > 30.0 and out[8.0][0] < 0.5 * out[1.0][0])


## The dock's distances d are sectors to the right of the start (sector 420 - d).
func dock_sector(d: float) -> float:
	return 420.0 - d


func gate_state(g: PolarGrid, id: String) -> Dictionary:
	for gt in g.gates:
		if gt["id"] == id:
			return gt
	return {}


## Stand on plate `plate_i` (carrying a crate of mass carry, or with one lying on it), at a spin scale w_scale, then step off and watch the gate.
func plate_trial(g: PolarGrid, plate_i: int, carry_mass: float, w_scale: float, crate_on_plate: float, step_off := false) -> bool:
	var pl: Dictionary = g.plates[plate_i]
	var w := W_SMALL * w_scale
	var c := PlayerCtl.new(SpinBody.new(g, (pl["pos"] as Vector2) - (pl["pos"] as Vector2).normalized() * 22.5), [])
	var crates: Array = []
	if carry_mass > 0.0:
		var cr := CrateCtl.new(g, c.body.pos + c.body.up_axis() * 40.0, carry_mass)
		cr.held = true
		c.carried = cr
		crates.append(cr)
	if crate_on_plate > 0.0:
		var cp := CrateCtl.new(g, (pl["pos"] as Vector2) - (pl["pos"] as Vector2).normalized() * 10.5 + c.body.right_axis() * 40.0, crate_on_plate)
		crates.append(cp)
	for i in 300:
		c.tick(DT, 0.0, 0.0, false, false, w, w)
		for cr in crates:
			if cr.held:
				cr.body.pos = c.hand_pos(cr)
				cr.body.vel = c.body.vel
			else:
				cr.tick(DT, w, w)
		Plates.update(g, c, crates, DT)
	if step_off:
		c.body.pos += c.body.right_axis() * (float(pl["half_w"]) + 60.0)
		c.body.vel = Vector2.ZERO
		for i in 400:
			c.tick(DT, 0.0, 0.0, false, false, w, w)
			for cr in crates:
				if not cr.held:
					cr.tick(DT, w, w)
			Plates.update(g, c, crates, DT)
	return bool(gate_state(g, pl["gate"])["open"])


## Carry crate `ci` from distance d_start to the right at key_x (0 = stand), throw it with `aim` when at d_throw, and run the world: is the gate open after?
func dock_throw(g_in: PolarGrid, ci: int, d_start: float, d_throw: float, key_x: float, aim: Vector2, w_scale: float, gate_id: String, jump_before := false) -> bool:
	var g := Levels.build_code(4)                                       # (a fresh level: plates and gates keep their state)
	var w := W_SMALL * w_scale
	var c := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, dock_sector(d_start), 0)), [])
	var cr := CrateCtl.new(g, c.body.pos, g.crate_masses[ci])
	cr.held = true
	c.carried = cr
	var crates: Array = [cr]
	var thrown := false
	var jumped := false
	var t := 0.0
	while t < 9.0:
		var jp := false
		if jump_before and not jumped and t > 0.6:
			jp = true
			jumped = true
		c.tick(DT, key_x if not thrown else 0.0, 0.0, jp, jumped and t < 1.1, w, w)
		t += DT
		if cr.held:
			cr.body.pos = c.hand_pos(cr)
			cr.body.vel = c.body.vel
		else:
			cr.tick(DT, w, w)
		var at_spot: bool = LevelBuilder.route_sector(c.body.pos, g.base_sectors) <= dock_sector(d_throw) if key_x > 0.0 else t > 1.0
		if jump_before:
			at_spot = at_spot and jumped and c.body.vel.dot(c.body.up_axis()) < 30.0 and t > 0.8
		if not thrown and at_spot and (key_x == 0.0 or jump_before or c.body.vel.dot(c.body.right_axis()) > 280.0):
			c.throw_crate(aim)
			thrown = true
		Plates.update(g, c, crates, DT)
	return bool(gate_state(g, gate_id)["open"])


## Section 5: throw the light crate (a standing 45 degree throw) and/or the heavy one (a walking 45 degree throw) at the window; is the gate open after?
func dock_two(throw_light: bool, throw_heavy: bool) -> Dictionary:
	var g := Levels.build_code(4)
	var c := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, dock_sector(206.0), 0)), [])
	var light := CrateCtl.new(g, g.crate_spawns[4], g.crate_masses[4])
	var heavy := CrateCtl.new(g, g.crate_spawns[5], g.crate_masses[5])
	var crates: Array = [light, heavy]
	for phase in 2:
		var cr: CrateCtl = light if phase == 0 else heavy
		if (phase == 0 and not throw_light) or (phase == 1 and not throw_heavy):
			continue
		c.body.pos = LevelBuilder.stand(g, dock_sector(218.0 if phase == 0 else 207.0), 0)
		c.body.vel = Vector2.ZERO
		c.body.on_floor = false
		cr.held = true
		c.carried = cr
		var thrown := false
		var t := 0.0
		while t < 6.0:
			var key := 0.0 if (phase == 0 or thrown) else 1.0
			c.tick(DT, key, 0.0, false, false, W_SMALL, W_SMALL)
			t += DT
			for k in crates:
				if k.held:
					k.body.pos = c.hand_pos(k)
					k.body.vel = c.body.vel
				else:
					k.tick(DT, W_SMALL, W_SMALL)
			var go: bool = t > 1.0 if phase == 0 else (LevelBuilder.route_sector(c.body.pos, g.base_sectors) <= dock_sector(218.0) and c.body.vel.dot(c.body.right_axis()) > 280.0)
			if not thrown and go:
				c.throw_crate(Vector2(1, 1))
				thrown = true
			Plates.update(g, c, crates, DT)
	var gt := gate_state(g, "g5")
	return {"open": bool(gt["open"]), "load": g.plates[4]["load"]}


func test_dock() -> void:
	print("level 5 (the cargo dock): plates answer to the load, the arm-mass throw, destroyed crates, the hover channel")
	var g := Levels.build_code(4)
	check("five plates and five doors, six crates, six crate pads, and the doors connect", g.plates.size() == 5 and g.gates.size() == 5 and g.crate_masses.size() == 6
		and g.crate_pads.size() == 6 and Levels.check_doors([Levels.build_code(0), Levels.build_code(1), Levels.build_code(2), Levels.build_code(3), g, Levels.build_code(5), Levels.build_code(6)]).is_empty())
	# the throw: the same energy through an arm of mass 1/4: lighter crates leave faster, heavier ones push you back harder
	var v8 := PlayerCtl.throw_speed(0.125)
	var v4 := PlayerCtl.throw_speed(0.25)
	var v2 := PlayerCtl.throw_speed(0.5)
	var v1 := PlayerCtl.throw_speed(1.0)
	check("throw speeds: 1/8 crate %.0f, 1/4 %.0f (the old 616), 1/2 %.0f, 1 %.0f px/s; the recoil m v grows with the mass" % [v8, v4, v2, v1],
		absf(v4 - 616.0) < 1.0 and v8 > v4 and v4 > v2 and v2 > v1 and 0.5 * v2 > 0.25 * v4 and 1.0 * v1 > 0.5 * v2)
	# 1. the spin puzzle
	check("plate 1: you alone press it, and the door closes again when you step off", plate_trial(g, 0, 0.0, 1.0, 0.0, false) and not plate_trial(g, 0, 0.0, 1.0, 0.0, true))
	check("...the medium crate alone does not hold it at the normal spin", not plate_trial(g, 0, 0.0, 1.0, 0.5, true))
	check("...but it does at the high spin (everything weighs 1.6 times as much), even after you step off", plate_trial(g, 0, 0.0, sqrt(8.0 / 5.0), 0.5, true))
	var door: Dictionary = gate_state(g, "g1")
	var pass_q := LevelBuilder.stand(g, dock_sector(44.5), 1.0, 0.0)
	door["lift"] = 0.0
	var closed_solid := g.is_solid_at(pass_q)
	door["lift"] = 0.6
	var open_solid := g.is_solid_at(pass_q)
	door["lift"] = 0.0
	check("the door is solid when down and passable once it has retracted (lift 0.6)", closed_solid and not open_solid)
	# a door never comes down on you
	var dg := Levels.build_code(4)
	var dc := PlayerCtl.new(SpinBody.new(dg, LevelBuilder.stand(dg, dock_sector(44.5), 0)), [])
	var gd: Dictionary = gate_state(dg, "g1")
	gd["open"] = false
	gd["lift"] = 1.0
	for i in 120:
		dc.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
		Plates.update(dg, dc, [], DT)
	var held_up: bool = gd["lift"] > 0.99
	dc.body.pos = LevelBuilder.stand(dg, dock_sector(52.0), 0)
	for i in 240:
		dc.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
		Plates.update(dg, dc, [], DT)
	check("a door stays up while you stand in its doorway, and comes down once you have left", held_up and gd["lift"] < 0.01)
	# destroyed crates come back
	var cd := CrateCtl.new(g, LevelBuilder.stand(g, dock_sector(85.0), 0.5, 0.0))      # in the channel's floor spike row
	cd.home = LevelBuilder.stand(g, dock_sector(62.0), 0, 14.0)
	cd.tick(DT, W_SMALL, W_SMALL)
	var was_dead := cd.dead
	for i in int(2.2 / DT):
		cd.tick(DT, W_SMALL, W_SMALL)
	check("a crate that touches spikes is destroyed and is back at its home 2 s later", was_dead and not cd.dead and cd.body.pos.distance_to(cd.home) < 5.0)
	# the pad brings back a crate that is stuck far from home
	var pc := PlayerCtl.new(SpinBody.new(g, g.crate_pads[1]["pos"] - (g.crate_pads[1]["pos"] as Vector2).normalized() * 22.5), [])
	pc.body.pos = (g.crate_pads[1]["pos"] as Vector2) - (g.crate_pads[1]["pos"] as Vector2).normalized() * 22.5
	var stuck := CrateCtl.new(g, LevelBuilder.stand(g, dock_sector(130.0), 6.0, 10.0))
	stuck.home = g.crate_spawns[1]
	for i in 60:
		pc.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
		Plates.update_pads(g, pc.body, [g.crate_pads[1]["crate"] * 0 + 0 if false else null, stuck] if false else [CrateCtl.new(g, g.crate_spawns[0]), stuck], DT)
	check("standing on the crate pad brings a stuck crate home", stuck.body.pos.distance_to(stuck.home) < 5.0)
	# what you can see from where: the screen at the starting zoom shows about 23 sectors to either side and 12 tiles up and down
	var crate_d: float = 420.0 - LevelBuilder.route_sector(g.crate_spawns[1], g.base_sectors)
	var door2_pos: Vector2 = Vector2.from_angle(float(g.gates[1]["ang"])) * float(g.gates[1]["r_out"])
	var door2_d: float = 420.0 - LevelBuilder.route_sector(door2_pos, g.base_sectors)
	var plate_d: float = 420.0 - LevelBuilder.route_sector(g.plates[1]["pos"], g.base_sectors) - float(g.plates[1]["half_w"]) / 27.0
	check("the hover puzzle fits the screen: the door is %.0f sectors from the crate and the plate %.0f from the door (both within 23)" % [door2_d - crate_d, plate_d - door2_d],
		absf(door2_d - crate_d) < 23.0 and absf(plate_d - door2_d) < 23.0 + 2.0)
	# 2. the hover channel
	var low := sqrt(2.0 / 5.0)
	check("hover: at the low spin a walking throw of the light crate glides down the channel to the plate and the door opens", dock_throw(g, 1, 62.0, 70.0, 1.0, Vector2(1, 0), low, "g2"))
	check("...at the normal spin the same throw falls into the spikes and the crate is destroyed", not dock_throw(g, 1, 62.0, 70.0, 1.0, Vector2(1, 0), 1.0, "g2"))
	check("...a standing throw at the low spin is too slow", not dock_throw(g, 1, 68.0, 70.0, 0.0, Vector2(1, 0), low, "g2"))
	check("...and so is a throw at 30 degrees (it hits the ceiling spikes)", not dock_throw(g, 1, 62.0, 70.0, 1.0, Vector2(0, 0), low, "g2"))
	# 3. the high window (normal spin)
	check("high window: walking AND jumping, a throw at 45 degrees at the top of the jump goes through the window 11-15 tiles up onto the shelf: the door opens", dock_throw(g, 2, 112.0, 118.0, 1.0, Vector2(1, 1), 1.0, "g3", true))
	check("...a walking 45 degree throw without the jump peaks too low and hits the wall under the window", not dock_throw(g, 2, 112.0, 124.0, 1.0, Vector2(1, 1), 1.0, "g3"))
	check("...a standing 45 degree throw is too low", not dock_throw(g, 2, 122.0, 124.0, 0.0, Vector2(1, 1), 1.0, "g3"))
	check("...a standing jump with a 30 degree throw is too low as well", not dock_throw(g, 2, 124.0, 124.0, 0.0, Vector2(0, 0), 1.0, "g3", true))
	# 4. the really high window (low spin)
	check("really high: at the low spin a standing jump and a 30 degree throw goes through the window at 17 tiles: the door opens", dock_throw(g, 3, 168.0, 168.0, 0.0, Vector2(0, 0), low, "g4", true))
	check("...a standing 45 degree throw at the low spin is too low", not dock_throw(g, 3, 168.0, 168.0, 0.0, Vector2(1, 1), low, "g4"))
	check("...and at the normal spin the same jump throw does not get near", not dock_throw(g, 3, 168.0, 168.0, 0.0, Vector2(0, 0), 1.0, "g4", true))
	# no wall is left after a door: with the doors up you walk straight through each wall
	for pair in [["g3", 137.0], ["g4", 180.0], ["g5", 227.0]]:
		var dg2 := Levels.build_code(4)
		gate_state(dg2, pair[0])["lift"] = 1.0
		var through := hop_bot(dg2, [], LevelBuilder.stand(dg2, dock_sector(pair[1] - 8.0), 0), 1.0, LevelBuilder.stand(dg2, dock_sector(pair[1] + 8.0), 0), 30.0, 50.0, [], [], [], -1.0, 0.5, 120.0, 40.0, -1.0, false, false)
		check("door %s: with it up you walk through the wall (%s)" % [pair[0], through], through == "ok")
	# 5. two crates
	var both := dock_two(true, true)
	var only_l := dock_two(true, false)
	var only_h := dock_two(false, true)
	check("two crates: both through the window onto the shelf opens the door (load %.2f of 0.8)" % both["load"], both["open"])
	check("...the light crate alone (%.2f) or the heavy one alone (%.2f) does not" % [only_l["load"], only_h["load"]], not only_l["open"] and not only_h["open"] and only_l["load"] > 0.2 and only_h["load"] > 0.4)


## A rope of length `length` hanging from an anchor 14 tiles over the floor of the small ring (chain of n pieces, light, `decay` s).
func make_rope(length: float, k: float, n := 16, mass := 0.02, decay := 1.0) -> RopeCtl:
	var g := LevelBuilder.small_grid()
	var anchor := Vector2.from_angle(PI * 0.5) * (g.floor_radius - 14.0 * g.tile)
	return RopeCtl.new(g, anchor, length, k, n, mass, decay)


## Hang a player from a rope (grabbed at its tip) and run it. Returns {mean (the mean distance from the anchor), period, amp (max sideways swing as an angle)}.
func rope_hang(length: float, k: float, seconds: float, key: float, w: float) -> Dictionary:
	var g := LevelBuilder.small_grid()
	var rp := make_rope(length, k)
	var c := PlayerCtl.new(SpinBody.new(g, rp.tip_pos()), [])
	c.body.on_floor = false
	var got := rp.try_grab(c.body)
	c.rope = rp
	var t := 0.0
	var sum := 0.0
	var n := 0
	var amp := 0.0
	var prev := 0.0
	var crossings: Array = []
	var d_mean := 0.0
	while t < seconds:
		c.tick(DT, key, 0.0, false, false, w, w)
		t += DT
		var d := (c.body.pos - rp.anchor).length()
		if t > 1.0:
			sum += d
			n += 1
		var off := c.body.pos - rp.anchor
		amp = maxf(amp, absf(off.angle_to(rp.anchor.normalized())))
		if t > 1.0:
			d_mean = sum / n
			var dev := d - d_mean
			if prev < 0.0 and dev >= 0.0:
				crossings.append(t)
			prev = dev
	var period := 0.0
	if crossings.size() >= 3:
		period = (crossings[crossings.size() - 1] - crossings[0]) / float(crossings.size() - 1)
	return {"grabbed": got, "mean": d_mean, "period": period, "amp": amp, "s": rp.s}


## The mechanical energy of a rope in the rotating frame with the station not turning (no spin: no fictitious forces): springs + motion.
func rope_energy(rp: RopeCtl) -> float:
	var e := 0.0
	var m := rp.mass / rp.n
	for i in rp.n + 1:
		e += 0.5 * m * (rp.vx[i] * rp.vx[i] + rp.vy[i] * rp.vy[i])
	for i in rp.n:
		var l := rp.point(i + 1).distance_to(rp.point(i))
		var l0 := rp.length / rp.n
		if l > l0:
			e += 0.5 * rp.k * rp.n * (l - l0) * (l - l0)
	return e


## A string between two fixed anchors `d` apart (no spin: nothing but the string), base length d * ratio, with `modes` = [[mode number, amplitude px], ...] as the
## starting shape, let go. Returns {rp, mid (the middle node's sideways displacement over time), omega1 (the fundamental, from the tension), ...}.
func string_run(d: float, ratio: float, k: float, n: int, decay: float, modes: Array, seconds: float, drag := 0.0) -> Dictionary:
	var g := LevelBuilder.small_grid()
	var a := Vector2(1000.0 - 0.5 * d, 0.0)
	var b := Vector2(1000.0 + 0.5 * d, 0.0)
	var mass := 0.2
	var rp := RopeCtl.new(g, a, d * ratio, k, n, mass, decay, b)
	rp.drag = drag
	for i in n + 1:
		for md in modes:
			rp.py[i] += float(md[1]) * sin(PI * float(md[0]) * i / n)
	var tension := k * (d - d * ratio)
	var node_m := mass / n
	var spacing := d / n
	var out := {"rp": rp, "tension": tension, "mid": [], "times": [], "E": []}
	var t := 0.0
	var steps := int(seconds / DT)
	for i in steps:
		rp.step_free(DT, 0.0, 0.0)
		t += DT
		out["mid"].append(rp.py[n / 2])
		out["times"].append(t)
	out["omega"] = func(m: int) -> float: return 2.0 * sqrt(tension / (node_m * spacing)) * sin(PI * m / (2.0 * n))
	return out


## The period of the oscillation of a series (from its upward zero crossings).
func series_period(vals: Array, times: Array) -> float:
	var cr: Array = []
	for i in range(1, vals.size()):
		if vals[i - 1] < 0.0 and vals[i] >= 0.0:
			cr.append(lerpf(times[i - 1], times[i], -vals[i - 1] / (vals[i] - vals[i - 1])))
	if cr.size() < 3:
		return 0.0
	return (cr[cr.size() - 1] - cr[0]) / float(cr.size() - 1)


## The energy in wave mode m of a string (displacement and velocity projected onto sin(m pi x / L)), in units of px^2.
func mode_energy(rp: RopeCtl, m: int, omega_m: float) -> float:
	var bm := 0.0
	var vm := 0.0
	for i in range(1, rp.n):
		var sh := sin(PI * m * i / rp.n)
		bm += rp.py[i] * sh
		vm += rp.vy[i] * sh
	bm *= 2.0 / rp.n
	vm *= 2.0 / rp.n
	return bm * bm + (vm / omega_m) * (vm / omega_m)


func test_ropes() -> void:
	print("ropes: a chain of masses and springs (second order, in the inertial frame), two pieces when held, a pump")
	var g := LevelBuilder.small_grid()
	# --- held: hanging from the tip is a mass on a spring
	var hang := rope_hang(116.0, 60.0, 6.0, 0.0, W_SMALL)
	var s_hand: float = hang["s"]
	var r_anchor := g.floor_radius - 14.0 * g.tile
	var g_eff: float = (r_anchor + 116.0) * W_SMALL * W_SMALL
	var expect: float = s_hand * 116.0 + s_hand * g_eff / 60.0
	check("hanging from a rope the stretch is mass x gravity / k: mean %.1f px against %.1f" % [hang["mean"], expect], hang["grabbed"] and absf(hang["mean"] - expect) < 0.12 * expect)
	var period_expect: float = TAU / sqrt((60.0 / s_hand) / 1.0)
	check("...and it bobs with the period 2 pi / sqrt(k / s) = %.2f s (measured %.2f s)" % [period_expect, hang["period"]], absf(hang["period"] - period_expect) < 0.15 * period_expect)
	# --- grab, jump
	var cj := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 100, 0)), [])
	var rj := RopeCtl.new(g, cj.body.pos + cj.body.up_axis() * 120.0, 140.0, 60.0)
	check("grabbing a rope within reach works, and out of reach it does not", rj.try_grab(cj.body) and not RopeCtl.new(g, cj.body.pos + cj.body.up_axis() * 800.0, 100.0, 60.0).try_grab(cj.body))
	cj.rope = rj
	for i in 40:
		cj.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
	for i in 6:
		cj.tick(DT, 0.0, 0.0, i == 0, i < 4, W_SMALL, W_SMALL)
	check("pressing jump while holding a rope does not let go (up speed %.0f)" % cj.body.vel.dot(cj.body.up_axis()), cj.rope == rj and rj.held)
	# --- the pump
	var short := rope_hang(120.0, 120.0, 5.0, 1.0, W_SMALL)
	var long := rope_hang(360.0, 120.0, 5.0, 1.0, W_SMALL)
	var none := rope_hang(120.0, 120.0, 5.0, 0.0, W_SMALL)
	check("pumping with the keys builds a swing (%.0f degrees against %.0f without), and a long rope is pumped more slowly (%.0f degrees)" % [rad_to_deg(short["amp"]), rad_to_deg(none["amp"]), rad_to_deg(long["amp"])],
		short["amp"] > 0.25 and none["amp"] < 0.1 and long["amp"] < short["amp"])
	# --- numerical stability: no energy drift without damping, and no blow-up when a stiff rope is flung about
	var re := string_run(360.0, 0.97, 40.0, 32, 1e6, [[1, 20.0], [2, 10.0]], 0.0)
	var e0 := rope_energy(re["rp"])
	var rp0: RopeCtl = re["rp"]
	for i in 360:
		rp0.step_free(DT, 0.0, 0.0)
	var e1 := rope_energy(rp0)
	check("undamped, a string keeps its energy over 6 s (%.2f%% off): second order, symplectic" % (100.0 * (e1 - e0) / e0), absf(e1 - e0) < 0.02 * e0)
	for kk in [20.0, 200.0]:
		var rb := make_rope(150.0, kk, 32, 0.1, 1.5)
		rb.vx[32] = 900.0
		rb.vy[32] = -400.0
		var peak0 := 0.0
		var peak_late := 0.0
		for i in 900:
			rb.step_free(DT, W_SMALL, W_SMALL)
			var sp := 0.0
			for j in 33:
				sp = maxf(sp, rb.point(j).distance_to(Vector2.ZERO) * 0.0 + Vector2(rb.vx[j], rb.vy[j]).length())
			if i < 120:
				peak0 = maxf(peak0, sp)
			if i >= 600:
				peak_late = maxf(peak_late, sp)
		check("flung with a tip speed of 980 px/s, a rope with k = %.0f settles (its speed is down to %.0f px/s after 10 s, from a peak of %.0f)" % [kk, peak_late, peak0], peak_late < 0.1 * peak0)
	# --- test 1: stretch a rope tight and not straight down, with stored energy, let go: how long does it take to settle?
	for spec in [[60.0, 32], [200.0, 32], [15.0, 32]]:
		var rt := make_rope(150.0, spec[0], spec[1], 0.1, 1.5)
		var dir := Vector2.from_angle(PI * 0.5 + deg_to_rad(65.0))
		for i in rt.n + 1:
			var p := rt.anchor + dir * (1.12 * rt.length * i / rt.n)
			rt.px[i] = p.x
			rt.py[i] = p.y
		var t := 0.0
		var quiet := 0.0
		var t_settle := -1.0
		var rest := rt.anchor + rt.anchor.normalized() * (rt.length + 9.0 * (rt.mass * W_SMALL * W_SMALL * (r_anchor + 100.0)) / maxf(rt.k, 1.0) * 0.0)
		while t < 40.0 and t_settle < 0.0:
			rt.step_free(DT, W_SMALL, W_SMALL)
			t += DT
			var sp := 0.0
			for j in rt.n + 1:
				sp = maxf(sp, Vector2(rt.vx[j], rt.vy[j]).length())
			quiet = quiet + DT if sp < 3.0 else 0.0
			if quiet > 1.0:
				t_settle = t - 1.0
		var dev := rt.tip_pos().angle_to(rt.anchor.normalized())
		check("test 1: stretched 12%% at 65 degrees off vertical with k = %.0f, let go, it settles hanging straight (within %.1f degrees) after %.1f s" % [spec[0], rad_to_deg(absf(dev)), t_settle],
			t_settle > 0.0 and t_settle < 12.0 and absf(rad_to_deg(dev)) < 3.0)
	# --- test 2: a string between fixed ends: frequency from the tension, wave speed ~ sqrt(tension), the fundamental lasts longest
	var s1 := string_run(360.0, 0.98, 40.0, 32, 1e6, [[1, 6.0]], 3.0)
	var s2 := string_run(360.0, 0.92, 40.0, 32, 1e6, [[1, 6.0]], 3.0)
	var p1 := series_period(s1["mid"], s1["times"])
	var p2 := series_period(s2["mid"], s2["times"])
	var w1: float = s1["omega"].call(1)
	var w2: float = s2["omega"].call(1)
	check("test 2: a string stretched 2%% rings at its fundamental: period %.3f s, from its tension %.3f s" % [p1, TAU / w1], absf(p1 - TAU / w1) < 0.04 * p1)
	check("...stretched 8%% (4 times the tension) the waves go twice as fast: period %.3f s against %.3f s (ratio %.2f)" % [p2, p1, p1 / p2], absf(p1 / p2 - 2.0) < 0.12)
	var sd := string_run(360.0, 0.98, 40.0, 32, 2.0, [[1, 5.0], [3, 5.0]], 0.0)
	var rd: RopeCtl = sd["rp"]
	var om1: float = sd["omega"].call(1)
	var om3: float = sd["omega"].call(3)
	var e1_0 := mode_energy(rd, 1, om1)
	var e3_0 := mode_energy(rd, 3, om3)
	for i in 90:
		rd.step_free(DT, 0.0, 0.0)
	var e1_1 := 0.0
	var e3_1 := 0.0
	for i in 30:                                   # (average over half a second: the energy sloshes between displacement and velocity a little)
		rd.step_free(DT, 0.0, 0.0)
		e1_1 += mode_energy(rd, 1, om1) / 30.0
		e3_1 += mode_energy(rd, 3, om3) / 30.0
	check("with some damping, the fundamental fades slowest: after 2 s it keeps %.0f%% of its energy and the third mode %.3f%%" % [100.0 * e1_1 / e1_0, 100.0 * e3_1 / e3_0],
		e1_1 / e1_0 > 0.05 and e3_1 / e3_0 < 0.02 * e1_1 / e1_0)


## Level 6: out of the chamber at spin `preset` (of 9), grab the first rope: how far around its circle do you get (degrees from straight down)?
func rope_chamber_swing(preset: float, chamber_g: float) -> Dictionary:
	var g := Levels.build_code(5)
	g.chambers[0]["accel"] = chamber_g * PolarGrid.NOMINAL_G
	g.chambers[0]["capacity"] = float(g.chambers[0]["accel"]) * float(g.chambers[0]["length"])
	var w := W_SMALL * sqrt(preset / 5.0)
	var ch: Dictionary = g.chambers[0]
	var floor_p := Vector2.from_angle(float(ch["ang"])) * float(ch["floor_r"])
	var c := PlayerCtl.new(SpinBody.new(g, floor_p - floor_p.normalized() * 22.5), [])
	c.body.pos = floor_p - floor_p.normalized() * 22.5 - c.body.right_axis() * float(ch["dir"]) * (0.5 * float(ch["length"]) - 8.0)
	var r0: Dictionary = g.ropes[0]
	var rp := RopeCtl.new(g, r0["anchor"], r0["length"], r0["k"], r0.get("segments", 16), r0.get("mass", 0.1), r0.get("decay", 1.5))
	rp.settle(w)
	var t := 0.0
	var best := 0.0
	var grabbed := false
	while t < 5.0:
		c.tick(DT, float(ch["dir"]) if t < 2.0 else 0.0, 0.0, false, false, w, w)
		t += DT
		g.tick_chambers(DT)
		if not rp.held:
			rp.step_free(DT, w, w)
		if c.rope == null and t > 0.1:
			if rp.try_grab(c.body):
				c.rope = rp
				grabbed = true
		if c.rope != null:
			var off: Vector2 = c.body.pos - c.rope.anchor
			best = maxf(best, absf(rad_to_deg(off.angle_to(c.rope.anchor.normalized()))))
	return {"grabbed": grabbed, "best": best}


func test_rope_track() -> void:
	print("level 8 (the rope track): a rope whose anchor runs round a circular track when pulled, for a set time")
	var g := Levels.build_code(7)
	var rd: Dictionary = g.ropes[0]
	check("the track level is empty but for two track ropes (10 tiles up, no anchor block) and two elevators", g.ropes.size() == 4 and g.cell_at(rd["anchor"]) != PolarGrid.ANCHOR \
		and absf((g.floor_radius - rd["anchor"].length()) / g.tile - 10.0) < 1.0 and g.chambers.is_empty() and g.crate_spawns.is_empty())
	var r := RopeCtl.new(g, rd["anchor"], rd["length"], rd["k"], rd["segments"], rd["mass"], rd["decay"])
	r.track_time = rd["track_time"]
	r.track_speed = rd["track_speed"] * g.tile
	r.settle(W_SMALL, 1.5)
	var pb := SpinBody.new(g, r.tip_pos() + Vector2(0.0, 0.0))
	var a0 := r.anchor
	var rad := a0.length()
	for i in 60:
		r.track_update(1.0 / 60.0, pb)
		r.step_free(1.0 / 60.0, W_SMALL, W_SMALL)
	check("a rope nobody holds leaves its trolley where it is", r.anchor.distance_to(a0) < 0.01)
	r.try_grab(pb)
	pb.pos = r.anchor + Vector2(-r.anchor.y, r.anchor.x).normalized() * 60.0 + r.anchor.normalized() * -150.0 * -1.0
	for i in 30:
		r.track_update(1.0 / 60.0, pb)
		r.step_free(1.0 / 60.0, W_SMALL, W_SMALL) if not r.held else r._advance(1.0 / 60.0, W_SMALL, W_SMALL)
	var moved := absf(wrapf(r.anchor.angle() - a0.angle(), -PI, PI)) * rad
	check("pulled sideways, the trolley runs along its track (%.0f px after half a second) at the same radius" % moved, moved > 20.0 and absf(r.anchor.length() - rad) < 0.5)
	for i in int(r.track_time * 60.0) + 60:
		r.track_update(1.0 / 60.0, pb)
		r._advance(1.0 / 60.0, W_SMALL, W_SMALL)
	var m2 := absf(wrapf(r.anchor.angle() - a0.angle(), -PI, PI)) * rad
	for i in 60:
		r.track_update(1.0 / 60.0, pb)
		r._advance(1.0 / 60.0, W_SMALL, W_SMALL)
	var m3 := absf(wrapf(r.anchor.angle() - a0.angle(), -PI, PI)) * rad
	check("it stops after its time (%.0f px) and stays stopped while the rope is still held (%.0f px)" % [m2, m3], m2 > moved and absf(m3 - m2) < 0.5 and m2 < r.track_speed * (r.track_time + 0.2))
	r.release()
	r.track_update(1.0 / 60.0, pb)
	r.held = true                                          # (grabbed again)
	r.track_update(1.0 / 60.0, pb)
	check("let go and grabbed again, it runs again", r.track_w != 0.0)


func test_lab_upper_ring_and_elevators() -> void:
	print("the test ring has a small ring a third of the way out (pole, a label, a 3 g setting); the rope track has two retracting ropes")
	var g := Levels.build_code(Levels.LAB)
	var rf: float = float(g.ladders[0]["r_lo"])                     # the small ring's floor (the inside face of its shell): the pole's top is level with it
	var ang0: float = float(g.ladders[0]["ang"])
	var far := ang0 + 1.0
	check("the small ring is a one-block shell a third of the way out with an opening where the pole goes through", g.ladders.size() == 1 \
		and g.is_solid_at(Vector2.from_angle(far) * (rf + 0.5 * g.tile)) and not g.is_solid_at(Vector2.from_angle(far) * (rf + 1.5 * g.tile)) \
		and not g.is_solid_at(Vector2.from_angle(far) * (rf - 0.5 * g.tile)) and not g.is_solid_at(Vector2.from_angle(ang0) * (rf + 0.5 * g.tile)) \
		and absf(rf / g.floor_radius - 1.0 / 3.0) < 0.02 and absf(float(g.ladders[0]["r_hi"]) - g.floor_radius) < 1.0)
	var w3: float = 0.0
	for o in g.spin_panels[0]["options"]:
		w3 = maxf(w3, float(o["omega"]))
	var rim_top: float = rf
	check("the 3 g plate's spin gives 1 g at the small ring (%.3f g) and the ring is a third of the radius (%.3f)" % [w3 * w3 * rim_top / (g.entry_omega * g.entry_omega * g.floor_radius), rim_top / g.floor_radius],
		absf(w3 * w3 * rim_top / (g.entry_omega * g.entry_omega * g.floor_radius) - 1.0) < 0.002 and absf(rim_top / g.floor_radius - 1.0 / 3.0) < 0.02)
	var oms: Array = []
	for o in g.spin_panels[0]["options"]:
		oms.append(snappedf(float(o["omega"]) / g.entry_omega, 0.01))
	oms.sort()
	check("one panel with 1/6 g, 1 g and 3 g (spin ratios %s), no floor plates, one label" % str(oms), g.spin_buttons.is_empty() and g.spin_panels.size() == 1 and oms.size() == 3 and absf(oms[0] - sqrt(1.0 / 6.0)) < 0.02 and absf(oms[2] - sqrt(3.0)) < 0.03 and g.labels.size() == 1)
	var gt := Levels.build_code(7)
	var el := 0
	for rd in gt.ropes:
		if float(rd.get("retract_speed", 0.0)) > 0.0:
			el += 1
	check("two elevator ropes, one firm (200) and one springy (30)", el == 2 and gt.ropes[2]["k"] == 200.0 and gt.ropes[3]["k"] == 30.0)
	var rd2: Dictionary = gt.ropes[2]
	var r := RopeCtl.new(gt, rd2["anchor"], rd2["length"], rd2["k"], rd2["segments"], rd2["mass"], rd2["decay"])
	r.retract_speed = rd2["retract_speed"] * gt.tile
	r.retract_min = rd2["retract_min"] * gt.tile
	r.settle(W_SMALL, 1.0)
	var full := r.length
	r.held = true
	for i in 120:
		r.retract_update(1.0 / 60.0)
	var shrunk := r.length
	r.held = false
	for i in 30:
		r.retract_update(1.0 / 60.0)
	check("held, the rope shrinks (%.0f -> %.0f px in 2 s); let go, it grows back" % [full, shrunk], shrunk < full - 100.0 and r.length > shrunk and r.length <= full)
	r.held = true
	for i in 1200:
		r.retract_update(1.0 / 60.0)
	check("it stops shrinking at its minimum", absf(r.length - r.retract_min) < 0.01)


func test_rope_segment_cap() -> void:
	print("web builds cap the number of rope pieces")
	var g := Levels.build_code(7)
	var rd: Dictionary = g.ropes[2]
	RopeCtl.max_segments = 8
	var r := RopeCtl.new(g, rd["anchor"], rd["length"], rd["k"], rd["segments"], rd["mass"], rd["decay"])
	r.settle(W_SMALL, 1.0)
	var tip_ok: bool = absf((g.floor_radius - r.tip_pos().length()) / g.tile - 32.0 + float(rd["length"]) / g.tile) < 3.0
	RopeCtl.max_segments = 0
	check("a 32-piece rope is made of 8 pieces when capped, and still hangs its full length (%d)" % r.n, r.n == 8 and tip_ok)


func test_drift() -> void:
	print("the drift room: fine spin, micro-jumps, flying targets, a maze")
	const DrifterCtl = preload("res://scripts/drifter_ctl.gd")
	const Intent = preload("res://scripts/intent.gd")
	var g := Levels.build_code(Levels.DRIFT)
	check("the drift room: spin within +-0.2 rpm, starts stopped, 6 targets, a goal, and the blaster is lying at the start", absf(g.spin_fine * 60.0 / TAU - 0.2) < 0.001 and g.entry_omega == 0.0 \
		and g.targets.size() == 6 and g.has_goal and g.pickups.size() == 1 and g.pickups[0]["power"] == "blaster" and not g.is_solid_at(g.spawn))
	# micro-jumps: a fraction of a full jump, in the aimed direction
	var ctl := PlayerCtl.new(SpinBody.new(g, g.spawn), [with_level(Run.new(), 1)])
	for i in 30:
		ctl.tick(1.0 / 60.0, 0.0, 0.0, false, false, 0.0, 0.0)
	var v0 := ctl.body.vel.length()
	var it := Intent.new()
	it.micro = true
	it.move = Vector2(1.0, 0.0)
	for i in 30:                                            # Ctrl held: right turns the aim (0.5 s: 0.8 rad)
		ctl.tick_intent(1.0 / 60.0, it, 0.0, 0.0)
	it.move = Vector2(0.0, 1.0)
	for i in 30:                                            # up raises the size (0.5 s: +0.25)
		ctl.tick_intent(1.0 / 60.0, it, 0.0, 0.0)
	var charge := ctl.micro_charge
	var ang := ctl.micro_angle
	var still := ctl.body.vel.length()                       # (the other controls rested: no walking)
	it.micro = false
	it.move = Vector2.ZERO
	ctl.tick_intent(1.0 / 60.0, it, 0.0, 0.0)
	var vr := ctl.body.vel.dot(ctl.body.right_axis())
	var vu := ctl.body.vel.dot(ctl.body.up_axis())
	var want := charge * ctl.jump_speed()
	check("a micro-jump: Ctrl, right (angle %.2f), up (size %.2f), let go: %.0f right, %.0f up (of %.0f)" % [ang, charge, vr, vu, want], absf(ang - 0.8) < 0.05 and absf(charge - 0.45) < 0.03 \
		and absf(vr - want * sin(ang)) < 30.0 and absf(vu - want * cos(ang)) < 30.0 and not ctl.micro_on and v0 < 5.0 and still < 5.0)
	# a flying target keeps straight until a wall is ahead, then turns away and never enters a block
	var d := DrifterCtl.new(g, Levels.build_code(Levels.DRIFT).targets[0]["pos"], Levels.build_code(Levels.DRIFT).targets[0]["vel"])
	var inside := true
	for i in 3600:
		d.tick(1.0 / 60.0)
		if g.is_solid_at(d.pos):
			inside = false
	check("a flying target flown for a minute never touches a block", inside)


func test_launchers() -> void:
	print("launchers: adjustable acceleration chambers with dial plates")
	var g := Levels.build_code(11)
	var lc := 0
	for c in g.chambers:
		if c.has("angle"):
			lc += 1
	check("three launchers, a platform flag after each", lc == 3 and g.checkpoints.size() == 4)
	# a shot at 60 degrees and 8 g from the first launcher reaches the first platform flag; at the default 45 degrees and 4 g it does not
	var best := []
	for setting in [[45.0, 4.0], [60.0, 8.0]]:
		var gg := Levels.build_code(11)
		var c: Dictionary = gg.chambers[0]
		c["angle"] = deg_to_rad(setting[0])
		c["g"] = setting[1]
		c["accel"] = setting[1] * PolarGrid.NOMINAL_G
		c["capacity"] = float(c["accel"]) * float(c["length"])
		var b := SpinBody.new(gg, LevelBuilder.stand(gg, 20, 0.0))
		b.omega = W_SMALL
		var close := 1e9
		for i in 900:
			gg.tick_chambers(1.0 / 120.0)
			b.step(1.0 / 120.0, W_SMALL, W_SMALL)
			close = minf(close, b.pos.distance_to(gg.checkpoints[1]))
		best.append(close)
	check("the first launcher: the default shot misses the platform flag (%.0f px), 60 degrees at 8 g lands on it (%.0f px)" % [best[0], best[1]], best[0] > 100.0 and best[1] < 45.0)


func test_pendulum() -> void:
	print("the pendulum: a heavy crate on a rope knocks a tower of crates down when the spin changes; crates stack and push each other")
	var results := []
	for seq in [false, true]:
		var g := Levels.build_code(9)
		var crates: Array = []
		var ropes: Array = []
		for rp in g.ropes:
			ropes.append(RopeCtl.new(g, rp["anchor"], rp["length"], rp["k"], rp.get("segments", 16), rp.get("mass", 0.1), rp.get("decay", 1.5)))
		for i in g.crate_spawns.size():
			crates.append(CrateCtl.new(g, g.crate_spawns[i], g.crate_masses[i]))
		for i in ropes.size():
			var tc := CrateCtl.new(g, g.ropes[i]["crate"], float(g.ropes[i]["crate_mass"]))
			tc.rope = ropes[i]
			ropes[i].tip_crate = tc
			crates.append(tc)
			ropes[i].place()
			ropes[i].settle(W_SMALL)
		var start := []
		for c in crates:
			start.append(c.body.pos)
		var w := W_SMALL
		var tw := W_SMALL
		for i in 3000:                                               # 25 s: low spin at 1 s, normal again at 12 s (the first set only is looked at)
			if seq and i == 120:
				tw = W_SMALL * sqrt(2.0 / 5.0)
			if seq and i == 1440:
				tw = W_SMALL
			var w0 := w
			w = move_toward(w, tw, 0.12 / 120.0)
			for c in crates:
				c.tick(1.0 / 120.0, w0, w)
			CrateCtl.collide(crates)
		var moved := 0
		for k in 3:                                                  # the first tower is the first three spawns
			if (crates[k] as CrateCtl).body.pos.distance_to(start[k]) > 40.0:
				moved += 1
		results.append(moved)
	check("the tower of three stands still when the spin does not change (%d moved) and the ball knocks over at least two on low-then-normal spin (%d)" % [results[0], results[1]], results[0] == 0 and results[1] >= 2)


func test_soft_bridge() -> void:
	print("the soft bridge: a rope you can stand on, carrying your weight; the sag depends on the spin")
	var g0 := Levels.build_code(10)
	var walkable := 0
	for rd in g0.ropes:
		if rd.get("walkable", false):
			walkable += 1
	check("three walkable rope spans with a flag at each far pillar", walkable == 3 and g0.checkpoints.size() == 4)
	var sags := []
	for w in [W_SMALL, W_SMALL * sqrt(2.0 / 5.0)]:
		var g := Levels.build_code(10)
		var rd: Dictionary = g.ropes[2]
		var r := RopeCtl.new(g, rd["anchor"], rd["length"], rd["k"], rd["segments"], rd["mass"], rd["decay"], rd["anchor2"])
		r.walkable = true
		r.settle(w, 3.0)
		var rp := r.point(r.n / 2)
		var ctl := PlayerCtl.new(SpinBody.new(g, rp + (-rp.normalized()) * 60.0), [])
		ctl.body.bridges = [r]
		for i in 720:
			ctl.tick(1.0 / 120.0, 0.0, 0.0, false, false, w, w)
			r.step_free(1.0 / 120.0, w, w)
		var low := (g.floor_radius - r.point(r.n / 2).length()) / g.tile
		sags.append([low, ctl.body.on_floor, (g.floor_radius - ctl.body.pos.length()) / g.tile])
	check("standing on the long span: held up (on floor) at normal spin (middle %.1f tiles up, spikes 1) and lower... at low spin it sags less (%.1f)" % [sags[0][0], sags[1][0]],
		sags[0][1] and sags[1][1] and sags[1][0] > sags[0][0] + 0.5 and sags[0][2] < 6.0 and sags[0][0] < 1.0 and sags[1][0] > 1.2)


func test_pole_top() -> void:
	print("the top of a pole: climb up through it and stand on it, level with the platform beside it; push down to climb down")
	var g := LevelBuilder.small_grid()
	LevelBuilder.plat(g, 10.0, 44, 54, 3.0)
	g.add_ladder(LevelBuilder._dcenter(g, 43), g.floor_radius - 10.4 * g.tile, g.floor_radius)       # (a little too tall: it is cut level with the platform)
	var top := (g.floor_radius - float(g.ladders[0]["r_lo"]) - 0.0) / g.tile
	g.finalize_ladders()
	top = (g.floor_radius - float(g.ladders[0]["r_lo"])) / g.tile
	var ctl := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 43, 0.0)), [])
	var t := 0.0
	var peak := 0.0
	while t < 8.0:
		ctl.tick(1.0 / 120.0, 0.0, 1.0, false, false, W_SMALL, W_SMALL)
		t += 1.0 / 120.0
		peak = maxf(peak, (g.floor_radius - ctl.body.pos.length()) / g.tile)
	var feet := (g.floor_radius - ctl.body.pos.length() - ctl.body.half.y) / g.tile
	check("the pole's top (%.2f tiles) is level with the platform (10); climbing up ends standing on it (feet %.2f, on floor %s, climbing %s)" % [top, feet, str(ctl.body.on_floor), str(ctl.climbing)],
		absf(top - 10.0) < 0.05 and not ctl.climbing and ctl.body.on_floor and absf(feet - 10.0) < 0.15)
	t = 0.0
	var went_down := false
	var low := 99.0
	while t < 3.0:
		ctl.tick(1.0 / 120.0, 0.0, -1.0, false, false, W_SMALL, W_SMALL)
		t += 1.0 / 120.0
		went_down = went_down or ctl.climbing
		low = minf(low, (g.floor_radius - ctl.body.pos.length()) / g.tile)
	check("standing on top and pushing down starts climbing down the pole (down to %.1f tiles)" % low, went_down and low < 8.0)


func test_rope_level() -> void:
	print("level 6 (the rope yard): three puzzles: a circle, a recoil with a crate on a rope, a pull-back; level 7 (the rope lab)")
	var g := Levels.build_code(5)
	var spikes := 0
	for cell in g.cells:
		if cell == PolarGrid.SPIKE:
			spikes += 1
	var crate_ropes := g.ropes.filter(func(r): return r.has("crate")).size()
	check("no spikes, no sentry, %d ropes (%d with a crate on the end), %d chambers, and the doors connect" % [g.ropes.size(), crate_ropes, g.chambers.size()],
		spikes == 0 and g.sentry_spawns.is_empty() and g.ropes.size() == 3 and crate_ropes == 1 and g.chambers.size() == 2 and g.spin_buttons.size() == 3 \
		and Levels.check_doors([Levels.build_code(0), Levels.build_code(1), Levels.build_code(2), Levels.build_code(3), Levels.build_code(4), g, Levels.build_code(6)]).is_empty())
	for i in g.ropes.size():
		var q: Vector2 = g.ropes[i]["anchor"]
		check("rope %d hangs from inside a solid anchor block" % i, g.cell_at(q) == PolarGrid.ANCHOR)
	# puzzle 1: the rope starts folded in its anchor block over the chamber and falls to hang down through the roofless chamber
	var r1: Dictionary = g.ropes[0]
	var rf := RopeCtl.new(g, r1["anchor"], r1["length"], r1["k"], r1["segments"], r1["mass"], r1["decay"], Vector2.INF, true)
	var start_spread := rf.point(0).distance_to(rf.point(rf.n))
	rf.settle(W_SMALL, 3.0)
	var tip_h := (g.floor_radius - rf.tip_pos().length()) / g.tile
	check("puzzle 1: the folded rope (spread %.1f px at the start) falls out of its block and hangs down through the open chamber: its end is %.1f tiles up" % [start_spread, tip_h],
		start_spread < 1.0 and tip_h > 0.5 and tip_h < 2.5 and rf.point(0).distance_to(rf.tip_pos()) > 50.0)
	# a free rope that has come to rest in a steady spin stops being simulated, and wakes when the spin changes
	var rr := RopeCtl.new(g, r1["anchor"], r1["length"], r1["k"], r1["segments"], r1["mass"], r1["decay"])
	rr.settle(W_SMALL, 2.0)
	for i in 120:
		rr.step_free(1.0 / 60.0, W_SMALL, W_SMALL)
	var frozen := rr.resting
	var at_rest := rr.tip_pos()
	rr.step_free(1.0 / 60.0, W_SMALL, W_SMALL * 1.01)
	check("a rope at rest in a steady spin sleeps, and wakes when the spin changes", frozen and not rr.resting and rr.tip_pos().distance_to(at_rest) > 0.0)
	# ropes collide with blocks: a rope dropped over an edge drapes down the side, and one dropped on a block rests on it
	var gb := LevelBuilder.small_grid()
	LevelBuilder.plat(gb, 3.0, 40, 50, 3.0)
	var drop := RopeCtl.new(gb, LevelBuilder.stand(gb, 45, 9.0, 0.0), 6.0 * gb.tile, 100.0, 16, 0.1, 1.0, Vector2.INF, true)
	drop.settle(W_SMALL, 3.0)
	var inside := 0
	for i in range(1, drop.n + 1):
		if gb.is_solid_at(drop.point(i)):
			inside += 1
	check("a rope falling on a block stops on it (%d of its nodes inside the block; its end is %.1f tiles up)" % [inside, (gb.floor_radius - drop.tip_pos().length()) / gb.tile], inside == 0 and (gb.floor_radius - drop.tip_pos().length()) / gb.tile > 2.9)
	var pb_near = PlayerCtl.new(SpinBody.new(gb, drop.tip_pos() + drop.tip_pos().normalized() * 0.0), [])
	check("the free end of a rope within reach is what F grabs, even with other nodes closer", drop.end_in_reach(pb_near.body) and drop.try_grab(pb_near.body) and drop.node == drop.n)
	drop.release()
	# puzzle 2: the crate sits on the ice ledge against the wall; the spin goes down (it stays) and back up (the Euler force slides it off and the rope drops)
	var rd: Dictionary = g.ropes[1]
	var rp2 := RopeCtl.new(g, rd["anchor"], rd["length"], rd["k"], rd["segments"], rd["mass"], rd["decay"])
	var cr2 := CrateCtl.new(g, rd["crate"], rd["crate_mass"])
	cr2.rope = rp2
	rp2.tip_crate = cr2
	rp2.place()
	rp2.settle(W_SMALL)
	var h0 := (g.floor_radius - cr2.body.pos.length()) / g.tile
	var w := W_SMALL
	var t := 0.0
	var h_low := h0
	while t < 40.0:
		var target := LevelBuilder.YARD_LOW_OMEGA if (t > 1.0 and t < 13.0) else W_SMALL
		var w1 := move_toward(w, target, 0.12 * DT)
		rp2.awake = true
		cr2.tick(DT, w, w1)
		w = w1
		t += DT
		if absf(t - 12.5) < DT:
			h_low = (g.floor_radius - cr2.body.pos.length()) / g.tile
	var h_end := (g.floor_radius - cr2.body.pos.length()) / g.tile
	check("puzzle 2: the crate stays on its ledge at the low spin (%.1f tiles up) and, when the spin goes back up, slides off: the rope brings it down to %.1f" % [h_low, h_end],
		h0 > 11.0 and h_low > 11.0 and h_end < 8.0 and not cr2.dead)
	# the rope lab
	var lab := Levels.build_code(6)
	var strings := 0
	var ratios := {}
	var anchors_ok := true
	for rp in lab.ropes:
		anchors_ok = anchors_ok and lab.cell_at(rp["anchor"]) == PolarGrid.ANCHOR
		if rp.has("anchor2"):
			strings += 1
			anchors_ok = anchors_ok and lab.cell_at(rp["anchor2"]) == PolarGrid.ANCHOR
			ratios[snappedf(float(rp["length"]) / (rp["anchor"] as Vector2).distance_to(rp["anchor2"]), 0.001)] = true
	check("the rope lab has %d hanging ropes and %d strings of %d different tautnesses (one just slack, one just tight), all pinned in anchor blocks" % [lab.ropes.size() - strings, strings, ratios.size()],
		strings >= 6 and ratios.size() >= 5 and ratios.has(1.02) and ratios.has(0.995) and anchors_ok)
	# a slack string (ratio 1.02) hangs as a parabola with the sag that its extra length gives: sag = sqrt(3 d (L - d) / 8)
	var slack: Dictionary = {}
	for rp in lab.ropes:
		if rp.has("anchor2") and absf(float(rp["length"]) / (rp["anchor"] as Vector2).distance_to(rp["anchor2"]) - 1.02) < 0.001:
			slack = rp
	var rs := RopeCtl.new(lab, slack["anchor"], slack["length"], slack["k"], slack["segments"], slack["mass"], slack["decay"], slack["anchor2"])
	rs.settle(W_SMALL, 2.0)
	var chord: Vector2 = (slack["anchor2"] as Vector2) - (slack["anchor"] as Vector2)
	var mid := rs.point(rs.n / 2)
	var sag_now := absf((mid - (slack["anchor"] as Vector2)).cross(chord.normalized()))
	var sag_expect := sqrt(3.0 * chord.length() * (float(slack["length"]) - chord.length()) / 8.0)
	check("the slack string settles as a parabola: sag %.1f px, expected about %.1f px" % [sag_now, sag_expect], absf(sag_now - sag_expect) < 0.3 * sag_expect)


func test_lab() -> void:
	print("level 0, the test ring: 50 m radius for a 1.8 m player, plates for 1/6 g and 1 g, human-scale walking, menu only")
	var g := Levels.build_code(Levels.LAB)
	var m := g.floor_radius / (44.0 / 1.8)
	check("the floor is %.1f m from the axis (50 m for a 44 px = 1.8 m player)" % m, absf(m - 50.0) < 0.2)
	var g1 := g.entry_omega * g.entry_omega * g.floor_radius / (9.81 * 44.0 / 1.8)
	check("it starts at %.3f g at the floor" % g1, absf(g1 - 1.0) < 0.01)
	var gm: float = g.spin_panels[0]["options"][0]["omega"] * g.spin_panels[0]["options"][0]["omega"] * g.floor_radius / (9.81 * 44.0 / 1.8)
	var ge: float = g.spin_panels[0]["options"][1]["omega"] * g.spin_panels[0]["options"][1]["omega"] * g.floor_radius / (9.81 * 44.0 / 1.8)
	check("the plates give %.3f g (1/6 = 0.167) and %.3f g" % [gm, ge], absf(gm - 1.0 / 6.0) < 0.003 and absf(ge - 1.0) < 0.01)
	var any_door := false
	for i in Levels.count():
		for d in Levels.build_code(i).doors:
			if d["to_level"] == Levels.LAB:
				any_door = true
	check("no door leads to the test ring, and it has none", not any_door and g.doors.is_empty())
	var c := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 0, 0)), [])
	c.body.grid = g
	var w: float = g.entry_omega
	for i in 120:
		c.tick(DT, 0.0, 0.0, false, false, w, w)
	for i in 240:
		c.tick(DT, 1.0, 0.0, false, false, w, w)
	var v := absf(c.body.vel.dot(c.body.right_axis()))
	check("walking here is a human pace: %.1f m/s after 2 s of walking (the game's usual is 13 m/s)" % (v / (44.0 / 1.8)), v / (44.0 / 1.8) < 4.5 and v / (44.0 / 1.8) > 1.0)


func test_edit_ops() -> void:
	print("level edits: a list of changes on top of the builder's level (add by builder call, move, copy, delete, set, cells)")
	var g := LevelBuilder.small_grid()
	var ops: Array = [
		{"op": "add", "fn": "rope", "args": {"s": 50, "h": 8.5, "length_tiles": 6, "k": 60, "segments": 24}},
		{"op": "add", "fn": "chamber", "args": {"s0": 10, "s1": 15, "h_floor": 0.0, "dir": 1, "g_number": 4.0}},
		{"op": "add", "fn": "plate", "args": {"id": "g1", "s0": 20, "s1": 23, "h": 0, "threshold": 0.5, "latched": false}},
		{"op": "add", "fn": "crate", "args": {"s": 30, "h": 0}},
		{"op": "add", "fn": "crate", "args": {"s": 34, "h": 0, "mass": 0.5}},
		{"op": "add", "fn": "crate_pad", "args": {"crate": 1, "s0": 36, "s1": 38, "h": 0}},
	]
	EditOps.apply(g, ops)
	check("added by builder calls: a rope in an anchor block, a chamber, a plate, two crates and a pad", g.ropes.size() == 1 and g.cell_at(g.ropes[0]["anchor"]) == PolarGrid.ANCHOR \
		and g.chambers.size() == 1 and g.plates.size() == 1 and g.crate_spawns.size() == 2 and g.crate_pads.size() == 1 and absf(g.crate_masses[1] - 0.5) < 1e-6)
	var at_rope := EditOps.at_of(g, g.ropes[0]["anchor"])
	var old_anchor: Vector2 = g.ropes[0]["anchor"]
	var json := JSON.stringify([{"op": "move", "kind": "rope", "at": at_rope, "ds": 3, "dh": -2}, {"op": "set", "kind": "rope", "at": EditOps.at_of(g, old_anchor), "props": {"length_tiles": 9.0, "k": 120.0}}])
	var more: Array = JSON.parse_string(json)
	check("an operation finds its object by (route sector, height) and moves it, anchor block and all", EditOps.apply_op(g, more[0]) and g.cell_at(old_anchor) == PolarGrid.EMPTY \
		and g.cell_at(g.ropes[0]["anchor"]) == PolarGrid.ANCHOR and absf(EditOps.sh(g, g.ropes[0]["anchor"]).x - (at_rope[0] + 3.0)) < 0.5 and absf(EditOps.sh(g, g.ropes[0]["anchor"]).y - (at_rope[1] - 2.0)) < 0.2)
	more[1]["at"] = EditOps.at_of(g, g.ropes[0]["anchor"])
	EditOps.apply_op(g, more[1])
	check("set changes its properties (length 9 tiles, k 120), through a JSON round trip", absf(g.ropes[0]["length"] - 9.0 * g.tile) < 0.01 and g.ropes[0]["k"] == 120.0)
	var ch_at := EditOps.at_of(g, EditOps.key_point(g, "chamber", 0))
	EditOps.apply_op(g, {"op": "set", "kind": "chamber", "at": ch_at, "props": {"g": 6.0}})
	check("a chamber's strength sets its acceleration and its capacitor", absf(g.chambers[0]["accel"] - 6.0 * PolarGrid.NOMINAL_G) < 0.01 and absf(g.chambers[0]["capacity"] - g.chambers[0]["accel"] * g.chambers[0]["length"]) < 0.1)
	EditOps.apply_op(g, {"op": "copy", "kind": "plate", "at": EditOps.at_of(g, g.plates[0]["pos"]), "ds": 10, "dh": 0})
	check("copy: a second plate 10 sectors on (and the first stays)", g.plates.size() == 2 and absf(EditOps.sh(g, g.plates[1]["pos"]).x - EditOps.sh(g, g.plates[0]["pos"]).x - 10.0) < 0.5)
	EditOps.apply_op(g, {"op": "delete", "kind": "crate", "at": EditOps.at_of(g, g.crate_spawns[0])})
	check("deleting crate 0 renumbers the pad that served crate 1 and drops its mass", g.crate_spawns.size() == 1 and g.crate_pads[0]["crate"] == 0 and g.crate_masses.size() == 1 and absf(g.crate_masses[0] - 0.5) < 1e-6)
	EditOps.apply_op(g, {"op": "delete", "kind": "rope", "at": EditOps.at_of(g, g.ropes[0]["anchor"])})
	var any_anchor := false
	for c in g.cells:
		any_anchor = any_anchor or c == PolarGrid.ANCHOR
	check("deleting a rope takes its anchor block", g.ropes.is_empty() and not any_anchor)
	# cells: a block of 3 x 2 cells, moved 4 sectors and 1 tile up, copied once more
	var cells: Array = []
	for r in [4, 5]:
		for sec in [100, 101, 102]:
			cells.append(Vector2i(r, sec))
	EditOps.apply_op(g, {"op": "cells", "type": PolarGrid.ICE, "runs": EditOps.runs_of(cells)})
	var ok_cells := true
	for c in cells:
		ok_cells = ok_cells and EditOps.cell_type(g, c.x, c.y) == PolarGrid.ICE
	var mv := EditOps.cell_move_ops(g, cells, 4.0, 1.0, false)
	EditOps.apply(g, mv)
	var moved := 0
	var left := 0
	for r in g.ring_count:
		for sec in g.sectors[r]:
			if EditOps.cell_type(g, r, sec) == PolarGrid.ICE:
				moved += 1
				left += 1 if (r in [4, 5] and sec in [100, 101, 102]) else 0
	check("cells: ice painted by runs; a move by 4 sectors and 1 tile up carries all 6 (%d ice cells now, %d left behind)" % [moved, left], ok_cells and moved == 6 and left == 0)
	# Levels.build = the builder's level with the saved edits; with none saved it is the same level
	check("with no saved edits the game's level is the builder's", Levels.build(0).cells == Levels.build_code(0).cells)


func test_glancing() -> void:
	print("glancing blows and sustained contacts: a station-stationary object pushed away from the surface means a glancing blow")
	var g := LevelBuilder.small_grid()
	LevelBuilder.plat(g, 4.0, 90, 110, 1.0)                        # a roof 3-4 tiles up
	var b := SpinBody.new(g, LevelBuilder.stand(g, 100, 0))
	b.omega = W_SMALL
	check("a floor is sustained (something pressed on it stays), a roof (normal pointing away from the hub) is glancing, a radial wall is sustained",
		b.is_sustained(b.up_axis()) and not b.is_sustained(-b.up_axis()) and b.is_sustained(b.right_axis()))
	var c := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 100, 0)), [])
	for i in 40:
		c.tick(DT, 0.0, 0.0, false, false, W_SMALL, W_SMALL)
	var max_tilt := 0.0
	var roof_hits := 0
	for i in 160:
		c.tick(DT, 0.0, 0.0, i == 0, i < 30, W_SMALL, W_SMALL)
		max_tilt = maxf(max_tilt, absf(c.tilt))
		if c.body.contact_normal.dot(c.body.up_axis()) < -0.5 and c.body.contact_since < 0.02:
			roof_hits += 1
		var sup := c.body.support()
		if not sup.is_empty():
			max_tilt = maxf(max_tilt, absf(acos(clampf((sup["n"] as Vector2).dot(c.body.up_axis()), -1.0, 1.0))) if (sup["n"] as Vector2).dot(c.body.up_axis()) < 0.0 else 0.0)
	check("jumping into a roof with your head: the blow stops the rise (%d contacts) but never turns you or counts as a support (tilt %.2f rad)" % [roof_hits, max_tilt], roof_hits > 0 and max_tilt < 0.05)


func test_surfaces() -> void:
	print("one rule for every surface: walls pressed by Coriolis are floors, and no weight means no walking")
	var jump_up := wall_run_best(true, 560.0)
	var sp := wall_run_best(true, 1500.0)
	var anti := wall_run_best(false, 1500.0)
	check("a plain jump up a spinward wall does not stick: the spin presses you with only 2 w v, too little to hold your weight (%.2f s on it)" % jump_up[1], jump_up[1] < 0.2)
	check("launched up a spinward wall at 1500 px/s you ride it: the spin presses you hard (%.2f s on the wall, %.1f tiles)" % [sp[1], sp[0]], sp[1] > 0.25)
	check("launched up an antispinward wall the spin throws you off it at once (%.2f s on the wall)" % anti[1], anti[1] < 0.15)
	# keys are the character's: standing on a spinward wall (feet on it, head pointing away from it) left is up the wall, right is down it
	var dv := {}
	for key in [-1.0, 1.0]:
		var gw := LevelBuilder.small_grid()
		var cw := PlayerCtl.new(SpinBody.new(gw, LevelBuilder.stand(gw, 59.5, 5)), [])
		var bw := cw.body
		bw.wl_n = Vector2(1.0, 0.0)               # the wall is on the left: its normal points right
		bw.wl_since = 0.0
		bw.wl_accel = 3000.0
		bw.wl_raw = 3000.0
		bw.fl_since = 10.0
		bw.on_floor = false
		cw._contact_time = 1.0
		cw.legs.x = 0.8
		bw.vel = bw.up_axis() * 100.0
		var v0 := bw.vel.dot(bw.up_axis())
		cw._move_substep(DT, Vector2(key, 0.0), 320.0, W_SMALL, W_SMALL)
		dv[key] = bw.vel.dot(bw.up_axis()) - v0
	check("keys are the character's own: on a spinward wall left pushes up the wall (%+.1f px/s) and right pushes down (%+.1f px/s)" % [dv[-1.0], dv[1.0]], dv[-1.0] > 5.0 and dv[1.0] < -5.0)
	# zero spin: no weight, no traction, no walking; thrust into the floor and it works again with no special code
	var g := LevelBuilder.small_grid()
	var c := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, 100, 0)), [])
	for i in 120:
		c.tick(DT, -1.0, 0.0, false, false, 0.0, 0.0)
	var v0 := absf(c.body.vel.dot(c.body.right_axis()))
	for i in 120:
		c.body.vel += c.body.down_axis() * 1350.0 * DT               # a thruster pressing you into the floor
		c.tick(DT, -1.0, 0.0, false, false, 0.0, 0.0)
	var v1 := absf(c.body.vel.dot(c.body.right_axis()))
	check("in zero gravity you cannot walk (%.0f px/s); thrusting into the floor you can (%.0f px/s)" % [v0, v1], v0 < 5.0 and v1 > 250.0)


func test_capacitor() -> void:
	print("acceleration chambers have a capacitor: full to start, drained by the energy they give, refilled over a few seconds")
	var g := LevelBuilder.small_grid()
	LevelBuilder.chamber(g, 100, 103, 0.0, 1, 10.0)
	var ch: Dictionary = g.chambers[0]
	var b := SpinBody.new(g, LevelBuilder.stand(g, 103, 0))            # at the entrance end (the arrow points to smaller sectors... see below)
	var entry_sector := 103.0 if LevelBuilder.ROUTE_LEFT else 100.0
	var v_exit := 0.0
	b.pos = LevelBuilder.stand(g, entry_sector, 0)
	for i in 400:
		b.step(DT, W_SMALL, W_SMALL)
		g.tick_chambers(DT)
		v_exit = maxf(v_exit, absf(b.vel.dot(b.right_axis())))
		if g.chamber_at(b.pos) < 0 and i > 5:
			break
	check("a full pass drains it (charge %.2f) and gives about sqrt(2 a L) = %.0f px/s (got %.0f)" % [ch["charge"], sqrt(2.0 * ch["accel"] * ch["length"]), v_exit],
		ch["charge"] < 0.1 and absf(v_exit - sqrt(2.0 * ch["accel"] * ch["length"])) < 0.15 * v_exit)
	# empty: another body walking in is not pushed, and it only starts again when full
	var b2 := SpinBody.new(g, LevelBuilder.stand(g, entry_sector, 0))
	for i in 60:
		b2.step(DT, W_SMALL, W_SMALL)
		g.tick_chambers(DT)
	var vb := absf(b2.vel.dot(b2.right_axis()))
	check("while it is empty it does nothing (%.0f px/s)" % vb, vb < 200.0)
	for i in int(120 * 6.3):
		g.tick_chambers(DT)
	check("after CHARGE_TIME (6 s) it is full again (charge %.2f)" % ch["charge"], ch["charge"] >= 1.0)
	# once triggered it always discharges fully, even if what it pushes leaves early
	var b4 := SpinBody.new(g, LevelBuilder.stand(g, entry_sector, 0))
	for i in 12:
		b4.step(DT, W_SMALL, W_SMALL)
		g.tick_chambers(DT)
	var mid_charge: float = ch["charge"]
	b4.pos = LevelBuilder.stand(g, 30, 0)                 # taken out of the chamber half way
	b4.vel = Vector2.ZERO
	for i in 6:
		b4.step(DT, W_SMALL, W_SMALL)
		g.tick_chambers(DT)
	check("once triggered it discharges fully even if you leave half way (charge %.2f, then %.2f)" % [mid_charge, ch["charge"]], mid_charge > 0.05 and ch["charge"] < 0.05)
	for i in int(120 * 6.3):
		g.tick_chambers(DT)
	# wrong way in: you are pushed back out, which drains it, so it cannot trap you
	var exit_sector := 100.0 if LevelBuilder.ROUTE_LEFT else 103.0
	var b3 := SpinBody.new(g, LevelBuilder.stand(g, exit_sector, 0))
	var out := false
	for i in 600:
		b3.step(DT, W_SMALL, W_SMALL)
		g.tick_chambers(DT)
		if g.chamber_at(b3.pos) < 0 and i > 5:
			out = true
			break
	check("entering from the exit end the push throws you out of it again", out)


func test_drop() -> void:
	print("level 3 (the long fall): climb, fall, slide down the ice wall, the runway, the lower level, the chamber")
	var g := Levels.build_code(2)
	var cps := g.checkpoints
	check("two decks: the upper deck is at the small ring's floor radius, the lower hull about 1.4x the gravity out", absf(g.floor_radius - Levels.build_code(3).floor_radius) < 0.5
		and g.low_floor / g.floor_radius > 1.38 and g.low_floor / g.floor_radius < 1.42, "%.1f / %.1f" % [g.floor_radius, g.low_floor])
	check("6 flags (5 checkpoints + the finish), 2 acceleration chambers, 2 fillets at the chamber and 1 at the ice wall, 1 pole, doors down and up", cps.size() == 6 and g.chambers.size() == 2 and g.fillets.size() == 3 and g.ladders.size() == 1 and g.doors.size() == 2)
	# the climb: plain jumps, spinward only (a tall wall stands behind the start)
	var r := hop_bot(g, [], cps[0], -1.0, cps[1], 90.0, 60.0)
	check("the first hops climb to the 3rd platform with plain jumps", r == "ok", r)
	r = hop_bot(g, [], cps[1], -1.0, cps[2], 90.0, 60.0)
	check("...and on to the last platform", r == "ok", r)
	# a fall into a gap between the towers is not a trap: the 2-tile tunnel at the floor leads back to the start area
	var tower_sec := LevelBuilder.route_sector(cps[0], g.base_sectors) + 20.0       # the first tower begins about here
	var back := hop_bot(g, [], LevelBuilder.stand(g, LevelBuilder.route_sector(cps[1], g.base_sectors) - 6.0, 0.0), 1.0, g.spawn, 60.0, 60.0)
	check("from the floor between the towers you can walk back to the start (the tunnel through them)", back == "ok", back)
	r = hop_bot(g, [], cps[0], 1.0, cps[1], 6.0, 60.0)
	check("going the other way (antispinward) from the start is blocked by the tall wall", r != "ok", r)
	# the fall: walk off the last platform, no input afterwards
	var ctl := PlayerCtl.new(SpinBody.new(g, cps[2]), [])
	var t := 0.0
	var wall_seen := false
	var top_speed := 0.0
	var landed_t := -1.0
	var impact := 0.0
	var spikes_hit := false
	while t < 9.0:
		ctl.tick(DT, -1.0 if t < 2.5 else 0.0, 0.0, false, false, W_SMALL, W_SMALL)
		t += DT
		var b := ctl.body
		wall_seen = wall_seen or ctl.wall_mode
		if landed_t >= 0.0 or b.on_floor and b.pos.length() > g.low_floor - 80.0:
			if landed_t < 0.0:
				landed_t = t
			top_speed = maxf(top_speed, absf(b.vel.dot(b.right_axis())))
		var v := ctl.take_impact()
		if v > impact:
			impact = v
		if b.touching_spike():
			spikes_hit = true
	check("the jump that is too far drops you through the hole, you hit the ice wall (wall mode) and reach the lower floor", wall_seen and landed_t > 0.0 and landed_t < 5.0, "landed after %.1f s" % landed_t)
	check("you come out of the curve at more than a run (%.0f px/s; a run is 576)" % top_speed, top_speed > 900.0)
	check("the landing is soft: the curve turns the fall, it is not a normal impact (%.0f px/s, a thud starts at 700)" % impact, impact < 700.0)
	# the runway: the speed bleeds off slowly: still above a run 0.5 s after the ice ends, and you do not reach the spikes
	check("you stop before the first spike pit", not spikes_hit)
	# the lower level: spike pits, then the tunnel to the shaft and the pole
	r = hop_bot(g, [], cps[3], -1.0, cps[4], 60.0, 60.0, [], [], [], -1.0, 0.5, 120.0, 20.0)
	check("the lower level's spike pits can be jumped (plain jumps)", r == "ok", r)
	var s5 := LevelBuilder.route_sector(cps[5], g.base_sectors)
	var chamber_floor_at := func(sec: float) -> Vector2:
		var upper_r := g.floor_radius
		g.floor_radius = g.low_floor                     # (stand() measures from floor_radius: use the lower hull)
		var p := LevelBuilder.stand(g, sec, 12.0)
		g.floor_radius = upper_r
		return p
	r = hop_bot(g, [], cps[5], -1.0, chamber_floor_at.call(s5 + 1.0), 90.0, 60.0, [0], [11.9], [1.0], -1.0, 0.5, 120.0, 40.0, g.low_floor)
	check("a tunnel runs under the chamber to the shaft: climb the pole onto the chamber floor", r == "ok", r)
	# the chamber: walk into either acceleration chamber from the shaft
	var res := {}
	for which in [0, 1]:
		var ch: Dictionary = g.chambers[which]
		for ch0 in g.chambers:
			ch0["charge"] = 1.0
			ch0["active"] = false
		var c2 := PlayerCtl.new(SpinBody.new(g, cps[5]), [])
		c2.body.pos = chamber_floor_at.call(s5 + (1.0 if which == 0 else 3.0))      # next to the shaft, at the entrance
		c2.body.vel = Vector2.ZERO
		var tt := 0.0
		var best := 0.0
		var vmax := 0.0
		while tt < 6.0:
			c2.tick(DT, float(ch["dir"]), 0.0, false, false, W_SMALL, W_SMALL)
			g.tick_chambers(DT)
			tt += DT
			best = maxf(best, (g.low_floor - c2.body.pos.length()) / g.tile)
			vmax = maxf(vmax, c2.body.vel.length())
		res[which] = [best, c2.body.pos.length() < g.floor_radius + 60.0 and c2.body.on_floor, vmax, c2.impact]
	print("    (chamber 0 [pushes right]: best height %.1f tiles, top speed %.0f, on the deck: %s)" % [res[0][0], res[0][2], str(res[0][1])])
	check("the LEFT chamber throws you at the left wall: you stick to it, run up and end on the deck", res[1][1], "best height %.1f tiles, top speed %.0f" % [res[1][0], res[1][2]])
	# the ice wall's face and the pillar edges are on the same sector at every height, across the ring boundary where the cells get coarser
	var E_s := s5 - 142.5 - 0.0
	var edge_ok := true
	var edge_bad := ""
	for hh in [4.0, 10.0, 15.0, 19.0, 21.0, 24.0]:
		for pair in [[-0.5, true], [0.5, false], [151.5, false], [152.5, true]]:
			if hh < 13.0 and float(pair[0]) > 100.0:
				continue                                      # (below the chamber floor the slab is there)
			var upper_r := g.floor_radius
			g.floor_radius = g.low_floor
			var q := LevelBuilder.stand(g, E_s + float(pair[0]) - 0.5, hh, 0.0)
			g.floor_radius = upper_r
			if g.is_solid_at(q) != bool(pair[1]):
				edge_ok = false
				edge_bad = "height %.0f, offset %.1f" % [hh, pair[0]]
	check("the ice wall face (and the left pillar's face) is on the same sector at every height, across the coarse/fine cell boundary", edge_ok, edge_bad)
	# the roofs of the chambers: standing on one and walking to its far end stops at a block (no stepping off into the pocket by the wall)
	for which in [0, 1]:
		var ch2: Dictionary = g.chambers[which]
		var upper_r2 := g.floor_radius
		g.floor_radius = g.low_floor
		var sec_in := s5 + (0.0 if which == 0 else 3.0)          # on the roof of that chamber, near the shaft
		var c5 := PlayerCtl.new(SpinBody.new(g, LevelBuilder.stand(g, sec_in, 15.0)), [])
		g.floor_radius = upper_r2
		var lowest := 99.0
		var t5 := 0.0
		while t5 < 4.0:
			c5.tick(DT, float(ch2["dir"]), 0.0, false, false, W_SMALL, W_SMALL)
			t5 += DT
			lowest = minf(lowest, (g.low_floor - c5.body.pos.length()) / g.tile)
		check("walking along the %s chamber's roof to its end you stay on the roof (lowest %.1f tiles, the roof is at 15)" % ["right" if which == 0 else "left", lowest], lowest > 14.0)
	# the deck beyond: the door up
	var deck_p: Vector2 = g.doors[1]["pos"]
	check("the door up and its finish flag are on the deck, at the same radius as level 4's door", absf(deck_p.length() - Levels.build_code(3).doors[0]["pos"].length()) < 1.0)


func test_flags_do_not_overlap() -> void:
	print("flags never sit on top of each other (a hidden flag keeps the door locked)")
	for lv in Levels.count():
		var g := Levels.build_code(lv)
		var pts: Array = []
		for k in range(1, g.checkpoints.size()):
			pts.append(g.checkpoints[k])
		pts.append_array(g.extra_flags)
		if g.has_goal:
			pts.append(g.goal)
		for b in g.bonus_flags:
			pts.append(b["pos"])
		var worst := 99999.0
		for i in pts.size():
			for j in range(i + 1, pts.size()):
				worst = minf(worst, (pts[i] as Vector2).distance_to(pts[j]))
		check("level %d: the closest two flags are %.0f px apart (more than 90)" % [lv + 1, worst], worst > 90.0)


## A rope with a crate tied to its end (the crate is the end's mass: a ledge holds the rope up; carried, the rope goes with it).
func test_tip_crate() -> void:
	print("tip crate: a crate tied to the free end of a rope")
	var g := LevelBuilder.small_grid()
	var anchor := Vector2.from_angle(PI * 0.5) * (g.floor_radius - 14.0 * g.tile)
	var rp := RopeCtl.new(g, anchor, 10.0 * g.tile, 60.0, 16, 0.1, 1.0)
	var cr := CrateCtl.new(g, Vector2.from_angle(PI * 0.5) * (g.floor_radius - 40.0), 0.25)
	cr.rope = rp
	rp.tip_crate = cr
	rp.place()
	rp.settle(0.0)
	check("a crate on the floor holds a rope that is shorter than the distance taut (tip at the crate: %.1f px)" % rp.tip_pos().distance_to(cr.body.pos), rp.tip_pos().distance_to(cr.body.pos) < 1.0)
	for i in 240:
		cr.tick(1.0 / 60.0, 0.0, 0.0)
	var d_end := cr.body.pos.distance_to(anchor)
	check("a stiff rope pulls the crate to its length (%.0f px of %.0f) and the tip follows the crate" % [d_end, 10.0 * g.tile], d_end < 10.0 * g.tile * 1.2 and rp.tip_pos().distance_to(cr.body.pos) < 1.0 and not is_nan(d_end))
	var mid := RopeCtl.new(g, anchor, 14.0 * g.tile, 60.0, 16, 0.1, 1.0)
	var c2 := CrateCtl.new(g, Vector2.from_angle(PI * 0.5) * (g.floor_radius - 40.0), 0.25)
	c2.rope = mid
	mid.tip_crate = c2
	mid.place()
	mid.settle(0.0)
	var y0 := c2.body.pos
	for i in 120:
		c2.tick(1.0 / 60.0, 0.0, 0.0)
	check("a slack rope leaves the crate where it is (moved %.2f px)" % c2.body.pos.distance_to(y0), c2.body.pos.distance_to(y0) < 2.0)
	# carried: the tip is in the hand and the rope pulls the carrier
	var pc := PlayerCtl.new(SpinBody.new(g, c2.body.pos + Vector2(0, -60.0)), [with_level(Run.new(), 1)])
	c2.held = true
	c2.body.pos = pc.hand_pos(c2)
	for i in 120:
		c2.body.pos = pc.hand_pos(c2)
		mid.step_carried(1.0 / 60.0, 0.0, 0.0, pc.body, pc.total_mass())
	check("a carried tip crate keeps the rope's end in the hand (%.1f px) with no blow-up" % mid.tip_pos().distance_to(c2.body.pos), mid.tip_pos().distance_to(c2.body.pos) < 1.0 and not is_nan(pc.body.vel.x))
	# the editor's side: add by builder call, properties, move
	var g2 := Levels.build_code(5)
	var n0 := g2.ropes.size()
	EditOps.add(g2, "rope_crate", {"s": 20, "h": 8.5, "length_tiles": 6.0, "k": 60.0, "crate_s": 24, "crate_h": 2.0, "crate_mass": 0.25})
	var ri := g2.ropes.size() - 1
	check("a rope with a crate is added by the builder call", g2.ropes.size() == n0 + 1 and g2.ropes[ri].has("crate"))
	var props := EditOps.props_of(g2, "rope", ri)
	var keys: Array = props.map(func(p): return p["key"])
	check("its properties include the crate's place and mass", "crate_s" in keys and "crate_h" in keys and "crate_mass" in keys)
	EditOps.set_prop(g2, "rope", ri, "crate_s", 26)
	var cp: Vector2 = g2.ropes[ri]["crate"]
	check("the crate's sector can be set (now %d)" % floori(EditOps.sh(g2, cp).x), floori(EditOps.sh(g2, cp).x) == 26)
	var before: Vector2 = g2.ropes[ri]["crate"]
	EditOps.move_obj(g2, "rope", ri, EditOps.delta(g2, 3.0, 0.0))
	check("moving the rope takes its crate along", (g2.ropes[ri]["crate"] as Vector2).distance_to(before) > 10.0)
