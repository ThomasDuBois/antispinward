extends SceneTree
const LevelBuilder = preload("res://scripts/level_builder.gd")
const EditOps = preload("res://scripts/edit_ops.gd")
const SpinBody = preload("res://scripts/spin_body.gd")
const PolarGrid = preload("res://scripts/polar_grid.gd")
const DT := 1.0 / 120.0
var W0 := sqrt(1350.0 / 2000.0)

func shoot(angle: float, gn: float, with_plat := false) -> Array:
	var g = LevelBuilder.small_grid()
	var li := LevelBuilder.launcher(g, 14, 0.0, angle, gn)
	if with_plat:
		LevelBuilder.plat(g, 7.0, 40, 48, 2.0)
	var ch: Dictionary = g.chambers[li]
	var b := SpinBody.new(g, LevelBuilder.stand(g, 14, 0.0))
	b.omega = W0
	var out := [0.0, 0.0]
	var apex := 0.0
	var left := false
	for i in 1200:
		g.tick_chambers(DT)
		b.step(DT, W0, W0)
		var sh = EditOps.sh(g, b.pos)
		apex = maxf(apex, sh.y)
		if g.chamber_at(b.pos) < 0:
			left = true
		if left and b.on_floor:
			return [snappedf(sh.x, 0.1), snappedf(sh.y, 0.1), snappedf(apex, 0.1), i * DT]
	var sh2 = EditOps.sh(g, b.pos)
	return [snappedf(sh2.x, 0.1), snappedf(sh2.y, 0.1), snappedf(apex, 0.1), -1.0]

## Which (angle, g) land within 45 px of the flag at checkpoint k of the launchers level, from the launcher li?
func reach(li: int, cp: int) -> Array:
	var out := []
	for a in range(10, 90, 5):
		for gn in range(1, 16):
			var g = LevelBuilder.build_launchers()
			var c: Dictionary = g.chambers[li]
			c["angle"] = deg_to_rad(float(a))
			c["g"] = float(gn)
			c["accel"] = float(gn) * PolarGrid.NOMINAL_G
			c["capacity"] = float(c["accel"]) * float(c["length"])
			var b := SpinBody.new(g, LevelBuilder.stand(g, [20, 90, 175][li], 0.0))
			b.omega = W0
			var best := 1e9
			for i in 900:
				g.tick_chambers(DT)
				b.step(DT, W0, W0)
				best = minf(best, b.pos.distance_to(g.checkpoints[cp]))
			if best < 45.0:
				out.append("%d/%d" % [a, gn])
	return out


func _init() -> void:
	if true:
		print("L1 ", reach(0, 1))
		print("L3 ", reach(2, 3))
		quit()
		return
	for a in [20, 30, 40, 50, 60, 70, 80]:
		var row := []
		for gn in [2, 4, 6, 8, 10]:
			var r := shoot(a, gn)
			row.append("%d:%s" % [gn, str(r)])
		print("angle ", a, "  ", row)
	quit()
