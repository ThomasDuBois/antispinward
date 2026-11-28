extends SceneTree
const Levels = preload("res://scripts/levels.gd")
const PlayerCtl = preload("res://scripts/player_ctl.gd")
const SpinBody = preload("res://scripts/spin_body.gd")
const CrateCtl = preload("res://scripts/crate_ctl.gd")
const DT := 1.0 / 60.0
func _init() -> void:
	var w := sqrt(1350.0 / 2000.0)
	var g = Levels.build_code(4)
	var ctl := PlayerCtl.new(SpinBody.new(g, g.spawn), [])
	var t0 := Time.get_ticks_usec()
	for i in 300:
		ctl.tick(DT, 0.0, 0.0, false, false, w, w)
	print("player only: ", float(Time.get_ticks_usec() - t0) / 300.0, " us")
	var crates := []
	for i in g.crate_spawns.size():
		crates.append(CrateCtl.new(g, g.crate_spawns[i], 0.25))
	t0 = Time.get_ticks_usec()
	for i in 300:
		for c in crates:
			c.tick(DT, w, w)
	print("6 crates: ", float(Time.get_ticks_usec() - t0) / 300.0, " us  (", crates.size(), ")")
	var one = crates[0]
	for c in crates:
		print("sleeping ", c.sleeping, " still ", c._still, " floor ", c.body.on_floor, " v ", c.body.vel.length())
	print("crate on floor ", one.body.on_floor, " vel ", one.body.vel, " pos ", one.body.pos)
	t0 = Time.get_ticks_usec()
	for i in 300:
		one.body.overlaps(one.body.pos)
	print("one overlaps(): ", float(Time.get_ticks_usec() - t0) / 300.0, " us")
	t0 = Time.get_ticks_usec()
	for i in 300:
		g.is_solid_at(one.body.pos)
	print("one is_solid_at: ", float(Time.get_ticks_usec() - t0) / 300.0, " us")
	var gg = Levels.build_code(5)
	t0 = Time.get_ticks_usec()
	for i in 300:
		gg.is_solid_at(one.body.pos)
	print("no-gate level is_solid_at: ", float(Time.get_ticks_usec() - t0) / 300.0, " us")
	quit()
