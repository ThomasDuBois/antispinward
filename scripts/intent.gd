extends RefCounted
## One tick of player intent, independent of where it came from (keyboard, gamepad, a test bot, later
## an AI or a replay). Everything that reads the player's wishes reads this, never `Input`.

var move := Vector2.ZERO        # x: right(+)/left(-), y: up(+)/down(-); analog -1..1
var jump_pressed := false
var jump_held := false
var run := false
var fire := false
var micro := false              # Ctrl held: charging a micro-jump (aim with the direction keys, release to jump)
# Room to grow without touching callers: a third axis for top-down walking, extra buttons, etc.
var move_z := 0.0


## The held direction as one of 8 digital directions (each component -1/0/1), like the arrow keys.
func dir8() -> Vector2:
	return Vector2(signf(move.x) if absf(move.x) > 0.5 else 0.0, signf(move.y) if absf(move.y) > 0.5 else 0.0)
