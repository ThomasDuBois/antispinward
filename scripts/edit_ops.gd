extends RefCounted
## Level edits as a short list of changes on top of the level the builder code makes. The file edits/level_<n>.json holds the list; Levels.build applies it, so
## a saved edit is in the game at once. Every change the editor makes is one of these operations, applied (in order) to the live level and kept in the list:
##
##   {"op": "cells", "type": 1, "runs": [[ring, sector0, sector1], ...]}        set cells (type 0 clears them)
##   {"op": "add", "fn": "rope", "args": {"s": 50, "h": 8.5, "length_tiles": 6, ...}}   a builder call (the level_builder.gd function of that name), or one of ours
##   {"op": "move", "kind": "rope", "at": [s, h], "ds": 2, "dh": -1}              move the object whose key point is at route sector s, h tiles up
##   {"op": "copy", ...same...}   a copy, moved       {"op": "delete", "kind": ..., "at": [s, h]}
##   {"op": "set", "kind": "rope", "at": [s, h], "props": {"length_tiles": 7}}    change properties (see props_of)
##
## Objects are found by their position, as it is when that operation runs: (s, h) = route sector and height in tiles of the object's key point.

const PolarGrid = preload("res://scripts/polar_grid.gd")
const LevelBuilder = preload("res://scripts/level_builder.gd")
const CrateCtl = preload("res://scripts/crate_ctl.gd")

const DIR := "res://edits/"

## The kinds of objects, and the lists in the grid that hold them. flag = the checkpoints after the spawn.
const KINDS := ["rope", "plate", "gate", "chamber", "crate", "pad", "ladder", "spin", "flag", "extra", "bonus", "pickup", "door", "fillet", "enemy", "sentry"]
const POINT_KINDS := ["crate", "flag", "extra", "enemy", "sentry"]       # kinds that are bare Vector2s in their list
const POWERS := ["run", "thrusters", "blaster", "grapple", "spin_control"]

## The parameters of the builder functions that "add" can call, in order.
const FN_ARGS := {
	"rope": ["s", "h", "length_tiles", "k", "segments", "mass", "decay", "folded"],
	"rope_crate": ["s", "h", "length_tiles", "k", "crate_s", "crate_h", "crate_mass", "segments", "mass", "decay"],
	"string": ["s0", "s1", "h", "ratio", "k", "segments", "mass", "decay", "walkable"],
	"plate": ["id", "s0", "s1", "h", "threshold", "latched"],
	"gate": ["id", "s0", "s1", "h_lo", "h_hi", "bridge"],
	"chamber": ["s0", "s1", "h_floor", "dir", "g_number", "roof"],
	"crate_pad": ["crate", "s0", "s1", "h"],
	"ladder": ["s", "h_lo", "h_hi"],
	"fillet": ["wall_edge", "open_larger", "h_floor", "radius_tiles", "ice"],
}
const INT_ARGS := ["s", "s0", "s1", "crate_s", "segments", "dir", "crate", "wall_edge", "preset", "to_level"]
const STR_ARGS := ["id", "power", "to_door"]
const BOOL_ARGS := ["latched", "bridge", "ice", "open_larger", "folded", "roof", "walkable"]


# ---- the file ----------------------------------------------------------------------------------

static func path(level: int) -> String:
	return DIR + "level_%d.json" % level


static func load_ops(level: int) -> Array:
	if not FileAccess.file_exists(path(level)):
		return []
	var f := FileAccess.open(path(level), FileAccess.READ)
	if f == null:
		return []
	var data = JSON.parse_string(f.get_as_text())
	return data if data is Array else []


static func save_ops(level: int, ops: Array) -> bool:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(DIR))
	var f := FileAccess.open(path(level), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(ops, "\t"))
	return true


# ---- coordinates ---------------------------------------------------------------------------------

## (route sector, height in tiles above the floor) of a point.
static func sh(g: PolarGrid, p: Vector2) -> Vector2:
	return Vector2(LevelBuilder.route_sector(p, g.base_sectors), (g.floor_radius - p.length()) / g.tile)


static func at_of(g: PolarGrid, p: Vector2) -> Array:
	var v := sh(g, p)
	return [snappedf(v.x, 0.01), snappedf(v.y, 0.01)]


static func _same_at(g: PolarGrid, p: Vector2, at: Array) -> bool:
	var v := sh(g, p)
	var half := g.base_sectors / 2.0
	return absf(wrapf(v.x - float(at[0]), -half, half)) < 0.06 and absf(v.y - float(at[1])) < 0.06


