extends SceneTree
const LevelBuilder = preload("res://scripts/level_builder.gd")
const EditOps = preload("res://scripts/edit_ops.gd")
const RopeCtl = preload("res://scripts/rope_ctl.gd")
const CrateCtl = preload("res://scripts/crate_ctl.gd")
const PolarGrid = preload("res://scripts/polar_grid.gd")
const DT := 1.0 / 120.0
var W0 := sqrt(1350.0 / 2000.0)

func run(vari: int, seq: Array, verbose := false) -> void:
	var g = LevelBuilder.build_pendulum()
	var b: int = [20, 100, 180][vari]
	var crates := []
	var ropes := []
	for rp in g.ropes:
		ropes.append(RopeCtl.new(g, rp["anchor"], rp["length"], rp["k"], rp.get("segments", 16), rp.get("mass", 0.1), rp.get("decay", 1.5)))
	for i in g.crate_spawns.size():
		crates.append(CrateCtl.new(g, g.crate_spawns[i], g.crate_masses[i]))
	for i in ropes.size():
		var rd: Dictionary = g.ropes[i]
		var tc := CrateCtl.new(g, rd["crate"], float(rd["crate_mass"]))
		tc.rope = ropes[i]
		ropes[i].tip_crate = tc
		crates.append(tc)
		ropes[i].place()
		ropes[i].settle(W0)
	var ball = ropes[vari].tip_crate
	var mine := []
	for c in crates:
		var sx0 = EditOps.sh(g, c.body.pos).x
		if sx0 >= b - 2 and sx0 <= b + 30:
			mine.append(c)
	var w := W0
	var tw := W0
	var t := 0.0
	var start := []
	for c in crates:
		start.append(c.body.pos)
	var maxx := 0.0
	var minx := 999.0
	var i := 0
	var next := 0
	while next < seq.size() or t < 40.0:
		if next < seq.size() and t >= seq[next][0]:
			tw = W0 * sqrt(float(seq[next][1]) / 5.0)
			next += 1
		var w0 := w
		w = move_toward(w, tw, 0.12 * DT)
		for c in crates:
			c.tick(DT, w0, w)
		CrateCtl.collide(crates)
		t += DT
		if ball != null:
			var sx = EditOps.sh(g, ball.body.pos).x
			maxx = maxf(maxx, sx)
			minx = minf(minx, sx)
		if t > 40.0:
			break
	var moved := 0
	for c in mine:
		if c != ball and c.body.pos.distance_to(start[crates.find(c)]) > 40.0:
			moved += 1
	print("var ", vari, " seq ", seq, " ball sector range ", snappedf(minx, 0.1), "..", snappedf(maxx, 0.1), " tower crates moved: ", moved, " of ", mine.size() - 1)

func _init() -> void:
	run(0, [])
	run(0, [[1.0, 2], [12.0, 5]])
	run(0, [[1.0, 8], [12.0, 5]])
	run(1, [])
	run(1, [[1.0, 2], [12.0, 5]])
	run(1, [[1.0, 2], [10.0, 5], [13.5, 2], [17.0, 5]])
	run(1, [[1.0, 2], [9.0, 5], [12.0, 2], [15.0, 5], [18.0, 2], [21.0, 5]])
	run(2, [])
	run(2, [[1.0, 2], [12.0, 5]])
	run(2, [[1.0, 8], [12.0, 5]])
	run(2, [[1.0, 2], [12.0, 8]])
	quit()
