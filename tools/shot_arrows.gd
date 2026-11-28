extends SceneTree
## Windowed screenshot of the force arrows with the mouse on one of them: godot -s tools/shot_arrows.gd -- out=<png> [arrow=coriolis]
const PolarGrid = preload("res://scripts/polar_grid.gd")
var frames := 0
var world: Node
var out := "res://shots/arrows.png"
var which := "coriolis"
var inertial := false
var stand := false
var step := 0
func _process(_d: float) -> bool:
	frames += 1
	if frames == 1:
		for a in OS.get_cmdline_user_args():
			if a.begins_with("out="):
				out = a.substr(4)
			if a.begins_with("arrow="):
				which = a.substr(6)
			if a == "inertial":
				inertial = true
			if a == "stand":
				stand = true
		root.get_node("Powers").set_dev_mode(true)
		root.get_node("Game").started = true
		world = load("res://World.tscn").instantiate()
		root.add_child(world)
		current_scene = world
		return false
	var pm = world.physics_mode
	if step == 0 and frames == 10 and stand:
		step = 1
	elif step == 0 and frames == 10:
		var pb = world.player.ctl.body
		# climb the pole a bit by teleporting, then give it a sideways speed in the air
		pb.pos = Vector2.from_angle(PolarGrid.design_to_angle(-3.0)) * (world.grid.floor_radius - 500.0)
		pb.vel = pb.right_axis() * 420.0
		world.player._sync()
		step = 1
	elif step == 1 and frames == 40:
		pm.enter()
		if inertial:
			world.view.toggle(root.get_node("Spin").omega)
			world.view.blend = 1.0
		world.zoom_target = 1.0
		world.zoom = 1.0
		step = 2
	elif step == 2 and frames == 50:
		for a in pm._arrow_set():
			if a["f"]["key"] == which:
				var mid: Vector2 = (a["from"] + a["to"]) * 0.5
				var scr: Vector2 = world.get_viewport().get_canvas_transform() * pm.get_global_transform() * mid
				root.warp_mouse(scr)
				Input.warp_mouse(scr)
		step = 3
	elif step == 3 and frames == 60:
		root.get_texture().get_image().save_png(out)
		print("hover=", pm.hover)
		quit()
	return false