## The turn (radians) and radial shift (px) of a move by ds route sectors and dh tiles up.
static func delta(g: PolarGrid, ds: float, dh: float) -> Vector2:
	var da := deg_to_rad(ds * 360.0 / g.base_sectors)
	return Vector2(da, -dh * g.tile)


static func xf(p: Vector2, d: Vector2) -> Vector2:
	var l := p.length()
	if l < 1e-6:
		return p
	return p.rotated(d.x) * ((l + d.y) / l)


# ---- cells ---------------------------------------------------------------------------------------

static func cell_of(g: PolarGrid, q: Vector2) -> Vector2i:
	var ring := int((g.outer_radius - q.length()) / g.tile)
	if ring < 0 or ring >= g.ring_count:
		return Vector2i(-1, -1)
	var n := g.sectors[ring]
	return Vector2i(ring, mini(int(fposmod(atan2(q.y, q.x), TAU) / TAU * n), n - 1))


static func cell_center(g: PolarGrid, ring: int, sec: int) -> Vector2:
	return Vector2.from_angle((sec + 0.5) * TAU / g.sectors[ring]) * g.ring_mid_radius(ring)


static func cell_type(g: PolarGrid, ring: int, sec: int) -> int:
	return g.cells[g.offsets[ring] + posmod(sec, g.sectors[ring])]


static func set_cell(g: PolarGrid, ring: int, sec: int, type: int) -> void:
	g.cells[g.offsets[ring] + posmod(sec, g.sectors[ring])] = type


## Runs [ring, sector0, sector1] of a set of cells (Vector2i(ring, sector)).
static func runs_of(cells: Array) -> Array:
	var by_ring := {}
	for c in cells:
		if not by_ring.has(c.x):
			by_ring[c.x] = []
		by_ring[c.x].append(c.y)
	var runs: Array = []
	var rings := by_ring.keys()
	rings.sort()
	for r in rings:
		var secs: Array = by_ring[r]
		secs.sort()
		var a: int = secs[0]
		var b: int = secs[0]
		for i in range(1, secs.size()):
			if secs[i] == b + 1:
				b = secs[i]
			elif secs[i] != b:
				runs.append([r, a, b])
				a = secs[i]
				b = secs[i]
		runs.append([r, a, b])
	return runs


## The operations that move cells (Vector2i list) by (ds, dh); copy keeps the originals.
static func cell_move_ops(g: PolarGrid, cells: Array, ds: float, dh: float, copy: bool) -> Array:
	var d := delta(g, ds, dh)
	var gone: Array = []
	var by_type := {}
	for c in cells:
		var t := cell_type(g, c.x, c.y)
		if t == PolarGrid.EMPTY:
			continue
		gone.append(c)
		var nc := cell_of(g, xf(cell_center(g, c.x, c.y), d))
		if nc.x < 0:
			continue
		if not by_type.has(t):
			by_type[t] = []
		by_type[t].append(nc)
	var ops: Array = []
	if not copy and not gone.is_empty():
		ops.append({"op": "cells", "type": 0, "runs": runs_of(gone)})
	for t in by_type:
		ops.append({"op": "cells", "type": t, "runs": runs_of(by_type[t])})
	return ops


# ---- the objects -----------------------------------------------------------------------------------

static func list_of(g: PolarGrid, kind: String) -> Array:
	match kind:
		"rope": return g.ropes
		"plate": return g.plates
		"gate": return g.gates
		"chamber": return g.chambers
		"crate": return g.crate_spawns
		"pad": return g.crate_pads
		"ladder": return g.ladders
		"spin": return g.spin_buttons
		"flag": return g.checkpoints
		"extra": return g.extra_flags
		"bonus": return g.bonus_flags
		"pickup": return g.pickups
		"door": return g.doors
		"fillet": return g.fillets
		"enemy": return g.enemy_spawns
		"sentry": return g.sentry_spawns
	return []


static func first_index(kind: String) -> int:
	return 1 if kind == "flag" else 0


