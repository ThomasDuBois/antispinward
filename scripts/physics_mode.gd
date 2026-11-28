extends Node2D
## "Explain the physics" mode (press P). The game is paused and you control time:
##
##   J / K / L        slower-backward / stop / faster-forward: each press moves the speed ONE notch along
##                    -4x -2x -1x -1/2 -1/4 | stop | 1/4 1/2 1x 2x 4x (the speed never changes any other way,
##                    except playback stops when it reaches the start or the end of the recording)
##   , and .          step back / forward 0.1 s    (Shift: one physics tick, Ctrl: one second); playback is unaffected
##   Home / End       jump to the oldest recorded moment / to the moment you paused
##   time line        along the bottom: the entry point is marked; drag the playhead or click to jump; the
##                    three buttons on its left are J / K / L
##   Enter            resume the game from the moment on screen (the future you rewound is dropped)
##   P or Esc         leave, back to where you paused
##   C                camera: STATION-LOCKED <-> INERTIAL. The trajectories change frame with it.
##   Tab              what the camera follows: the player, each object in flight, or a fixed point
##                    (in the inertial view a fixed point does not move, however the station turns)
##   F                force arrows on the player (they depend on the camera frame: station = fictitious + real
##                    forces, inertial = real forces only; see force_arrows.gd); hover one
##                    with the mouse for what it is and its numbers right now
##   arrow keys       pan;   mouse wheel / Q / E   zoom
##
## Every object in flight gets its path drawn: the recorded path behind it (dashed) and the predicted path
## ahead (solid), with a dot every half second. In the INERTIAL frame a body that nothing pushes moves in a
## straight line; in the STATION frame the same path is a curve, only because the frame turns under it.
## Time travel backward is a recording (History), so thrusters, blasters and bumps are shown as they happened;
## the prediction ahead assumes no further pushes. Past the end of the recording, playing forward just runs the
## game with the player's controls off.

const History = preload("res://scripts/history.gd")
const Trajectory = preload("res://scripts/trajectory.gd")
const SpinBody = preload("res://scripts/spin_body.gd")

const TPS := History.TICKS_PER_SECOND
const SPEEDS := [0.0, 0.25, 0.5, 1.0, 2.0, 4.0]       # play speed by notch (sign = direction)
const Timeline = preload("res://scripts/timeline_bar.gd")
const ForceArrows = preload("res://scripts/force_arrows.gd")
const ARROW_SCALE := 0.09          # screen px per px/s^2 of acceleration
const ARROW_MAX := 240.0           # screen px
const ARROW_MIN_LONGEST := 60.0    # screen px: the longest arrow is at least this long
const PAST_SECONDS := 20.0
const FUTURE_SECONDS := 8.0
const PREDICT_DT := 1.0 / 30.0
const PAN_SPEED := 700.0                              # screen px per second
const MAX_OBJECTS := 14

var active := false
var world: Node
var pause_menu: Node
var hist := History.new()
var cursor := 0                      # index into hist of the moment on screen
var pause_index := 0                 # the moment you paused at
var level := 0                       # -5..5: play speed level (negative = backward)
var follow := "player"               # "player", "fixed", or an object key like "b12" (bullet) / "c0" / "e3"
var pan := Vector2.ZERO              # screen px
var fixed_station := Vector2.ZERO
var fixed_inertial := Vector2.ZERO
var live := false                    # playing forward past the recording: the real game runs, player locked
var trajs: Array = []                # [{key, color, past: [[pos, theta, t]], future: [...]}]

var timeline: Control
var arrows_on := true               # F: force arrows on the player
var hover := ""                     # the arrow under the mouse
var _tip: PanelContainer
var _tip_label: Label
var _acc := 0.0
var _prev_pos := Vector2.ZERO
var _prev_vel := Vector2.ZERO
var _hud: Label
var _layer: CanvasLayer


