extends SceneTree
const Levels = preload("res://scripts/levels.gd")
const LB = preload("res://scripts/level_builder.gd")
func _initialize() -> void:
	var g = Levels.build_code(1)
	var N: int = g.base_sectors
	# columns: route sectors from -140 to 200 (each 1 char), rows: heights 34..0
	var lo := -150
	var hi := 170
	for h in range(34, -1, -1):
		var line := "%2d " % h
		for s in range(lo, hi):
			var sc: int = posmod(s, N)
			var p = LB_stand(g, sc, h)
			line += "#" if g.is_solid_at(p) else ("^" if g.is_spike_at(p) else ("." if (s % 20 != 0 or h != 0) else "|"))
		print(line)
	var marks := "   "
	for s in range(lo, hi):
		marks += str(abs(s) / 100 % 10) if s % 50 == 0 else " "
	print(marks)
	for i in g.checkpoints.size():
		print("cp ", i, " sector ", snappedf(LB.route_sector(g.checkpoints[i], N), 0.1))
	print("goal ", snappedf(LB.route_sector(g.goal, N), 0.1), " pickup ", snappedf(LB.route_sector(g.pickups[0]["pos"], N), 0.1))
	quit()
func LB_stand(g, s, h):
	# centre of the cell at route sector s, h tiles up (mid-cell)
	return LB.stand(g, s, h + 0.5, 0.0)
