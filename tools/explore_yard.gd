extends SceneTree
const Levels = preload("res://scripts/levels.gd")
const EditOps = preload("res://scripts/edit_ops.gd")
const LevelBuilder = preload("res://scripts/level_builder.gd")
const PlayerCtl = preload("res://scripts/player_ctl.gd")
const SpinBody = preload("res://scripts/spin_body.gd")
const RopeCtl = preload("res://scripts/rope_ctl.gd")
const CrateCtl = preload("res://scripts/crate_ctl.gd")
const PolarGrid = preload("res://scripts/polar_grid.gd")
const DT := 1.0 / 120.0
var W0 := sqrt(1350.0 / 2000.0)

func hs(g, p: Vector2) -> Array:
	var v = EditOps.sh(g, p)
	return [snappedf(v.x, 0.1), snappedf(v.y, 0.1)]

func make_player(g, p: Vector2):
	return PlayerCtl.new(SpinBody.new(g, p), [])

func ropes_of(g) -> Array:
	var out := []
	for rd in g.ropes:
		var r := RopeCtl.new(g, rd["anchor"], rd["length"], rd["k"], rd.get("segments", 16), rd.get("mass", 0.1), rd.get("decay", 1.5), rd.get("anchor2", Vector2.INF))
		out.append(r)
	return out

## P1: from the left end of the chamber at spin w, throw right, grab the rope, release at release_t seconds after the grab; returns where you end up after 6 s.
func p1(w: float, release_t: float, chamber_g: float, verbose := false) -> Dictionary:
	var g = LevelBuilder.build_ropes()
	var ch: Dictionary = g.chambers[0]
	ch["accel"] = chamber_g * PolarGrid.NOMINAL_G
	ch["capacity"] = float(ch["accel"]) * float(ch["length"])
	var floor_p := Vector2.from_angle(float(ch["ang"])) * float(ch["floor_r"])
	var c = make_player(g, floor_p - floor_p.normalized() * 22.5)
	c.body.pos = floor_p - floor_p.normalized() * 22.5 - c.body.right_axis() * float(ch["dir"]) * (0.5 * float(ch["length"]) - 8.0)
	var rp = ropes_of(g)[0]
	rp.settle(w)
	var t := 0.0
	var tg := -1.0
	var peak := 0.0
	var grabbed := false
	while t < 9.0:
		var held: bool = c.rope != null and tg >= 0.0 and t - tg < release_t
		if c.rope != null and t - tg >= release_t:
			rp.release()
			c.rope = null
			c.grab_lock = 1.0
		c.tick(DT, 1.0 if t < 1.5 else 0.0, 0.0, false, false, w, w)
		t += DT
		g.tick_chambers(DT)
		if not rp.held:
			rp.step_free(DT, w, w)
		if c.rope == null and tg < 0.0 and t > 0.1 and rp.try_grab(c.body):
			c.rope = rp
			grabbed = true
			tg = t
		if verbose and int(t / DT) % 12 == 0 and tg >= 0.0 and t - tg < 3.0:
			print("  t ", snappedf(t - tg, 0.01), " ", hs(g, c.body.pos), " v ", snapped(c.body.vel.length(), 1), " floor ", c.body.on_floor, " rope ", c.rope != null, " sliding ", c.sliding, " vr ", snapped(c.body.vel.dot(c.body.right_axis()), 1))
		peak = maxf(peak, (g.floor_radius - c.body.pos.length()) / g.tile)
	return {"grabbed": grabbed, "end": hs(g, c.body.pos), "on_floor": c.body.on_floor, "peak": snappedf(peak, 0.1)}

