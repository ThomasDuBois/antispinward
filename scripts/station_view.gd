extends Node2D
## Draws the whole station as ONE mesh (one draw call): interior disc, beveled solid blocks, ladders,
## hub core. Rebuilt only when the grid changes. Cells are annular sectors, subdivided in angle so
## that the wide cells near the hub still look round.

const PolarGrid = preload("res://scripts/polar_grid.gd")

const INTERIOR := Color(0.055, 0.065, 0.10)
const HULL := Color(0.36, 0.40, 0.47)
const STRUCT := Color(0.52, 0.58, 0.66)
const CORE := Color(0.78, 0.55, 0.22)
const LADDER := Color(0.95, 0.72, 0.25)
const SPIKE_COLOR := Color(0.85, 0.35, 0.35)
const ICE_COLOR := Color(0.62, 0.84, 0.96)
const ICE_EDGE := Color(0.35, 0.55, 0.75)
const MAX_SEG_ANGLE := 0.03

var _v := PackedVector2Array()
var _c := PackedColorArray()
var _i := PackedInt32Array()


func build(g: PolarGrid) -> void:
	for c in get_children():
		c.queue_free()                           # (a rebuild after an edit)
	_v.clear()
	_c.clear()
	_i.clear()
	_disc(g.floor_radius, INTERIOR, 720)
	for ring in g.ring_count:
		var n := g.sectors[ring]
		var r1 := g.outer_radius - ring * g.tile
		var r0 := r1 - g.tile
		var rc := 0.5 * (r0 + r1)
		for s in n:
			var t := g.cells[g.offsets[ring] + s]
			if t == PolarGrid.EMPTY:
				continue
			var a0 := TAU * s / n
			var a1 := TAU * (s + 1) / n
			if t == PolarGrid.SOLID:
				var base := HULL if rc > g.floor_radius else STRUCT
				var shade := 1.0 if (ring + s) % 2 == 0 else 0.9
				_quad(r0, r1, a0, a1, 0.0, 1.0, 0.0, 1.0, base * 0.55)       # dark edge
				_quad(r0, r1, a0, a1, 0.06, 0.94, 0.06, 0.94, Color(base.r * shade, base.g * shade, base.b * shade))
			elif t == PolarGrid.RAMP_R or t == PolarGrid.RAMP_L:
				var base2 := HULL if rc > g.floor_radius else STRUCT
				# vertices (angle, radius): bottom-left, bottom-right, and the top corner on the high side. The cell's left edge is
				# the larger polar angle (a1), its right edge the smaller (a0).
				var top_a := a0 if t == PolarGrid.RAMP_R else a1
				_wedge(Vector2(a1, r1), Vector2(a0, r1), Vector2(top_a, r0), base2 * 0.55)
				_wedge(Vector2(lerpf(a1, a0, 0.08), r1 - 0.06 * (r1 - r0)), Vector2(lerpf(a1, a0, 0.92), r1 - 0.06 * (r1 - r0)),
					Vector2(lerpf(top_a, (a0 + a1 - top_a), 0.1), r0 + 0.1 * (r1 - r0)), base2 * 0.95)
			elif t == PolarGrid.ICE:
				var sh := 1.0 if (ring + s) % 2 == 0 else 0.93
				_quad(r0, r1, a0, a1, 0.0, 1.0, 0.0, 1.0, ICE_EDGE)
				_quad(r0, r1, a0, a1, 0.06, 0.94, 0.06, 0.94, ICE_COLOR * sh)
				_quad(r0, r1, a0, a1, 0.14, 0.5, 0.60, 0.80, Color(1.0, 1.0, 1.0, 0.55))          # a glint
				_quad(r0, r1, a0, a1, 0.58, 0.74, 0.20, 0.32, Color(1.0, 1.0, 1.0, 0.35))
			elif t == PolarGrid.ANCHOR:
				# a round block with a pin: the rope hangs from its centre (drawn as a circle on a dark square)
				var base4 := HULL if rc > g.floor_radius else STRUCT
				_quad(r0, r1, a0, a1, 0.0, 1.0, 0.0, 1.0, base4 * 0.55)
				var am2 := 0.5 * (a0 + a1)
				var ctr := Vector2.from_angle(am2) * rc
				_disc_at(ctr, 0.46 * (r1 - r0), Color(0.78, 0.82, 0.9), 20)
				_disc_at(ctr, 0.30 * (r1 - r0), Color(0.5, 0.55, 0.65), 20)
				_disc_at(ctr, 0.09 * (r1 - r0), Color(0.15, 0.16, 0.2), 10)
			elif t == PolarGrid.SPIKE:
				var am0 := 0.5 * (a0 + a1)
				var hangs := g.is_solid_at(Vector2.from_angle(am0) * (r0 - 2.0))      # solid just toward the hub: a ceiling spike
				_tri(r0, r1, a0, a1, hangs)
	for f in g.fillets:
		_fillet(f)
	for l in g.ladders:
		_pole(l)
	_disc(g.core_radius, CORE, 64)
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _v
	arrays[Mesh.ARRAY_COLOR] = _c
	arrays[Mesh.ARRAY_INDEX] = _i
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var mi := MeshInstance2D.new()
	mi.mesh = mesh
	add_child(mi)