func setup(w: Node, menu: Node) -> void:
	world = w
	pause_menu = menu
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 100
	_layer = CanvasLayer.new()
	_layer.layer = 15
	_layer.visible = false
	add_child(_layer)
	_hud = Label.new()
	_hud.position = Vector2(12, 8)
	_hud.add_theme_color_override("font_outline_color", Color.BLACK)
	_hud.add_theme_constant_override("outline_size", 5)
	_layer.add_child(_hud)
	_tip = PanelContainer.new()
	_tip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.visible = false
	_tip_label = Label.new()
	_tip_label.custom_minimum_size = Vector2(380, 0)
	_tip_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_tip_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_tip.add_child(_tip_label)
	_layer.add_child(_tip)
	timeline = Timeline.new()
	timeline.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	timeline.offset_left = 140.0
	timeline.offset_right = -290.0                     # leave the minimap's corner free
	timeline.offset_top = -88.0
	timeline.offset_bottom = -6.0
	timeline.seek_requested.connect(_on_timeline_seek)
	_layer.add_child(timeline)
	var row := HBoxContainer.new()
	row.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	row.offset_left = 12.0
	row.offset_top = -62.0
	row.offset_bottom = -30.0
	for spec in [["<", -1], ["||", 0], [">", 1]]:
		var b := Button.new()
		b.text = spec[0]
		b.focus_mode = Control.FOCUS_NONE
		b.tooltip_text = "J / K / L"
		b.pressed.connect(_on_transport.bind(spec[1]))
		row.add_child(b)
	_layer.add_child(row)


# ---- recording ------------------------------------------------------------------------------

func _physics_process(dt: float) -> void:
	if get_tree().paused:
		return
	hist.push(History.capture(world, Spin, _real_forces(dt)))
	_prev_pos = world.player.ctl.body.pos
	_prev_vel = world.player.ctl.body.vel
	if active and live:
		cursor = hist.last_index()


## The REAL forces on the player this tick, as accelerations (px/s^2). The floor's is not known directly, so it is
## what is left of the measured change in velocity once the fictitious forces, the thrusters and the recoil are taken out
## (in free flight it comes out ~0, which is a check on the whole bookkeeping).
func _real_forces(dt: float) -> Dictionary:
	var ctl = world.player.ctl
	var b = ctl.body
	if _prev_vel == Vector2.ZERO and _prev_pos == Vector2.ZERO:
		_prev_pos = b.pos
		_prev_vel = b.vel
	var measured: Vector2 = (b.vel - ctl.recoil_dv - _prev_vel) / dt          # without the recoil impulse
	var mid_pos: Vector2 = 0.5 * (b.pos + _prev_pos)
	var mid_vel: Vector2 = 0.5 * (b.vel + _prev_vel)
	var omega: float = 0.5 * (Spin.omega + Spin.omega_prev)
	var fict := mid_pos * omega * omega + Vector2(mid_vel.y, -mid_vel.x) * (2.0 * omega) + Vector2(mid_pos.y, -mid_pos.x) * Spin.alpha
	var thrust := Vector2.ZERO
	var th = ctl.ab("thrusters")
	if th != null and th.active() and th.dir != Vector2.ZERO:
		thrust = th.dir * th.accel() * ctl.accel_scale()
	return {"contact": measured - fict - thrust, "thrust": thrust, "recoil_dv": ctl.recoil_dv}


# ---- entering and leaving -------------------------------------------------------------------

func enter() -> void:
	if active:
		return
	if world.split_view.active:
		world.split_view.set_active(false)              # one debug view at a time
	active = true
	pause_index = hist.last_index()
	cursor = pause_index
	level = 0
	_acc = 0.0
	live = false
	pan = Vector2.ZERO
	follow = "player"
	Game.input_locked = true
	get_tree().paused = true
	world.hud.visible = false
	_layer.visible = true
	_refresh()


func leave(resume_here := false) -> void:
	if not active:
		return
	if resume_here:
		hist.truncate_after(cursor)
	else:
		_apply(hist.last_index())                      # back to where we paused
	_prev_pos = world.player.ctl.body.pos
	_prev_vel = world.player.ctl.body.vel
	active = false
	live = false
	Engine.time_scale = 1.0
	Game.input_locked = false
	get_tree().paused = false
	world.hud.visible = true
	world.rig.started = false                          # a jump in time is not camera movement: snap
	_layer.visible = false
	queue_redraw()


