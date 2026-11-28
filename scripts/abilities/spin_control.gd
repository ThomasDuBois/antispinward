extends "res://scripts/abilities/ability.gd"
## Station speed control (a world-side power).
##   Level 1 ("three"): three options only, keys 1 / 2 / 3 = LOW (gravity 2/5), NORMAL (5/5), HIGH (8/5).
##   Level 2 ("full", and in dev mode): presets 0-9 (gravity k/5) and = / - to nudge the spin.
## Planned further levels: a full-stop button, reverse, and translational acceleration of the whole station.
## Uses the Spin autoload through the world's tree so this script compiles without it (headless tests).

const NUDGE_RATE := 0.25        # rad/s of target spin per second while +/- is held
const THREE := {KEY_1: 2, KEY_2: 5, KEY_3: 8}


func _init() -> void:
	id = "spin_control"
	title = "Station speed control"
	desc = "1/2/3: low, normal, high gravity"
	stats = [{"mode": "three"}, {"mode": "full"}]
	tutorial = "You found STATION SPEED CONTROL.\n\nThe station's spin makes the gravity you stand in, and you have learned what it does to a jump: " \
		+ "low gravity throws you high and far, high gravity keeps you low and short.\n\nPress 1 for LOW gravity, 2 for NORMAL and 3 for HIGH. " \
		+ "A change warns you first with a pulsing red light, then builds up slowly, and the six thrusters on the rim fire to turn the station faster or slower. " \
		+ "While the spin changes, everything is shoved sideways (the Euler force).\n\nThe floor plates you met do the same thing: blue = low, grey = normal, red = high."


## "three" or "full": dev mode gets everything.
func mode() -> String:
	return "full" if forced or level >= 2 else "three"


func keys_hint() -> String:
	return "1 low  2 normal  3 high" if mode() == "three" else "0-9 gravity presets, hold =/- to change"


func world_input(world: Node, event: InputEvent) -> void:
	if world.grid.spin_fine > 0.0:
		return                                  # (the drift room has its own fine control, see Entities)
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var spin: Node = world.get_node("/root/Spin")
	var k: int = event.physical_keycode
	if mode() == "three":
		if THREE.has(k):
			spin.set_gravity_preset(THREE[k])
	elif k >= KEY_0 and k <= KEY_9:
		spin.set_gravity_preset(k - KEY_0)
	elif k >= KEY_KP_0 and k <= KEY_KP_9:
		spin.set_gravity_preset(k - KEY_KP_0)


func world_tick(world: Node, dt: float) -> void:
	if world.grid.spin_fine > 0.0:
		return
	if mode() != "full":
		return
	var nudge := Input.get_axis("spin_down", "spin_up")
	if nudge != 0.0:
		world.get_node("/root/Spin").nudge(nudge * NUDGE_RATE * dt)
