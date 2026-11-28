extends "res://scripts/abilities/ability.gd"
## Hold run to move faster on the ground.

func _init() -> void:
	id = "run"
	title = "Running"
	desc = "Hold Shift / X to run"
	tutorial = "You found RUNNING.\n\nHold Shift (or the X button) while moving to run about 1.8 times faster. A longer run-up means a longer jump, and on a spinning station that matters: how fast you are moving changes how far you go."
	stats = [{"speed_mult": 1.8}]


func modify_move(_ctl, intent, mp) -> void:
	if intent.run:
		mp.speed_mult *= stat("speed_mult", 1.8)
