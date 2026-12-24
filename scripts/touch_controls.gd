extends Control
## The on-screen controls for touch devices (see Shell.gd): a stick, buttons, and a few small extras, drawn
## on two panels (the left and right strips, or the two halves of the bottom strip). It speaks the same
## input actions as the keyboard and gamepad (Controls), so nothing else in the game knows about it.
##
##   left panel:   stick (move, climb);  zoom -/+, camera;  LOW/NORM/HIGH gravity (with the spin-control power)
##   In a menu (the game is paused) the stick moves the focus and JUMP turns into OK.
##   right panel:  JUMP, GRAB, RUN, FIRE (the last two only once owned);  MICRO, PUT, MENU;  SPIN -/+ (full spin control)
## Each finger is tracked on its own, so the stick and any buttons work at the same time.

const BuildId = preload("res://scripts/build_id.gd")
const MOUSE_FINGER := 1000
const UI_ACTIONS := ["ui_left", "ui_right", "ui_up", "ui_down"]

var _left := Rect2()
var _right := Rect2()
var _items: Array = []              # dictionaries: kind ("stick" / "btn" / "key"), label, c (centre), r (radius), what, show (Callable or null)
var _fingers := {}                  # finger index -> item
var _sent := {}                     # action -> strength last sent
var _stick_v := Vector2.ZERO        # the stick's offset, -1..1 (screen axes)


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS             # the menu pauses the game; the controls must keep working
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func set_strips(left: Rect2, right: Rect2) -> void:
	_left = left
	_right = right
	_release_all()
	_build()


# ---- layout ------------------------------------------------------------------------------------

func _build() -> void:
	_items.clear()
	var g := _pad_geometry(_left)
	var row1: float = g["row1"]
	var row2: float = g["row2"]
	var rb: float = g["rb"]
	var x: Array = g["cols"]
	_items.append({"kind": "stick", "c": g["c"], "r": g["rs"], "what": "", "label": ""})
	_add_btn("-", Vector2(x[0], row1), rb, "zoom_out")
	_add_btn("+", Vector2(x[1], row1), rb, "zoom_in")
	_add_btn("CAM", Vector2(x[2], row1), rb, "cam_toggle")
	var spin := func() -> bool: return Powers.has(Powers.SPIN_CONTROL)
	_add_key("LOW", Vector2(x[0], row2), rb, 0, spin)
	_add_key("NORM", Vector2(x[1], row2), rb, 1, spin)
	_add_key("HIGH", Vector2(x[2], row2), rb, 2, spin)

	g = _pad_geometry(_right)
	row1 = g["row1"]
	row2 = g["row2"]
	rb = g["rb"]
	x = g["cols"]
	var c: Vector2 = g["c"]
	var d: float = g["rs"] * 0.62
	var rbig: float = g["rs"] * 0.4
	_add_btn("JUMP", c + Vector2(d, 0), rbig, "jump", null, true)
	_add_btn("GRAB", c + Vector2(0, d), rbig, "grab", null, true)
	_add_btn("RUN", c + Vector2(-d, 0), rbig, "run", func() -> bool: return Powers.has(Powers.RUN), true)
	_add_btn("FIRE", c + Vector2(0, -d), rbig, "fire", func() -> bool: return Powers.has(Powers.BLASTER), true)
	_add_btn("MICRO", Vector2(x[0], row1), rb, "micro")
	_add_btn("PUT", Vector2(x[1], row1), rb, "put_down")
	_add_btn("MENU", Vector2(x[2], row1), rb, "pause")
	var full := func() -> bool:
		var sc = Powers.get_ability(Powers.SPIN_CONTROL)
		return sc != null and sc.active() and sc.mode() == "full"
	_add_btn("SPIN-", Vector2(x[0], row2), rb, "spin_down", full)
	_add_btn("SPIN+", Vector2(x[1], row2), rb, "spin_up", full)


## Where things go on one panel: the stick (or the button diamond) at the bottom, rows of small buttons above it.
func _pad_geometry(r: Rect2) -> Dictionary:
	var rs := minf(0.38 * r.size.x, 0.27 * r.size.y)
	var rb := minf(0.1 * r.size.x, 0.075 * r.size.y)
	var row1 := r.position.y + rb * 1.5
	return {
		"rs": rs, "rb": rb, "row1": row1, "row2": row1 + rb * 2.4,
		"c": Vector2(r.position.x + r.size.x / 2.0, r.end.y - rs - 0.05 * r.size.y),
		"cols": [r.position.x + r.size.x / 6.0, r.position.x + r.size.x / 2.0, r.position.x + r.size.x * 5.0 / 6.0],
	}


func _add_btn(label: String, c: Vector2, r: float, action: String, show = null, big := false) -> void:
	_items.append({"kind": "btn", "label": label, "c": c, "r": r, "what": action, "show": show, "big": big})


## A gravity preset: key 1/2/3 with the three-way spin control, 2/5/8 (gravity k/5) with the full one (SpinControl reads keys).
func _add_key(label: String, c: Vector2, r: float, slot: int, show) -> void:
	_items.append({"kind": "key", "label": label, "c": c, "r": r, "what": slot, "show": show, "big": false})


func _shown(it: Dictionary) -> bool:
	return it.get("show") == null or it["show"].call()


# ---- touches -----------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		_touch(event.index, event.position, event.pressed)
	elif event is InputEventScreenDrag:
		_drag(event.index, event.position)
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.device != InputEvent.DEVICE_ID_EMULATION:
		_touch(MOUSE_FINGER, event.position, event.pressed)          # (a mouse, to try this on a desktop)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION and _fingers.has(MOUSE_FINGER):
		_drag(MOUSE_FINGER, event.position)


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT or what == NOTIFICATION_WM_WINDOW_FOCUS_OUT:
		_release_all()


