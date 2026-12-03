extends Node2D
## The level editor (F2 toggles it; the game is paused while it is on). Everything it does is an operation of edit_ops.gd, applied to the live level and added to the
## list that Ctrl+S saves to edits/level_<n>.json (Levels.build applies that file, so a saved edit is in the game at once).
##
## Select: click (one thing), Ctrl+click (add or remove), drag on empty space (everything inside the box; Ctrl adds). A thing is a cell (a block, ice, spikes, a ramp, an
## anchor block) or an object (rope, plate, gate, chamber, crate, ...). Drag a selected thing to move the selection (snapped to the grid; Alt+drag, or Ctrl+D first, drops
## a copy instead), Delete removes it, Shift+arrows nudge it. With ONE object selected the panel shows its properties. The palette on the right makes new things: drag one
## onto the level. Arrows/WASD or the middle mouse button pan, the wheel zooms.

const PolarGrid = preload("res://scripts/polar_grid.gd")
const EditOps = preload("res://scripts/edit_ops.gd")
const Levels = preload("res://scripts/levels.gd")

## The palette: "cell" entries paint a cell; the others are builder calls (edit_ops.gd FN_ARGS) or markers, with the arguments they start with.
## span/width/height are in sectors/tiles; the drop point gives the sector and the height.
const PALETTE := [
	{"id": "solid", "label": "Block", "cell": 1},
	{"id": "ice", "label": "Ice block", "cell": 4},
	{"id": "spike", "label": "Spikes", "cell": 3},
	{"id": "ramp_l", "label": "Ramp (rises left)", "cell": 6},
	{"id": "ramp_r", "label": "Ramp (rises right)", "cell": 5},
	{"id": "anchor", "label": "Anchor block (alone)", "cell": 7},
	{"id": "rope", "label": "Rope (hangs from an anchor)", "fn": "rope", "kind": "rope", "args": {"length_tiles": 4.0, "k": 60.0, "segments": 16, "mass": 0.1, "decay": 1.5}},
	{"id": "rope_crate", "label": "Rope with a crate on its end", "fn": "rope_crate", "kind": "rope", "args": {"length_tiles": 6.0, "k": 60.0, "crate_ds": 4, "crate_h": 0.0, "crate_mass": 0.25, "segments": 16, "mass": 0.1, "decay": 1.5}},
	{"id": "string", "label": "String (between two anchors)", "fn": "string", "kind": "rope", "span": 12, "args": {"ratio": 1.02, "k": 40.0, "segments": 32, "mass": 0.1, "decay": 2.5}},
	{"id": "plate", "label": "Pressure plate", "fn": "plate", "kind": "plate", "width": 3, "args": {"id": "g1", "threshold": 0.5, "latched": false}},
	{"id": "gate", "label": "Door (opened by a plate)", "fn": "gate", "kind": "gate", "width": 2, "height": 5, "args": {"id": "g1", "bridge": false}},
	{"id": "chamber", "label": "Acceleration chamber", "fn": "chamber", "kind": "chamber", "width": 6, "args": {"dir": 1, "g_number": 4.0, "roof": false}},
	{"id": "crate", "label": "Crate", "fn": "crate", "kind": "crate", "args": {}},
	{"id": "pad", "label": "Crate pad", "fn": "crate_pad", "kind": "pad", "width": 3, "args": {"crate": 0}},
	{"id": "pole", "label": "Pole (ladder)", "fn": "ladder", "kind": "ladder", "height": 6, "args": {}},
	{"id": "spin", "label": "Spin plate", "fn": "spin", "kind": "spin", "args": {"preset": 2}},
	{"id": "flag", "label": "Checkpoint flag", "fn": "flag", "kind": "flag", "args": {}},
	{"id": "extra", "label": "Required flag", "fn": "extra", "kind": "extra", "args": {}},
	{"id": "bonus", "label": "Bonus flag", "fn": "bonus", "kind": "bonus", "args": {"power": "run"}},
	{"id": "pickup", "label": "Power pickup", "fn": "pickup", "kind": "pickup", "args": {"power": "run"}},
	{"id": "door", "label": "Door to another level", "fn": "door", "kind": "door", "args": {"id": "door", "dir": 1, "to_level": 0, "to_door": "down"}},
	{"id": "fillet", "label": "Curved corner", "fn": "fillet", "kind": "fillet", "args": {"open_larger": false, "radius_tiles": 3.0, "ice": true}},
	{"id": "enemy", "label": "Walker (enemy)", "fn": "enemy", "kind": "enemy", "args": {}},
	{"id": "sentry", "label": "Sentry", "fn": "sentry", "kind": "sentry", "args": {}},
]
const KIND_NAMES := {"rope": "Rope", "plate": "Pressure plate", "gate": "Door", "chamber": "Acceleration chamber", "crate": "Crate", "pad": "Crate pad", "ladder": "Pole",
	"spin": "Spin plate", "flag": "Checkpoint flag", "extra": "Required flag", "bonus": "Bonus flag", "pickup": "Power pickup", "door": "Level door", "fillet": "Curved corner",
	"enemy": "Walker", "sentry": "Sentry"}
