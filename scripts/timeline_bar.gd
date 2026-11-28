extends Control
## The time line along the bottom of the explain-the-physics mode: the recorded stretch of time, the moment
## where the mode was entered (marked), the playhead (drag it, or click anywhere on the bar), and a tick every
## second, labelled relative to the entry point.

signal seek_requested(index: int)
signal drag_changed(dragging: bool)

const PAD := 16.0

var first := 0
var last := 1
var cursor := 0
var marker := 0
var tps := 120.0
var dragging := false


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_STOP


func track() -> Rect2:
	return Rect2(PAD, size.y * 0.5 - 7.0, maxf(size.x - 2.0 * PAD, 1.0), 14.0)


func x_at(i: int) -> float:
	var r := track()
	return r.position.x + r.size.x * float(i - first) / float(maxi(last - first, 1))


func index_at(x: float) -> int:
	var r := track()
	var t := clampf((x - r.position.x) / r.size.x, 0.0, 1.0)
	return first + roundi(t * (last - first))


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			dragging = true
			drag_changed.emit(true)
			seek_requested.emit(index_at(event.position.x))
		else:
			dragging = false
			drag_changed.emit(false)
		accept_event()
	elif event is InputEventMouseMotion and dragging:
		seek_requested.emit(index_at(event.position.x))
		accept_event()


func _draw() -> void:
	var r := track()
	draw_rect(Rect2(r.position - Vector2(6, 22), r.size + Vector2(12, 44)), Color(0, 0, 0, 0.55))
	var xm := x_at(marker)
	var xc := x_at(cursor)
	# before the entry point (what already happened) and after it (recorded while running live)
	draw_rect(Rect2(r.position.x, r.position.y, xm - r.position.x, r.size.y), Color(0.25, 0.45, 0.7))
	draw_rect(Rect2(xm, r.position.y, r.position.x + r.size.x - xm, r.size.y), Color(0.55, 0.45, 0.25))
	# a tick every second, a label every few
	var font := ThemeDB.fallback_font
	var span_s := float(last - first) / tps
	var every := 1 if span_s <= 12.0 else (2 if span_s <= 24.0 else 5)
	var k := ceili(float(first - marker) / tps)
	while marker + k * tps <= last:
		var x := x_at(marker + int(round(k * tps)))
		var major := k % every == 0
		draw_line(Vector2(x, r.position.y + r.size.y), Vector2(x, r.position.y + r.size.y + (8 if major else 4)), Color(1, 1, 1, 0.8), 1.0)
		if major and absi(x - xm) > 24.0:
			draw_string(font, Vector2(x - 12, r.position.y + r.size.y + 20), "%+d s" % k, HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.85))
		k += 1
	# the entry point
	draw_line(Vector2(xm, r.position.y - 14), Vector2(xm, r.position.y + r.size.y + 8), Color(1.0, 0.85, 0.2), 3.0)
	draw_string(font, Vector2(xm - 44, r.position.y - 17), "PAUSED HERE", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1.0, 0.85, 0.2))
	# the playhead
	draw_line(Vector2(xc, r.position.y - 8), Vector2(xc, r.position.y + r.size.y + 8), Color(1, 1, 1), 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(xc - 7, r.position.y - 16), Vector2(xc + 7, r.position.y - 16), Vector2(xc, r.position.y - 4)]), Color(1, 1, 1))
	var t := float(cursor - marker) / tps
	draw_string(font, Vector2(clampf(xc - 24, 0.0, size.x - 56.0), r.position.y + r.size.y + 36), "%+.2f s" % t, HORIZONTAL_ALIGNMENT_LEFT, -1, 13, Color(1, 1, 1))
	draw_string(font, Vector2(r.position.x, r.position.y + r.size.y + 36), "%.1f s ago" % (float(marker - first) / tps), HORIZONTAL_ALIGNMENT_LEFT, -1, 11, Color(1, 1, 1, 0.6))
