extends "res://scripts/abilities/ability.gd"
## Test-only ability: records events and scales the jump, to prove the hooks reach any ability.

var events: Array = []
var jump_mult_seen := 1.0


func _init() -> void:
	id = "probe"


func modify_move(_ctl, _intent, mp) -> void:
	mp.jump_mult *= 2.0
	jump_mult_seen = mp.jump_mult


func on_event(_ctl, name: String, _data: Dictionary) -> void:
	if not events.has(name):
		events.append(name)
