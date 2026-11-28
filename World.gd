extends Node2D
## Builds the station, player, camera and HUD, and handles spin / camera controls.
##
## Everything physical lives in the station's rotating frame under `rotor`. The camera is either
## STATION-LOCKED (rotor stays put, camera turns so "up" points at the hub) or INERTIAL (camera fixed,
## rotor turns by the station angle). Toggling blends between the two over CAM_BLEND_TIME. Whatever
## the camera "wants" is fed through a CameraRig, which gives it position and rotation inertia.
##
## Dev options (after `--`):  --shot=<png path>  --inertial  --at=<design deg>,<height px>
##   --preset=<0-9>  --zoom=<z>   saves a screenshot after a few frames and quits.

const PolarGrid = preload("res://scripts/polar_grid.gd")
const LevelBuilder = preload("res://scripts/level_builder.gd")
const StationView = preload("res://scripts/station_view.gd")
const StarField = preload("res://scripts/star_field.gd")
const Player = preload("res://scripts/player.gd")
const CameraRig = preload("res://scripts/camera_rig.gd")
const Entities = preload("res://scripts/entities.gd")
const ViewBlend = preload("res://scripts/view_blend.gd")
const Levels = preload("res://scripts/levels.gd")
const PauseMenu = preload("res://scripts/pause_menu.gd")
const AlarmLight = preload("res://scripts/alarm_light.gd")
const RimThrusters = preload("res://scripts/rim_thrusters.gd")
const PhysicsMode = preload("res://scripts/physics_mode.gd")
const SplitView = preload("res://scripts/split_view.gd")
const LevelEditor = preload("res://scripts/editor.gd")

const CAM_BLEND_TIME := 1.0
const MINIMAP_SIZE := 240

var grid: PolarGrid
var rotor: Node2D
var stars: Node2D
var player: Node2D
var camera: Camera2D
var hud: Label
var mini_cam: Camera2D
var mini_holder: Control
var rig := CameraRig.new()
var entities: Node2D
var physics_mode: Node2D
var editor: Node2D
var split_view: Node
var last_tg := {"s": 0.0, "rotor_rot": 0.0}
var rim_thrusters: Node2D

var view := ViewBlend.new()         # station-locked <-> inertial view and the blend between them
var zoom := 1.0
var zoom_target := 1.0

var _shot_path := ""
var _shot_frames := 0


func _ready() -> void:
	RenderingServer.set_default_clear_color(Color(0.015, 0.015, 0.04))
	grid = Levels.build(Game.level)
	if Game.arrive_door != "":
		var d := grid.find_door(Game.arrive_door)
		if not d.is_empty():
			grid.spawn = d["pos"]
			grid.checkpoints[0] = d["pos"]
	Spin.ensure_started(Levels.REFERENCE_RADIUS, Levels.REFERENCE_RIM_GRAVITY)
	if grid.entry_omega >= 0.0:
		Spin.omega = grid.entry_omega
		Spin.omega_prev = Spin.omega
		Spin.target_omega = Spin.omega
		Spin.warn = 0.0
	elif Game.from_lab:
		Spin.reset_to_nominal()
		Game.from_lab = false

	stars = StarField.new()
	add_child(stars)
	stars.setup(grid.outer_radius)
	rotor = Node2D.new()
	add_child(rotor)
	var station_view := StationView.new()
	rotor.add_child(station_view)
	station_view.build(grid)
	rim_thrusters = RimThrusters.new()
	rotor.add_child(rim_thrusters)
	rim_thrusters.setup(grid.outer_radius)
	rim_thrusters.process_mode = Node.PROCESS_MODE_ALWAYS       # keeps animating while the physics mode scrubs time
	player = Player.new()
	rotor.add_child(player)
	player.setup(grid)
	entities = Entities.new()
	rotor.add_child(entities)
	entities.setup(grid, player)

	camera = Camera2D.new()
	camera.ignore_rotation = false
	add_child(camera)
	camera.make_current()

	split_view = SplitView.new()
	add_child(split_view)
	split_view.setup(self)
	var layer := CanvasLayer.new()
	layer.layer = 5                         # above the split view's layer
	add_child(layer)
	hud = Label.new()
	hud.position = Vector2(12, 8)
	hud.add_theme_color_override("font_outline_color", Color.BLACK)
	hud.add_theme_constant_override("outline_size", 5)
	layer.add_child(hud)
	_build_minimap(layer)
	var alarm := AlarmLight.new()
	layer.add_child(alarm)
	var pause_menu := PauseMenu.new()
	add_child(pause_menu)
	physics_mode = PhysicsMode.new()
	add_child(physics_mode)                 # after everything else, so it records each tick after the world has moved
	physics_mode.setup(self, pause_menu)
	pause_menu.physics_mode = physics_mode
	editor = LevelEditor.new()
	rotor.add_child(editor)
	editor.setup(self, grid, Game.level, station_view, entities, rotor)
	_parse_dev_args()
	update_camera(0.0, player.position, Vector2.ZERO, true)       # a proper first frame, even if we start paused
	mini_holder.position = get_viewport_rect().size - Vector2.ONE * (MINIMAP_SIZE + 12)
	_update_hud(player.position)
	if not Game.started:
		pause_menu.open_start()                # the game opens paused on its menu


