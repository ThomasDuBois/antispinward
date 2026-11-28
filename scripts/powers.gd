extends Node
## The registry of abilities and what the player owns (autoload "Powers"). Metroidvania style:
## gameplay asks `Powers.has(Powers.X)` or, better, just loops over `Powers.abilities` and lets each
## ability's hooks do the work (see abilities/ability.gd). In dev mode everything is unlocked.
##
## Hand one out with a level pickup (`grid.pickups.append({"pos": ..., "power": id})`, each pickup of
## an owned power raises its level) or `Powers.grant(id)` from any event.

signal changed
signal acquired(id: String, level: int)     # a power was picked up or upgraded in play (not from the menu)

const Run = preload("res://scripts/abilities/run.gd")
const Blaster = preload("res://scripts/abilities/blaster.gd")
const SpinControl = preload("res://scripts/abilities/spin_control.gd")
const Thrusters = preload("res://scripts/abilities/thrusters.gd")
const Grapple = preload("res://scripts/abilities/grapple.gd")

const RUN := "run"
const BLASTER := "blaster"
const THRUSTERS := "thrusters"
const SPIN_CONTROL := "spin_control"
const GRAPPLE := "grapple"

var abilities: Array = []            # in menu order
var dev_mode := false                # everything unlocked (Esc menu checkbox, or --dev). Off: powers are earned
var infinite_thrusters := false      # dev override: thrusters never drain (only in dev mode)


func _init() -> void:
	abilities = [Run.new(), Blaster.new(), SpinControl.new(), Thrusters.new(), Grapple.new()]
	_apply_dev()


func get_ability(id: String):
	for a in abilities:
		if a.id == id:
			return a
	return null


func has(id: String) -> bool:
	var a = get_ability(id)
	return a != null and a.active()


func level(id: String) -> int:
	var a = get_ability(id)
	return a.level if a != null else 0


## Own the power, or raise it one level if already owned.
func grant(id: String) -> void:
	var a = get_ability(id)
	if a != null:
		set_level(id, mini(a.level + 1, a.max_level()))
		acquired.emit(id, a.level)


func set_level(id: String, lv: int) -> void:
	var a = get_ability(id)
	if a != null and a.level != lv:
		a.level = clampi(lv, 0, a.max_level())
		changed.emit()


func revoke(id: String) -> void:
	set_level(id, 0)


func display_name(id: String) -> String:
	var a = get_ability(id)
	return a.title if a != null else id


func set_dev_mode(on: bool) -> void:
	dev_mode = on
	_apply_dev()
	changed.emit()


func set_infinite_thrusters(on: bool) -> void:
	infinite_thrusters = on
	_apply_dev()
	changed.emit()


func _apply_dev() -> void:
	for a in abilities:
		a.forced = dev_mode
	get_ability(THRUSTERS).infinite = dev_mode and infinite_thrusters


func reset() -> void:
	for a in abilities:
		a.level = 0
	changed.emit()