static func key_point(g: PolarGrid, kind: String, i: int) -> Vector2:
	var o = list_of(g, kind)[i]
	match kind:
		"rope": return o["anchor"]
		"plate", "pad", "spin", "bonus", "pickup", "door": return o["pos"]
		"gate": return Vector2.from_angle(o["ang"]) * (0.5 * (float(o["r_in"]) + float(o["r_out"])))
		"chamber": return Vector2.from_angle(o["ang"]) * (float(o["floor_r"]) - 0.5 * float(o["height"]))
		"ladder": return Vector2.from_angle(o["ang"]) * (0.5 * (float(o["r_lo"]) + float(o["r_hi"])))
		"fillet": return Vector2.from_angle(o["ang"]) * (float(o["floor_r"]) - 0.5 * float(o["R"]))
	return o


## How to draw and hit an object: {"t": "pt", "p"}, {"t": "line", "a", "b"} or {"t": "box", "ang", "half" (radians), "r0", "r1"} (a patch of the ring).
static func shape_of(g: PolarGrid, kind: String, i: int) -> Dictionary:
	var o = list_of(g, kind)[i]
	match kind:
		"rope":
			var a: Vector2 = o["anchor"]
			if o.has("anchor2"):
				return {"t": "line", "a": a, "b": o["anchor2"]}
			if o.has("crate"):
				return {"t": "line", "a": a, "b": o["crate"]}
			return {"t": "line", "a": a, "b": a + a.normalized() * float(o["length"])}
		"plate", "pad":
			var p: Vector2 = o["pos"]
			return {"t": "box", "ang": p.angle(), "half": float(o["half_w"]) / p.length(), "r0": p.length() - 5.0, "r1": p.length() + 5.0}
		"gate":
			return {"t": "box", "ang": o["ang"], "half": o["half_ang"], "r0": o["r_in"], "r1": o["r_out"]}
		"chamber":
			var fr: float = o["floor_r"]
			return {"t": "box", "ang": o["ang"], "half": 0.5 * float(o["length"]) / fr, "r0": fr - float(o["height"]), "r1": fr}
		"ladder":
			return {"t": "box", "ang": o["ang"], "half": float(o["half_w"]) / float(o["r_hi"]), "r0": o["r_lo"], "r1": o["r_hi"]}
	return {"t": "pt", "p": key_point(g, kind, i)}


static func find(g: PolarGrid, kind: String, at: Array) -> int:
	var lst := list_of(g, kind)
	for i in range(first_index(kind), lst.size()):
		if _same_at(g, key_point(g, kind, i), at):
			return i
	return -1


static func _recentre(g: PolarGrid, q: Vector2) -> Vector2:
	var c := cell_of(g, q)
	if c.x < 0:
		return q
	return cell_center(g, c.x, c.y)


static func _anchor_cells(g: PolarGrid, o: Dictionary, type: int, only_anchor := false) -> void:
	for key in ["anchor", "anchor2"]:
		if o.has(key):
			var c := cell_of(g, o[key])
			if c.x >= 0 and (not only_anchor or cell_type(g, c.x, c.y) == PolarGrid.ANCHOR):
				set_cell(g, c.x, c.y, type)


## Move object i of a kind by d (see delta). Ropes take their anchor blocks along.
static func move_obj(g: PolarGrid, kind: String, i: int, d: Vector2) -> void:
	var lst := list_of(g, kind)
	var o = lst[i]
	match kind:
		"rope":
			_anchor_cells(g, o, PolarGrid.EMPTY, true)
			o["anchor"] = _recentre(g, xf(o["anchor"], d))
			if o.has("anchor2"):
				o["anchor2"] = _recentre(g, xf(o["anchor2"], d))
			if o.has("crate"):
				o["crate"] = xf(o["crate"], d)
			_anchor_cells(g, o, PolarGrid.ANCHOR)
		"plate", "pad", "spin", "bonus", "pickup", "door":
			o["pos"] = xf(o["pos"], d)
		"gate":
			o["ang"] = float(o["ang"]) + d.x
			o["r_in"] = float(o["r_in"]) + d.y
			o["r_out"] = float(o["r_out"]) + d.y
		"chamber", "fillet":
			o["ang"] = float(o["ang"]) + d.x
			o["floor_r"] = float(o["floor_r"]) + d.y
		"ladder":
			o["ang"] = float(o["ang"]) + d.x
			o["r_lo"] = float(o["r_lo"]) + d.y
			o["r_hi"] = float(o["r_hi"]) + d.y
		_:
			lst[i] = xf(o, d)


