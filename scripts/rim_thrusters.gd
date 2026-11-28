extends Node2D
## The six thrusters on the station's rim. Each is mounted on the hull and swivels its nozzle.
##   - Speeding the spin up or down: all six swing to fire along the tangent, in unison (during the red-light
##     warning they move into position first), then fire for as long as the spin is changing.
##   - Translating the station (a later power): only the two or three facing away from the push fire, aimed
##     so the exhaust goes the opposite way, with thrusts balanced for zero torque (ThrusterAlloc).
##   - Otherwise they rest pointing outward and look like decoration.
## Drawn in the station frame, so it turns with the station.

const ThrusterAlloc = preload("res://scripts/thruster_alloc.gd")

const COUNT := 6
const SWIVEL_RATE := 2.5            # rad/s
const SIZE := 2.6                   # drawing scale: the ring is huge, the thrusters must read from afar
const FLAME_LENGTH := 260.0 * SIZE

var radius := 2000.0
var angles: Array = []              # polar angle of each thruster in the station frame
var nozzle: Array = []              # current exhaust direction angle (station frame) of each
var fire: Array = []                # 0..1 how hard each is firing
var demo_translation := Vector2.ZERO    # dev: pretend the station is being pushed this way (station frame)


func setup(outer_radius: float) -> void:
	radius = outer_radius
	for i in COUNT:
		angles.append(TAU * i / COUNT)
		nozzle.append(angles[i])
		fire.append(0.0)


## What each thruster should do right now: [exhaust direction angle, strength 0..1].
func targets(spin_dir: int, firing: bool) -> Array:
	var out: Array = []
	var w: Array = []
	if demo_translation != Vector2.ZERO:
		w = ThrusterAlloc.translation(angles, demo_translation)
	for i in COUNT:
		var rest: float = angles[i]
		if demo_translation != Vector2.ZERO:
			var act: float = w[i] * COUNT / 2.0            # an even split of 2-3 thrusters reads as ~1
			if act > 0.0:
				out.append([(-demo_translation).angle(), clampf(act, 0.0, 1.0)])
			else:
				out.append([rest, 0.0])
		elif spin_dir != 0:
			# speeding up pushes the rim forward (+tangent), so the exhaust goes backward (-tangent)
			var t := Vector2.from_angle(angles[i] + PI / 2.0)
			out.append([(-t * spin_dir).angle(), 1.0 if firing else 0.0])
		else:
			out.append([rest, 0.0])
	return out


func _process(dt: float) -> void:
	var spin: Node = get_node("/root/Spin")
	var firing: bool = absf(spin.alpha) > 1e-4
	var dir: int = int(signf(spin.alpha)) if firing else spin.pending_direction()
	var tg := targets(dir, firing)
	for i in COUNT:
		# a nozzle never turns toward the station: it swivels within 90 degrees of straight out, and goes the long way round through "out"
		var off: float = wrapf(float(tg[i][0]) - float(angles[i]), -PI, PI)
		off = clampf(off, -0.5 * PI, 0.5 * PI)
		var cur: float = clampf(wrapf(float(nozzle[i]) - float(angles[i]), -PI, PI), -0.5 * PI, 0.5 * PI)
		nozzle[i] = float(angles[i]) + move_toward(cur, off, SWIVEL_RATE * dt)
		fire[i] = move_toward(fire[i], tg[i][1], 6.0 * dt)
	queue_redraw()


func _draw() -> void:
	var t := Time.get_ticks_msec() / 1000.0
	for i in COUNT:
		var p := Vector2.from_angle(angles[i]) * (radius + 4.0)
		var out_dir := Vector2.from_angle(angles[i])
		# fixed mount on the hull
		draw_set_transform(p, angles[i] - PI / 2.0, Vector2.ONE * SIZE)
		draw_rect(Rect2(-34, -4, 68, 26), Color(0.30, 0.33, 0.40))
		draw_rect(Rect2(-34, -4, 68, 5), Color(0.55, 0.60, 0.70))
		draw_circle(Vector2(0, 14), 17.0, Color(0.18, 0.2, 0.26))
		# the swivelling nozzle, from the pivot outward along the exhaust direction
		draw_set_transform(p + out_dir * 18.0 * SIZE, nozzle[i] + PI / 2.0, Vector2.ONE * SIZE)
		draw_colored_polygon(PackedVector2Array([Vector2(-9, 0), Vector2(9, 0), Vector2(17, -48), Vector2(-17, -48)]), Color(0.62, 0.66, 0.74))
		draw_colored_polygon(PackedVector2Array([Vector2(-5, -6), Vector2(5, -6), Vector2(11, -46), Vector2(-11, -46)]), Color(0.28, 0.30, 0.36))
		draw_circle(Vector2.ZERO, 10.0, Color(0.75, 0.78, 0.85))
		var f: float = fire[i]
		if f > 0.02:
			var flick := 0.85 + 0.15 * sin(t * 40.0 + i * 2.0)
			var len := FLAME_LENGTH / SIZE * f * flick
			draw_colored_polygon(PackedVector2Array([Vector2(-14 * f, -48), Vector2(14 * f, -48), Vector2(0, -48 - len)]), Color(1.0, 0.55, 0.15, 0.9))
			draw_colored_polygon(PackedVector2Array([Vector2(-7 * f, -48), Vector2(7 * f, -48), Vector2(0, -48 - len * 0.6)]), Color(1.0, 0.95, 0.7))
	draw_set_transform(Vector2.ZERO)
