extends SceneTree
## Headless smoke test of the level editor in the real game: toggling, the palette drop, properties, box select, move, copy, delete, save and load.
const EditOps = preload("res://scripts/edit_ops.gd")
var frames := 0
var started := false
var results := []
var phase := 0
var wait := 0


func check(name: String, ok: bool, detail := "") -> void:
	print(("  PASS  " if ok else "  FAIL  "), name, "  ", detail)
	results.append(ok)


func _process(_d: float) -> bool:
	frames += 1
	if not started:
		started = true
		root.get_node("Game").started = true
		root.get_node("Game").level = 1
		var w0: Node = load("res://World.tscn").instantiate()
		root.add_child(w0)
		current_scene = w0
		return false
	if frames < 6:
		return false
	if phase == 1:
		return false if frames < wait else part2()
	var w = current_scene
	var ed = w.editor
	var g = w.grid
	var Levels = root.get_node("Game").Levels
	check("the editor exists and is off at the start", ed != null and not ed.active and not paused)
	ed.toggle()
	check("F2 turns it on: the game is paused and the panel shows", ed.active and paused and root.get_node("Game").editing and ed._layer.visible)
	var n0: int = g.ropes.size()
	var q0: Vector2 = EditOps.cell_center(g, 8, 10)
	ed._drop("rope", Vector2.from_angle(PI * 0.5) * (g.floor_radius - 6.5 * g.tile))
	check("dropping a rope from the palette adds it (and it is selected, with its properties listed)", g.ropes.size() == n0 + 1 and ed.selection.size() == 1 \
		and ed._props_box.find_children("*", "SpinBox", true, false).size() >= 4)
	var i: int = g.ropes.size() - 1
	ed._on_prop("rope", i, "length_tiles", 7.0)
	check("editing a property changes the level", absf(g.ropes[i]["length"] - 7.0 * g.tile) < 0.01 and ed.ops.size() == 2)
	var before: Vector2 = g.ropes[i]["anchor"]
	ed._apply_move(3.0, -1.0, false)
	check("moving the selection moves the rope (and its anchor block)", g.ropes[i]["anchor"].distance_to(before) > 40.0 and g.cell_at(g.ropes[i]["anchor"]) == 7 and g.cell_at(before) == 0)
	ed._apply_move(2.0, 0.0, true)
	check("a copy makes a second rope and selects it", g.ropes.size() == n0 + 2 and ed.selection[0]["i"] == g.ropes.size() - 1)
	ed.zoom = 0.012
	ed.center = Vector2.ZERO
	phase = 1
	wait = frames + 4
	return false


func part2() -> bool:
	var w = current_scene
	var ed = w.editor
	var g = w.grid
	var Levels = root.get_node("Game").Levels
	var n0: int = g.ropes.size() - 2
	var vp: Rect2 = Rect2(Vector2.ZERO, w.get_viewport().get_visible_rect().size)
	var found: Array = ed._in_rect(vp)
	var objs := found.filter(func(it): return it["t"] == "obj")
	var cells := found.filter(func(it): return it["t"] == "cell")
	check("a box over the whole level selects objects and cells (%d objects, %d cells)" % [objs.size(), cells.size()], objs.size() >= 3 and cells.size() > 1000)
	ed.selection = [{"t": "obj", "kind": "rope", "i": g.ropes.size() - 1}, {"t": "obj", "kind": "rope", "i": g.ropes.size() - 2}]
	ed._delete_selection()
	check("Delete removes the selection", g.ropes.size() == n0 and ed.selection.is_empty())
	var hull: Vector2 = Vector2.from_angle(PI * 0.5) * (g.floor_radius + 0.5 * g.tile)
	ed.zoom = 0.5
	var picked: Dictionary = ed._pick(hull)
	check("a click on the hull picks a cell", picked.get("t", "") == "cell")
	# (a throwaway level number: this test must never touch a real saved edit)
	var saved: bool = EditOps.save_ops(99, ed.ops)
	var loaded: Array = EditOps.load_ops(99)
	var fresh = Levels.build_code(1)
	EditOps.apply(fresh, loaded)
	check("saved edits come back and rebuild the same level (%d ropes, as in the edited one)" % fresh.ropes.size(), saved and loaded.size() == ed.ops.size() and fresh.ropes.size() == g.ropes.size())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(EditOps.path(99)))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(EditOps.DIR))          # (only succeeds if the folder is empty)
	ed.toggle()
	check("F2 again plays: unpaused", not ed.active and not paused and not root.get_node("Game").editing)
	var bad := results.filter(func(r): return not r).size()
	print("ALL EDITOR CHECKS PASSED" if bad == 0 else "%d EDITOR CHECK(S) FAILED" % bad)
	quit()
	return true
