extends "res://scripts/abilities/ability.gd"
## Suit thrusters: a weak continuous push in the held direction (8 ways) while off the ground.
## Base force is 75% of the ORIGINAL blaster's thrust (mass 0.025, 800 dv, 6/s = 120) = 90 px/s^2,
## fixed regardless of how the blaster is retuned. It spends `capacity` seconds of charge; running dry
## locks it out until the charge is full again; the charge refills at `recharge` s per s.
## Level numbers past the first are placeholders to play with.

const BASE_ACCEL := 0.75 * 0.025 * 800.0 * 6.0

var charge := 3.0               # seconds of thrust left
var locked := false             # emptied: unusable until fully recharged
var infinite := false           # dev override: always fully charged
var dir := Vector2.ZERO         # direction pushed this tick (zero = off), for drawing


func _init() -> void:
	id = "thrusters"
	title = "Suit thrusters"
	desc = "Hold a direction in mid-air to thrust that way; limited charge"
	tutorial = "You found the SUIT THRUSTERS.\n\nIn mid-air, hold an arrow key (or WASD, or the stick) and the suit pushes you that way, in any of eight directions. " \
		+ "Use it to correct a jump: lean toward the platform you are heading for, and hold up as you fall to stretch the jump.\n\n" \
		+ "You have 3 seconds of charge (shown under the status text). Run it dry and the thrusters lock until they have fully " \
		+ "recharged, which takes 12 seconds. They recharge whenever you are standing, walking or climbing, so spend a little, land, and rest.\n\n" \
		+ "At the rim the push is gentle next to gravity (90 against about 1300 px/s^2): it stretches a jump by a little, it does not fly you. " \
		+ "Higher up, where the spin's gravity is weaker, it counts for much more."
	stats = [
		{"force": 1.0, "capacity": 3.0, "recharge": 0.25},
		{"force": 1.25, "capacity": 4.0},
		{"force": 1.5, "capacity": 5.0, "recharge": 0.33},
	]


func capacity() -> float:
	return maxf(stat("capacity", 3.0), 0.01)


func accel() -> float:
	return BASE_ACCEL * stat("force", 1.0)


func pre_move(ctl, intent, dt: float) -> void:
	dir = Vector2.ZERO
	var held: Vector2 = intent.dir8()
	if intent.fire:
		pass                                  # the blaster is firing: the suit thrusters are off (no thrust, no recharge) until the trigger is released
	elif not locked and held != Vector2.ZERO and not ctl.body.on_floor and not ctl.climbing and charge > 0.0:
		var d: Vector2 = (ctl.body.right_axis() * held.x + ctl.body.up_axis() * held.y).normalized()
		ctl.body.vel += d * accel() * ctl.accel_scale() * dt
		dir = d
		ctl.jumping = false                   # thrusting up must not be cancelled by a jump release
		if not infinite:
			charge = maxf(charge - dt, 0.0)
		if charge <= 0.0:
			locked = true
	else:
		charge = minf(charge + dt * stat("recharge", 0.25), capacity())
	if infinite:
		charge = capacity()
		locked = false
	charge = minf(charge, capacity())
	if locked and charge >= capacity():
		locked = false


func hud_line() -> String:
	var cells := int(round(10.0 * charge / capacity()))
	return "Thrusters [%s%s] %.1f/%.1f s %s   (hold arrows in mid-air)" % ["#".repeat(cells), ".".repeat(10 - cells),
		charge, capacity(), "RECHARGING - locked" if locked else ("(always charged: dev)" if infinite else "")]


func draw_on(canvas: CanvasItem, ctl) -> void:
	if dir == Vector2.ZERO:
		return
	var b = ctl.body
	var local := Vector2(dir.dot(b.right_axis()), -dir.dot(b.up_axis()))
	var flick := 0.7 + 0.3 * sin(Time.get_ticks_msec() * 0.06)
	var base := -local * 13.0
	var side := Vector2(-local.y, local.x) * 2.5
	canvas.draw_colored_polygon(PackedVector2Array([base + side, base - side, base - local * 9.0 * flick]), Color(1.0, 0.6, 0.15))
	canvas.draw_colored_polygon(PackedVector2Array([base + side * 0.5, base - side * 0.5, base - local * 4.5 * flick]), Color(1.0, 0.95, 0.7))