const CELL_NAMES := {1: "block", 3: "spikes", 4: "ice", 5: "ramp (rises right)", 6: "ramp (rises left)", 7: "anchor block"}

var world: Node
var grid: PolarGrid
var level := 0
var station_view: Node2D
var entities: Node2D
var rotor: Node2D
var active := false

var ops: Array = []
var selection: Array = []                  # [{"t": "cell", "ring", "sec"} or {"t": "obj", "kind", "i"}]
var center := Vector2.ZERO
var zoom := 0.5
var dirty := false

var _layer: CanvasLayer
var _panel: PanelContainer
var _props_box: VBoxContainer
var _status: Label
var _ghost: Label
var _hover := {}
var _mode := ""                            # "", "box", "move", "pan"
var _press_pos := Vector2.ZERO             # screen
var _press_world := Vector2.ZERO
var _press_item := {}
var _press_ctrl := false
var _press_copy := false
var _was_selected_before_press := false
var _anchor_point := Vector2.ZERO
var _move := Vector2.ZERO                  # (ds, dh) of the drag in progress
var _dup_armed := false
var _pal := ""
var _msg := ""
var _msg_time := 0.0


func setup(w: Node, g: PolarGrid, level_index: int, sv: Node2D, ent: Node2D, rot: Node2D) -> void:
	world = w
	grid = g
	level = level_index
	station_view = sv
	entities = ent
	rotor = rot
	process_mode = Node.PROCESS_MODE_ALWAYS
	z_index = 100
	ops = EditOps.load_ops(level)
	_build_ui()


# ---- on / off ---------------------------------------------------------------------------------------

func toggle() -> void:
	if not active:
		if get_tree().paused or (world.physics_mode != null and world.physics_mode.active):
			return
		active = true
		Game.editing = true
		get_tree().paused = true
		world.camera.process_mode = Node.PROCESS_MODE_ALWAYS          # (a paused camera would not follow the editor's moves)
		_layer.visible = true
		rotor.rotation = 0.0
		center = world.player.position
		zoom = 0.5
		selection.clear()
		_rebuild_props()
		_say("Edit mode: %d saved change(s) loaded" % ops.size())
	else:
		active = false
		Game.editing = false
		_layer.visible = false
		_pal = ""
		_ghost.visible = false
		selection.clear()
		_refresh(true)
		get_tree().paused = false
		world.camera.process_mode = Node.PROCESS_MODE_INHERIT
		world.rig.started = false
		world.update_camera(0.0, world.player.position, Vector2.ZERO, true)
	queue_redraw()


func _say(t: String) -> void:
	_msg = t
	_msg_time = 6.0


# ---- the interface ------------------------------------------------------------------------------------

func _build_ui() -> void:
	_layer = CanvasLayer.new()
	_layer.layer = 30
	_layer.visible = false
	add_child(_layer)
	_status = Label.new()
	_status.position = Vector2(12, 8)
	_status.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_status.add_theme_color_override("font_outline_color", Color.BLACK)
	_status.add_theme_constant_override("outline_size", 5)
	_layer.add_child(_status)
	_ghost = Label.new()
	_ghost.visible = false
	_ghost.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ghost.add_theme_color_override("font_outline_color", Color.BLACK)
	_ghost.add_theme_constant_override("outline_size", 5)
	_layer.add_child(_ghost)
	_panel = PanelContainer.new()
	_panel.anchor_left = 1.0
	_panel.anchor_right = 1.0
	_panel.anchor_top = 0.0
	_panel.anchor_bottom = 1.0
	_panel.offset_left = -270.0
	_panel.offset_right = 0.0
	_layer.add_child(_panel)
	var v := VBoxContainer.new()
	_panel.add_child(v)
	var t1 := Label.new()
	t1.text = "PALETTE  (drag onto the level)"
	v.add_child(t1)
	var sc := ScrollContainer.new()
	sc.custom_minimum_size = Vector2(0, 330)
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc)
	var pb := VBoxContainer.new()
	pb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(pb)
	for e in PALETTE:
		var b := Button.new()
		b.text = e["label"]
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.focus_mode = Control.FOCUS_NONE
		b.button_down.connect(_start_palette.bind(String(e["id"])))
		pb.add_child(b)
	var save := Button.new()
	save.text = "Save (Ctrl+S)"
	save.focus_mode = Control.FOCUS_NONE
	save.pressed.connect(_save)
	v.add_child(save)
	v.add_child(HSeparator.new())
	var t2 := Label.new()
	t2.text = "SELECTION"
	v.add_child(t2)
	var sc2 := ScrollContainer.new()
	sc2.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc2.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	v.add_child(sc2)
	_props_box = VBoxContainer.new()
	_props_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc2.add_child(_props_box)


