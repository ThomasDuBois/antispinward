extends RefCounted
## A flying target (a bullseye): it drifts in a straight line in the station frame and turns away from walls it is heading for. Shoot it with the blaster.
## It is not a SpinBody: it is meant for the near-zero-g drift room, where the station frame is (almost) an inertial one.

const PolarGrid = preload("res://scripts/polar_grid.gd")

const TURN_RATE := 2.5          # rad/s while a wall is ahead
const LOOK_TIME := 0.7          # s of flight looked ahead

var grid: PolarGrid
var pos: Vector2
var vel: Vector2
var r := 16.0
var alive := true
var hit_t := 0.0                # seconds since it was hit (for the burst)
var turn := 1.0                 # which way it turns at a wall


func _init(g: PolarGrid, p: Vector2, v: Vector2, radius := 16.0, turn_dir := 1.0) -> void:
	grid = g
	pos = p
	vel = v
	r = radius
	turn = turn_dir


## Is a disc of this radius at q touching a block?
func blocked_at(q: Vector2) -> bool:
	if grid.is_solid_at(q):
		return true
	for o in [Vector2(r, 0.0), Vector2(-r, 0.0), Vector2(0.0, r), Vector2(0.0, -r)]:
		if grid.is_solid_at(q + o):
			return true
	return false


func tick(dt: float) -> void:
	if not alive:
		hit_t += dt
		return
	var sp := vel.length()
	if sp < 1e-3:
		return
	var dir := vel / sp
	var ahead := pos + dir * (r + sp * LOOK_TIME)
	var turning := blocked_at(ahead) or blocked_at(pos + dir * (r + sp * LOOK_TIME * 0.4))
	if turning:
		vel = vel.rotated(turn * TURN_RATE * dt)
	var np := pos + vel * dt
	if blocked_at(np):
		vel = -vel                         # (cornered: turn right round)
		turn = -turn
	else:
		pos = np
