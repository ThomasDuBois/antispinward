extends Node
## Which level we are in (autoload "Game"). Changing level reloads the World scene, which builds the
## level named here and puts the player at `arrive_door` (or the level's spawn if empty).
##
## Dev options (after `--`):  --level=<n>  start in level n (0-based)    --dev  start with dev mode on (all powers unlocked)

const Levels = preload("res://scripts/levels.gd")

var flags_got := {}            # "<level>:<flag id>" -> true: the flags touched so far (kept for the whole session)

var level := 0
var editing := false            # the level editor is on (the pause menu stays out of the way)
var bonus_menu := false         # the level menu lists the bonus levels (Tab)
var from_lab := false           # the level just left was the test ring (its spin is not carried over)
var arrive_door := ""
var fall_damage := false        # hard landings hurt (not yet: there is no health; the effect is only displayed)
var tutorial := true           # pop-ups that explain a power the first time it is picked up
var started := false           # the start menu has been used (the game starts paused on its menu)
## Running in a browser (or started with --web, to try it natively): no quitting, no writing the level edits to disk.
var web_mode := OS.has_feature("web")
var input_locked := false     # the explain-the-physics mode is running time: the player cannot act


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--level="):
			level = clampi(int(a.substr(8)), 0, Levels.count() - 1)
		elif a == "--nomenu" or a.begins_with("--shot="):
			started = true                     # skip the start menu (screenshots, scripted runs)
		elif a == "--web":
			web_mode = true
		elif a == "--dev":
			Powers.set_dev_mode(true)


func go_to(index: int, door := "") -> void:
	from_lab = Levels.sets_spin(level) and not Levels.sets_spin(index)
	level = clampi(index, 0, Levels.count() - 1)
	arrive_door = door
	get_tree().paused = false
	get_tree().reload_current_scene()


func use_door(d: Dictionary) -> void:
	go_to(d["to_level"], d["to_door"])


func flag_got(lv: int, id: String) -> bool:
	return flags_got.has("%d:%s" % [lv, id])


func collect_flag(lv: int, id: String) -> void:
	flags_got["%d:%s" % [lv, id]] = true


## How many of the level's required (normal) flags are still to be touched.
func normal_missing(lv: int) -> int:
	var n := 0
	for id in Levels.flag_layout(lv)["normal"]:
		if not flag_got(lv, id):
			n += 1
	return n