func _rebuild_props() -> void:
	for c in _props_box.get_children():
		c.queue_free()
	var lab := Label.new()
	lab.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	lab.custom_minimum_size = Vector2(240, 0)
	_props_box.add_child(lab)
	if selection.is_empty():
		lab.text = "nothing selected"
		return
	if selection.size() > 1:
		var counts := {}
		for it in selection:
			var nm: String = "cells" if it["t"] == "cell" else String(KIND_NAMES.get(it["kind"], it["kind"]))
			counts[nm] = int(counts.get(nm, 0)) + 1
		var parts: Array = []
		for nm in counts:
			parts.append("%d %s" % [counts[nm], nm])
		lab.text = "%d things: %s" % [selection.size(), ", ".join(parts)]
		return
	var one: Dictionary = selection[0]
	if one["t"] == "cell":
		var t := EditOps.cell_type(grid, one["ring"], one["sec"])
		lab.text = "cell: %s   (ring %d, sector %d of %d)" % [CELL_NAMES.get(t, "empty"), one["ring"], one["sec"], grid.sectors[one["ring"]]]
		return
	var kind: String = one["kind"]
	var i: int = one["i"]
	var at := EditOps.at_of(grid, EditOps.key_point(grid, kind, i))
	lab.text = "%s   at sector %.1f, %.1f tiles up" % [KIND_NAMES.get(kind, kind), at[0], at[1]]
	for spec in EditOps.props_of(grid, kind, i):
		_add_prop_row(kind, i, spec)


func _add_prop_row(kind: String, i: int, spec: Dictionary) -> void:
	var row := HBoxContainer.new()
	var lab := Label.new()
	lab.text = spec["label"]
	lab.custom_minimum_size = Vector2(112, 0)
	row.add_child(lab)
	var key: String = spec["key"]
	match String(spec["type"]):
		"float", "int":
			var sb := SpinBox.new()
			sb.min_value = float(spec["min"])
			sb.max_value = float(spec["max"])
			sb.step = float(spec["step"])
			sb.value = float(spec["value"])
			sb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			sb.value_changed.connect(func(v: float) -> void: _on_prop(kind, i, key, v))
			row.add_child(sb)
		"bool":
			var cb := CheckBox.new()
			cb.button_pressed = bool(spec["value"])
			cb.toggled.connect(func(v: bool) -> void: _on_prop(kind, i, key, v))
			row.add_child(cb)
		"str":
			var le := LineEdit.new()
			le.text = String(spec["value"])
			le.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			le.text_submitted.connect(func(v: String) -> void: _on_prop(kind, i, key, v))
			le.focus_exited.connect(func() -> void: _on_prop(kind, i, key, le.text))
			row.add_child(le)
		"choice":
			var ob := OptionButton.new()
			var choices: Array = spec["choices"]
			var sel := 0
			for n in choices.size():
				ob.add_item(String(choices[n][1]), n)
				if choices[n][0] == spec["value"]:
					sel = n
			ob.select(sel)
			ob.size_flags_horizontal = Control.SIZE_EXPAND_FILL
			ob.item_selected.connect(func(n: int) -> void: _on_prop(kind, i, key, choices[n][0]))
			row.add_child(ob)
	_props_box.add_child(row)


