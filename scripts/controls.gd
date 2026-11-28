extends Node
## Registers input actions in code (keyboard + gamepad both always active).
##
##   move: A/D or arrows, left stick, d-pad        climb: W/S, stick up/down
##   run: hold Shift / X button    jump: Space / A button                         camera toggle: C / Y button
##   spin: hold =/- (or +/- on keypad), LB/RB       gravity presets: 0-9 (handled in World)
##   micro-jump: hold Ctrl (aim with the direction keys; the longer you hold, the bigger the jump), release to jump
##   fire the blaster: hold X / right trigger (aims like a throw; also thrusts you in low gravity)
##   grab: F / B button (pick up, or throw if carrying; Down+F on the ground puts it down)
##   put down: G / left-stick click
##   debug split screen (station-locked | inertial): F3
##   pause menu: Esc / Start button    explain-the-physics mode: P (then J/K/L, comma/period, Tab, arrows; see physics_mode.gd)
##   zoom: Q/E or mouse wheel                       reset: R / Back button


func _ready() -> void:
	_add("move_left", [KEY_A, KEY_LEFT], [JOY_BUTTON_DPAD_LEFT], [[JOY_AXIS_LEFT_X, -1.0]])
	_add("move_right", [KEY_D, KEY_RIGHT], [JOY_BUTTON_DPAD_RIGHT], [[JOY_AXIS_LEFT_X, 1.0]])
	_add("climb_up", [KEY_W, KEY_UP], [JOY_BUTTON_DPAD_UP], [[JOY_AXIS_LEFT_Y, -1.0]])
	_add("climb_down", [KEY_S, KEY_DOWN], [JOY_BUTTON_DPAD_DOWN], [[JOY_AXIS_LEFT_Y, 1.0]])
	_add("jump", [KEY_SPACE], [JOY_BUTTON_A], [])
	_add("cam_toggle", [KEY_C], [JOY_BUTTON_Y], [])
	_add("spin_up", [KEY_EQUAL, KEY_KP_ADD], [JOY_BUTTON_RIGHT_SHOULDER], [])
	_add("spin_down", [KEY_MINUS, KEY_KP_SUBTRACT], [JOY_BUTTON_LEFT_SHOULDER], [])
	_add("zoom_in", [KEY_E], [], [[JOY_AXIS_RIGHT_Y, -1.0]])
	_add("zoom_out", [KEY_Q], [], [[JOY_AXIS_RIGHT_Y, 1.0]])
	_add("run", [KEY_SHIFT], [JOY_BUTTON_X], [])
	_add("micro", [KEY_CTRL], [JOY_BUTTON_RIGHT_STICK], [])
	_add("fire", [KEY_X], [], [[JOY_AXIS_TRIGGER_RIGHT, 1.0]])
	_add("grab", [KEY_F], [JOY_BUTTON_B], [])
	_add("put_down", [KEY_G], [JOY_BUTTON_LEFT_STICK], [])
	_add("pause", [KEY_ESCAPE], [JOY_BUTTON_START], [])
	_add("physics_mode", [KEY_P], [], [])
	_add("split_view", [KEY_F3], [], [])
	_add("reset", [KEY_R], [JOY_BUTTON_BACK], [])


func _add(action: String, keys: Array, buttons: Array, axes: Array) -> void:
	if not InputMap.has_action(action):
		InputMap.add_action(action, 0.3)
	for k in keys:
		var e := InputEventKey.new()
		e.physical_keycode = k
		InputMap.action_add_event(action, e)
	for b in buttons:
		var e := InputEventJoypadButton.new()
		e.button_index = b
		InputMap.action_add_event(action, e)
	for a in axes:
		var e := InputEventJoypadMotion.new()
		e.axis = a[0]
		e.axis_value = a[1]
		InputMap.action_add_event(action, e)