## Minimap: a second viewport that shares our world, with its own camera framing the whole station.
## The player marker lives on visibility layer 2, which the main viewport hides.
func _build_minimap(layer: CanvasLayer) -> void:
	get_viewport().canvas_cull_mask = 0xFFFFFFFD
	mini_holder = Control.new()
	mini_holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(mini_holder)
	var border := ColorRect.new()
	border.color = Color(0.6, 0.65, 0.75)
	border.position = Vector2(-2, -2)
	border.size = Vector2.ONE * (MINIMAP_SIZE + 4)
	border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_holder.add_child(border)
	var box := SubViewportContainer.new()
	box.stretch = true
	box.size = Vector2.ONE * MINIMAP_SIZE
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mini_holder.add_child(box)
	var sv := SubViewport.new()
	sv.world_2d = get_viewport().world_2d
	sv.size = Vector2i(MINIMAP_SIZE, MINIMAP_SIZE)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	box.add_child(sv)
	mini_cam = Camera2D.new()
	mini_cam.ignore_rotation = false
	mini_cam.zoom = Vector2.ONE * (MINIMAP_SIZE * 0.5 * 0.97 / grid.outer_radius)
	sv.add_child(mini_cam)
	mini_cam.make_current()


func _parse_dev_args() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--shot="):
			_shot_path = a.substr(7)
		elif a == "--split":
			split_view.set_active(true)
		elif a == "--inertial":
			view.toggle(Spin.omega)
			view.blend = 1.0
		elif a == "--edit":
			editor.toggle.call_deferred()
		elif a.begins_with("--preset="):
			Spin.set_gravity_preset(int(a.substr(9)))
			Spin.omega = Spin.target_omega
			Spin.omega_prev = Spin.omega
		elif a.begins_with("--translate="):                 # dev: show the rim thrusters pushing the station this way (design degrees)
			rim_thrusters.demo_translation = Vector2.from_angle(PolarGrid.design_to_angle(float(a.substr(12))))
		elif a == "--carry":
			var cr = entities.crates[0]
			cr.held = true
			player.ctl.carried = cr
		elif a.begins_with("--zoom="):
			zoom_target = float(a.substr(7))
			zoom = zoom_target
		elif a.begins_with("--at="):
			var parts := a.substr(5).split(",")
			var p := Vector2.from_angle(PolarGrid.design_to_angle(float(parts[0]))) \
				* (grid.floor_radius - float(parts[1]))
			player.ctl.body.pos = p
			player.ctl.body.vel = Vector2.ZERO
			player._sync()


func _unhandled_input(event: InputEvent) -> void:
	if Game.input_locked:
		return
	for a in Powers.abilities:
		if a.active():
			a.world_input(self, event)
	if event.is_action_pressed("split_view"):
		split_view.toggle()
	elif event.is_action_pressed("cam_toggle") and not split_view.active:
		view.toggle(Spin.omega)
	elif event.is_action_pressed("reset"):
		entities.restart()
		rig.started = false       # a teleport is not camera movement: snap rather than fly
	elif event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_target *= 1.15
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_target /= 1.15


## The menu's "Return to last flag": the player goes back to the last checkpoint touched (the level's start if none), keeping everything else.
func return_to_last_flag() -> void:
	entities.return_to_checkpoint()
	rig.started = false           # a teleport is not camera movement: snap rather than fly


func _physics_process(dt: float) -> void:
	if Game.input_locked:
		return
	for a in Powers.abilities:
		if a.active():
			a.world_tick(self, dt)
	var z := Input.get_axis("zoom_out", "zoom_in")
	if z != 0.0:
		zoom_target *= pow(2.0, z * dt * 1.5)


func _process(delta: float) -> void:
	if editor != null and editor.active:
		return                                  # the level editor drives the camera
	if physics_mode != null and physics_mode.active:
		return                                  # the explain-the-physics mode drives the camera
	var p: Vector2 = player.position
	if split_view.active:
		split_view.update(delta)
	else:
		update_camera(delta, p, player.ctl.body.vel, false)
	mini_holder.position = get_viewport_rect().size - Vector2.ONE * (MINIMAP_SIZE + 12)
	_update_hud(p)
	if _shot_path != "":
		_shot_frames += 1
		if _shot_frames == 20:
			get_viewport().get_texture().get_image().save_png(_shot_path)
			get_tree().quit()


