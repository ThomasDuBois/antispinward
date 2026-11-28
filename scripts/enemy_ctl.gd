extends RefCounted
## A walker ("goomba"): patrols back and forth, turning at walls and ledges. It is a SpinBody, so spin
## physics (and Coriolis, if it ever falls) applies to it just like the player.

const PolarGrid = preload("res://scripts/polar_grid.gd")
const SpinBody = preload("res://scripts/spin_body.gd")

const SPEED := 70.0
const ACCEL := 1200.0
const NONE := 0
const STOMP := 1
const HURT := 2

var body: SpinBody
var dir := -1.0
var alive := true
var turn_cooldown := 0.0
var stationary := false      # a sentry: never moves, and can never be stomped


func _init(g: PolarGrid, p: Vector2, start_dir := -1.0) -> void:
	body = SpinBody.new(g, p, Vector2(11.0, 11.0))
	body.step_height = 0.0
	dir = start_dir


func tick(dt: float, w0: float, w1: float) -> void:
	if not alive:
		return
	turn_cooldown = maxf(turn_cooldown - dt, 0.0)
	if body.on_floor and turn_cooldown <= 0.0 and not stationary:
		var right := body.right_axis()
		var side := right * dir * (body.half.x + 2.0)
		var g := body.grid
		var no_floor := not g.is_solid_at(body.pos + side + body.down_axis() * (body.half.y + 6.0))
		var wall := g.is_solid_at(body.pos + side) or g.is_solid_at(body.pos + side + body.down_axis() * (body.half.y - 3.0))
		if no_floor or wall:
			dir = -dir
			turn_cooldown = 0.4
	var sd := dt / 2.0
	for i in 2:
		var a := lerpf(w0, w1, i / 2.0)
		var b := lerpf(w0, w1, (i + 1) / 2.0)
		if body.on_floor:
			var right2 := body.right_axis()
			var vt := body.vel.dot(right2)
			body.vel += right2 * (move_toward(vt, 0.0 if stationary else dir * SPEED, ACCEL * sd) - vt)
		body.step(sd, a, b)


## How does the player's body meet this enemy's body? NONE, STOMP (player lands on top) or HURT.
static func classify(player: SpinBody, enemy: SpinBody, can_stomp := true) -> int:
	var d := enemy.pos - player.pos
	var up := player.up_axis()
	var dx := d.dot(player.right_axis())
	var dy := d.dot(up)
	if absf(dx) >= player.half.x + enemy.half.x - 1.0 or absf(dy) >= player.half.y + enemy.half.y - 1.0:
		return NONE
	var feet := -player.half.y
	var enemy_top := dy + enemy.half.y
	var closing := player.vel.dot(up) - enemy.vel.dot(up)
	if can_stomp and closing < 80.0 and feet > enemy_top - 12.0:
		return STOMP
	return HURT
