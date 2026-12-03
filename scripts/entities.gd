extends Node2D
## Everything that lives in the level besides the terrain and the player: walkers, checkpoints, the
## goal. Added to the rotor AFTER the player so it ticks after it. Also owns death/respawn and the
## run statistics shown in the HUD.

const PolarGrid = preload("res://scripts/polar_grid.gd")
const EnemyCtl = preload("res://scripts/enemy_ctl.gd")
const EnemyView = preload("res://scripts/enemy_view.gd")
const CrateCtl = preload("res://scripts/crate_ctl.gd")
const Plates = preload("res://scripts/plates.gd")
const RopeCtl = preload("res://scripts/rope_ctl.gd")
const ROPE_WAKE := 1400.0       # px: ropes farther than this from the player are not simulated
const CrateView = preload("res://scripts/crate_view.gd")
const BulletCtl = preload("res://scripts/bullet_ctl.gd")
const DrifterCtl = preload("res://scripts/drifter_ctl.gd")
const Flags = preload("res://scripts/flags.gd")
const Levels = preload("res://scripts/levels.gd")

const CHECKPOINT_RADIUS := 45.0
const GOAL_RADIUS := 45.0          # (the same as a checkpoint: two flags close together are touched together)
const DOOR_RADIUS := 36.0
const PICKUP_RADIUS := 34.0
## Landing speeds (px/s): a thud is shown above IMPACT_THUD, an injury above IMPACT_HURT. There is no health yet, so the
## injury has no effect unless Game.fall_damage is switched on (then it costs a respawn).
const IMPACT_THUD := 700.0
const IMPACT_HURT := 1000.0
const INVULN_TIME := 1.5
const STOMP_BOUNCE := 420.0

var grid: PolarGrid
var player: Node2D
var enemies: Array = []              # EnemyCtl
var crates: Array = []               # CrateCtl
var ropes: Array = []                # RopeCtl
var bullets: Array = []              # BulletCtl
var drifters: Array = []             # DrifterCtl: the flying targets
var targets_hit := 0
var panel_open := -1                 # index of the spin control panel being used (F), or -1
var panel_sel := 0                   # the highlighted setting
var launcher_ctl := -1               # index of the launcher (a chamber) the player is working with F, or -1
var enemy_views: Array = []          # EnemyView per enemy (may have been freed after a kill)
var _next_bullet_uid := 1
const CRATE_KILL_SPEED := 140.0
var checkpoint_index := 0            # 0 = the spawn point
var elapsed := 0.0
var deaths := 0
var kills := 0
var finished := false
var message := ""
var message_time := 0.0
var invuln := 0.0
var door_lock := 0.6                 # no door use right after arriving (a held key must not bounce you back)
var pickups: Array = []              # {pos, power} still lying around
var flags: Array = []                # every flag in the level: {id, pos, kind: "checkpoint"|"extra"|"finish"|"bonus", power, k}
var impacts: Array = []              # {pos, born, speed}: the landing effects
var bursts: Array = []               # {pos, born (ms)}: the bonus collection effect


func setup(g: PolarGrid, p: Node2D) -> void:
	grid = g
	player = p
	_build_flags()
	# Minimap-only markers (visibility layer 2): one per flag, in the flag's colour.
	for f in flags:
		_marker(f["pos"], 200.0 if f["kind"] == "finish" else 140.0, Flags.color_of(f["kind"], f["power"]))
	for d in g.doors:
		_marker(d["pos"], 150.0, Color(0.35, 0.65, 1.0))
	restart()


func _build_flags() -> void:
	flags.clear()
	for k in range(1, grid.checkpoints.size()):
		flags.append({"id": "cp%d" % k, "pos": grid.checkpoints[k], "kind": "checkpoint", "power": "", "k": k})
	for i in grid.extra_flags.size():
		flags.append({"id": "x%d" % i, "pos": grid.extra_flags[i], "kind": "extra", "power": "", "k": -1})
	if grid.has_goal:
		flags.append({"id": "fin", "pos": grid.goal, "kind": "finish", "power": "", "k": -1})
	for i in grid.bonus_flags.size():
		flags.append({"id": "b%d" % i, "pos": grid.bonus_flags[i]["pos"], "kind": "bonus", "power": grid.bonus_flags[i].get("power", ""), "k": -1})


func flags_got_count() -> int:
	var n := 0
	for id in Levels.flag_layout(Game.level)["normal"]:
		if Game.flag_got(Game.level, id):
			n += 1
	return n


func flags_total() -> int:
	return Levels.flag_layout(Game.level)["normal"].size()


func bonus_counts() -> Vector2i:
	var lay: Dictionary = Levels.flag_layout(Game.level)
	var got := 0
	for b in lay["bonus"]:
		if Game.flag_got(Game.level, b["id"]):
			got += 1
	return Vector2i(got, lay["bonus"].size())


