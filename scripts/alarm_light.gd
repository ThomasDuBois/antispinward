extends Control
## The spin-change warning: a pulsing red lamp at the top of the screen and a red glow on the screen
## edges, from the moment a change is requested until the station has settled. (Sound will get a mild
## siren on the same signal, `Spin.alert()`.)

const PULSE_HZ := 1.6


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	var spin: Node = get_node("/root/Spin")
	if not spin.alert():
		return
	var t := Time.get_ticks_msec() / 1000.0
	var pulse := 0.5 + 0.5 * sin(t * TAU * PULSE_HZ)
	var size_v := get_viewport_rect().size
	var edge := 26.0
	var col := Color(1.0, 0.1, 0.1, 0.10 + 0.22 * pulse)
	draw_rect(Rect2(0, 0, size_v.x, edge), col)
	draw_rect(Rect2(0, size_v.y - edge, size_v.x, edge), col)
	draw_rect(Rect2(0, 0, edge, size_v.y), col)
	draw_rect(Rect2(size_v.x - edge, 0, edge, size_v.y), col)
	var c := Vector2(size_v.x * 0.5, 22.0)
	draw_circle(c, 16.0 + 6.0 * pulse, Color(1.0, 0.1, 0.1, 0.18 + 0.2 * pulse))
	draw_circle(c, 9.0, Color(0.35 + 0.65 * pulse, 0.05, 0.05))
	draw_arc(c, 9.0, 0.0, TAU, 20, Color(0.1, 0.0, 0.0), 2.0)