## A sub-rectangle of a cell: u = fraction along angle, w = fraction along radius (0 = inner edge).
func _quad(r0: float, r1: float, a0: float, a1: float, u0: float, u1: float, w0: float, w1: float,
		col: Color) -> void:
	var ra := lerpf(r0, r1, w0)
	var rb := lerpf(r0, r1, w1)
	var aa := lerpf(a0, a1, u0)
	var ab := lerpf(a0, a1, u1)
	var segs := maxi(1, ceili((ab - aa) / MAX_SEG_ANGLE))
	for k in segs:
		var p0 := lerpf(aa, ab, float(k) / segs)
		var p1 := lerpf(aa, ab, float(k + 1) / segs)
		var base := _v.size()
		_v.append(Vector2.from_angle(p0) * ra)
		_v.append(Vector2.from_angle(p1) * ra)
		_v.append(Vector2.from_angle(p1) * rb)
		_v.append(Vector2.from_angle(p0) * rb)
		for j in 4:
			_c.append(col)
		_i.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


## A filled disc (a fan) at a point.
func _disc_at(c: Vector2, radius: float, col: Color, segs: int) -> void:
	var base := _v.size()
	_v.append(c)
	_c.append(col)
	for k in segs:
		_v.append(c + Vector2.from_angle(TAU * k / segs) * radius)
		_c.append(col)
	for k in segs:
		_i.append_array([base, base + 1 + k, base + 1 + (k + 1) % segs])


## A triangle given as (angle, radius) corners.
func _wedge(p0: Vector2, p1: Vector2, p2: Vector2, col: Color) -> void:
	var base := _v.size()
	for p in [p0, p1, p2]:
		_v.append(Vector2.from_angle(p.x) * p.y)
		_c.append(col)
	_i.append_array([base, base + 1, base + 2])


## A spike: base on the outer edge of the cell (the hull side), point toward the hub.
func _tri(r0: float, r1: float, a0: float, a1: float, hanging := false) -> void:
	var base := _v.size()
	var am := 0.5 * (a0 + a1)
	var rb := r0 if hanging else r1                  # the base of the spike
	var rp := lerpf(r1, r0, 0.08) if hanging else lerpf(r0, r1, 0.08)       # its point
	_v.append(Vector2.from_angle(lerpf(a0, a1, 0.08)) * rb)
	_v.append(Vector2.from_angle(lerpf(a0, a1, 0.92)) * rb)
	_v.append(Vector2.from_angle(am) * rp)
	for j in 3:
		_c.append(SPIKE_COLOR)
	_i.append_array([base, base + 1, base + 2])
	if hanging:
		_quad(r0, r0 + (r1 - r0) * 0.12, a0, a1, 0.0, 1.0, 0.0, 1.0, SPIKE_COLOR * 0.6)
	else:
		_quad(r1 - (r1 - r0) * 0.12, r1, a0, a1, 0.0, 1.0, 0.0, 1.0, SPIKE_COLOR * 0.6)    # a dark foot


## A fillet: the corner outside a quarter circle, a fan from the corner point. x runs from the wall along the floor, y up from it.
func _fillet(f: Dictionary) -> void:
	var rad: float = f["R"]
	var fr: float = f["floor_r"]
	var corner := Vector2(0.0, 0.0)
	var pts := [corner]
	var n := 14
	for k in n + 1:
		var t := 0.5 * PI * k / n
		pts.append(Vector2(rad - rad * cos(t), rad - rad * sin(t)))       # from (0, R) at the wall to (R, 0) on the floor
	var col_edge := ICE_EDGE if f["ice"] else HULL * 0.55
	var col := ICE_COLOR if f["ice"] else HULL
	for k in n:
		_fillet_tri(f, fr, pts[0], pts[k + 1], pts[k + 2], col)
	# a light rim along the curve
	for k in n:
		var a: Vector2 = pts[k + 1]
		var b: Vector2 = pts[k + 2]
		var o := Vector2(a.x + 0.9, a.y + 0.9)
		_fillet_tri(f, fr, a, b, o, col_edge)


func _fillet_tri(f: Dictionary, fr: float, a: Vector2, b: Vector2, c: Vector2, col: Color) -> void:
	var base := _v.size()
	for p in [a, b, c]:
		var ang: float = float(f["ang"]) + float(f["dir"]) * p.x / fr
		_v.append(Vector2.from_angle(ang) * (fr - p.y))
		_c.append(col)
	_i.append_array([base, base + 1, base + 2])


## A pole: two rails and rungs, drawn in a straight radial strip of constant width.
func _pole(l: Dictionary) -> void:
	var dir := Vector2.from_angle(l["ang"])
	var side := Vector2(-dir.y, dir.x)
	var w: float = l["half_w"]
	_strip(dir, side, l["r_lo"], l["r_hi"], -w, -w + 4.0)
	_strip(dir, side, l["r_lo"], l["r_hi"], w - 4.0, w)
	var r: float = l["r_lo"] + 6.0
	while r < l["r_hi"]:
		_strip(dir, side, r, r + 3.0, -w, w)
		r += 14.0


func _strip(dir: Vector2, side: Vector2, ra: float, rb: float, x0: float, x1: float) -> void:
	var base := _v.size()
	_v.append(dir * ra + side * x0)
	_v.append(dir * ra + side * x1)
	_v.append(dir * rb + side * x1)
	_v.append(dir * rb + side * x0)
	for j in 4:
		_c.append(LADDER)
	_i.append_array([base, base + 1, base + 2, base, base + 2, base + 3])


func _disc(radius: float, col: Color, segs: int) -> void:
	var base := _v.size()
	_v.append(Vector2.ZERO)
	_c.append(col)
	for k in segs:
		_v.append(Vector2.from_angle(TAU * k / segs) * radius)
		_c.append(col)
	for k in segs:
		_i.append_array([base, base + 1 + k, base + 1 + (k + 1) % segs])
