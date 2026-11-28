extends Node
## Debug mode (F3, or --split): the screen is split in two and the SAME live game is shown through two cameras at
## once. Left: STATION-LOCKED (the station holds still, "up" is toward the hub, the stars wheel past). Right:
## INERTIAL (the camera holds still in space, the station turns under it). Not available while in the
## explain-the-physics mode.
##
## One world, two cameras: the station is kept unrotated in the world and the cameras do the turning. The locked
## camera turns with the player's position around the hub; the inertial camera keeps its orientation in inertial
## space, which in station coordinates means counter-rotating by the station angle theta. The stars are
## inertial, so they are rotated by -theta in the world (stationary through the inertial camera).

const CameraRig = preload("res://scripts/camera_rig.gd")

var active := false
var world: Node
var layer: CanvasLayer
var left_vp: SubViewport
var right_vp: SubViewport
var left_box: SubViewportContainer
var right_box: SubViewportContainer
var cam_locked: Camera2D
var cam_inertial: Camera2D
var rig_locked := CameraRig.new()
var rig_inertial := CameraRig.new()
var alpha0 := 0.0                   # the inertial camera's orientation, relative to the station frame at theta = 0
var divider: ColorRect
var labels: Array[Label] = []


func setup(w: Node) -> void:
	world = w
	layer = CanvasLayer.new()
	layer.layer = 1                 # above the main picture, below the HUD (layer 5)
	layer.visible = false
	add_child(layer)
	left_box = _make_view(true)
	right_box = _make_view(false)
	divider = ColorRect.new()
	divider.color = Color(1, 1, 1, 0.8)
	divider.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(divider)
	for text in ["STATION-LOCKED (rotating frame)", "INERTIAL (fixed in space)"]:
		var l := Label.new()
		l.text = text
		l.add_theme_color_override("font_outline_color", Color.BLACK)
		l.add_theme_constant_override("outline_size", 5)
		l.add_theme_font_size_override("font_size", 20)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(l)
		labels.append(l)


func _make_view(is_left: bool) -> SubViewportContainer:
	var box := SubViewportContainer.new()
	box.stretch = true
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(box)
	var sv := SubViewport.new()
	sv.world_2d = world.get_viewport().world_2d            # the same world as the main view
	sv.canvas_cull_mask = 0xFFFFFFFD                        # hide the minimap-only markers (layer 2)
	sv.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	box.add_child(sv)
	var cam := Camera2D.new()
	cam.ignore_rotation = false
	sv.add_child(cam)
	cam.make_current()
	if is_left:
		left_vp = sv
		cam_locked = cam
	else:
		right_vp = sv
		cam_inertial = cam
	return box


func set_active(on: bool) -> void:
	if on == active:
		return
	active = on
	layer.visible = on
	if on:
		world.view.blend = 0.0
		world.view.inertial = false
		rig_locked.started = false
		rig_inertial.started = false
		var p: Vector2 = world.player.position
		alpha0 = (p.angle() - PI / 2.0) + Spin.theta          # start both views at the same orientation
	else:
		world.rig.started = false                              # the normal camera takes over without a lurch


func toggle() -> void:
	if not active and world.physics_mode != null and world.physics_mode.active:
		return
	set_active(not active)


## Called by World every frame while active (instead of its own camera update).
func update(delta: float) -> void:
	var p: Vector2 = world.player.position
	var v: Vector2 = world.player.ctl.body.vel
	var theta: float = Spin.theta
	var omega: float = Spin.omega
	world.rotor.rotation = 0.0                                 # the station stays put in the world; the cameras turn
	world.stars.rotation = fposmod(-theta, TAU)
	var angle_rate := (p.x * v.y - p.y * v.x) / maxf(p.length_squared(), 1.0)
	rig_locked.update(delta, p, v, p.angle() - PI / 2.0, angle_rate)
	rig_inertial.update(delta, p, v, alpha0 - theta, -omega)
	cam_locked.position = rig_locked.pos
	cam_locked.rotation = rig_locked.rot
	cam_inertial.position = rig_inertial.pos
	cam_inertial.rotation = rig_inertial.rot
	world.zoom_target = clampf(world.zoom_target, 0.03, 4.0)
	world.zoom = lerpf(world.zoom, world.zoom_target, 1.0 - exp(-10.0 * delta))
	cam_locked.zoom = Vector2.ONE * world.zoom
	cam_inertial.zoom = Vector2.ONE * world.zoom
	world.camera.position = cam_locked.position              # the minimap follows the locked camera
	world.camera.rotation = cam_locked.rotation
	world.mini_cam.rotation = cam_locked.rotation
	var size_v: Vector2 = world.get_viewport_rect().size
	var half := roundi(size_v.x * 0.5)
	left_box.position = Vector2.ZERO
	left_box.size = Vector2(half - 2, size_v.y)
	right_box.position = Vector2(half + 2, 0)
	right_box.size = Vector2(size_v.x - half - 2, size_v.y)
	divider.position = Vector2(half - 2, 0)
	divider.size = Vector2(4, size_v.y)
	labels[0].position = Vector2(12, size_v.y - 34)
	labels[1].position = Vector2(half + 14, size_v.y - 34)
