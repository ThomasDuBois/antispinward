extends Node2D
## Scene-side wrapper for the player: reads input, ticks PlayerCtl, and draws a block character whose
## "up" always points at the hub.

const PolarGrid = preload("res://scripts/polar_grid.gd")
const SpinBody = preload("res://scripts/spin_body.gd")
const PlayerCtl = preload("res://scripts/player_ctl.gd")
const Sprites = preload("res://scripts/sprites.gd")
const Intent = preload("res://scripts/intent.gd")

var ctl: PlayerCtl
var spawn := Vector2.ZERO
var controls_locked := false       # the player is working a launcher: the keys are not the body's (see Entities)
var hurt_flash := 0.0              # seconds of red flash after a hard landing


func setup(grid: PolarGrid) -> void:
	spawn = grid.spawn
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	# Minimap marker: huge in world units, visible only on the minimap (visibility layer 2).
	for spec in [[300.0, Color(0, 0, 0)], [210.0, Color(1.0, 0.25, 0.2)]]:
		var pts := PackedVector2Array()
		for k in 24:
			pts.append(Vector2.from_angle(TAU * k / 24.0) * spec[0])
		var dot := Polygon2D.new()
		dot.polygon = pts
		dot.color = spec[1]
		dot.visibility_layer = 2
		add_child(dot)
	ctl = PlayerCtl.new(SpinBody.new(grid, spawn), Powers.abilities)
	_sync()


func respawn(p: Vector2) -> void:
	ctl.body.pos = p
	ctl.body.vel = Vector2.ZERO
	ctl.climbing = false
	ctl.jumping = false
	if ctl.rope != null:
		ctl.rope.release()
		ctl.rope = null
	ctl.body.half_scale_x = 1.0
	_sync()


func reset() -> void:
	ctl.body.pos = spawn
	ctl.body.vel = Vector2.ZERO
	ctl.climbing = false
	ctl.body.half_scale_x = 1.0
	_sync()


func _physics_process(dt: float) -> void:
	var it := Intent.new()
	if not Game.input_locked and not controls_locked:
		it.move = Vector2(Input.get_axis("move_left", "move_right"), Input.get_axis("climb_down", "climb_up"))
		it.jump_pressed = Input.is_action_just_pressed("jump")
		it.jump_held = Input.is_action_pressed("jump")
		it.run = Input.is_action_pressed("run")
		it.fire = Input.is_action_pressed("fire")
		it.micro = Input.is_action_pressed("micro")
	ctl.tick_intent(dt, it, Spin.omega_prev, Spin.omega)
	_sync()


func _sync() -> void:
	position = ctl.body.pos
	rotation = ctl.body.up_axis().angle() + PI / 2.0
	queue_redraw()


# ---- drawing: NES/SNES-style astronaut --------------------------------------------------------
# The body is a 12x22 art-pixel sprite facing right, drawn at Sprites.SCALE; arms are drawn on top as
# little pixel rects so one body sprite serves every pose.

const SUIT := Color("f2f4f8")
const SUIT_SHADE := Color("b9c1d0")
const OUTLINE := Color("1b2233")
const GLOVE := Color("f08a24")

var _phase := 0.0          # walk-cycle distance accumulator


func _process(dt: float) -> void:
	hurt_flash = maxf(hurt_flash - dt, 0.0)
	if hurt_flash > 0.0:
		self_modulate = Color(1.0, 0.45, 0.45) if int(hurt_flash * 20.0) % 2 == 0 else Color(1, 1, 1)
	else:
		self_modulate = Color(1, 1, 1)
	var b := ctl.body
	if ctl.climbing:
		_phase += absf(b.vel.dot(b.up_axis())) * dt
	elif b.on_floor:
		_phase += absf(b.vel.dot(b.right_axis())) * dt


func _legs() -> String:
	var b := ctl.body
	if ctl.climbing:
		return "runa" if int(_phase / 14.0) % 2 == 0 else "runb"
	if not b.on_floor:
		return "jump" if b.vel.dot(b.up_axis()) > 0.0 else "idle"
	if absf(b.vel.dot(b.right_axis())) < 25.0:
		return "idle"
	return "runa" if int(_phase / 18.0) % 2 == 0 else "runb"