func _on_prop(kind: String, i: int, key: String, v: Variant) -> void:
	if i >= EditOps.list_of(grid, kind).size():
		return
	for spec in EditOps.props_of(grid, kind, i):                # (nothing to do if it is unchanged: a LineEdit reports when it loses focus)
		if spec["key"] == key and spec["value"] == v:
			return
	var at := EditOps.at_of(grid, EditOps.key_point(grid, kind, i))
	_commit({"op": "set", "kind": kind, "at": at, "props": {key: v}})
	_refresh(false)


# ---- palette --------------------------------------------------------------------------------------------

func _start_palette(id: String) -> void:
	_pal = id
	_ghost.visible = true
	for e in PALETTE:
		if e["id"] == id:
			_ghost.text = String(e["label"])
	_ghost.position = get_viewport().get_mouse_position() + Vector2(14, 10)


func _palette_entry(id: String) -> Dictionary:
	for e in PALETTE:
		if e["id"] == id:
			return e
	return {}


## Drop palette entry `id` at world point q.
func _drop(id: String, q: Vector2) -> void:
	var e := _palette_entry(id)
	if e.is_empty():
		return
	if e.has("cell"):
		var c := EditOps.cell_of(grid, q)
		if c.x >= 0:
			_commit({"op": "cells", "type": int(e["cell"]), "runs": [[c.x, c.y, c.y]]})
			selection = [{"t": "cell", "ring": c.x, "sec": c.y}]
		_refresh(false)
		return
	var v := EditOps.sh(grid, q)
	var s := floori(v.x)
	var surface := roundf(v.y)                          # (things that stand on a surface: the nearest whole tile height)
	var args: Dictionary = (e["args"] as Dictionary).duplicate()
	var fn: String = e["fn"]
	var w := int(e.get("width", 1))
	match fn:
		"rope":
			args["s"] = s
			args["h"] = floorf(v.y) + 0.5
		"rope_crate":
			args["s"] = s
			args["h"] = floorf(v.y) + 0.5
			args["crate_s"] = s + int(args["crate_ds"])
			args["crate_h"] = maxf(floorf(v.y) - 6.0, 0.0)
			args.erase("crate_ds")
		"string":
			args["s0"] = s
			args["s1"] = s + int(e["span"])
			args["h"] = floorf(v.y) + 0.5
		"plate", "crate_pad":
			args["s0"] = s
			args["s1"] = s + w - 1
			args["h"] = surface
		"gate":
			args["s0"] = s
			args["s1"] = s + w - 1
			args["h_lo"] = surface
			args["h_hi"] = surface + float(e["height"])
		"chamber":
			args["s0"] = s
			args["s1"] = s + w - 1
			args["h_floor"] = surface
		"ladder":
			args["s"] = s
			args["h_lo"] = surface
			args["h_hi"] = surface + float(e["height"])
		"fillet":
			args["wall_edge"] = s
			args["h_floor"] = surface
		_:
			args["s"] = s
			args["h"] = surface
	var kind: String = e["kind"]
	_commit({"op": "add", "fn": fn, "args": args})
	selection = [{"t": "obj", "kind": kind, "i": EditOps.list_of(grid, kind).size() - 1}]
	_refresh(false)
	_say("added: %s" % String(e["label"]))


# ---- operations ---------------------------------------------------------------------------------------------

func _commit(op: Dictionary) -> void:
	if EditOps.apply_op(grid, op):
		ops.append(op)
		dirty = true


## After a change: redraw the blocks, put the objects (ropes, crates, ...) back as the level now has them.
func _refresh(settle: bool) -> void:
	station_view.build(grid)
	entities.restart(settle)
	entities.queue_redraw()
	_rebuild_props()
	queue_redraw()


func _save() -> void:
	if Game.web_mode:
		_say("Saving is disabled in the web version (the changes last until you reload)")
		return
	if EditOps.save_ops(level, ops):
		dirty = false
		_say("Saved %d change(s) to %s" % [ops.size(), ProjectSettings.globalize_path(EditOps.path(level))])
	else:
		_say("COULD NOT SAVE to %s" % EditOps.path(level))


func _cells_of_selection() -> Array:
	var out: Array = []
	for it in selection:
		if it["t"] == "cell":
			out.append(Vector2i(it["ring"], it["sec"]))
	return out


func _objects_of_selection() -> Array:
	var out: Array = []
	for it in selection:
		if it["t"] == "obj":
			out.append(it)
	return out