func p2_crate(w_low: float, verbose := true) -> Dictionary:
	var g = LevelBuilder.build_ropes()
	var rd: Dictionary = g.ropes[1]
	var rp := RopeCtl.new(g, rd["anchor"], rd["length"], rd["k"], rd.get("segments", 16), rd.get("mass", 0.1), rd.get("decay", 1.5))
	var cr := CrateCtl.new(g, rd["crate"], rd["crate_mass"])
	cr.rope = rp
	rp.tip_crate = cr
	rp.place()
	rp.settle(W0)
	var w := W0
	var t := 0.0
	var target := W0
	var phase_t := 0.0
	var out := {"fell": -1.0}
	var seen_low := false
	while t < 40.0:
		# schedule: normal 1 s, low (ramp, hold 3 s), back to normal
		if t < 1.0:
			target = W0
		elif t < 1.0 + 12.0:
			target = w_low
		else:
			target = W0
		var w1 := move_toward(w, target, 0.12 * DT)
		rp.awake = true
		cr.tick(DT, w, w1)
		w = w1
		t += DT
		var h: float = (g.floor_radius - cr.body.pos.length()) / g.tile
		if verbose and int(t / DT) % 60 == 0 and t > 12.5 and t < 17:
			print("  t ", snappedf(t, 0.1), " w ", snappedf(w, 0.01), " crate ", hs(g, cr.body.pos), " v ", snapped(cr.body.vel.length(), 1), " strain ", snappedf(rp.strain, 0.001), " nodes ", [hs(g, rp.point(0)), hs(g, rp.point(4)), hs(g, rp.point(8)), hs(g, rp.point(12)), hs(g, rp.point(16))])
		if out["fell"] < 0.0 and h < 11.0:
			out["fell"] = t
	out["end"] = hs(g, cr.body.pos)
	out["tip"] = hs(g, rp.tip_pos())
	return out

## P2: the crate has fallen and hangs; from the chamber's right end throw left, grab, release at release_t; where do we end (and the peak)?
func p2_player(release_t: float, chamber_g: float, k := 20.0, verbose := false, w := W0) -> Dictionary:
	var g = LevelBuilder.build_ropes()
	var ch: Dictionary = g.chambers[1]
	ch["accel"] = chamber_g * PolarGrid.NOMINAL_G
	ch["capacity"] = float(ch["accel"]) * float(ch["length"])
	var rd: Dictionary = g.ropes[1]
	var tipp: Vector2 = rd["anchor"].normalized() * (rd["anchor"].length() + rd["length"])
	var rp := RopeCtl.new(g, rd["anchor"], rd["length"], k, rd.get("segments", 16), rd.get("mass", 0.1), rd.get("decay", 1.5))
	var cr := CrateCtl.new(g, tipp, rd["crate_mass"])
	cr.rope = rp
	rp.tip_crate = cr
	rp.place()
	rp.settle(w)
	var floor_p := Vector2.from_angle(float(ch["ang"])) * float(ch["floor_r"])
	var c = make_player(g, floor_p - floor_p.normalized() * 22.5)
	c.body.pos = floor_p - floor_p.normalized() * 22.5 - c.body.right_axis() * float(ch["dir"]) * (0.5 * float(ch["length"]) - 8.0)
	var t := 0.0
	var tg := -1.0
	var peak := 0.0
	var peak_at := 0.0
	var gr := false
	var rel_pos := Vector2.ZERO
	var apex := Vector2.ZERO
	var apex_h := 0.0
	var released := false
	while t < 10.0:
		if released:
			var hh2: float = (g.floor_radius - c.body.pos.length()) / g.tile
			if hh2 > apex_h:
				apex_h = hh2
				apex = c.body.pos
		if c.rope != null and t - tg >= release_t:
			released = true
			rel_pos = c.body.pos
			rp.release()
			c.rope = null
			c.grab_lock = 1.0
		c.tick(DT, -1.0 if t < 1.5 else 0.0, 0.0, false, false, w, w)
		t += DT
		g.tick_chambers(DT)
		rp.awake = true
		if not rp.held:
			cr.tick(DT, w, w)
		else:
			cr.tick(DT, w, w)
		if c.rope == null and tg < 0.0 and t > 0.05 and rp.try_grab(c.body):
			c.rope = rp
			gr = true
			tg = t
		if verbose and tg >= 0.0 and int(t / DT) % 12 == 0 and t - tg < 3.0:
			print("  t ", snappedf(t - tg, 0.01), " ", hs(g, c.body.pos), " v ", snapped(c.body.vel.length(), 1), " floor ", c.body.on_floor, " node ", rp.node)
		var hh: float = (g.floor_radius - c.body.pos.length()) / g.tile
		if hh > peak:
			peak = hh
			peak_at = t
	return {"rel": hs(g, rel_pos), "apex": hs(g, apex), "grabbed": gr, "end": hs(g, c.body.pos), "floor": c.body.on_floor, "peak": snappedf(peak, 0.1)}