func _marker(pos: Vector2, radius: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for k in 12:
		pts.append(pos + Vector2.from_angle(TAU * k / 12.0) * radius)
	var m := Polygon2D.new()
	m.polygon = pts
	m.color = col
	m.visibility_layer = 2
	add_child(m)


func restart(settle := true) -> void:
	grid.forget_gate_cache()
	for c in get_children():
		if c is EnemyView or c is CrateView:
			c.queue_free()
	enemies.clear()
	crates.clear()
	bullets.clear()
	drifters.clear()
	targets_hit = 0
	var tn := 0
	for t in grid.targets:
		drifters.append(DrifterCtl.new(grid, t["pos"], t["vel"], float(t.get("r", 16.0)), 1.0 if tn % 2 == 0 else -1.0))
		tn += 1
	enemy_views.clear()
	player.ctl.carried = null
	player.ctl.rope = null
	ropes.clear()
	for rp in grid.ropes:
		var r := RopeCtl.new(grid, rp["anchor"], rp["length"], rp["k"], rp.get("segments", 16), rp.get("mass", RopeCtl.DEFAULT_MASS), rp.get("decay", 1.5), rp.get("anchor2", Vector2.INF), rp.get("folded", false))
		r.walkable = bool(rp.get("walkable", false))
		r.track_time = float(rp.get("track_time", 0.0))
		r.track_speed = float(rp.get("track_speed", 0.0)) * grid.tile
		r.retract_speed = float(rp.get("retract_speed", 0.0)) * grid.tile
		r.retract_min = float(rp.get("retract_min", 0.0)) * grid.tile
		if settle:
			r.settle(Spin.omega, 3.0 if r.folded else 1.2)
		ropes.append(r)
	player.ctl.body.bridges = ropes.filter(func(r): return r.walkable)
	for i in grid.crate_spawns.size():
		var cr := CrateCtl.new(grid, grid.crate_spawns[i], grid.crate_masses[i] if i < grid.crate_masses.size() else CrateCtl.MASS)
		crates.append(cr)
		var cv := CrateView.new()
		cv.setup(cr)
		add_child(cv)
	for i in ropes.size():                                   # ropes with a crate on the end: the crate is made here (after the level's own crates, so their numbers hold)
		var rd: Dictionary = grid.ropes[i]
		if rd.has("crate"):
			var tc := CrateCtl.new(grid, rd["crate"], float(rd.get("crate_mass", CrateCtl.MASS)))
			tc.rope = ropes[i]
			ropes[i].tip_crate = tc
			crates.append(tc)
			var tv := CrateView.new()
			tv.setup(tc)
			add_child(tv)
			ropes[i].place()
			if settle:
				ropes[i].settle(Spin.omega)
	for p in grid.enemy_spawns:
		_spawn_enemy(p, false)
	for p in grid.sentry_spawns:
		_spawn_enemy(p, true)
	pickups = grid.pickups.filter(func(pk): return Powers.level(pk["power"]) < Powers.get_ability(pk["power"]).max_level())
	checkpoint_index = 0
	elapsed = 0.0
	deaths = 0
	kills = 0
	finished = false
	invuln = 0.0
	message = ""
	player.reset()


func _spawn_enemy(p: Vector2, stationary: bool) -> void:
	var e := EnemyCtl.new(grid, p, -1.0)
	e.stationary = stationary
	enemies.append(e)
	var v := EnemyView.new()
	v.setup(e)
	add_child(v)
	enemy_views.append(v)


## After the time-scrub brings a dead walker back to life, give it a view again if the old one was freed.
func revive_enemy_view(i: int) -> void:
	if i < enemy_views.size() and not is_instance_valid(enemy_views[i]):
		var v := EnemyView.new()
		v.setup(enemies[i])
		add_child(v)
		enemy_views[i] = v


func _physics_process(dt: float) -> void:
	if not finished:
		elapsed += dt
	invuln = maxf(invuln - dt, 0.0)
	message_time = maxf(message_time - dt, 0.0)
	player.modulate.a = 0.45 if (invuln > 0.0 and int(invuln * 10.0) % 2 == 0) else 1.0
	var pb = player.ctl.body
	if grid.spin_fine > 0.0 and not Game.input_locked:
		_fine_spin(dt)
	_work_launcher(dt)
	for rp in ropes:
		rp.track_update(dt, pb)
		rp.retract_update(dt)
	_handle_carry_input()
	for sp in player.ctl.spawns:                        # things abilities asked for during the player's tick
		if sp["kind"] == "bullet":
			var bl := BulletCtl.new(grid, sp["pos"], sp["vel"])
			bl.uid = _next_bullet_uid
			_next_bullet_uid += 1
			bullets.append(bl)
	player.ctl.spawns.clear()
	for dr in drifters:
		dr.tick(dt)
	_tick_bullets(dt)
	for rp in ropes:
		rp.awake = rp.held or rp.near(pb.pos, ROPE_WAKE)           # (a rope far from the player sleeps, and so does its crate)
	for cr in crates:
		if cr.held:
			cr.body.pos = player.ctl.hand_pos(cr)
			cr.body.vel = pb.vel
		else:
			cr.tick(dt, Spin.omega_prev, Spin.omega)
	CrateCtl.collide(crates)
	var free_ropes: Array = []
	for rp in ropes:
		if rp.held or not rp.awake:
			continue
		if rp.tip_crate == null or rp.tip_crate.dead:
			if not rp.resting or Spin.omega_prev != Spin.omega:
				free_ropes.append(rp)
		elif rp.tip_crate.held:
			rp.step_carried(dt, Spin.omega_prev, Spin.omega, pb, player.ctl.total_mass())
		# (a loose tip crate advances its rope in its own tick)
	_step_free_ropes(free_ropes, dt)
	for e in enemies:
		e.tick(dt, Spin.omega_prev, Spin.omega)
		if not e.alive or invuln > 0.0 or finished:
			continue
		var hit := EnemyCtl.classify(pb, e.body, not e.stationary)
		if hit == EnemyCtl.STOMP:
			e.alive = false
			kills += 1
			var up: Vector2 = pb.up_axis()
			pb.vel += up * (STOMP_BOUNCE - pb.vel.dot(up))
			player.ctl.jumping = Input.is_action_pressed("jump")
			pb.on_floor = false
		elif hit == EnemyCtl.HURT:
			_hurt()
	_crate_hits()
	_plates(dt)
	_crate_pads(dt)
	_spikes_and_buttons(pb)
	_doors_and_pickups(dt, pb)
	_touch_flags(pb)
	_impacts(pb)
	grid.tick_chambers(dt)
	queue_redraw()


## Pressure plates and gates: see plates.gd.
func _plates(dt: float) -> void:
	Plates.update(grid, player.ctl, crates, dt)


## Crate pads: standing on one brings its crate back home (unless you are carrying it): see plates.gd.
func _crate_pads(dt: float) -> void:
	Plates.update_pads(grid, player.ctl.body, crates, dt)


## A landing hard enough to notice: a dust puff, and above IMPACT_HURT a red flash and "OUCH -N" (no health, so no effect).
func _impacts(pb: Object) -> void:
	var v: float = player.ctl.take_impact()
	if v >= IMPACT_THUD:
		impacts.append({"pos": pb.pos + pb.down_axis() * pb.half.y, "born": Time.get_ticks_msec(), "speed": v})
		if v >= IMPACT_HURT:
			player.hurt_flash = 0.5
			if Game.fall_damage and invuln <= 0.0:
				_hurt()


## Touch a flag to collect it (any order). A checkpoint flag also becomes the respawn point if it is further along. When the last
## required (normal) flag is touched the level is complete and the door up opens.
func _touch_flags(pb: Object) -> void:
	for f in flags:
		var r: float = GOAL_RADIUS if f["kind"] != "checkpoint" else CHECKPOINT_RADIUS
		if pb.pos.distance_to(f["pos"]) >= r:
			continue
		if f["kind"] == "checkpoint" and f["k"] > checkpoint_index:
			checkpoint_index = f["k"]
		if Game.flag_got(Game.level, f["id"]):
			continue
		Game.collect_flag(Game.level, f["id"])
		if f["kind"] == "bonus":
			bursts.append({"pos": f["pos"], "born": Time.get_ticks_msec()})
			_say("BONUS FLAG!", 6.0)
		else:
			bursts.append({"pos": f["pos"], "born": Time.get_ticks_msec() + 900})     # a small burst, already half faded
			_say("Flag %d/%d" % [flags_got_count(), flags_total()])
		if not finished and flags_got_count() == flags_total():
			finished = true
			_say("ALL FLAGS: LEVEL COMPLETE  %.1f s,  %d deaths,  %d stomped%s   The door up is open." % [elapsed, deaths, kills,
				(",  bonus %d/%d" % [bonus_counts().x, bonus_counts().y]) if bonus_counts().y > 0 else ""], 8.0)


## Is this door locked? Only doors up are, until every normal flag of the level has been touched.
func door_locked(d: Dictionary) -> bool:
	return d["dir"] > 0 and Game.normal_missing(Game.level) > 0


## Touching a spike hurts (respawn at the last checkpoint). Stepping on a spin button asks the station for
## that gravity preset (once per visit to the plate).
func _spikes_and_buttons(pb: Object) -> void:
	if invuln <= 0.0 and not finished:
		if pb.touching_spike():
			_hurt()
			return
	for b in grid.spin_buttons:
		var on: bool = pb.on_floor and pb.pos.distance_to(b["pos"]) < 30.0
		if on and not b.get("down", false):
			if b.has("omega"):
				Spin.request(b["omega"])
				_say("%s: the spin is changing" % b["label"])
			else:
				Spin.set_gravity_preset(b["preset"])
				_say("%s gravity (%d/5): the spin is changing" % [("LOW" if b["preset"] < 5 else ("HIGH" if b["preset"] > 5 else "NORMAL")), b["preset"]])
		b["down"] = on


func _doors_and_pickups(dt: float, pb: Object) -> void:
	door_lock = maxf(door_lock - dt, 0.0)
	for pk in pickups.duplicate():
		if pb.pos.distance_to(pk["pos"]) < PICKUP_RADIUS:
			pickups.erase(pk)
			Powers.grant(pk["power"])
			_say("New power: %s" % Powers.display_name(pk["power"]), 4.0)
	if door_lock > 0.0 or not pb.on_floor:
		return
	for d in grid.doors:
		var key := "climb_up" if d["dir"] > 0 else "climb_down"
		if pb.pos.distance_to(d["pos"]) < DOOR_RADIUS and Input.is_action_just_pressed(key):
			if door_locked(d):
				_say("The door is locked: %d flag%s still to touch." % [Game.normal_missing(Game.level), "" if Game.normal_missing(Game.level) == 1 else "s"], 3.5)
			else:
				Game.use_door(d)
			return


## Direction held right now: x = right(+)/left(-), y = up(+)/down(-), digital.
func dir_input() -> Vector2:
	var mx := Input.get_axis("move_left", "move_right")
	var my := Input.get_axis("climb_down", "climb_up")
	return Vector2(signf(mx) if absf(mx) > 0.5 else 0.0, signf(my) if absf(my) > 0.5 else 0.0)


func _handle_carry_input() -> void:
	if Game.input_locked:
		return
	var ctl = player.ctl
	if panel_open >= 0:
		_panel_input()
		return
	if launcher_ctl >= 0:
		if Input.is_action_just_pressed("grab"):
			launcher_ctl = -1                                       # F again: let go of the launcher
		return
	if Input.is_action_just_pressed("put_down"):
		ctl.put_down()
	elif Input.is_action_just_pressed("grab"):
		var li := _launcher_near(ctl.body.pos)
		var pi := _panel_near(ctl.body.pos)
		if pi >= 0 and ctl.carried == null and ctl.rope == null and ctl.body.on_floor:
			panel_open = pi                                         # F at a control panel: up/down (or 1-3) pick a setting, F sets it
			panel_sel = _panel_current(pi)
		elif li >= 0 and ctl.carried == null and ctl.rope == null:
			launcher_ctl = li                                       # F at a launcher: left/right turn it, up/down set its power, F lets go
		elif ctl.rope != null and ctl.carried == null:
			ctl.rope.release()                                     # let go of the rope (carrying a crate, F throws it as usual)
			ctl.rope = null
		elif ctl.carried != null:
			var d := dir_input()
			if ctl.body.on_floor and d.y < 0.0:
				ctl.put_down()                                   # Down + grab on the ground: set it down
			else:
				ctl.throw_crate(d)
		else:
			var best = null
			var best_d := 1e9
			for cr in crates:
				if ctl.can_reach(cr):
					var dd: float = cr.body.pos.distance_to(ctl.body.pos)
					if dd < best_d:
						best_d = dd
						best = cr
			if best != null:
				ctl.pickup(best)
			else:
				for rp in ropes:                                       # the free end of a rope within reach first
					if rp.end_in_reach(ctl.body) and rp.try_grab(ctl.body):
						ctl.rope = rp
						break
				if ctl.rope == null:
					for rp in ropes:
						if rp.try_grab(ctl.body):
							ctl.rope = rp
							break


const PANEL_REACH := 70.0                    # px from the panel within which F works it


func _panel_near(q: Vector2) -> int:
	for i in grid.spin_panels.size():
		if q.distance_to(grid.spin_panels[i]["pos"]) < PANEL_REACH:
			return i
	return -1


## The option of the panel closest to the spin the station is heading for.
func _panel_current(i: int) -> int:
	var best := 0
	var opts: Array = grid.spin_panels[i]["options"]
	for k in opts.size():
		if absf(float(opts[k]["omega"]) - Spin.target_omega) < absf(float(opts[best]["omega"]) - Spin.target_omega):
			best = k
	return best


func _panel_choose(k: int) -> void:
	var opt: Dictionary = grid.spin_panels[panel_open]["options"][k]
	Spin.request(opt["omega"])
	_say("%s: the spin is changing" % opt["label"])
	panel_open = -1


## Using a panel: up/down move the highlight, F (or 1-3) sets that spin, G or walking away leaves it.
func _panel_input() -> void:
	var n: int = grid.spin_panels[panel_open]["options"].size()
	if finished or _panel_near(player.ctl.body.pos) != panel_open or Input.is_action_just_pressed("put_down"):
		panel_open = -1
	elif Input.is_action_just_pressed("climb_up"):
		panel_sel = posmod(panel_sel - 1, n)
	elif Input.is_action_just_pressed("climb_down"):
		panel_sel = posmod(panel_sel + 1, n)
	elif Input.is_action_just_pressed("grab"):
		_panel_choose(panel_sel)


func _unhandled_input(event: InputEvent) -> void:
	if panel_open >= 0 and event is InputEventKey and event.pressed and not event.echo:
		var k: int = event.physical_keycode - KEY_1
		if k >= 0 and k < grid.spin_panels[panel_open]["options"].size():
			_panel_choose(k)
			get_viewport().set_input_as_handled()


## The launcher (a chamber with an angle) the point is in or within 1.5 tiles of, or -1.
func _launcher_near(q: Vector2) -> int:
	var r := q.length()
	for i in grid.chambers.size():
		var c: Dictionary = grid.chambers[i]
		if not c.has("angle"):
			continue
		var y: float = float(c["floor_r"]) - r
		var x: float = wrapf(atan2(q.y, q.x) - float(c["ang"]), -PI, PI) * float(c["floor_r"])
		var m := 1.5 * grid.tile
		if y >= -m and y <= float(c["height"]) + m and absf(x) <= 0.5 * float(c["length"]) + m:
			return i
	return -1


const LAUNCHER_TURN := deg_to_rad(40.0)     # per second, left/right
const LAUNCHER_POWER := 3.0                  # g per second, up/down


## Working a launcher: the body's keys are the launcher's. Left/right turn the arrow, up/down set the power.
func _work_launcher(dt: float) -> void:
	if launcher_ctl >= 0 and (_launcher_near(player.ctl.body.pos) != launcher_ctl or finished):
		launcher_ctl = -1
	player.controls_locked = launcher_ctl >= 0 or panel_open >= 0
	if launcher_ctl < 0 or Game.input_locked:
		return
	var c: Dictionary = grid.chambers[launcher_ctl]
	var turn := Input.get_axis("move_left", "move_right") * float(c["xdir"]) * -1.0           # (the arrow turns toward the key: clockwise for right when it points left)
	c["angle"] = clampf(float(c["angle"]) + turn * LAUNCHER_TURN * dt, deg_to_rad(5.0), deg_to_rad(175.0))
	c["g"] = clampf(float(c["g"]) + Input.get_axis("climb_down", "climb_up") * LAUNCHER_POWER * dt, 1.0, 30.0)
	c["accel"] = float(c["g"]) * PolarGrid.NOMINAL_G
	c["capacity"] = float(c["accel"]) * float(c["length"])


func _tick_bullets(dt: float) -> void:
	for bl in bullets:
		bl.tick(dt, Spin.omega_prev, Spin.omega)
		if not bl.alive:
			continue
		var up: Vector2 = bl.body.up_axis()
		var right: Vector2 = bl.body.right_axis()
		for e in enemies:
			if e.alive:
				var d: Vector2 = e.body.pos - bl.body.pos
				if absf(d.dot(right)) < 2.0 + e.body.half.x and absf(d.dot(up)) < 2.0 + e.body.half.y:
					e.alive = false
					bl.alive = false
					kills += 1
					break
		for dr in drifters:
			if dr.alive and bl.body.pos.distance_to(dr.pos) < dr.r + 3.0:
				dr.alive = false
				bl.alive = false
				targets_hit += 1
				_say("Bullseye!  targets %d/%d" % [targets_hit, drifters.size()] + ("   ALL HIT" if targets_hit == drifters.size() else ""))
				break
	bullets = bullets.filter(func(b): return b.alive)


## A thrown crate kills any walker it hits (and loses some speed doing it).
func _crate_hits() -> void:
	for cr in crates:
		if cr.held or cr.dead or cr.body.vel.length() < CRATE_KILL_SPEED:
			continue
		var up: Vector2 = cr.body.up_axis()
		var right: Vector2 = cr.body.right_axis()
		for e in enemies:
			if not e.alive:
				continue
			var d: Vector2 = e.body.pos - cr.body.pos
			if absf(d.dot(right)) < cr.body.half.x + e.body.half.x and absf(d.dot(up)) < cr.body.half.y + e.body.half.y:
				e.alive = false
				kills += 1
				cr.body.vel *= 0.6
				_say("Smashed!")


func return_to_checkpoint() -> void:
	player.respawn(grid.checkpoints[checkpoint_index])


func _hurt() -> void:
	deaths += 1
	invuln = INVULN_TIME
	player.respawn(grid.checkpoints[checkpoint_index])
	_say("Ouch!")


## The drift room's spin control: = and - move the target spin slowly (FINE_RATE rad/s per second), 0 stops it; it stays within +-grid.spin_fine.
const FINE_RATE := 0.008


func _fine_spin(dt: float) -> void:
	var d := Input.get_axis("spin_down", "spin_up")
	var t := Spin.target_omega + d * FINE_RATE * dt
	if Input.is_key_pressed(KEY_0):
		t = 0.0
	Spin.direct(clampf(t, -grid.spin_fine, grid.spin_fine))


func _say(text: String, seconds := 2.5) -> void:
	message = text
	message_time = seconds


func _draw() -> void:
	var now := Time.get_ticks_msec()
	for f in flags:
		var got: bool = Game.flag_got(Game.level, f["id"])
		var col: Color = Flags.color_of(f["kind"], f["power"])
		if f["kind"] == "bonus" and not got:
			_bonus_beacon(f["pos"], now, col)
		else:
			_flag(f["pos"], col, 26.0 if f["kind"] == "finish" else (20.0 if f["kind"] == "bonus" else 16.0), got)
	for lb in grid.labels:
		_label(lb)
	for dr in drifters:
		_drifter(dr)
	for d in grid.doors:
		_door(d)
	for c in grid.chambers:
		_chamber(c, now)
	for pk in pickups:
		_pickup(pk["pos"])
	for b in grid.spin_buttons:
		_button(b["pos"], b.get("down", false), b.get("preset", 2 if b.get("omega", 1.0) < 0.3 else 8))
	for i in grid.spin_panels.size():
		_spin_panel(i)
	for rp in ropes:
		if rp.track_time > 0.0:
			draw_arc(Vector2.ZERO, rp.anchor.length(), 0.0, TAU, 360, Color(0.55, 0.6, 0.7, 0.55), 3.0)       # the track (nothing collides with it)
			draw_circle(rp.anchor, 7.0, Color(0.75, 0.8, 0.9))
		_rope(rp)
	for gt in grid.gates:
		_gate(gt)
	for pl in grid.plates:
		_plate(pl)
	for pd in grid.crate_pads:
		_crate_pad(pd)
	impacts = impacts.filter(func(b): return now - b["born"] < 1400)
	for im in impacts:
		_impact_fx(im, (now - im["born"]) / 1400.0)
	bursts = bursts.filter(func(b): return now - b["born"] < 1800)
	for b in bursts:
		_burst(b["pos"], maxf(now - b["born"], 0.0) / 1800.0)
	for bl in bullets:
		var dir: Vector2 = bl.body.vel.normalized()
		draw_line(bl.body.pos - dir * 9.0, bl.body.pos, Color(1.0, 0.75, 0.2), 3.0)
		draw_line(bl.body.pos - dir * 3.0, bl.body.pos + dir * 2.0, Color(1.0, 1.0, 0.8), 3.0)


## Ropes with nobody holding them don't touch anything else, so they are stepped side by side on the worker threads (each only changes itself and reads the grid).
func _step_free_ropes(list: Array, dt: float) -> void:
	if list.size() < 3:
		for rp in list:
			rp.step_free(dt, Spin.omega_prev, Spin.omega)
		return
	var w0 := Spin.omega_prev
	var w1 := Spin.omega
	var task := func(i: int) -> void: (list[i] as RopeCtl).step_free(dt, w0, w1)
	var id := WorkerThreadPool.add_group_task(task, list.size(), -1, true, "ropes")
	WorkerThreadPool.wait_for_group_task_completion(id)


## An acceleration chamber: a tinted tunnel that follows the curve of the station, with chevrons running along its arrow (faster for a bigger number)
## and the number in nominal gravities.
func _chamber(c: Dictionary, now: int) -> void:
	var fr: float = c["floor_r"]
	var ang: float = c["ang"]
	var d: float = float(c["dir"])
	var len: float = c["length"]
	var h: float = c["height"]
	# (x, y): x along the arrow's right (arc length at the floor), y up from the floor (negative = toward the centre in the old frame): a point on the curve
	var P := func(x: float, y: float) -> Vector2: return Vector2.from_angle(ang - x / fr) * (fr - y)
	var band := func(x0: float, x1: float, y0: float, y1: float, col: Color) -> void:
		var n := maxi(int(ceil((x1 - x0) / 40.0)), 1)
		var pts := PackedVector2Array()
		for k in n + 1:
			pts.append(P.call(lerpf(x0, x1, float(k) / n), y1))
		for k in range(n, -1, -1):
			pts.append(P.call(lerpf(x0, x1, float(k) / n), y0))
		draw_colored_polygon(pts, col)
	band.call(-len / 2.0, len / 2.0, 0.0, h, Color(0.10, 0.22, 0.30, 0.85))
	band.call(-len / 2.0, len / 2.0, h - 3.0, h, Color(0.3, 0.85, 1.0, 0.8))
	band.call(-len / 2.0, len / 2.0, 0.0, 3.0, Color(0.3, 0.85, 1.0, 0.8))
	if c.has("angle"):
		# a launcher: a ring with an arrow along its angle, and its numbers
		var xd: float = float(c["xdir"])
		var a: float = c["angle"]
		var from: Vector2 = P.call(0.0, h * 0.5)
		var to: Vector2 = P.call(xd * cos(a) * h * 0.9, h * 0.5 + sin(a) * h * 0.9)
		draw_line(from, to, Color(1.0, 0.7, 0.25), 5.0)
		var back: Vector2 = (from - to).normalized() * 14.0
		draw_line(to, to + back.rotated(0.5), Color(1.0, 0.7, 0.25), 5.0)
		draw_line(to, to + back.rotated(-0.5), Color(1.0, 0.7, 0.25), 5.0)
		var lp2: Vector2 = P.call(-len / 2.0, h + 14.0)
		draw_set_transform(lp2, ang - PI / 2.0)
		draw_string(ThemeDB.fallback_font, Vector2.ZERO, "%d deg  %.0f g" % [int(round(rad_to_deg(a))), float(c["g"])], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.85, 0.55))
		draw_set_transform(Vector2.ZERO)
		return
	var phase := fposmod(now / 1000.0 * 0.8, 1.0)
	var n := 4
	for k in n:
		var u := fposmod(float(k) / n + phase, 1.0)              # 0 at the entrance, 1 at the exit
		var x: float = (-d * 0.5 + d * u) * len
		var a := 0.15 + 0.6 * u
		draw_polyline(PackedVector2Array([P.call(x - d * 7.0, h * 0.5 + 10.0), P.call(x, h * 0.5), P.call(x - d * 7.0, h * 0.5 - 10.0)]),
			Color(0.6, 0.95, 1.0, a), 3.0)
	var lp: Vector2 = P.call(-len / 2.0 + 3.0, h + 6.0)
	draw_set_transform(lp, ang - PI / 2.0)
	draw_string(ThemeDB.fallback_font, Vector2.ZERO, "%d g" % int(round(float(c["g"]))), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.7, 0.95, 1.0))
	draw_set_transform(Vector2.ZERO)
	# the capacitor gauge along the top of the tunnel: full = ready, filling = recharging, draining = being used
	var ch: float = c["charge"]
	var ready: bool = ch >= 1.0 or c["active"]
	band.call(-len / 2.0, len / 2.0, h, h + 3.0, Color(0.05, 0.1, 0.14))
	var x0 := -len / 2.0 + (0.0 if d > 0.0 else len * (1.0 - ch))
	band.call(x0, x0 + len * ch, h, h + 3.0, Color(0.3, 1.0, 0.6) if ready else Color(1.0, 0.75, 0.25))