func _touch(finger: int, pos: Vector2, pressed: bool) -> void:
	if not pressed:
		if _fingers.has(finger):
			_let_go(_fingers[finger])
			_fingers.erase(finger)
		return
	if _fingers.has(finger):
		return
	var best = null
	var best_d := INF
	for it in _items:
		if not _shown(it) or _fingers.values().has(it):
			continue
		var reach: float = it["r"] * (1.5 if it["kind"] == "stick" else 1.25)
		var dist: float = pos.distance_to(it["c"])
		if dist <= reach and dist < best_d:
			best = it
			best_d = dist
	if best != null:
		_fingers[finger] = best
		_press(best)
		_drag(finger, pos)
		get_viewport().set_input_as_handled()


func _drag(finger: int, pos: Vector2) -> void:
	var it = _fingers.get(finger)
	if it == null or it["kind"] != "stick":
		return
	var v: Vector2 = (pos - it["c"]) / it["r"]
	_stick_v = v.limit_length(1.0)
	var len := _stick_v.length()
	var out := Vector2.ZERO
	if len > 0.15:
		out = _stick_v / len * minf((len - 0.15) / 0.7, 1.0)          # a dead centre, full tilt a little before the rim
	if get_tree().paused:                                           # a menu is open: the stick moves the focus (one step per flick)
		for a in ["move_right", "move_left", "climb_down", "climb_up"]:
			_send(a, 0.0)
		_send("ui_right", 1.0 if out.x > 0.5 else 0.0)
		_send("ui_left", 1.0 if out.x < -0.5 else 0.0)
		_send("ui_down", 1.0 if out.y > 0.5 else 0.0)
		_send("ui_up", 1.0 if out.y < -0.5 else 0.0)
		return
	for a in UI_ACTIONS:
		_send(a, 0.0)
	_send("move_right", maxf(out.x, 0.0))
	_send("move_left", maxf(-out.x, 0.0))
	_send("climb_down", maxf(out.y, 0.0))
	_send("climb_up", maxf(-out.y, 0.0))


func _press(it: Dictionary) -> void:
	if it["kind"] == "btn":
		it["sent"] = "ui_accept" if it["what"] == "jump" and get_tree().paused else it["what"]       # in a menu, JUMP is OK (Enter)
		_send(it["sent"], 1.0)
	elif it["kind"] == "key":
		_key(_preset_key(it["what"]), true)
		it["sent_key"] = _preset_key(it["what"])


func _let_go(it: Dictionary) -> void:
	match it["kind"]:
		"btn":
			_send(it.get("sent", it["what"]), 0.0)
		"key":
			_key(it.get("sent_key", KEY_NONE), false)
		"stick":
			_stick_v = Vector2.ZERO
			for a in ["move_left", "move_right", "climb_up", "climb_down"] + UI_ACTIONS:
				_send(a, 0.0)


func _release_all() -> void:
	for f in _fingers.keys():
		_let_go(_fingers[f])
	_fingers.clear()
	for a in _sent.keys():
		_send(a, 0.0)


func _preset_key(slot: int) -> int:
	var sc = Powers.get_ability(Powers.SPIN_CONTROL)
	if sc != null and sc.mode() == "full":
		return [KEY_2, KEY_5, KEY_8][slot]
	return [KEY_1, KEY_2, KEY_3][slot]


## Send an action as a real input event (so "just pressed" and event handlers see it), only when it changes.
func _send(action: String, strength: float) -> void:
	var old: float = _sent.get(action, 0.0)
	if absf(old - strength) < 0.02:
		return
	_sent[action] = strength
	var e := InputEventAction.new()
	e.action = action
	e.pressed = strength > 0.0
	e.strength = strength
	Input.parse_input_event(e)


func _key(code: int, pressed: bool) -> void:
	if code == KEY_NONE:
		return
	var e := InputEventKey.new()
	e.physical_keycode = code as Key
	e.keycode = code as Key
	e.pressed = pressed
	Input.parse_input_event(e)


# ---- drawing -----------------------------------------------------------------------------------

const PANEL := Color(0.055, 0.065, 0.095)
const FACE := Color(0.16, 0.19, 0.27)
const FACE_DOWN := Color(0.36, 0.42, 0.6)
const EDGE := Color(0.5, 0.56, 0.72)
const TEXT := Color(0.88, 0.92, 1.0)


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	draw_rect(_left, PANEL)
	draw_rect(_right, PANEL)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(_left.position.x + 6.0, _left.end.y - 6.0), "build " + BuildId.ID, HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Color(0.4, 0.45, 0.55))
	var down := _fingers.values()
	for it in _items:
		if not _shown(it):
			continue
		var c: Vector2 = it["c"]
		var r: float = it["r"]
		if it["kind"] == "stick":
			draw_circle(c, r, FACE)
			draw_arc(c, r, 0.0, TAU, 48, EDGE, 3.0, true)
			draw_circle(c + _stick_v * r * 0.6, r * 0.42, FACE_DOWN if down.has(it) else EDGE)
			continue
		draw_circle(c, r, FACE_DOWN if down.has(it) else FACE)
		draw_arc(c, r, 0.0, TAU, 32, EDGE, 2.0, true)
		var fs := int(r * (0.5 if it.get("big", false) else 0.52))
		var label: String = "OK" if it["what"] == "jump" and get_tree().paused else it["label"]
		var w := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, c + Vector2(-w / 2.0, fs * 0.35), label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, TEXT)
