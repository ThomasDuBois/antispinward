extends RefCounted
## Flag kinds and colours, and the small flag icon used by the menu. See Levels.flag_layout for which flags a level has.
##   normal  (green): the level's checkpoints and any other required flags; ALL of them must be touched to open the door up.
##   finish  (gold):  the level-finished flag near the door up; it is a normal flag too (required).
##   bonus   (coloured by the power it is meant to be found with): optional.

const NORMAL := Color(0.35, 0.95, 0.45)
const FINISH := Color(1.0, 0.85, 0.2)
const HOLLOW := Color(0.62, 0.65, 0.72)
const BONUS_DEFAULT := Color(1.0, 1.0, 1.0)
const BONUS_COLORS := {
	"run": Color(1.0, 0.9, 0.3),
	"blaster": Color(1.0, 0.4, 0.35),
	"thrusters": Color(1.0, 0.6, 0.15),
	"spin_control": Color(0.8, 0.45, 1.0),
	"grapple": Color(0.4, 0.9, 0.9),
}


static func bonus_color(power: String) -> Color:
	return BONUS_COLORS.get(power, BONUS_DEFAULT)


static func color_of(kind: String, power := "") -> Color:
	match kind:
		"finish":
			return FINISH
		"bonus":
			return bonus_color(power)
	return NORMAL


## A flag icon whose pole's foot is at `foot`, `h` px tall: filled with `col` or hollow (an outline).
static func draw_icon(c: CanvasItem, foot: Vector2, h: float, col: Color, filled: bool) -> void:
	var top := foot + Vector2(0, -h)
	c.draw_line(foot, top, Color(0.85, 0.85, 0.9), 2.0)
	var tri := PackedVector2Array([top, top + Vector2(h * 0.7, h * 0.22), top + Vector2(0, h * 0.5)])
	if filled:
		c.draw_colored_polygon(tri, col)
	else:
		c.draw_polyline(tri + PackedVector2Array([tri[0]]), Color(col, 0.9) if col != NORMAL else HOLLOW, 1.6)
