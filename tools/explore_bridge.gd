extends SceneTree
const LevelBuilder = preload("res://scripts/level_builder.gd")
const EditOps = preload("res://scripts/edit_ops.gd")
const RopeCtl = preload("res://scripts/rope_ctl.gd")
const SpinBody = preload("res://scripts/spin_body.gd")
const PlayerCtl = preload("res://scripts/player_ctl.gd")
const Run = preload("res://scripts/abilities/run.gd")
const DT := 1.0 / 120.0
var W0 := sqrt(1350.0 / 2000.0)

func make(vi: int):
	var g = LevelBuilder.build_soft_bridge()
	var r = null
	var rd: Dictionary = g.ropes[vi]
	r = RopeCtl.new(g, rd["anchor"], rd["length"], rd["k"], rd["segments"], rd["mass"], rd["decay"], rd["anchor2"])
	r.walkable = true
	r.settle(W0, 3.0)
	return [g, r]

func run(vi: int, walk: float, secs: float, w := W0) -> void:
	var gr = make(vi)
	var g = gr[0]
	var r = gr[1]
	var mid: Vector2 = (r.anchor + r.anchor2) * 0.5
	var ctl = PlayerCtl.new(SpinBody.new(g, mid), [])
	var rp: Vector2 = r.point(r.n / 2)
	ctl.body.pos = rp + (-rp.normalized()) * 60.0
	ctl.body.bridges = [r]
	var t := 0.0
	var minh := 99.0
	var line := ""
	for i in int(secs / DT):
		ctl.tick(DT, walk, 0.0, false, false, w, w)
		r.step_free(DT, w, w)
		t += DT
		if i % 120 == 0:
			var sh = EditOps.sh(g, ctl.body.pos)
			var rm = EditOps.sh(g, r.point(r.n / 2))
			line += " [t%.0f s%.1f h%.2f floor=%s rope_mid_h%.2f]" % [t, sh.x, sh.y, ctl.body.on_floor, rm.y]
	print("var ", vi, " walk ", walk, line)

func _init() -> void:
	run(1, 0.0, 6.0)
	run(2, 0.0, 6.0)
	run(2, 0.0, 6.0, W0 * sqrt(8.0 / 5.0))
	run(2, 0.0, 6.0, W0 * sqrt(2.0 / 5.0))
	quit()
