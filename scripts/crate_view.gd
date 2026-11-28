extends Node2D
## Draws one crate (pixel art), oriented with "up" toward the hub.

const CrateCtl = preload("res://scripts/crate_ctl.gd")
const Sprites = preload("res://scripts/sprites.gd")

var ctl: CrateCtl


func setup(c: CrateCtl) -> void:
	ctl = c
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sync()


func _physics_process(_dt: float) -> void:
	_sync()


func _sync() -> void:
	visible = not ctl.dead
	position = ctl.body.pos
	rotation = ctl.body.up_axis().angle() + PI / 2.0
	queue_redraw()


func _draw() -> void:
	var s := Sprites.SCALE
	var k: float = ctl.body.half.x / 10.0                   # heavier crates are bigger and darker
	draw_texture_rect(Sprites.crate(), Rect2(-5.0 * s * k, -5.0 * s * k, 10.0 * s * k, 10.0 * s * k), false, Color.WHITE.lerp(Color(0.55, 0.5, 0.5), clampf((k - 1.0), 0.0, 1.0)))