static func delete_obj(g: PolarGrid, kind: String, i: int) -> void:
	var lst := list_of(g, kind)
	if kind == "rope":
		_anchor_cells(g, lst[i], PolarGrid.EMPTY, true)
	if kind == "crate":
		if i < g.crate_masses.size():
			g.crate_masses.remove_at(i)
		for j in range(g.crate_pads.size() - 1, -1, -1):
			var pad: Dictionary = g.crate_pads[j]
			if int(pad["crate"]) == i:
				g.crate_pads.remove_at(j)
			elif int(pad["crate"]) > i:
				pad["crate"] = int(pad["crate"]) - 1
	lst.remove_at(i)


## A copy of object i, moved by d, at the end of its list. Returns its index.
static func copy_obj(g: PolarGrid, kind: String, i: int, d: Vector2) -> int:
	var lst := list_of(g, kind)
	var o = lst[i]
	if o is Dictionary:
		var c: Dictionary = o.duplicate(true)
		for key in ["load", "down", "cd", "lift", "active", "drew", "age"]:
			if c.has(key):
				c[key] = 0.0 if key in ["load", "cd", "lift", "age"] else false
		if c.has("charge"):
			c["charge"] = 1.0
		if c.has("open"):
			c["open"] = false
		lst.append(c)
	else:
		lst.append(o)
		if kind == "crate":
			while g.crate_masses.size() < lst.size() - 1:
				g.crate_masses.append(CrateCtl.MASS)
			g.crate_masses.append(g.crate_masses[i] if i < g.crate_masses.size() else CrateCtl.MASS)
	var n := lst.size() - 1
	move_obj(g, kind, n, d)
	return n


# ---- the operations ----------------------------------------------------------------------------------

static func apply(g: PolarGrid, ops: Array) -> void:
	for op in ops:
		apply_op(g, op)


## Apply one operation. Returns false (and does nothing) if its target is not there.
static func apply_op(g: PolarGrid, op: Dictionary) -> bool:
	match str(op.get("op", "")):
		"cells":
			for run in op["runs"]:
				for s in range(int(run[1]), int(run[2]) + 1):
					set_cell(g, int(run[0]), s, int(op["type"]))
			return true
		"add":
			return add(g, str(op["fn"]), op["args"])
		"move", "copy", "delete", "set":
			var kind := str(op["kind"])
			var i := find(g, kind, op["at"])
			if i < 0:
				push_warning("edit: no %s at %s" % [kind, str(op["at"])])
				return false
			match str(op["op"]):
				"move":
					move_obj(g, kind, i, delta(g, float(op["ds"]), float(op["dh"])))
				"copy":
					copy_obj(g, kind, i, delta(g, float(op["ds"]), float(op["dh"])))
				"delete":
					delete_obj(g, kind, i)
				"set":
					for key in op["props"]:
						set_prop(g, kind, i, key, op["props"][key])
			return true
	return false


static func _coerce(name: String, v):
	if name in INT_ARGS:
		return int(v)
	if name in STR_ARGS:
		return str(v)
	if name in BOOL_ARGS:
		return bool(v)
	return float(v)


## Create something: a builder function (see FN_ARGS) or one of ours (a bare marker at route sector s, h tiles up).
static func add(g: PolarGrid, fn: String, args: Dictionary) -> bool:
	if FN_ARGS.has(fn):
		var a: Array = [g]
		for name in FN_ARGS[fn]:
			if not args.has(name):
				break
			a.append(_coerce(name, args[name]))
		LevelBuilder.new().callv(fn, a)         # (static functions can be called by name through an instance)
		return true
	var s := int(args.get("s", 0))
	var h := float(args.get("h", 0.0))
	match fn:
		"crate":
			g.crate_spawns.append(LevelBuilder.stand(g, s, h))
			if args.has("mass") or not g.crate_masses.is_empty():
				while g.crate_masses.size() < g.crate_spawns.size() - 1:
					g.crate_masses.append(CrateCtl.MASS)
				g.crate_masses.append(float(args.get("mass", CrateCtl.MASS)))
		"flag":
			g.checkpoints.append(LevelBuilder.stand(g, s, h))
		"extra":
			g.extra_flags.append(LevelBuilder.stand(g, s, h))
		"enemy":
			g.enemy_spawns.append(LevelBuilder.stand(g, s, h))
		"sentry":
			g.sentry_spawns.append(LevelBuilder.stand(g, s, h))
		"bonus":
			g.bonus_flags.append({"pos": LevelBuilder.stand(g, s, h), "power": str(args.get("power", "run"))})
		"pickup":
			g.pickups.append({"pos": LevelBuilder.stand(g, s, h, 30.0), "power": str(args.get("power", "run"))})
		"spin":
			g.spin_buttons.append({"pos": LevelBuilder.stand(g, s, h, 4.0), "preset": int(args.get("preset", 2))})
		"door":
			g.add_door(str(args.get("id", "door")), LevelBuilder.stand(g, s, h), int(args.get("dir", 1)), int(args.get("to_level", 0)), str(args.get("to_door", "down")))
		_:
			return false
	return true


