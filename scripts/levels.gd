extends RefCounted
## The stack of levels: parallel disks along the station's axis. Index 0 is the bottom.
## A door with dir=+1 leads up to the door named `to_door` in level `to_level`; dir=-1 leads down.
## Levels may have different sizes, but two doors that connect must sit at the same radius.
##
## The station has ONE spin, shared by every level: it carries over when you change level (so the
## gravity at the rim of a bigger ring is higher, and a smaller ring's lower). A level that needs a
## different spin gets a spin button (grid.spin_buttons); a change warns with the red light first.

const LevelBuilder = preload("res://scripts/level_builder.gd")
const PolarGrid = preload("res://scripts/polar_grid.gd")
const EditOps = preload("res://scripts/edit_ops.gd")

const NAMES := ["The Ring", "The Scaffold", "The Long Fall", "The Governor", "The Cargo Dock", "The Rope Yard", "The Rope Lab", "The Rope Track", "The Test Ring", "The Pendulum", "The Soft Bridge", "The Launchers", "Drift"]
## Level 0: a real-size ring (50 m radius for a 1.8 m player) with a control panel for 1/6 g, 1 g and 3 g. Only reachable from the start menu: no door leads to it or from it.
const LAB := 8
const DRIFT := 12
const RADIUS_TOLERANCE := 1.0
## The spin the station starts with: this rim gravity (px/s^2) at the small ring's outer radius.
const REFERENCE_RADIUS := 2000.0
const REFERENCE_RIM_GRAVITY := 1350.0


static var _layouts := {}


## The flags a level has: {"normal": [ids], "bonus": [{id, power}]}. Ids: "cp<k>" (checkpoint k, the spawn is not a flag),
## "x<i>" (other required flags), "fin" (the finish flag near the door up), "b<i>" (bonus flags). All normal flags must be touched
## to open the door up. Built from the level once and remembered.
static func flag_layout(index: int) -> Dictionary:
	if not _layouts.has(index):
		_layouts[index] = flag_layout_of(build(index))
	return _layouts[index]


static func flag_layout_of(g: PolarGrid) -> Dictionary:
	var normal: Array = []
	for k in range(1, g.checkpoints.size()):
		normal.append("cp%d" % k)
	for i in g.extra_flags.size():
		normal.append("x%d" % i)
	if g.has_goal:
		normal.append("fin")
	var bonus: Array = []
	for i in g.bonus_flags.size():
		bonus.append({"id": "b%d" % i, "power": g.bonus_flags[i].get("power", "")})
	return {"normal": normal, "bonus": bonus}


## The levels the menu lists: the numbered game (the test ring first, as "0"), or with Tab the bonus levels (experiments, one idea each, no doors).
const MAIN_LEVELS := [8, 0, 1, 2, 3, 4, 5]
const BONUS_LEVELS := [6, 7, 9, 10, 11, 12]


static func menu_levels(bonus: bool) -> Array:
	return BONUS_LEVELS if bonus else MAIN_LEVELS


static func is_bonus(index: int) -> bool:
	return index in BONUS_LEVELS


## Levels that set the station's spin on arrival (the test ring, the drift room): leaving one puts the spin back to nominal.
static func sets_spin(index: int) -> bool:
	return index == LAB or index == DRIFT


static func is_lab(index: int) -> bool:
	return index == LAB


static func count() -> int:
	return NAMES.size()


## The level as the game uses it: the builder's level with the saved edits (edits/level_<n>.json, see edit_ops.gd) applied.
static func build(index: int) -> PolarGrid:
	var g := build_code(index)
	var ops := EditOps.load_ops(index)
	if not ops.is_empty():
		EditOps.apply(g, ops)
		g.finalize_ladders()
	return g


## The level straight from the builder code, without any saved edits (what the tests use).
static func build_code(index: int) -> PolarGrid:
	var g := _build_raw(index)
	g.finalize_ladders()                  # (poles end level with the platform beside them)
	return g


static func _build_raw(index: int) -> PolarGrid:
	match index:
		0:
			return LevelBuilder.build_ring()
		1:
			return LevelBuilder.build_scaffold()
		2:
			return LevelBuilder.build_drop()
		3:
			return LevelBuilder.build_governor()
		4:
			return LevelBuilder.build_dock()
		5:
			return LevelBuilder.build_ropes()
		6:
			return LevelBuilder.build_rope_lab()
		7:
			return LevelBuilder.build_rope_track()
		9:
			return LevelBuilder.build_pendulum()
		10:
			return LevelBuilder.build_soft_bridge()
		11:
			return LevelBuilder.build_launchers()
		12:
			return LevelBuilder.build_drift()
		_:
			return LevelBuilder.build_lab()


## Problems with the door network (empty = fine): missing targets, one-way links, wrong direction,
## radius mismatch.
static func check_doors(grids: Array) -> Array[String]:
	var errs: Array[String] = []
	for i in grids.size():
		for d in grids[i].doors:
			var tag := "level %d door '%s'" % [i, d["id"]]
			var j: int = d["to_level"]
			if j < 0 or j >= grids.size():
				errs.append(tag + ": target level %d does not exist" % j)
				continue
			if j != i + int(d["dir"]):
				errs.append(tag + ": goes %s but leads to level %d" % ["up" if d["dir"] > 0 else "down", j])
			var other: Dictionary = grids[j].find_door(d["to_door"])
			if other.is_empty():
				errs.append(tag + ": target door '%s' missing" % d["to_door"])
				continue
			if other["to_level"] != i or other["to_door"] != d["id"]:
				errs.append(tag + ": target door does not lead back")
			if absf(other["pos"].length() - d["pos"].length()) > RADIUS_TOLERANCE:
				errs.append(tag + ": radius %.1f vs %.1f at the other end" %
					[d["pos"].length(), other["pos"].length()])
	return errs
