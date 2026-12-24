extends Node
## Screenshot of the touch layout:  godot --path . tools/shot_touch.tscn -- --touch <w> <h> <out.png> [button label (or STICK) ...]
## Optional "button label (or STICK)" arguments press each one in turn (to check that a touch reaches the game).

func _ready() -> void:
	var root := get_tree().root
	var process_frame := get_tree().process_frame
	var a := OS.get_cmdline_user_args()
	var w := int(a[1])
	var h := int(a[2])
	root.size = Vector2i(w, h)
	DisplayServer.window_set_size(Vector2i(w, h))
	Game.started = true
	Game.level = 1
	Powers.set_dev_mode(true)
	var shell: Node = load("res://Shell.tscn").instantiate()
	add_child(shell)
	for i in 30:
		await process_frame
	var tc: Control = shell._controls
	var log := []
	Input.action_press("jump")
	Input.action_release("jump")
	log.append("window %s" % root.size)
	for label in a.slice(4):
		var pos := Vector2.ZERO
		for it in tc._items:
			if it["label"] == label or (label == "STICK" and it["kind"] == "stick"):
				pos = it["c"] + (Vector2(it["r"] * 0.8, 0) if it["kind"] == "stick" else Vector2.ZERO)
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = pos
		e.pressed = true
		tc._input(e)
		for i in 5:
			await process_frame
		log.append("pressed %s at %s: right=%.2f jump=%s" % [label, pos, Input.get_axis("move_left", "move_right"), Input.is_action_pressed("jump")])
		e = InputEventScreenTouch.new()
		e.index = 0
		e.pressed = false
		tc._input(e)
	await process_frame
	await process_frame
	root.get_texture().get_image().save_png(a[3])
	print("\n".join(log))
	get_tree().quit()
