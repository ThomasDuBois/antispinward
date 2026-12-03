extends SceneTree
## Headless smoke test of the real game: the start menu, the pause menu, power pop-ups, level jump, door travel.
var step := 0
var Game: Node
var Powers: Node
var started := false
var frames := 0
var results := []

func check(name: String, ok: bool, detail := "") -> void:
	print(("  PASS  " if ok else "  FAIL  "), name, "  ", detail)
	results.append(ok)

func menu_of(w: Node) -> Node:
	return w.get_children().filter(func(n): return n is CanvasLayer and n.has_method("open_start"))[0]

func _process(_d: float) -> bool:
	frames += 1
	Game = root.get_node("Game")
	Powers = root.get_node("Powers")
	if not started:
		started = true
		Game.started = false                      # as at a real launch
		Powers.set_dev_mode(false)
		var w0: Node = load("res://World.tscn").instantiate()
		root.add_child(w0)
		current_scene = w0
		return false
	if frames < 5:
		return false
	var w = current_scene
	var menu = menu_of(w)
	match step:
		0:
			check("the game starts paused on the start menu", paused and menu.visible and menu.mode == "start")
			var labels := menu.find_children("*", "Button", true, false).map(func(b): return b.text)
			check("...whose first button says Start game", labels.has("Start game"), str(labels.slice(0, 2)))
			check("the start menu has an About button", labels.has("About / licenses"))
			menu._show_about()
			var al: Array = menu.find_children("*", "Label", true, false).map(func(l): return l.text)
			check("About shows the repo link and Godot's license text", al.any(func(t): return t.contains("github.com/ThomasDuBois/antispinward")) \
				and al.any(func(t): return t.contains("Permission is hereby granted")), str(Engine.get_license_text().length()))
			menu._about_back()
			check("Back returns to the start menu", menu.mode == "start" and menu.visible)
			menu.close()
			check("starting unpauses and is remembered", not paused and Game.started)
			menu.toggle()
			check("Esc later gives the pause menu with Resume", paused and menu.mode == "pause" and menu.find_children("*", "Button", true, false).any(func(b): return b.text == "Resume"))
			menu.toggle()
			# tutorial pop-up on picking up a power
			Game.tutorial = true
			Powers.grant("thrusters")
			check("picking up a power opens its tutorial and pauses", paused and menu.visible and menu.mode == "tutorial")
			var texts := menu.find_children("*", "Label", true, false).map(func(l): return l.text)
			check("...which explains the thrusters", texts.any(func(t): return t.contains("SUIT THRUSTERS") or t.contains("NEW POWER")), "")
			menu.close()
			check("one button continues the game", not paused and menu.mode == "pause")
			Game.tutorial = false
			Powers.grant("run")
			check("with tutorials off there is no pop-up", not paused and not menu.visible)
			Game.tutorial = true
			var door: Dictionary = w.grid.find_door("up")
			check("the door up is locked until every normal flag is touched", w.entities.door_locked(door) and Game.normal_missing(0) == 3)
			menu.open()
			var labels2 := menu.find_children("*", "Control", true, false).filter(func(c): return c.get_script() != null and str(c.get_script().resource_path).ends_with("flag_row.gd"))
			check("the menu shows a row of flags next to each level name", labels2.size() >= 3)
			menu.close()
			# touch the flags: put the player on each one
			var pb = w.player.ctl.body
			for f in w.entities.flags:
				pb.pos = f["pos"]
				w.entities._touch_flags(pb)
			check("touching all three flags collects them and opens the door", Game.normal_missing(0) == 0 and not w.entities.door_locked(door) and w.entities.finished)
			check("the flags are remembered for the level (and filled in on the menu)", Game.flag_got(0, "cp1") and Game.flag_got(0, "fin"))
			Game.use_door(door)
			step = 1
			frames = 0
		1:
			var d = w.grid.find_door("down")
			check("through the door: level 2, standing at the door", Game.level == 1 and w.player.position.distance_to(d["pos"]) < 5.0)
			check("a later level does not start paused again", not paused)
			Game.go_to(0)
			step = 2
			frames = 0
		2:
			check("jumping to a level works", Game.level == 0)
			print("")
			print("ALL MENU CHECKS PASSED" if results.all(func(r): return r) else "SOME CHECKS FAILED")
			quit(0 if results.all(func(r): return r) else 1)
	return false
