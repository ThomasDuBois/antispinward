extends SceneTree
const LevelBuilder = preload("res://scripts/level_builder.gd")
const RopeCtl = preload("res://scripts/rope_ctl.gd")
const DT := 1.0 / 120.0
func _init() -> void:
	var g = LevelBuilder.build_ropes()
	var W := sqrt(1350.0 / 2000.0)
	for collide in [true, false]:
		var ropes := []
		for rd in g.ropes:
			if rd.has("crate"): continue
			var r := RopeCtl.new(g, rd["anchor"], rd["length"], rd["k"], rd.get("segments", 16), rd.get("mass", 0.1), rd.get("decay", 1.5), rd.get("anchor2", Vector2.INF))
			r.collide = collide
			ropes.append(r)
		for r in ropes: r.settle(W, 1.0)
		# disturb them
		for r in ropes: r.vx[r.n] = 300.0
		var t0 := Time.get_ticks_usec()
		for i in 600:
			for r in ropes: r.step_free(DT, W, W)
		var us := float(Time.get_ticks_usec() - t0) / 600.0 / ropes.size()
		print("collide=%s: %.0f us per rope-step (%d ropes)" % [collide, us, ropes.size()])
	quit()