# ---- input ----------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if not active:
		return
	if event.is_action_pressed("pause"):
		leave()
		get_viewport().set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("physics_mode"):
		if not active and not pause_menu.visible:
			enter()
		elif active:
			leave()
		get_viewport().set_input_as_handled()
		return
	if not active:
		return
	if event.is_action_pressed("cam_toggle"):
		world.view.toggle(Spin.omega)
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			world.zoom_target *= 1.15
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			world.zoom_target /= 1.15
		return
	if not (event is InputEventKey and event.pressed and not event.echo):
		return
	var shift: bool = event.shift_pressed
	var ctrl: bool = event.ctrl_pressed
	match event.physical_keycode:
		KEY_L:
			_bump(1)
		KEY_J:
			_bump(-1)
		KEY_K:
			level = 0
		KEY_COMMA:
			_seek(cursor - (1 if shift else (int(TPS) if ctrl else int(TPS * 0.1))))
		KEY_PERIOD:
			_seek(cursor + (1 if shift else (int(TPS) if ctrl else int(TPS * 0.1))))
		KEY_HOME:
			_seek(hist.first_index())
		KEY_END:
			_seek(hist.last_index())
		KEY_ENTER, KEY_KP_ENTER:
			leave(true)
		KEY_TAB:
			_cycle_follow()
		KEY_F:
			arrows_on = not arrows_on
	_set_live(level > 0 and cursor >= hist.last_index())


## One notch faster forward (+1) or faster backward (-1).
func _bump(d: int) -> void:
	level = clampi(level + d, -5, 5)
	_acc = 0.0
	_set_live(level > 0 and cursor >= hist.last_index())


func _on_transport(d: int) -> void:
	if d == 0:
		level = 0
	else:
		_bump(d)
	_set_live(level > 0 and cursor >= hist.last_index())


func _on_timeline_seek(i: int) -> void:
	_seek(i)


func _set_live(on: bool) -> void:
	if on == live:
		return
	live = on
	get_tree().paused = not live
	Engine.time_scale = SPEEDS[absi(level)] if live else 1.0


# ---- time -----------------------------------------------------------------------------------

func _seek(i: int) -> void:
	_set_live(false)
	_acc = 0.0
	cursor = clampi(i, hist.first_index(), hist.last_index())
	_apply(cursor)
	_refresh()


func _apply(i: int) -> void:
	History.apply(world, Spin, hist.get_snap(i))


func _process(real_delta: float) -> void:
	if not active:
		return
	var delta := minf(real_delta, 0.1)             # a hiccup must not make time jump
	var moved := false
	if level != 0 and not live and not timeline.dragging:
		_acc += signf(level) * SPEEDS[absi(level)] * TPS * delta
		var steps := int(_acc)
		_acc -= steps
		if steps != 0:
			var target := cursor + steps
			if target >= hist.last_index():
				cursor = hist.last_index()
				level = 0                         # reached the end of the recording: stop (L again runs the game on)
			elif target <= hist.first_index():
				cursor = hist.first_index()
				level = 0                         # reached the start: stop
			else:
				cursor = target
			_apply(cursor)
			moved = true
	elif live:
		if level <= 0:
			_set_live(false)
		else:
			Engine.time_scale = SPEEDS[absi(level)]
		cursor = hist.last_index()
		moved = true
	var pan_dir := Vector2(_axis(KEY_LEFT, KEY_RIGHT), _axis(KEY_UP, KEY_DOWN))
	pan += pan_dir * PAN_SPEED * delta
	var z := Input.get_axis("zoom_out", "zoom_in")
	if z != 0.0:
		world.zoom_target *= pow(2.0, z * delta * 1.5)
	if moved or live:
		_refresh()
	timeline.first = hist.first_index()
	timeline.last = hist.last_index()
	timeline.cursor = cursor
	timeline.marker = pause_index
	timeline.queue_redraw()
	_camera(delta)
	_update_hover()
	_update_hud()
	queue_redraw()


func _axis(neg: int, pos: int) -> float:
	return (1.0 if Input.is_key_pressed(pos) else 0.0) - (1.0 if Input.is_key_pressed(neg) else 0.0)


# ---- camera ---------------------------------------------------------------------------------

func _object_pos(key: String) -> Variant:
	var snap := hist.get_snap(cursor)
	if key == "player":
		return snap["player"]["pos"]
	var idx := int(key.substr(1))
	if key.begins_with("b"):
		for b in snap["bullets"]:
			if b["uid"] == idx:
				return b["pos"]
	elif key.begins_with("c") and idx < snap["crates"].size():
		return snap["crates"][idx]["pos"]
	elif key.begins_with("e") and idx < snap["enemies"].size():
		return snap["enemies"][idx]["pos"]
	return null