# ---- properties ----------------------------------------------------------------------------------------

static func _num(key: String, label: String, v: float, lo: float, hi: float, step: float) -> Dictionary:
	return {"key": key, "label": label, "type": "float", "value": v, "min": lo, "max": hi, "step": step}


## What can be edited on object i: [{key, label, type ("float", "int", "bool", "str", "choice"), value, min, max, step, choices}].
static func props_of(g: PolarGrid, kind: String, i: int) -> Array:
	var o = list_of(g, kind)[i]
	var out: Array = []
	match kind:
		"rope":
			if o.has("anchor2"):
				out.append(_num("ratio", "length / distance", float(o["length"]) / (o["anchor"] as Vector2).distance_to(o["anchor2"]), 0.5, 1.5, 0.005))
			else:
				out.append(_num("length_tiles", "length (tiles)", float(o["length"]) / g.tile, 0.5, 60.0, 0.5))
			out.append(_num("k", "spring k", float(o["k"]), 1.0, 1000.0, 1.0))
			out.append({"key": "segments", "label": "segments", "type": "int", "value": int(o.get("segments", 16)), "min": 2, "max": 128, "step": 1})
			out.append(_num("mass", "mass", float(o.get("mass", 0.1)), 0.005, 5.0, 0.005))
			out.append(_num("decay", "decay (s)", float(o.get("decay", 1.5)), 0.1, 20.0, 0.1))
			if not o.has("anchor2") and not o.has("crate"):
				out.append({"key": "folded", "label": "starts folded up", "type": "bool", "value": bool(o.get("folded", false))})
			if o.has("crate"):
				var cm: float = float(o.get("crate_mass", CrateCtl.MASS))
				var ch: float = (g.floor_radius - (o["crate"] as Vector2).length() - 10.0 * clampf(sqrt(cm / CrateCtl.MASS), 1.0, 2.0) - 0.1) / g.tile
				out.append({"key": "crate_s", "label": "crate at sector", "type": "int", "value": floori(sh(g, o["crate"]).x), "min": -2000, "max": 2000, "step": 1})
				out.append(_num("crate_h", "crate surface (tiles up)", snappedf(ch, 0.01), -10.0, 80.0, 0.5))
				out.append(_num("crate_mass", "crate mass", cm, 0.05, 4.0, 0.05))
		"plate":
			out.append(_num("threshold", "threshold", float(o["threshold"]), 0.0, 5.0, 0.01))
			out.append({"key": "gate", "label": "opens gate", "type": "str", "value": str(o["gate"])})
			out.append({"key": "latched", "label": "latched", "type": "bool", "value": bool(o["latched"])})
			out.append(_num("width_tiles", "width (tiles)", 2.0 * float(o["half_w"]) / g.tile, 1.0, 30.0, 1.0))
		"gate":
			out.append({"key": "id", "label": "id", "type": "str", "value": str(o["id"])})
			out.append({"key": "bridge", "label": "bridge", "type": "bool", "value": bool(o["bridge"])})
			out.append(_num("h_lo", "bottom (tiles up)", (g.floor_radius - float(o["r_out"])) / g.tile, -10.0, 60.0, 0.5))
			out.append(_num("h_hi", "top (tiles up)", (g.floor_radius - float(o["r_in"])) / g.tile, -10.0, 60.0, 0.5))
			out.append(_num("width", "width (sectors)", 2.0 * float(o["half_ang"]) / (TAU / g.base_sectors), 1.0, 30.0, 1.0))
		"chamber":
			out.append(_num("g", "strength (g)", float(o["g"]), 0.1, 30.0, 0.1))
			out.append({"key": "dir", "label": "direction", "type": "choice", "value": int(o["dir"]), "choices": [[-1, "left (spinward)"], [1, "right"]]})
			out.append(_num("length_tiles", "length (tiles)", float(o["length"]) / g.tile, 1.0, 60.0, 1.0))
		"crate":
			out.append(_num("mass", "mass", g.crate_masses[i] if i < g.crate_masses.size() else CrateCtl.MASS, 0.05, 4.0, 0.05))
		"pad":
			out.append({"key": "crate", "label": "crate number", "type": "int", "value": int(o["crate"]), "min": 0, "max": 30, "step": 1})
			out.append(_num("width_tiles", "width (tiles)", 2.0 * float(o["half_w"]) / g.tile, 1.0, 30.0, 1.0))
		"ladder":
			out.append(_num("half_w", "half width (px)", float(o["half_w"]), 4.0, 60.0, 1.0))
		"spin":
			if o.has("omega"):
				out.append(_num("omega", "spin (rad/s)", float(o["omega"]), 0.0, 2.0, 0.01))
			else:
				out.append({"key": "preset", "label": "gravity preset 0-9", "type": "int", "value": int(o["preset"]), "min": 0, "max": 9, "step": 1})
		"pickup", "bonus":
			var ch: Array = []
			for p in POWERS:
				ch.append([p, p])
			out.append({"key": "power", "label": "power", "type": "choice", "value": str(o["power"]), "choices": ch})
		"door":
			out.append({"key": "id", "label": "id", "type": "str", "value": str(o["id"])})
			out.append({"key": "dir", "label": "direction", "type": "choice", "value": int(o["dir"]), "choices": [[1, "up"], [-1, "down"]]})
			out.append({"key": "to_level", "label": "to level", "type": "int", "value": int(o["to_level"]), "min": 0, "max": 20, "step": 1})
			out.append({"key": "to_door", "label": "to door", "type": "str", "value": str(o["to_door"])})
		"fillet":
			out.append({"key": "ice", "label": "ice", "type": "bool", "value": bool(o["ice"])})
			out.append(_num("radius_tiles", "radius (tiles)", float(o["R"]) / g.tile, 1.0, 20.0, 0.5))
			out.append({"key": "dir", "label": "open side", "type": "choice", "value": int(o["dir"]), "choices": [[-1, "-1"], [1, "+1"]]})
	return out