## Move (or copy) the selection by ds route sectors and dh tiles.
func _apply_move(ds: float, dh: float, copy: bool) -> void:
	var new_sel: Array = []
	for it in _objects_of_selection():
		var kind: String = it["kind"]
		var i: int = it["i"]
		var at := EditOps.at_of(grid, EditOps.key_point(grid, kind, i))
		_commit({"op": "copy" if copy else "move", "kind": kind, "at": at, "ds": ds, "dh": dh})
		new_sel.append({"t": "obj", "kind": kind, "i": EditOps.list_of(grid, kind).size() - 1 if copy else i})
	var cells := _cells_of_selection()
	var d := EditOps.delta(grid, ds, dh)
	for op in EditOps.cell_move_ops(grid, cells, ds, dh, copy):
		_commit(op)
	for c in cells:
		var nc := EditOps.cell_of(grid, EditOps.xf(EditOps.cell_center(grid, c.x, c.y), d))
		if nc.x >= 0:
			new_sel.append({"t": "cell", "ring": nc.x, "sec": nc.y})
	selection = new_sel
	_refresh(false)


func _delete_selection() -> void:
	if selection.is_empty():
		return
	var objs := _objects_of_selection()
	objs.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return int(a["i"]) > int(b["i"]))
	for it in objs:
		var kind: String = it["kind"]
		var i: int = it["i"]
		if i < EditOps.list_of(grid, kind).size():
			_commit({"op": "delete", "kind": kind, "at": EditOps.at_of(grid, EditOps.key_point(grid, kind, i))})
	var cells: Array = []
	for c in _cells_of_selection():
		if EditOps.cell_type(grid, c.x, c.y) != PolarGrid.EMPTY:
			cells.append(c)
	if not cells.is_empty():
		_commit({"op": "cells", "type": 0, "runs": EditOps.runs_of(cells)})
	selection.clear()
	_refresh(false)


# ---- picking -----------------------------------------------------------------------------------------------------

func _seg_dist(p: Vector2, a: Vector2, b: Vector2) -> float:
	var ab := b - a
	var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
	return p.distance_to(a + ab * t)


## The thing at world point q: small things first, then big ones (gates, chambers), then the cell. {} if none.
func _pick(q: Vector2) -> Dictionary:
	var tol := 14.0 / zoom
	var best := {}
	var best_score := 1e18
	for kind in EditOps.KINDS:
		var lst := EditOps.list_of(grid, kind)
		for i in range(EditOps.first_index(kind), lst.size()):
			var sh := EditOps.shape_of(grid, kind, i)
			var score := -1.0
			match String(sh["t"]):
				"pt":
					if q.distance_to(sh["p"]) < tol:
						score = q.distance_to(sh["p"])
				"line":
					if _seg_dist(q, sh["a"], sh["b"]) < maxf(tol, 0.0) or q.distance_to(sh["a"]) < maxf(tol, grid.tile * 0.55):
						score = 5.0
				"box":
					var r := q.length()
					var da := absf(wrapf(q.angle() - float(sh["ang"]), -PI, PI))
					if r >= float(sh["r0"]) - tol * 0.3 and r <= float(sh["r1"]) + tol * 0.3 and da <= float(sh["half"]) + tol * 0.3 / r:
						score = 1000.0 + (float(sh["r1"]) - float(sh["r0"])) * float(sh["half"]) * 2.0 * r * 0.01
			if score >= 0.0 and score < best_score:
				best_score = score
				best = {"t": "obj", "kind": kind, "i": i}
	if not best.is_empty():
		return best
	var c := EditOps.cell_of(grid, q)
	if c.x >= 0 and EditOps.cell_type(grid, c.x, c.y) != PolarGrid.EMPTY:
		return {"t": "cell", "ring": c.x, "sec": c.y}
	return {}


func _key(it: Dictionary) -> String:
	if it["t"] == "cell":
		return "c%d_%d" % [it["ring"], it["sec"]]
	return "o%s_%d" % [it["kind"], it["i"]]


func _in_selection(it: Dictionary) -> bool:
	var k := _key(it)
	for s in selection:
		if _key(s) == k:
			return true
	return false


func _item_point(it: Dictionary) -> Vector2:
	if it["t"] == "cell":
		return EditOps.cell_center(grid, it["ring"], it["sec"])
	return EditOps.key_point(grid, it["kind"], it["i"])


