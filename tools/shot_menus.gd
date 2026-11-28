extends SceneTree
## Windowed screenshots: the start menu with some flags collected, and a locked door in level 1.
var frames := 0
var w: Node
func _process(_d: float) -> bool:
	frames += 1
	if frames == 1:
		var G = root.get_node("Game")
		G.started = false
		G.collect_flag(0, "cp1")
		G.collect_flag(0, "cp2")
		G.collect_flag(1, "cp1")
		G.collect_flag(2, "cp1")
		G.collect_flag(2, "x0")
		root.get_node("Powers").set_dev_mode(false)
		w = load("res://World.tscn").instantiate()
		root.add_child(w)
		current_scene = w
	elif frames == 30:
		root.get_texture().get_image().save_png("res://shots/menu_start.png")
		quit()
	return false