func _cycle_follow() -> void:
	var keys: Array = ["player"]
	for t in trajs:
		if t["key"] != "player":
			keys.append(t["key"])
	keys.append("fixed")
	var i := keys.find(follow)
	var nxt: String = keys[(i + 1) % keys.size()]
	if nxt == "fixed":
		var cur: Vector2 = world.rig.pos                      # hold where the camera is looking right now
		fixed_station = cur
		fixed_inertial = Trajectory.to_inertial(cur, Spin.theta)
	follow = nxt


func _focus() -> Vector2:
	if follow == "fixed":
		var s: float = world.last_tg["s"]
		return fixed_station.lerp(fixed_inertial.rotated(-Spin.theta), s)
	var p = _object_pos(follow)
	if p == null:
		follow = "player"
		p = _object_pos("player")
	return p


func _camera(delta: float) -> void:
	world.update_camera(delta, _focus(), Vector2.ZERO, true)
	if pan != Vector2.ZERO:
		world.camera.position += pan.rotated(world.camera.rotation) / world.zoom
	world.mini_holder.position = world.get_viewport_rect().size - Vector2.ONE * (world.MINIMAP_SIZE + 12)


# ---- trajectories ---------------------------------------------------------------------------

## Is this thing in flight (moving on its own, not standing or climbing)?
func _flying(d: Dictionary, is_player := false) -> bool:
	if is_player:
		return not d["on_floor"] and not d["climbing"]
	return not d.get("on_floor", false) and not d.get("held", false)


func _refresh() -> void:
	trajs.clear()
	var snap := hist.get_snap(cursor)
	var items: Array = []                 # [key, color, half, step_height, stop_on_floor, stop_on_block, finder]
	if _flying(snap["player"], true):
		items.append(["player", Color(0.4, 0.9, 1.0), Vector2(10, 22), 31.0, true, false])
	for b in snap["bullets"]:
		if b["alive"]:
			items.append(["b%d" % b["uid"], Color(1.0, 0.7, 0.2), Vector2(2, 2), 0.0, false, true])
	for i in snap["crates"].size():
		if _flying(snap["crates"][i]):
			items.append(["c%d" % i, Color(0.9, 0.8, 0.5), Vector2(10, 10), 0.0, true, false])
	for i in snap["enemies"].size():
		var e: Dictionary = snap["enemies"][i]
		if e["alive"] and _flying(e):
			items.append(["e%d" % i, Color(0.8, 0.5, 1.0), Vector2(11, 11), 0.0, true, false])
	if items.size() > MAX_OBJECTS:
		items.resize(MAX_OBJECTS)
	var n_future := int(FUTURE_SECONDS / PREDICT_DT)
	var spin: Dictionary = Spin.predict(n_future, PREDICT_DT)
	for it in items:
		var key: String = it[0]
		var st := _state(snap, key)
		var future := Trajectory.predict(world.grid, it[2], it[3], st["pos"], st["vel"], spin, PREDICT_DT, n_future, it[4], it[5])
		trajs.append({"key": key, "color": it[1], "past": _past(key, it[0] == "player"), "future": future})


func _state(snap: Dictionary, key: String) -> Dictionary:
	if key == "player":
		return snap["player"]
	var idx := int(key.substr(1))
	if key.begins_with("b"):
		for b in snap["bullets"]:
			if b["uid"] == idx:
				return b
	elif key.begins_with("c"):
		return snap["crates"][idx]
	return snap["enemies"][idx]


## The recorded path behind the cursor, sampled every 1/30 s: [[pos, theta, t], ...], oldest first.
func _past(key: String, is_player: bool) -> Array:
	var out: Array = []
	var lo := maxi(hist.first_index(), cursor - int(PAST_SECONDS * TPS))
	var j := cursor
	while j >= lo:
		var snap := hist.get_snap(j)
		var d: Variant = null
		if key == "player":
			d = snap["player"]
		else:
			var idx := int(key.substr(1))
			if key.begins_with("b"):
				for b in snap["bullets"]:
					if b["uid"] == idx:
						d = b
			elif key.begins_with("c") and idx < snap["crates"].size():
				d = snap["crates"][idx]
			elif key.begins_with("e") and idx < snap["enemies"].size():
				d = snap["enemies"][idx]
		if d == null:
			break
		out.append([d["pos"], snap["theta"], (j - cursor) / TPS])
		if j != cursor and not _flying(d, is_player) and key != "b" and not key.begins_with("b"):
			break                                       # the take-off point: the flight starts here
		j -= 4
	out.reverse()
	return out