## Everything whose centre is inside the screen rectangle r.
func _in_rect(r: Rect2) -> Array:
	var out: Array = []
	var ct := get_viewport().get_canvas_transform()
	for kind in EditOps.KINDS:
		var lst := EditOps.list_of(grid, kind)
		for i in range(EditOps.first_index(kind), lst.size()):
			if r.has_point(ct * EditOps.key_point(grid, kind, i)):
				out.append({"t": "obj", "kind": kind, "i": i})
	var inv := ct.affine_inverse()
	var corners: Array = [inv * r.position, inv * Vector2(r.end.x, r.position.y), inv * r.end, inv * Vector2(r.position.x, r.end.y)]
	var inside := false
	var rmin := 1e18
	var rmax := 0.0
	for n in 4:
		var a: Vector2 = corners[n]
		var b: Vector2 = corners[(n + 1) % 4]
		rmax = maxf(rmax, a.length())
		rmin = minf(rmin, _seg_dist(Vector2.ZERO, a, b))
	var o_screen := ct * Vector2.ZERO
	if r.has_point(o_screen):
		inside = true
		rmin = 0.0
	var centroid: Vector2 = (corners[0] + corners[2]) * 0.5
	var ac := centroid.angle()
	var amin := 0.0
	var amax := 0.0
	for p in corners:
		var da := wrapf((p as Vector2).angle() - ac, -PI, PI)
		amin = minf(amin, da)
		amax = maxf(amax, da)
	var ring_lo := clampi(int((grid.outer_radius - rmax) / grid.tile), 0, grid.ring_count - 1)
	var ring_hi := clampi(int((grid.outer_radius - rmin) / grid.tile), 0, grid.ring_count - 1)
	var count := 0
	for ring in range(ring_lo, ring_hi + 1):
		var n := grid.sectors[ring]
		var s0 := 0
		var s1 := n - 1
		if not inside:
			s0 = floori(fposmod(ac + amin, TAU) / TAU * n)
			s1 = s0 + ceili((amax - amin) / TAU * n) + 1
		for s in range(s0, s1 + 1):
			var sec := posmod(s, n)
			if cell_type_fast(ring, sec) == PolarGrid.EMPTY:
				continue
			if r.has_point(ct * EditOps.cell_center(grid, ring, sec)):
				out.append({"t": "cell", "ring": ring, "sec": sec})
				count += 1
				if count > 30000:
					return out
	return out


func cell_type_fast(ring: int, sec: int) -> int:
	return grid.cells[grid.offsets[ring] + sec]


# ---- input ------------------------------------------------------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if _pal == "":
		return
	if event is InputEventMouseMotion:
		_ghost.position = get_viewport().get_mouse_position() + Vector2(14, 10)
	elif event is InputEventMouseButton and (event as InputEventMouseButton).button_index == MOUSE_BUTTON_LEFT and not (event as InputEventMouseButton).pressed:
		var id := _pal
		_pal = ""
		_ghost.visible = false
		if not _panel.get_global_rect().has_point(get_viewport().get_mouse_position()):
			_drop(id, get_global_mouse_position())


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and (event as InputEventKey).pressed and not (event as InputEventKey).echo:
		var ke := event as InputEventKey
		if ke.keycode == KEY_F2:
			toggle()
			get_viewport().set_input_as_handled()
			return
		if not active:
			return
		var shift: bool = ke.shift_pressed
		var ctrl: bool = ke.ctrl_pressed
		match ke.keycode:
			KEY_S:
				if ctrl:
					_save()
			KEY_DELETE, KEY_BACKSPACE:
				_delete_selection()
			KEY_D:
				if ctrl and not selection.is_empty():
					_dup_armed = true
					_say("Duplicate: drag the selection to where the copy goes (Esc cancels)")
			KEY_ESCAPE:
				_dup_armed = false
				selection.clear()
				_rebuild_props()
			KEY_LEFT:
				if shift and not selection.is_empty():
					_apply_move(1.0, 0.0, false)                      # (spinward is to the left, and route sectors count up that way)
			KEY_RIGHT:
				if shift and not selection.is_empty():
					_apply_move(-1.0, 0.0, false)
			KEY_UP:
				if shift and not selection.is_empty():
					_apply_move(0.0, 1.0, false)
			KEY_DOWN:
				if shift and not selection.is_empty():
					_apply_move(0.0, -1.0, false)
		get_viewport().set_input_as_handled()
		return
	if not active:
		return
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			zoom = clampf(zoom * 1.15, 0.04, 4.0)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			zoom = clampf(zoom / 1.15, 0.04, 4.0)
		elif mb.button_index == MOUSE_BUTTON_MIDDLE or mb.button_index == MOUSE_BUTTON_RIGHT:
			_mode = "pan" if mb.pressed else ""
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press(mb)
			else:
				_release(mb)
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _mode == "pan":
			center -= (mm.relative / zoom).rotated(world.camera.rotation)
		elif _mode == "move":
			_move = _drag_delta(get_global_mouse_position())
		queue_redraw()


