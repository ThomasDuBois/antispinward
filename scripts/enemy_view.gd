extends Node2D
## Draws one walker. Oriented like the player: "up" points at the hub.

const EnemyCtl = preload("res://scripts/enemy_ctl.gd")
const Sprites = preload("res://scripts/sprites.gd")

var ctl: EnemyCtl
var _phase := 0.0          # walk-cycle distance
var squish := 0.0          # seconds since death (0 while alive)


func setup(c: EnemyCtl) -> void:
	ctl = c
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sync()


func _physics_process(dt: float) -> void:
	_phase += absf(ctl.body.vel.dot(ctl.body.right_axis())) * dt
	if not ctl.alive:
		squish += dt
		if squish > 0.5:
			queue_free()
			return
	_sync()


func _sync() -> void:
	position = ctl.body.pos
	rotation = ctl.body.up_axis().angle() + PI / 2.0
	queue_redraw()


func _draw() -> void:
	var sc := Sprites.SCALE
	if ctl.stationary:
		draw_texture_rect(Sprites.sentry(), Rect2(-5.5 * sc, -5.5 * sc, 11.0 * sc, 11.0 * sc), false)
		return
	var frame := "a" if int(_phase / 12.0) % 2 == 0 else "b"
	var tex := Sprites.walker(frame)
	var flat := clampf(squish / 0.12, 0.0, 1.0)         # 0 = full height, 1 = squashed
	# squash by scaling the sprite's height toward the floor
	var h := 11.0 * sc * (1.0 - 0.6 * flat)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(-ctl.dir, 1.0))
	draw_texture_rect(tex, Rect2(-5.5 * sc, ctl.body.half.y - h, 11.0 * sc, h), false)
	draw_set_transform(Vector2.ZERO)