# ---- drawing --------------------------------------------------------------------------------

## A station-frame point recorded/predicted when the station was at angle theta, in the picture's frame.
func _show(p: Vector2, theta: float) -> Vector2:
	var tg: Dictionary = world.last_tg
	return p.rotated(tg["rotor_rot"] + tg["s"] * (theta - Spin.theta))


func _draw() -> void:
	if not active:
		return
	var w: float = 2.5 / maxf(world.zoom, 0.02)
	_draw_arrows()
	for t in trajs:
		var col: Color = t["color"]
		var past := PackedVector2Array()
		for q in t["past"]:
			past.append(_show(q[0], q[1]))
		var fut := PackedVector2Array()
		for q in t["future"]:
			fut.append(_show(q["pos"], q["theta"]))
		_dashed(past, Color(col, 0.55), w)
		if fut.size() > 1:
			draw_polyline(fut, col, w, true)
		# a dot every half second, bigger each second
		for q in t["past"]:
			_dot(q, w, col)
		for q in t["future"]:
			if absf(fposmod(q["t"], 0.5)) < 1e-4 or absf(fposmod(q["t"], 0.5) - 0.5) < 1e-4:
				draw_circle(_show(q["pos"], q["theta"]), w * (2.6 if fposmod(q["t"] + 0.01, 1.0) < 0.02 else 1.7), col)
		if fut.size() > 0:
			draw_circle(fut[0], w * 3.4, Color(1, 1, 1))
			draw_circle(fut[0], w * 2.2, col)


# ---- force arrows ---------------------------------------------------------------------------

## The smoothed real accelerations at snapshot i: the floor and thrusters over the last 6 ticks, the recoil over the
## last quarter second (a shot is an instant; six a second should look like a steady push).
func _smoothed(i: int) -> Dictionary:
	var contact := Vector2.ZERO
	var thrust := Vector2.ZERO
	var n := 0
	for j in range(maxi(hist.first_index(), i - 5), i + 1):
		var f: Dictionary = hist.get_snap(j)["forces"]
		if f.is_empty():
			continue
		contact += f["contact"]
		thrust += f["thrust"]
		n += 1
	if n > 0:
		contact /= n
		thrust /= n
	var window := 30
	var dv := Vector2.ZERO
	for j in range(maxi(hist.first_index(), i - window + 1), i + 1):
		var f2: Dictionary = hist.get_snap(j)["forces"]
		if not f2.is_empty():
			dv += f2["recoil_dv"]
	return {"contact": contact, "thrust": thrust, "recoil": dv / (window / TPS)}


func _arrow_forces() -> Array:
	var snap := hist.get_snap(cursor)
	var p: Dictionary = snap["player"]
	var sm := _smoothed(cursor)
	var inertial: bool = world.last_tg["s"] > 0.5
	return ForceArrows.assemble(inertial, p["pos"], p["vel"], snap["omega"], snap["alpha"], sm["contact"], sm["thrust"], sm["recoil"])


## The player's arrows in world coordinates: [{f, from, to}].
func _arrow_set() -> Array:
	var out: Array = []
	if not arrows_on:
		return out
	var snap := hist.get_snap(cursor)
	var from: Vector2 = _show(snap["player"]["pos"], Spin.theta)
	var k: float = 1.0 / maxf(world.zoom, 0.02)
	var rr: float = world.last_tg["rotor_rot"]
	var forces := _arrow_forces()
	var biggest := 0.0
	for f in forces:
		biggest = maxf(biggest, f["vec"].length())
	var scale := maxf(ARROW_SCALE, ARROW_MIN_LONGEST / maxf(biggest, 1.0))        # (when every force is small the arrows grow so that the longest is visible)
	for f in forces:
		var len: float = minf(f["vec"].length() * scale, ARROW_MAX) * k
		var dir: Vector2 = f["vec"].normalized().rotated(rr)
		out.append({"f": f, "from": from, "to": from + dir * len})
	return out