func _press(mb: InputEventMouseButton) -> void:
	_press_pos = mb.position
	_press_world = get_global_mouse_position()
	_press_ctrl = mb.ctrl_pressed
	_press_copy = mb.alt_pressed or _dup_armed
	_press_item = _pick(_press_world)
	_was_selected_before_press = not _press_item.is_empty() and _in_selection(_press_item)
	_move = Vector2.ZERO
	if _press_item.is_empty():
		_mode = "box"
		return
	if not _in_selection(_press_item):
		if mb.ctrl_pressed:
			selection.append(_press_item)
		else:
			selection = [_press_item]
		_rebuild_props()
	_anchor_point = _item_point(_press_item)
	_mode = "move"


func _release(mb: InputEventMouseButton) -> void:
	var moved := mb.position.distance_to(_press_pos) > 5.0
	if _mode == "move":
		if moved and _move != Vector2.ZERO:
			_apply_move(_move.x, _move.y, _press_copy)
			_dup_armed = false
		elif not moved and _press_ctrl:
			# a ctrl-click on something already selected takes it out (one just added stays)
			var k := _key(_press_item)
			if _was_selected_before_press:
				selection = selection.filter(func(s: Dictionary) -> bool: return _key(s) != k)
				_rebuild_props()
	elif _mode == "box":
		if moved:
			var found := _in_rect(Rect2(_press_pos, mb.position - _press_pos).abs())
			if _press_ctrl:
				for it in found:
					if not _in_selection(it):
						selection.append(it)
			else:
				selection = found
		elif not _press_ctrl:
			selection.clear()
		_rebuild_props()
	_mode = ""
	_move = Vector2.ZERO
	queue_redraw()



## (ds, dh) of dragging the pressed thing to world point q, snapped to whole sectors and tiles.
func _drag_delta(q: Vector2) -> Vector2:
	var p1 := _anchor_point + (q - _press_world)
	var a := EditOps.sh(grid, _anchor_point)
	var b := EditOps.sh(grid, p1)
	var half := grid.base_sectors / 2.0
	return Vector2(roundf(wrapf(b.x - a.x, -half, half)), roundf(b.y - a.y))


# ---- every frame ------------------------------------------------------------------------------------------------------

func _process(dt: float) -> void:
	if not active:
		return
	var dir := Vector2.ZERO
	if not Input.is_key_pressed(KEY_SHIFT):
		dir.x = float(Input.is_key_pressed(KEY_RIGHT) or Input.is_key_pressed(KEY_D)) - float(Input.is_key_pressed(KEY_LEFT) or Input.is_key_pressed(KEY_A))
		dir.y = float(Input.is_key_pressed(KEY_DOWN) or Input.is_key_pressed(KEY_S)) - float(Input.is_key_pressed(KEY_UP) or Input.is_key_pressed(KEY_W))
		if Input.is_key_pressed(KEY_CTRL):
			dir = Vector2.ZERO                             # (Ctrl+S, Ctrl+D are commands)
	var cam: Camera2D = world.camera
	center += dir.rotated(cam.rotation) * (900.0 * dt / zoom)
	cam.position = center
	cam.rotation = atan2(-center.x, center.y) if center.length() > 1.0 else 0.0
	cam.zoom = Vector2.ONE * zoom
	cam.force_update_scroll()
	_hover = _pick(get_global_mouse_position()) if (_mode == "" and _pal == "") else {}
	_msg_time = maxf(_msg_time - dt, 0.0)
	_status.text = "EDIT MODE   level %d: %s   %d change%s%s\n" % [level + 1, Levels.NAMES[level], ops.size(), "" if ops.size() == 1 else "s", "  (UNSAVED)" if dirty else ""] \
		+ "click / ctrl-click / drag a box: select     drag a selection: move (Alt: copy)     Del: delete     Ctrl+D: duplicate     Shift+arrows: nudge     Ctrl+S: save     F2: play\n" \
		+ "arrows / WASD / middle drag: pan     wheel: zoom     the palette on the right makes new things     %s" % (_msg if _msg_time > 0.0 else "")
	queue_redraw()
	entities.queue_redraw()