static func set_prop(g: PolarGrid, kind: String, i: int, key: String, v) -> void:
	var lst := list_of(g, kind)
	var o = lst[i]
	if kind == "crate" and key == "mass":
		while g.crate_masses.size() < lst.size():
			g.crate_masses.append(CrateCtl.MASS)
		g.crate_masses[i] = float(v)
		return
	if kind == "rope" and key in ["crate_s", "crate_h", "crate_mass"]:
		var cm: float = float(o.get("crate_mass", CrateCtl.MASS))
		var half := 10.0 * clampf(sqrt(cm / CrateCtl.MASS), 1.0, 2.0)
		var cs: int = floori(sh(g, o["crate"]).x)
		var chh: float = (g.floor_radius - (o["crate"] as Vector2).length() - half - 0.1) / g.tile
		if key == "crate_s":
			cs = int(v)
		elif key == "crate_h":
			chh = float(v)
		else:
			cm = float(v)
			half = 10.0 * clampf(sqrt(cm / CrateCtl.MASS), 1.0, 2.0)
			o["crate_mass"] = cm
		o["crate"] = LevelBuilder.stand(g, float(cs), chh, half)
		return
	match key:
		"ratio":
			o["length"] = (o["anchor"] as Vector2).distance_to(o["anchor2"]) * float(v)
		"length_tiles":
			if kind == "chamber":
				o["length"] = float(v) * g.tile
				o["capacity"] = float(o["accel"]) * float(o["length"])
			else:
				o["length"] = float(v) * g.tile
		"width_tiles":
			o["half_w"] = 0.5 * float(v) * g.tile
		"h_lo":
			o["r_out"] = g.floor_radius - float(v) * g.tile
		"h_hi":
			o["r_in"] = g.floor_radius - float(v) * g.tile
		"width":
			o["half_ang"] = 0.5 * float(v) * TAU / g.base_sectors
		"g":
			o["g"] = float(v)
			o["accel"] = float(v) * PolarGrid.NOMINAL_G
			o["capacity"] = float(o["accel"]) * float(o["length"])
		"radius_tiles":
			o["R"] = float(v) * g.tile
		"segments", "dir", "crate", "preset", "to_level":
			o[key] = int(v)
		"id", "gate", "power", "to_door":
			o[key] = str(v)
		"latched", "bridge", "ice", "folded":
			o[key] = bool(v)
		_:
			o[key] = float(v)