## One art-pixel rectangle in sprite coordinates (col/row from the sprite's top-left corner).
func _px(col: float, row: float, w: float, h: float, color: Color) -> void:
	var s := Sprites.SCALE
	draw_rect(Rect2((col - 6.0) * s, (row - 11.0) * s, w * s, h * s), color)


func _limb(c0: float, r0: float, c1: float, r1: float, glove_end_top := false) -> void:
	_px(c0 - 1, r0 - 1, c1 - c0 + 3, r1 - r0 + 3, OUTLINE)
	_px(c0, r0, c1 - c0 + 1, r1 - r0 + 1, SUIT)
	_px(c0, r0 + (r1 - r0) * 0.5, c1 - c0 + 1, (r1 - r0 + 1) * 0.5, SUIT_SHADE)
	if glove_end_top:
		_px(c0, r0, c1 - c0 + 1, 2, GLOVE)


func _draw() -> void:
	var b := ctl.body
	var legs := _legs()
	var tex := Sprites.player(legs)
	var s := Sprites.SCALE
	# the body turns to the surface it stands on or lies against (the camera does not turn): about its feet on a floor, its centre on a wall
	var tilt: float = ctl.tilt
	var pivot := Vector2(0.0, b.half.y) if absf(tilt) < 1.0 else Vector2.ZERO          # about the feet, or about the centre when lying on a wall
	# on a slope the upright box rests on its low corner, so its middle is hx sin(tilt) off the surface: draw the body down onto it
	var gap := b.eff_half_x() * sin(absf(tilt)) if absf(tilt) < 1.0 else 0.0
	var shift := Vector2(0.0, ctl.legs.x + gap).rotated(ctl.tilt) if not ctl.sliding else Vector2.ZERO       # the legs' compression: the head bobs 2-3 %
	if ctl.sliding:
		# stumbled: lying on the back, feet first (toward the way it is moving), a little lower so it lies on the surface
		var dir := signf(b.vel.dot(b.right_axis()))
		tilt += -PI / 2.0 * (dir if dir != 0.0 else ctl.facing)
		pivot = Vector2.ZERO
		shift = Vector2(0.0, b.half.y - b.half.x).rotated(ctl.tilt)
	draw_set_transform(shift + pivot - pivot.rotated(tilt), tilt, Vector2(ctl.facing, 1.0))
	var bob := 0.0
	if legs == "runa" and b.on_floor and not ctl.climbing:
		bob = 0.0
	elif (legs == "runb") and b.on_floor and not ctl.climbing:
		bob = -s * 0.5
	draw_texture_rect(tex, Rect2(-6.0 * s, -11.0 * s + bob, 12.0 * s, 22.0 * s), false)
	# arms
	if ctl.carried != null:
		_limb(10, -4, 11, 10, true)                       # both hands up, holding the crate
	elif ctl.throw_flash > 0.0:
		_limb(9, 9, 14, 10, false)                        # arm thrown forward
	elif ctl.climbing:
		if int(_phase / 14.0) % 2 == 0:
			_limb(10, 0, 11, 10, true)
		else:
			_limb(10, 4, 11, 12, true)
	elif not b.on_floor:
		_limb(10, 4, 11, 11, true)                        # arm raised in the air
	elif legs == "runa":
		_limb(9, 10, 11, 12)                              # swinging forward
	elif legs == "runb":
		_limb(4, 11, 6, 14)                               # swinging back
	else:
		_limb(7, 10, 8, 14)                               # resting at the side
	draw_set_transform(Vector2.ZERO)
	if ctl.micro_on:
		# the micro-jump: an arrow along the aim (y up on the screen = -y here), as long as the charge, with a bar of how much of a full jump it is
		var d := Vector2(ctl.micro_aim().x, -ctl.micro_aim().y)
		var tip := d * (14.0 + 90.0 * ctl.micro_charge)
		var col := Color(0.5, 1.0, 0.7)
		draw_line(d * 14.0, tip, col, 3.0)
		draw_line(tip, tip - d.rotated(0.5) * 9.0, col, 3.0)
		draw_line(tip, tip - d.rotated(-0.5) * 9.0, col, 3.0)
		draw_string(ThemeDB.fallback_font, tip + Vector2(8.0, 4.0), "%d%%" % int(round(ctl.micro_charge * 100.0)), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, col)
	for a in ctl.abilities:
		if a.active():
			a.draw_on(self, ctl)