# ---- drawing (in the station's frame: the rotor does not turn in edit mode) --------------------------------------------

func _cell_poly(ring: int, sec: int) -> PackedVector2Array:
	var n := grid.sectors[ring]
	var r1 := grid.outer_radius - ring * grid.tile
	var r0 := r1 - grid.tile
	var a0 := TAU * sec / n
	var a1 := TAU * (sec + 1) / n
	var pts := PackedVector2Array()
	for k in 5:
		pts.append(Vector2.from_angle(lerpf(a0, a1, k / 4.0)) * r1)
	for k in 5:
		pts.append(Vector2.from_angle(lerpf(a1, a0, k / 4.0)) * r0)
	pts.append(pts[0])
	return pts


func _box_poly(sh: Dictionary) -> PackedVector2Array:
	var a0: float = float(sh["ang"]) - float(sh["half"])
	var a1: float = float(sh["ang"]) + float(sh["half"])
	var pts := PackedVector2Array()
	for k in 7:
		pts.append(Vector2.from_angle(lerpf(a0, a1, k / 6.0)) * float(sh["r1"]))
	for k in 7:
		pts.append(Vector2.from_angle(lerpf(a1, a0, k / 6.0)) * float(sh["r0"]))
	pts.append(pts[0])
	return pts


func _draw_item(it: Dictionary, col: Color, w: float, offset := Vector2.ZERO) -> void:
	if it["t"] == "cell":
		var ring: int = it["ring"]
		var sec: int = it["sec"]
		if offset == Vector2.ZERO:
			draw_polyline(_cell_poly(ring, sec), col, w)
		else:
			var nc := EditOps.cell_of(grid, EditOps.xf(EditOps.cell_center(grid, ring, sec), EditOps.delta(grid, offset.x, offset.y)))
			if nc.x >= 0:
				draw_polyline(_cell_poly(nc.x, nc.y), col, w)
		return
	var kind: String = it["kind"]
	var i: int = it["i"]
	if i >= EditOps.list_of(grid, kind).size():
		return
	var sh := EditOps.shape_of(grid, kind, i)
	var d := EditOps.delta(grid, offset.x, offset.y)
	match String(sh["t"]):
		"pt":
			draw_arc(EditOps.xf(sh["p"], d), 14.0, 0.0, TAU, 24, col, w)
		"line":
			draw_line(EditOps.xf(sh["a"], d), EditOps.xf(sh["b"], d), col, w * 1.5)
			draw_arc(EditOps.xf(sh["a"], d), 16.0, 0.0, TAU, 24, col, w)
		"box":
			var moved := sh.duplicate()
			moved["ang"] = float(sh["ang"]) + d.x
			moved["r0"] = float(sh["r0"]) + d.y
			moved["r1"] = float(sh["r1"]) + d.y
			draw_polyline(_box_poly(moved), col, w)


func _draw() -> void:
	if not active:
		return
	var w := 2.0 / zoom
	for it in selection:
		_draw_item(it, Color(1.0, 0.9, 0.2), w)
	if not _hover.is_empty() and not _in_selection(_hover):
		_draw_item(_hover, Color(1.0, 1.0, 1.0, 0.55), w * 0.7)
	if _mode == "move" and _move != Vector2.ZERO:
		var n := 0
		for it in selection:
			_draw_item(it, Color(0.4, 1.0, 0.5, 0.8) if not _press_copy else Color(0.4, 0.8, 1.0, 0.8), w, _move)
			n += 1
			if n > 3000:
				break
	elif _mode == "box":
		var ct := get_viewport().get_canvas_transform().affine_inverse()
		var m := get_viewport().get_mouse_position()
		var r := Rect2(_press_pos, m - _press_pos).abs()
		var poly := PackedVector2Array([ct * r.position, ct * Vector2(r.end.x, r.position.y), ct * r.end, ct * Vector2(r.position.x, r.end.y), ct * r.position])
		draw_polyline(poly, Color(0.5, 0.8, 1.0), w)
	if _pal != "":
		var q := get_global_mouse_position()
		var v := EditOps.sh(grid, q)
		var p := Vector2.from_angle(PolarGrid.design_to_angle(-(floorf(v.x) + 0.5) * 360.0 / grid.base_sectors)) * (grid.floor_radius - roundf(v.y) * grid.tile)
		draw_arc(p, 12.0, 0.0, TAU, 20, Color(0.4, 1.0, 0.5), w * 1.5)
