extends RefCounted
## Base class of every power / upgrade. An ability is an object with a level, per-level stats, its own
## runtime state, and optional hooks. The player controller and the world loop over the owned
## abilities and call the hooks; they never know which ability is which. To add a power: make a subclass
## here, register it in Powers._init, and override only the hooks it needs.
##
## Levels: `stats` holds one Dictionary per level (index 0 = level 1); a missing key inherits from the
## level below. level 0 = not owned. Dev mode "forces" an ability to act as at least level 1.
##
## Hooks (all optional, all no-ops here)
##   player side, called by PlayerCtl in this order each tick:
##     modify_move(ctl, intent, mp)    adjust MoveParams (speed, accel, grip, jump)
##     pre_move(ctl, intent, dt)       apply forces/impulses, tick timers, spawn things via ctl.spawns
##     on_event(ctl, name, data)       "jump", "land"; more as needed
##   presentation:
##     hud_line() -> String            one line for the HUD ("" = none)
##     draw_on(canvas, ctl)            draw suit effects (flames, hook rope...)
##   world side (powers that act on the station, not the player), called by World:
##     world_input(world, event), world_tick(world, dt)

var id := ""
var title := ""
var desc := ""
var tutorial := ""              # shown in a pop-up when the power is first picked up (if tutorials are on)
var built := true               # false = registered but the move does not exist yet
var level := 0                  # 0 = not owned
var forced := false             # dev mode: act as if owned
var stats: Array = [{}]         # per-level Dictionaries


func max_level() -> int:
	return maxi(stats.size(), 1)


func active() -> bool:
	return built and (level > 0 or forced)


## The level in effect (dev mode lifts 0 to 1).
func effective_level() -> int:
	return maxi(level, 1 if forced else 0)


## A stat at the current level, inheriting from lower levels when a level does not set it.
func stat(key: String, default: Variant = null) -> Variant:
	for i in range(mini(maxi(effective_level(), 1), stats.size()) - 1, -1, -1):
		if stats[i].has(key):
			return stats[i][key]
	return default


func modify_move(_ctl, _intent, _mp) -> void:
	pass


func pre_move(_ctl, _intent, _dt: float) -> void:
	pass


func on_event(_ctl, _name: String, _data: Dictionary) -> void:
	pass


func hud_line() -> String:
	return ""


func draw_on(_canvas: CanvasItem, _ctl) -> void:
	pass


func world_input(_world: Node, _event: InputEvent) -> void:
	pass


func world_tick(_world: Node, _dt: float) -> void:
	pass