## A flying target: a bullseye, or the burst of one that was hit.
func _drifter(dr) -> void:
	if not dr.alive:
		if dr.hit_t < 0.6:
			var k: float = dr.hit_t / 0.6
			draw_arc(dr.pos, dr.r * (1.0 + 2.0 * k), 0.0, TAU, 24, Color(1.0, 0.8, 0.3, 1.0 - k), 3.0)
		return
	draw_circle(dr.pos, dr.r, Color(0.95, 0.95, 0.95))
	draw_circle(dr.pos, dr.r * 0.75, Color(0.9, 0.2, 0.15))
	draw_circle(dr.pos, dr.r * 0.5, Color(0.95, 0.95, 0.95))
	draw_circle(dr.pos, dr.r * 0.25, Color(0.9, 0.2, 0.15))


## A painted label on the wall: upright text standing on `pos` (decoration only).
func _label(lb: Dictionary) -> void:
	var pos: Vector2 = lb["pos"]
	var font := ThemeDB.fallback_font
	var size: int = lb["size"]
	var w := font.get_string_size(lb["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	draw_set_transform(pos, pos.angle() - PI / 2.0)
	draw_string(font, Vector2(-0.5 * w, 0.0), lb["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color(0.75, 0.82, 0.95, 0.35))
	draw_set_transform(Vector2.ZERO)


## A wall-mounted control panel (3 m wide, 2.2 m tall) with a lamp per setting, the current target lit. Near it a hint; in use, the list of settings.
func _spin_panel(i: int) -> void:
	var pn: Dictionary = grid.spin_panels[i]
	var pos: Vector2 = pn["pos"]
	var opts: Array = pn["options"]
	var font := ThemeDB.fallback_font
	var near := _panel_near(player.ctl.body.pos) == i
	var using := panel_open == i
	var cur := _panel_current(i)
	draw_set_transform(pos, pos.angle() - PI / 2.0)
	draw_rect(Rect2(-36, -66, 72, 50), Color(0.17, 0.19, 0.25))
	draw_rect(Rect2(-36, -66, 72, 50), Color(0.45, 0.5, 0.62), false, 2.0)
	draw_rect(Rect2(-30, -60, 60, 14), Color(0.07, 0.09, 0.12))
	draw_string(font, Vector2(-27, -49), "SPIN", HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(0.6, 0.85, 0.7))
	for k in opts.size():
		var c: Color = opts[k]["color"]
		draw_circle(Vector2(-18.0 + 18.0 * k, -29.0), 6.0, c if k == cur else c.darkened(0.7))
	var top := Vector2(0.0, -76.0)
	if using:
		var w := 250.0
		var h := 34.0 + 30.0 * opts.size()
		draw_rect(Rect2(-0.5 * w, top.y - h, w, h), Color(0.05, 0.07, 0.1, 0.92))
		draw_rect(Rect2(-0.5 * w, top.y - h, w, h), Color(0.45, 0.5, 0.62), false, 2.0)
		draw_string(font, Vector2(-0.5 * w + 12.0, top.y - h + 22.0), "Spin control   (W/S, F or 1-3,  G: leave)", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(0.7, 0.8, 0.9))
		for k in opts.size():
			var y := top.y - h + 34.0 + 30.0 * k
			if k == panel_sel:
				draw_rect(Rect2(-0.5 * w + 6.0, y, w - 12.0, 26.0), Color(0.25, 0.32, 0.45))
			draw_circle(Vector2(-0.5 * w + 22.0, y + 13.0), 6.0, opts[k]["color"])
			draw_string(font, Vector2(-0.5 * w + 38.0, y + 19.0), "%d   %s" % [k + 1, opts[k]["label"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(0.92, 0.95, 1.0))
	elif near:
		var t := "F: spin control"
		var tw := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x
		draw_string(font, Vector2(-0.5 * tw, top.y), t, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 1.0, 0.8))
	draw_set_transform(Vector2.ZERO)


## A door standing on the surface under `pos`, with an arrow showing whether it leads up or down.
func _door(d: Dictionary) -> void:
	var pos: Vector2 = d["pos"]
	var up := -pos.normalized()
	var locked := door_locked(d)
	draw_set_transform(pos + (-up) * 22.0, up.angle() + PI / 2.0)
	draw_rect(Rect2(-22, -62, 44, 62), Color(0.16, 0.2, 0.3))
	draw_rect(Rect2(-17, -57, 34, 57), Color(0.28, 0.29, 0.34) if locked else Color(0.3, 0.55, 0.95))
	if locked:
		# a padlock and the number of flags still to touch
		draw_arc(Vector2(0, -42), 7.0, PI, TAU, 12, Color(0.8, 0.8, 0.85), 3.0)
		draw_rect(Rect2(-9, -42, 18, 14), Color(0.8, 0.8, 0.85))
		draw_string(ThemeDB.fallback_font, Vector2(-5, -17), str(Game.normal_missing(Game.level)), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Color(1.0, 0.9, 0.5))
	else:
		var s := -1.0 if d["dir"] > 0 else 1.0
		draw_colored_polygon(PackedVector2Array([Vector2(0, -30 + 14 * s), Vector2(-11, -30 - 6 * s),
			Vector2(11, -30 - 6 * s)]), Color(1, 1, 1))
	draw_set_transform(Vector2.ZERO)


## A rope: a line through its nodes (held, the node in the player's hand is the player). Taut ropes are lighter.
func _rope(rp: RopeCtl) -> void:
	var tense: float = clampf(rp.strain * 4.0, 0.0, 1.0)
	var col := Color(0.82, 0.68, 0.45).lerp(Color(1.0, 0.95, 0.75), tense)
	var pts := rp.points()
	if rp.held:
		pts[rp.node] = player.ctl.body.pos
	draw_polyline(pts, col, 6.0 if rp.walkable else 3.0, true)
	if not rp.two_ended:
		draw_circle(pts[pts.size() - 1], 4.0, col.darkened(0.25))


## A gate: a door is a panel of dark bars with warning stripes that slides up into the ceiling as it retracts (and back down); a bridge is a slab that
## rises into the floor line while its plate is pressed (a faint outline of where it is when it is down).
func _gate(gt: Dictionary) -> void:
	var a0: float = float(gt["ang"]) - float(gt["half_ang"])
	var a1: float = float(gt["ang"]) + float(gt["half_ang"])
	var ri: float = gt["r_in"]
	var ro: float = gt["r_out"]
	var lift: float = gt["lift"]
	var ext := ro - ri
	if gt["bridge"]:
		var off := (1.0 - lift) * 2.0 * ext                       # sunk below the floor line while down
		ri += off
		ro += off
	else:
		ro = ro - lift * ext                                       # the bottom edge rises
	if ro - ri < 2.0:
		return
	var pts := PackedVector2Array()
	var n := 8
	for k in n + 1:
		pts.append(Vector2.from_angle(lerpf(a0, a1, float(k) / n)) * ro)
	for k in range(n, -1, -1):
		pts.append(Vector2.from_angle(lerpf(a0, a1, float(k) / n)) * ri)
	var col := Color(0.2, 0.22, 0.28)
	if gt["bridge"]:
		draw_colored_polygon(pts, Color(0.3, 0.7, 0.9, 0.35 + 0.65 * lift))
		return
	draw_colored_polygon(pts, col)
	var rows := maxi(2, int((ro - ri) / 14.0))
	for k in rows:
		var rr := lerpf(ri, ro, (k + 0.5) / rows)
		draw_arc(Vector2.ZERO, rr, a0, a1, 12, Color(0.95, 0.75, 0.2) if k % 2 == 0 else Color(0.1, 0.1, 0.12), 5.0)
	# the bottom edge: a bright lip
	draw_arc(Vector2.ZERO, ro, a0, a1, 12, Color(0.9, 0.9, 0.95), 3.0)


## A crate pad: a flat pad with a little crate on it.
func _crate_pad(pd: Dictionary) -> void:
	var pos: Vector2 = pd["pos"]
	var up := -pos.normalized()
	draw_set_transform(pos, up.angle() + PI / 2.0)
	var w: float = pd["half_w"]
	draw_rect(Rect2(-w, -3.0, 2.0 * w, 3.0), Color(0.35, 0.55, 0.85))
	draw_rect(Rect2(-5.0, -11.0, 10.0, 8.0), Color(0.7, 0.55, 0.3))
	draw_rect(Rect2(-5.0, -11.0, 10.0, 8.0), Color(0.3, 0.2, 0.1), false, 1.0)
	draw_set_transform(Vector2.ZERO)


## A pressure plate: a slab on the floor with a gauge of the load against its threshold (the threshold is the mark).
func _plate(pl: Dictionary) -> void:
	var pos: Vector2 = pl["pos"]
	var up := -pos.normalized()
	draw_set_transform(pos, up.angle() + PI / 2.0)
	var w: float = pl["half_w"]
	var pressed := float(pl["load"]) >= float(pl["threshold"])
	draw_rect(Rect2(-w, -5.0, 2.0 * w, 5.0), Color(0.35, 0.8, 0.45) if pressed else Color(0.8, 0.5, 0.25))
	var thr: float = pl["threshold"]
	var top := maxf(thr * 1.6, float(pl["load"]))
	draw_rect(Rect2(-w, -9.0, 2.0 * w, 3.0), Color(0.1, 0.12, 0.16))
	draw_rect(Rect2(-w, -9.0, 2.0 * w * clampf(float(pl["load"]) / top, 0.0, 1.0), 3.0), Color(0.55, 0.95, 0.6) if pressed else Color(1.0, 0.8, 0.3))
	draw_rect(Rect2(-w + 2.0 * w * thr / top - 1.0, -11.0, 2.0, 7.0), Color(1, 1, 1))
	draw_set_transform(Vector2.ZERO)


## A spin button: a plate on the floor under `pos`.
func _button(pos: Vector2, pressed: bool, preset := 5) -> void:
	var up := -pos.normalized()
	draw_set_transform(pos + (-up) * 22.0, up.angle() + PI / 2.0)
	var col := Color(0.35, 0.6, 1.0) if preset < 5 else (Color(0.9, 0.25, 0.25) if preset > 5 else Color(0.75, 0.78, 0.85))
	draw_rect(Rect2(-18, -(3.0 if pressed else 7.0), 36, 7.0 if not pressed else 3.0), col)
	draw_rect(Rect2(-22, -2, 44, 2), Color(0.3, 0.3, 0.35))
	draw_set_transform(Vector2.ZERO)


## The bonus flag: a purple flag with a pulsing glow and little stars orbiting it, so it can be spotted from afar.
func _bonus_beacon(pos: Vector2, now: int, col: Color) -> void:
	var t := now / 1000.0
	var pulse := 0.5 + 0.5 * sin(t * 3.0)
	draw_circle(pos, 46.0 + 14.0 * pulse, Color(col, 0.10 + 0.10 * pulse))
	draw_circle(pos, 26.0 + 6.0 * pulse, Color(1.0, 1.0, 1.0, 0.10))
	_flag(pos, col, 20.0, false)
	for k in 5:
		var a := t * 1.6 + k * TAU / 5.0
		draw_circle(pos + Vector2.from_angle(a) * (34.0 + 6.0 * sin(t * 2.0 + k)), 3.0, Color(1.0, 0.95, 0.6, 0.9))


## A landing: dust, and for a hard one a red ring and the damage number floating up (display only).
func _impact_fx(im: Dictionary, u: float) -> void:
	var pos: Vector2 = im["pos"]
	var speed: float = im["speed"]
	var fade := 1.0 - u
	var up := -pos.normalized()
	var side := Vector2(-up.y, up.x)
	for k in 7:
		var dir := side * (-1.0 if k % 2 == 0 else 1.0) * (0.6 + 0.25 * (k / 2)) + up * 0.35
		draw_circle(pos + dir * 40.0 * u * (1.0 + speed / 1500.0), 5.0 * fade + 1.0, Color(0.85, 0.82, 0.75, 0.55 * fade))
	if speed >= IMPACT_HURT:
		draw_arc(pos, 18.0 + 90.0 * u, 0.0, TAU, 32, Color(1.0, 0.25, 0.2, 0.9 * fade), 3.0)
		var dmg := int((speed - IMPACT_HURT) / 40.0) + 1
		draw_set_transform(pos + up * (40.0 + 60.0 * u), up.angle() + PI / 2.0)
		draw_string(ThemeDB.fallback_font, Vector2(-24, 0), "OUCH -%d" % dmg, HORIZONTAL_ALIGNMENT_LEFT, -1, 22, Color(1.0, 0.35, 0.3, fade))
		draw_set_transform(Vector2.ZERO)


## Collecting it: a ring and a spray of sparks.
func _burst(pos: Vector2, u: float) -> void:
	var fade := 1.0 - u
	draw_arc(pos, 20.0 + 300.0 * u, 0.0, TAU, 48, Color(1.0, 0.85, 1.0, 0.8 * fade), 4.0 * fade + 1.0)
	for k in 24:
		var a := k * TAU / 24.0 + 0.3
		var r0 := 30.0 + 260.0 * u * (0.6 + 0.4 * sin(k * 1.7))
		draw_line(pos + Vector2.from_angle(a) * r0, pos + Vector2.from_angle(a) * (r0 + 22.0 * fade), Color(1.0, 0.9 + 0.1 * sin(k), 0.5, fade), 3.0)


func _pickup(pos: Vector2) -> void:
	var t := Time.get_ticks_msec() / 1000.0
	var c := pos + (-pos.normalized()) * (6.0 * sin(t * 3.0))
	var pts := PackedVector2Array([c + Vector2(0, -20), c + Vector2(14, 0), c + Vector2(0, 20), c + Vector2(-14, 0)])
	draw_colored_polygon(pts, Color(1.0, 0.85, 0.2))
	draw_polyline(pts + PackedVector2Array([pts[0]]), Color(1, 1, 1), 2.0)


## A flag whose pole stands on the surface under `pos` (the player's box centre), pointing at the hub.
func _flag(pos: Vector2, col: Color, size: float, filled := true) -> void:
	var up := -pos.normalized()
	draw_set_transform(pos + (-up) * 22.0, up.angle() + PI / 2.0)
	draw_rect(Rect2(-1.5, -size * 2.2, 3, size * 2.2), Color(0.85, 0.85, 0.9))
	var tri := PackedVector2Array([Vector2(1.5, -size * 2.2), Vector2(1.5 + size, -size * 1.8), Vector2(1.5, -size * 1.4)])
	if filled:
		draw_colored_polygon(tri, col)
	else:
		draw_polyline(tri + PackedVector2Array([tri[0]]), Color(col, 0.85) if col != Flags.NORMAL else Flags.HOLLOW, 2.0)
	draw_set_transform(Vector2.ZERO)