## Point the camera at station-frame position p (moving at v), in whichever view is selected. `snap` skips the
## camera's inertia (used when time is scrubbed, where smoothing would only add lag).
func update_camera(delta: float, p: Vector2, v: Vector2, snap: bool) -> void:
	var tg := view.update(delta, p, v, Spin.theta, Spin.omega)
	last_tg = tg
	rotor.rotation = tg["rotor_rot"]
	stars.rotation = fposmod(rotor.rotation - Spin.theta, TAU)

	# The camera WANTS to be on the player, at the angle the current view calls for; it gets there with
	# inertia (CameraRig). Its state is kept in the STATION frame so toggling the view never makes it
	# forget how it was moving; the rotor's turning is applied on top.
	if snap:
		rig.snap(tg["pos"], tg["rot"])
	else:
		rig.update(delta, tg["pos"], tg["vel"], tg["rot"], tg["rot_vel"])
	camera.position = rotor.transform * rig.pos
	camera.rotation = rotor.rotation + rig.rot

	zoom_target = clampf(zoom_target, 0.03, 4.0)
	zoom = lerpf(zoom, zoom_target, 1.0 - exp(-10.0 * delta))
	camera.zoom = Vector2.ONE * zoom
	mini_cam.rotation = camera.rotation


func _update_hud(p: Vector2) -> void:
	var r := p.length()
	var g_here := Spin.omega * Spin.omega * r
	var rim_g := Spin.nominal_omega * Spin.nominal_omega * Levels.REFERENCE_RADIUS
	var b: Object = player.ctl.body
	var earth_g := g_here / (9.81 * 44.0 / 1.8)        # (the player is 44 px tall = 1.8 m)
	var head := "%s: %s   [Esc: menu]   powers: %s\n" % ["Bonus level" if Levels.is_bonus(Game.level) else "Level %d" % (Game.level + 1), Levels.NAMES[Game.level], _power_list()]
	if Levels.is_lab(Game.level):
		head = "Level 0: %s   (%.2f g here, ring radius %.1f m)   [Esc: menu]   powers: %s\n" % [Levels.NAMES[Game.level], earth_g, grid.floor_radius / (44.0 / 1.8), _power_list()]
	hud.text = head \
		+ "Spin %.3f rad/s  (%.1f rpm)  target %.3f   %s\n" % \
			[Spin.omega, Spin.omega * 60.0 / TAU, Spin.target_omega, _spin_hint()] \
		+ "Gravity here %.0f px/s^2  (%.0f%% of nominal rim g)   height above hull %.0f px   %s\n" % \
			[g_here, 100.0 * g_here / rim_g, grid.floor_radius - r,
			"CLIMBING" if player.ctl.climbing else ("on floor" if b.on_floor else "airborne")] \
		+ "Flags %d/%d%s   deaths %d   stomped %d   time %.0f s   %s\n" % \
			[entities.flags_got_count(), entities.flags_total(),
			("  (+ bonus %d/%d)" % [entities.bonus_counts().x, entities.bonus_counts().y]) if entities.bonus_counts().y > 0 else "",
			entities.deaths, entities.kills, entities.elapsed,
			entities.message if entities.message_time > 0.0 else ""] \
		+ "%s\n" % _carry_hint() \
		+ "%s\n" % _ability_hud() \
		+ "Camera: %s   [C to toggle, F3 split screen]      A/D move, W/S climb, Space jump, Shift run, Q/E or wheel zoom, R reset" % \
			("SPLIT SCREEN (F3 to leave)" if split_view.active else ("INERTIAL" if view.inertial else "STATION-LOCKED"))


func _power_list() -> String:
	var names: Array[String] = []
	for a in Powers.abilities:
		if a.active():
			names.append(a.title + (" L%d" % a.effective_level() if a.max_level() > 1 else ""))
	return ", ".join(names) if not names.is_empty() else "none yet"


func _spin_hint() -> String:
	if grid.spin_fine > 0.0:
		return "[hold =/- : fine spin, 0: stop]   Ctrl: micro-jump"
	var sc = Powers.get_ability(Powers.SPIN_CONTROL)
	return "[%s]" % sc.keys_hint() if sc != null and sc.active() else "[spin: floor plates only]"


func _ability_hud() -> String:
	var lines: Array[String] = []
	for a in Powers.abilities:
		if a.active():
			var l: String = a.hud_line()
			if l != "":
				lines.append(l)
	return "\n".join(lines)


func _carry_hint() -> String:
	var ctl = player.ctl
	if entities.launcher_ctl >= 0:
		var c: Dictionary = grid.chambers[entities.launcher_ctl]
		return "LAUNCHER  %d degrees  %.0f g     left/right: turn   up/down: power   F: let go" % [int(round(rad_to_deg(float(c["angle"])))), float(c["g"])]
	if entities._launcher_near(ctl.body.pos) >= 0 and ctl.carried == null and ctl.rope == null:
		return "F: work the launcher (then left/right turn it, up/down set the power)"
	if ctl.micro_on:
		return "MICRO-JUMP  %d%% of a full jump, aimed %d degrees     left/right: aim   up/down: size   let go of Ctrl: jump" % [int(round(ctl.micro_charge * 100.0)), int(round(rad_to_deg(ctl.micro_angle)))]
	if ctl.carried != null:
		return "Carrying a crate (jump x0.8).  F: throw (arrows aim, none = forward+30 deg up)   Down+F or G: put down"
	for cr in entities.crates:
		if ctl.can_reach(cr):
			return "F: pick up the crate"
	return "P: physics mode    F: pick up / throw    G: put down    X (hold): blaster - aims like a throw, thrusts you in low gravity"