## P3: grab the rope near its tip, run spinward for run_t, press jump (held for hold s), release rope rel s after the jump.
func p3(run_t: float, rel: float, k := 25.0, hold := 0.4, verbose := false, w := W0) -> Dictionary:
	var g = LevelBuilder.build_ropes()
	var rd: Dictionary = g.ropes[2]
	var rp := RopeCtl.new(g, rd["anchor"], rd["length"], k, rd.get("segments", 16), rd.get("mass", 0.1), rd.get("decay", 1.5))
	rp.settle(w)
	var tipp: Vector2 = rp.tip_pos()
	var c = make_player(g, tipp.normalized() * (g.floor_radius - 22.5))
	for i in 60:
		c.tick(DT, 0.0, 0.0, false, false, w, w)
	var t := 0.0
	var tj := -1.0
	var peak := 0.0
	var peak_at := Vector2.ZERO
	var released := false
	var flag: Vector2 = g.checkpoints[3]
	var mind := 1e9
	rp.try_grab(c.body)
	c.rope = rp
	while t < 12.0:
		var jp := false
		if tj < 0.0 and t >= run_t:
			jp = true
			tj = t
		var jh := tj >= 0.0 and t - tj < hold
		if tj >= 0.0 and not released and t - tj >= rel:
			released = true
			rp.release()
			c.rope = null
			c.grab_lock = 1.0
		c.tick(DT, -1.0 if (tj < 0.0 and c.rope != null) else 0.0, 0.0, jp, jh, w, w)
		t += DT
		rp.awake = true
		if not rp.held:
			rp.step_free(DT, w, w)
		if verbose and int(t / DT) % 12 == 0 and t < 5.0 and t > run_t - 0.15:
			print("  t ", snappedf(t, 0.01), " ", hs(g, c.body.pos), " v ", snapped(c.body.vel.length(), 1), " floor ", c.body.on_floor)
		mind = minf(mind, c.body.pos.distance_to(flag))
		var hh: float = (g.floor_radius - c.body.pos.length()) / g.tile
		if hh > peak:
			peak = hh
			peak_at = c.body.pos
	return {"mind": snappedf(mind, 1.0), "peak": snappedf(peak, 0.1), "at": hs(g, peak_at), "end": hs(g, c.body.pos)}

func jump_apex(w: float, hold: float) -> float:
	var g = LevelBuilder.build_ropes()
	var c = make_player(g, LevelBuilder.stand(g, 30.0, 0.0))
	for i in 120:
		c.tick(DT, 0.0, 0.0, false, false, w, w)
	var t := 0.0
	var peak := 0.0
	while t < 12.0:
		c.tick(DT, 0.0, 0.0, t < DT, t < hold, w, w)
		t += DT
		peak = maxf(peak, (g.floor_radius - c.body.pos.length()) / g.tile - 0.76)
	return peak

func _init() -> void:
	var g = LevelBuilder.build_ropes()
	print("flags ", g.checkpoints.map(func(p): return hs(g, p)))
	for rel in [0.2, 0.5, 0.8]:
		var line := "rel %.1f:" % rel
		for k in 12:
			var rt := 0.9 + 0.1 * k
			var r := p3(rt, rel, 15.0, 0.8)
			line += " %.1f:%d" % [rt, int(r["mind"])]
		print(line)
	quit()
