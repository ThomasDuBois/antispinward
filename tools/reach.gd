extends SceneTree
const PlayerCtl = preload("res://scripts/player_ctl.gd")
const SpinBody = preload("res://scripts/spin_body.gd")
const Thrusters = preload("res://scripts/abilities/thrusters.gd")
const LB = preload("res://scripts/level_builder.gd")
const DT := 1.0 / 120.0
var W := 0.0

# Two platforms at height h0 and h0+rise, gap_px apart, in direction d. True if the bot lands on the 2nd.
func trial(h0: float, rise: float, d: int, gap_px: float, thr: bool, thrust_mode: int) -> bool:
	var g = LB.small_grid()
	var pps := LB.px_per_sector(g, h0)
	var p1 := LB.chain(g, 100.0, d, h0 - 1.0, 1.0, 1, 600.0, 0.0, 2.0)     # first platform top at h0
	var edge: float = p1["edge"]
	var c := LB.chain(g, edge, d, h0, rise, 1, 600.0, gap_px, 2.0)
	var q1: Vector2i = p1["plats"][0]
	var q2: Vector2i = c["plats"][0]
	var s_start := float(q1.x if d < 0 else q1.y) - d * 6.0   # stand 6 sectors from the leaving edge
	var start := LB.stand(g, s_start, h0)
	var th = Thrusters.new()
	th.level = 1 if thr else 0
	var ctl := PlayerCtl.new(SpinBody.new(g, start), [th])
	var dir := -float(d) if LB.ROUTE_LEFT else float(d)
	var t := 0.0
	var jumped := false
	var hold := 0.0
	while t < 5.0:
		var b = ctl.body
		var sec := LB.route_sector(b.pos, g.base_sectors)
		var jp := false
		var mv := Vector2(dir, 0)
		if b.on_floor:
			if not jumped:
				var side = b.right_axis() * dir * (b.half.x + 3.0)
				var ledge = not g.is_solid_at(b.pos + side + b.down_axis() * (b.half.y + 6.0))
				if ledge:
					jp = true
					jumped = true
					hold = t + 2.5
			elif t > 0.7:
				var on2 = g.is_solid_at(b.pos + b.down_axis() * (b.half.y + 3.0))
				var hh: float = (g.floor_radius - b.pos.length()) / g.tile
				return absf(hh - (h0 + rise)) < 1.2 and b.on_floor
		elif thr:
			var vu: float = b.vel.dot(b.up_axis())
			if thrust_mode == 1:
				mv.y = 1.0 if vu < 0.0 else 0.0
			elif thrust_mode == 2:
				mv.y = 1.0
		ctl.tick(DT, mv.x, mv.y, jp, t < hold, W, W)
		t += DT
		if (g.floor_radius - ctl.body.pos.length()) / g.tile < 0.5:
			return false
	return false

func maxgap(h0: float, rise: float, d: int, thr: bool, mode := 1) -> float:
	var best := 0.0
	for gp in range(60, 1400, 10):
		if trial(h0, rise, d, float(gp), thr, mode):
			best = float(gp)
	return best

func max_rise(h0: float, d: int, gap: float) -> float:
	var best := 0.0
	for r in range(1, 30):
		if trial(h0, float(r), d, gap, false, 0):
			best = float(r)
	return best


func _initialize() -> void:
	var w5 := sqrt(1350.0 / 2000.0)
	for k in [5, 4, 3, 2, 1]:
		W = w5 * sqrt(float(k) / 5.0)
		print("preset ", k, ":  max rise (gap 60px) spinward ", max_rise(2.0, 1, 60.0), "  antispinward ", max_rise(2.0, -1, 60.0),
			"   max gap at rise 0: spinward ", maxgap(2.0, 0.0, 1, false), "  antispinward ", maxgap(2.0, 0.0, -1, false))
	quit()
