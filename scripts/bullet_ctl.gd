extends RefCounted
## A blaster bolt. It is a tiny SpinBody, so it obeys spin physics like everything else (its path bends
## in the station frame). It dies on hitting anything, or after LIFETIME seconds. Its mass matters only
## at the moment it is fired (see PlayerCtl.try_fire); it is not tracked afterwards.

const PolarGrid = preload("res://scripts/polar_grid.gd")
const SpinBody = preload("res://scripts/spin_body.gd")

const LIFETIME := 3.0

var body: SpinBody
var age := 0.0
var uid := 0               # identity, so a bullet can be followed through the recorded history
var alive := true


func _init(g: PolarGrid, p: Vector2, v: Vector2) -> void:
	body = SpinBody.new(g, p, Vector2(2.0, 2.0))
	body.step_height = 0.0
	body.vel = v


func tick(dt: float, w0: float, w1: float) -> void:
	if not alive:
		return
	age += dt
	var sd := dt / 2.0
	for i in 2:
		body.step(sd, lerpf(w0, w1, i / 2.0), lerpf(w0, w1, (i + 1) / 2.0))
		if body.blocked:
			alive = false
			return
	if age > LIFETIME:
		alive = false
