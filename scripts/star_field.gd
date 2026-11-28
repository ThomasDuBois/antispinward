extends Node2D
## Stars fixed in the inertial frame. World rotates this node by (rotor rotation - station angle), so it
## counter-rotates in the station-locked view and stays put in the inertial view.


func setup(station_radius: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for i in 3500:
		var dist := station_radius * (1.0 + 1.6 * sqrt(rng.randf()))
		var p := Vector2.from_angle(rng.randf() * TAU) * dist
		var size := rng.randf_range(2.0, 5.0)
		var b := rng.randf_range(0.4, 1.0)
		draw_rect_deferred(Rect2(p, Vector2(size, size)), Color(b, b, b * 1.05))


var _rects: Array[Rect2] = []
var _cols: Array[Color] = []


func draw_rect_deferred(r: Rect2, c: Color) -> void:
	_rects.append(r)
	_cols.append(c)
	queue_redraw()


func _draw() -> void:
	for k in _rects.size():
		draw_rect(_rects[k], _cols[k])
