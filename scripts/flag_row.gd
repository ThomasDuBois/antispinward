extends Control
## A row of small flags for one level: hollow until touched, then filled. Normal flags (green, the finish one gold)
## first, then the bonus flags in the colour of the power they are meant for.

const Flags = preload("res://scripts/flags.gd")
const Levels = preload("res://scripts/levels.gd")

const STEP := 17.0
const HEIGHT := 22.0

var level := 0


func setup(lv: int) -> void:
	level = lv
	var lay: Dictionary = Levels.flag_layout(lv)
	custom_minimum_size = Vector2(STEP * (lay["normal"].size() + lay["bonus"].size()) + 8.0, HEIGHT + 4.0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE


func _draw() -> void:
	var lay: Dictionary = Levels.flag_layout(level)
	var x := 4.0
	for f in lay["normal"]:
		var col: Color = Flags.color_of("finish" if f == "fin" else "normal")
		Flags.draw_icon(self, Vector2(x, HEIGHT + 2.0), HEIGHT, col, Game.flag_got(level, f))
		x += STEP
	for f in lay["bonus"]:
		Flags.draw_icon(self, Vector2(x, HEIGHT + 2.0), HEIGHT, Flags.bonus_color(f["power"]), Game.flag_got(level, f["id"]))
		x += STEP