func _update_hover() -> void:
	hover = ""
	_tip.visible = false
	if not arrows_on or timeline.dragging:
		return
	var m := get_global_mouse_position()
	var thr: float = 14.0 / maxf(world.zoom, 0.02)
	var best := thr
	var pick: Dictionary = {}
	for a in _arrow_set():
		var d := _seg_dist(m, a["from"], a["to"])
		if d < best:
			best = d
			hover = a["f"]["key"]
			pick = a["f"]
	if hover == "":
		return
	var snap := hist.get_snap(cursor)
	var p: Dictionary = snap["player"]
	var ctx := {"pos": p["pos"], "vel": p["vel"], "omega": snap["omega"], "alpha": snap["alpha"], "on_floor": p["on_floor"],
		"inertial": world.last_tg["s"] > 0.5}
	_tip_label.text = ForceArrows.explain(pick, ctx)
	_tip.visible = true
	var vp: Vector2 = get_viewport().get_visible_rect().size
	var mp := get_viewport().get_mouse_position()
	_tip.position = Vector2(clampf(mp.x + 18.0, 4.0, vp.x - 400.0), clampf(mp.y + 18.0, 4.0, vp.y - 260.0))


static func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
	return p.distance_to(a + ab * t)


func _draw_arrows() -> void:
	var w: float = 3.0 / maxf(world.zoom, 0.02)
	for a in _arrow_set():
		var f: Dictionary = a["f"]
		var key: String = f["key"]
		var col: Color = f["color"]
		col.a = 1.0 if hover == key or hover == "" else 0.5
		var ww: float = w * (1.9 if hover == key else (1.5 if key == "total" else (0.6 if key == "gravity" else 1.0)))
		var d: Vector2 = a["to"] - a["from"]
		var n: Vector2 = d.normalized()
		var head: float = minf(d.length() * 0.45, 16.0 / maxf(world.zoom, 0.02))
		draw_line(a["from"], a["to"] - n * head * 0.6, col, ww, true)
		draw_colored_polygon(PackedVector2Array([a["to"], a["to"] - n * head + n.orthogonal() * head * 0.45,
			a["to"] - n * head - n.orthogonal() * head * 0.45]), col)


func _dot(q: Array, w: float, col: Color) -> void:
	var t: float = q[2]
	if absf(fposmod(t, 0.5)) < 0.017 or absf(fposmod(t, 0.5) - 0.5) < 0.017:
		draw_circle(_show(q[0], q[1]), w * (2.6 if absf(fposmod(t + 0.01, 1.0)) < 0.03 else 1.7), Color(col, 0.6))


func _dashed(pts: PackedVector2Array, col: Color, w: float) -> void:
	var i := 0
	while i + 1 < pts.size():
		draw_line(pts[i], pts[i + 1], col, w, true)
		i += 2


func _update_hud() -> void:
	var tg: Dictionary = world.last_tg
	var inertial: bool = world.view.inertial
	var t := (cursor - pause_index) / TPS
	var speed := "stopped" if level == 0 else ("%s x%s%s" % ["backward" if level < 0 else "forward", SPEEDS[absi(level)], " (live: the game is running, your controls are off)" if live else ""])
	var foll := "the player" if follow == "player" else ("a fixed point" if follow == "fixed" else "object " + follow)
	var arrow_note := ""
	if arrows_on and world.last_tg["s"] > 0.5 and _arrow_forces().filter(func(f): return f["key"] == "total").is_empty():
		arrow_note = "\nInertial view: no real force acts on the player right now, so it moves in a straight line at constant speed."
	_hud.text = "PHYSICS MODE    time %+.2f s   %s    spin %.3f rad/s%s\n" % [t, speed, Spin.omega, "  (changing)" if Spin.alert() else ""] \
		+ "Camera: %s    trajectories drawn in the %s frame%s    following %s\n" % [
			"INERTIAL" if inertial else "STATION-LOCKED", "INERTIAL (free flight is a straight line)" if inertial else "STATION (free flight curves)",
			"" if (tg["s"] < 0.01 or tg["s"] > 0.99) else "  (blending)", foll] \
		+ "J slower/backward   K stop   L faster/forward (one notch per press)   , . step 0.1 s (Shift: 1 tick, Ctrl: 1 s)   Home/End\n" \
		+ "C camera   Tab follow   F force arrows (hover one: what it is)   arrows pan   wheel or Q/E zoom   Enter resume from here   P or Esc leave\n" \
		+ "%d objects in flight   recorded %.1f s" % [trajs.size(), hist.size() / TPS] + arrow_note
