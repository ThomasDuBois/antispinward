extends RefCounted
## Builds the first test station. Angles are design degrees (0 = spawn, + = right); S is one base
## sector, so multiples of S line up with tile edges near the hull.

const PolarGrid = preload("res://scripts/polar_grid.gd")

const OUTER := 3000.0
const BASE_SECTORS := 640
const INNER := 150.0
const CORE := 100.0
const HULL_RINGS := 4


static func build_station() -> PolarGrid:
	var g := PolarGrid.new(OUTER, BASE_SECTORS, INNER)
	var T := g.tile
	var S := 360.0 / BASE_SECTORS
	g.floor_radius = OUTER - HULL_RINGS * T
	g.core_radius = CORE
	g.spawn = Vector2(0.0, g.floor_radius - 22.1)
	var solid := PolarGrid.SOLID

	# Outer hull.
	g.paint(g.floor_radius, OUTER, -180.0, 180.0, solid)

	# Obstacle course right of spawn: a 1-tile step (walk over it), then a 2-tile block (jump).
	g.paint_h(0, 1 * T, 10 * S, 12 * S, solid)
	g.paint_h(0, 2 * T, 18 * S, 20 * S, solid)

	# A staircase of 14 one-tile steps, leading up to deck 1.
	for i in 14:
		g.paint_h(0, (i + 1) * T, (30 + 2 * i) * S, (32 + 2 * i) * S, solid)

	# Deck 1 (top at 14 tiles), with open space beneath it. Deck 2 sits 24 tiles higher.
	g.paint_h(12 * T, 14 * T, 58 * S, 138 * S, solid)
	g.paint_h(36 * T, 38 * T, 100 * S, 138 * S, solid)
	g.paint_h(0, 40 * T, 139 * S, 141 * S, solid)       # wall behind the ladder

	# Obstacles left of spawn: 1-tile and 3-tile blocks.
	g.paint_h(0, 1 * T, -12 * S, -10 * S, solid)
	g.paint_h(0, 3 * T, -26 * S, -24 * S, solid)

	# Ladder up the end of deck 1 to deck 2 (extends 2 tiles above the deck for stepping off).
	g.paint_column(138.5 * S, 0.0, g.floor_radius, PolarGrid.EMPTY)
	g.add_ladder(138.5 * S, g.floor_radius - 40 * T, g.floor_radius)

	# A spoke ladder all the way from the hull up to the hub.
	g.add_ladder(-49.5 * S, g.core_radius, g.floor_radius)
	return g


# ================================================================================================
# Level 1: floating platforms joined by stairs, ladders and jumps, patrolled by walkers.
#
# Authored in "route" coordinates: sector numbers grow in the direction the player is meant to
# travel, and heights are in tiles above the hull. The route runs SPINWARD (screen-left). Measured
# jump reach says why: jumping spinward gives a steady ~3-tile hop and ~8-tile reach at any height,
# while jumping antispinward at walking speed gets floaty (6+ tiles up, 500+ px long at the rim,
# worse nearer the hub), so small platforms would be overshot. Set ROUTE_LEFT = false to mirror it.
# ================================================================================================

const ROUTE_LEFT := true


## Route sector range -> design-angle range (degrees) covering those sectors inclusive.
static func _dsec(g: PolarGrid, s0: int, s1: int) -> Vector2:
	var S := 360.0 / g.base_sectors
	if ROUTE_LEFT:
		return Vector2((-s1 - 1) * S, (-s0) * S)
	return Vector2(s0 * S, (s1 + 1) * S)


## Route sector (centre) -> design angle in degrees.
static func _dcenter(g: PolarGrid, s: float) -> float:
	var S := 360.0 / g.base_sectors
	return -(s + 0.5) * S if ROUTE_LEFT else (s + 0.5) * S


## Position -> route sector (continuous; sector s covers [s, s+1)), wrapped to [0, BASE_SECTORS).
static func route_sector(p: Vector2, n := BASE_SECTORS) -> float:
	var S := 360.0 / n
	var deg := PolarGrid.angle_to_design(p)
	return fposmod(-deg / S if ROUTE_LEFT else deg / S, float(n))


## Is the boundary between route sectors b - 1 and b also an edge of the coarse cells (where the sector count has halved, a cell is 2 base sectors
## wide, or 4)? `ratio` is how many base sectors the coarsest cell spans.
static func _aligned(g: PolarGrid, b: int, ratio: int) -> bool:
	var ang := PolarGrid.design_to_angle(_dcenter(g, float(b) - 0.5))
	var f := fposmod(ang, TAU) / (TAU / g.base_sectors)
	return int(round(f)) % ratio == 0


## The coarsest cell width (in base sectors) among the rings between radii r_in and r_out, and whether the span mixes widths.
static func _span_ratio(g: PolarGrid, r_in: float, r_out: float) -> Vector2i:
	var ring_a := clampi(int((g.outer_radius - r_out) / g.tile), 0, g.ring_count - 1)
	var ring_b := clampi(int((g.outer_radius - r_in) / g.tile), 0, g.ring_count - 1)
	var coarse := 1
	var fine := 1 << 20
	for ring in range(ring_a, ring_b + 1):
		var w := g.base_sectors / g.sectors[ring]
		coarse = maxi(coarse, w)
		fine = mini(fine, w)
	return Vector2i(coarse, 1 if fine < coarse else 0)


## Where a structure between these radii crosses a ring boundary (the cells are coarser above it) its edges are widened to the coarse cell edges,
## so that the fine cells below do not stick out one sector past the coarse ones above. Returns the sectors to use.
static func _snap(g: PolarGrid, s0: int, s1: int, r_in: float, r_out: float) -> Vector2i:
	var span := _span_ratio(g, r_in, r_out)
	if span.y == 1:
		while not _aligned(g, s0, span.x):
			s0 -= 1
		while not _aligned(g, s1 + 1, span.x):
			s1 += 1
	return Vector2i(s0, s1)


## Solid slab whose top surface is `h_top` tiles above the hull (its edges snapped by _snap). Returns the sectors used.
static func plat(g: PolarGrid, h_top: float, s0: int, s1: int, thick := 2.0) -> Vector2i:
	var sn := _snap(g, s0, s1, g.floor_radius - h_top * g.tile, g.floor_radius - (h_top - thick) * g.tile)
	s0 = sn.x
	s1 = sn.y
	var a := _dsec(g, s0, s1)
	g.paint_h((h_top - thick) * g.tile, h_top * g.tile, a.x, a.y, PolarGrid.SOLID)
	return Vector2i(s0, s1)


## Solid block from the hull up to `h` tiles.
static func block(g: PolarGrid, s0: int, s1: int, h: float) -> Vector2i:
	return plat(g, h, s0, s1, h)


## Staircase of `steps` one-tile steps, each `width` sectors wide, rising along the route.
static func stairs(g: PolarGrid, s0: int, steps: int, width := 2) -> void:
	for i in steps:
		block(g, s0 + i * width, s0 + (i + 1) * width - 1, i + 1)


static func ladder(g: PolarGrid, s: int, h_lo: float, h_hi: float) -> void:
	g.add_ladder(_dcenter(g, s), g.floor_radius - h_hi * g.tile, g.floor_radius - h_lo * g.tile)


## Box-centre position for standing on a surface `h_top` tiles up, at route sector s.
static func stand(g: PolarGrid, s: float, h_top: float, half_h := 22.0) -> Vector2:
	var ang := PolarGrid.design_to_angle(_dcenter(g, s))
	return Vector2.from_angle(ang) * (g.floor_radius - h_top * g.tile - half_h - 0.1)


# ================================================================================================
# The small rings (levels 1 and 2). Radius 2000 with 432 base sectors keeps the tile near 29 px, the
# same as the big ring, so the player is the same size relative to the blocks.
# ================================================================================================

const SMALL_OUTER := 2000.0
const SMALL_SECTORS := 432


static func small_grid() -> PolarGrid:
	var g := PolarGrid.new(SMALL_OUTER, SMALL_SECTORS, INNER)
	g.floor_radius = SMALL_OUTER - HULL_RINGS * g.tile
	g.core_radius = CORE
	g.paint(g.floor_radius, SMALL_OUTER, -180.0, 180.0, PolarGrid.SOLID)
	return g


## The same sector range mirrored about the start (route sector s <-> N-1-s).
static func mirror(g: PolarGrid, s0: int, s1: int) -> Vector2i:
	return Vector2i(g.base_sectors - 1 - s1, g.base_sectors - 1 - s0)


## A row of spikes on the hull, one tile high.
## One ramp cell at route sector s, in the tile row `row` above the hull (row 0 is the first tile above the hull). `toward_route`:
## true = it rises toward increasing route sectors (spinward), false = toward decreasing ones.
static func ramp(g: PolarGrid, s: int, row: int, toward_route: bool) -> void:
	var a := _dsec(g, s, s)
	# in the player's frame spinward is LEFT (ROUTE_LEFT); RAMP_L rises toward the left
	var kind := PolarGrid.RAMP_L if (toward_route == ROUTE_LEFT) else PolarGrid.RAMP_R
	g.paint_h(row * g.tile, (row + 1) * g.tile, a.x, a.y, kind)


## A smooth concave curve (a quarter circle, radius `radius_tiles` tiles, ice by default) in the corner between the floor `h_floor` tiles up and the
## radial wall whose face is the boundary between route sectors wall_edge - 1 and wall_edge. open_larger: the open side has the larger sectors.
static func fillet(g: PolarGrid, wall_edge: int, open_larger: bool, h_floor: float, radius_tiles := 3.0, ice := true) -> void:
	var ang := PolarGrid.design_to_angle(_dcenter(g, float(wall_edge) - 0.5))
	var da := wrapf(PolarGrid.design_to_angle(_dcenter(g, float(wall_edge) + 0.5)) - ang, -PI, PI)      # the larger sectors are this way
	var larger := 1 if da > 0.0 else -1
	g.add_fillet(ang, larger if open_larger else -larger, g.floor_radius - h_floor * g.tile, radius_tiles * g.tile, ice)


## An acceleration chamber over route sectors s0..s1 on the floor `h_floor` tiles up: a tunnel 2 tiles tall (open overhead, so ropes and people can
## come and go) that pushes you along its arrow (dir +1: to the player's right) at `g_number` times the nominal rim gravity. With `roof`, a solid
## slab closes it 2 tiles up (you can stand on it).
static func chamber(g: PolarGrid, s0: int, s1: int, h_floor: float, dir: int, g_number: float, roof := false) -> void:
	if roof:
		plat(g, h_floor + 3.0, s0, s1, 1.0)
	var fr := g.floor_radius - h_floor * g.tile
	var ang := PolarGrid.design_to_angle(_dcenter(g, 0.5 * (s0 + s1)))
	var length := float(s1 - s0 + 1) * TAU * fr / float(g.base_sectors)
	g.add_chamber(ang, fr, dir, length, 2.0 * g.tile, g_number)


## A launcher: an acceleration chamber, a box `size` tiles across with its floor `h_floor` tiles up at route sector s, that pushes along `angle_deg` up from the route
## direction (`xdir` -1: toward increasing sectors = left, +1: right) at `g_number` nominal gravities. Press F next to it (see Entities) to turn it and set its power. Returns its index among the chambers.
static func launcher(g: PolarGrid, s: int, h_floor: float, angle_deg: float, g_number: float, xdir := -1, size := 3.0) -> int:
	var fr := g.floor_radius - h_floor * g.tile
	var ang := PolarGrid.design_to_angle(_dcenter(g, float(s)))
	g.add_chamber(ang, fr, 1, size * g.tile, size * g.tile, g_number)
	var c: Dictionary = g.chambers[g.chambers.size() - 1]
	c["angle"] = deg_to_rad(angle_deg)
	c["xdir"] = xdir
	c["launcher"] = true
	return g.chambers.size() - 1


## A row of spikes floating `lo` to `lo + 1` tiles above the surface `h` tiles up, over the sectors s0..s1 (points up: landing on them from above hurts).
## A jump's arc comes down through them; a flat run underneath does not touch them (a running body arrives about 2 tiles above the landing, head at
## 3.5, so lo = 4 clears it). No slab above them: it would be a platform to land on.
static func spike_ceiling(g: PolarGrid, h: float, s0: int, s1: int, lo := 4.0) -> void:
	var sn := _snap(g, s0, s1, g.floor_radius - (h + lo + 1.0) * g.tile, g.floor_radius - (h + lo) * g.tile)
	var a := _dsec(g, sn.x, sn.y)
	g.paint_h((h + lo) * g.tile, (h + lo + 1.0) * g.tile, a.x, a.y, PolarGrid.SPIKE)


## A gate over route sectors s0..s1 from `h_lo` to `h_hi` tiles up: solid until the plate with the same id is pressed.
static func gate(g: PolarGrid, id: String, s0: int, s1: int, h_lo: float, h_hi: float, bridge := false) -> void:
	var a := _dsec(g, s0, s1)
	var a0 := PolarGrid.design_to_angle(a.x)
	var a1 := PolarGrid.design_to_angle(a.y)
	var diff := wrapf(a1 - a0, -PI, PI)
	g.gates.append({"id": id, "ang": a0 + 0.5 * diff, "half_ang": 0.5 * absf(diff), "r_in": g.floor_radius - h_hi * g.tile,
		"r_out": g.floor_radius - h_lo * g.tile, "open": false, "lift": 0.0, "bridge": bridge})


## A pressure plate on the floor `h` tiles up over route sectors s0..s1, opening gate `id` at a load of `threshold` (see PolarGrid.plates).
static func plate(g: PolarGrid, id: String, s0: int, s1: int, h: float, threshold: float, latched := false) -> void:
	var a := _dsec(g, s0, s1)
	var c := PolarGrid.design_to_angle(0.5 * (a.x + a.y))
	var fr := g.floor_radius - h * g.tile
	g.plates.append({"pos": Vector2.from_angle(c) * fr, "half_w": 0.5 * float(s1 - s0 + 1) * TAU * fr / float(g.base_sectors), "threshold": threshold,
		"gate": id, "latched": latched, "load": 0.0})


## A crate pad over route sectors s0..s1 on the floor `h` tiles up, for the crate with index `crate` (see PolarGrid.crate_pads).
static func crate_pad(g: PolarGrid, crate: int, s0: int, s1: int, h: float) -> void:
	var a := _dsec(g, s0, s1)
	var c := PolarGrid.design_to_angle(0.5 * (a.x + a.y))
	var fr := g.floor_radius - h * g.tile
	g.crate_pads.append({"pos": Vector2.from_angle(c) * fr, "half_w": 0.5 * float(s1 - s0 + 1) * TAU * fr / float(g.base_sectors), "crate": crate, "cd": 0.0})


## An anchor block (one round cell, `h` tiles up at its centre) at route sector s: returns the centre of the cell, where a rope is pinned.
static func _anchor_at(g: PolarGrid, s: int, h: float) -> Vector2:
	var q := stand(g, float(s), h, 0.0)                              # (a point in the cell: the rope is pinned at the centre of the cell itself)
	g.set_cell_at(q, PolarGrid.ANCHOR)
	var ring := clampi(int((g.outer_radius - q.length()) / g.tile), 0, g.ring_count - 1)
	return Vector2.from_angle(g.cell_center_angle(q)) * g.ring_mid_radius(ring)


## A rope hanging from an anchor block at route sector s, `h` tiles up: `length_tiles` long, spring coefficient k (acceleration per px of stretch for a mass of
## 1: about 15 is a bungee, 60 springy, 200 stiff), cut into `segments` pieces (see rope_ctl.gd), of total mass `mass` (the player is 1) and with `decay` seconds
## for its slowest wave to fade. Put the block just under something solid, or let it float. `folded`: the rope starts in a heap in its anchor block and falls out of it
## when the level starts (onto a roof under it, say, to lie there).
static func rope(g: PolarGrid, s: int, h: float, length_tiles: float, k: float, segments := 16, mass := 0.1, decay := 1.5, folded := false) -> void:
	var o := {"anchor": _anchor_at(g, s, h), "length": length_tiles * g.tile, "k": k, "segments": segments, "mass": mass, "decay": decay}
	if folded:
		o["folded"] = true                                          # (starts folded up in the anchor block and falls out on the first steps)
	g.ropes.append(o)


## A rope whose anchor is a trolley on a circular track round the station, `h` tiles up (the track is only drawn: nothing collides with it, and there is no block).
## Pull the rope sideways and the trolley runs toward you for `track_time` seconds at `track_speed` tiles/s, then waits until you let go and grab again.
static func _free_anchor(g: PolarGrid, s: int, h: float) -> Vector2:
	var q := stand(g, float(s), h, 0.0)
	var ring := clampi(int((g.outer_radius - q.length()) / g.tile), 0, g.ring_count - 1)
	return Vector2.from_angle(g.cell_center_angle(q)) * g.ring_mid_radius(ring)


## A tall retracting rope (an elevator): it hangs from a free anchor `h` tiles up (no block) to about 1.5 tiles off the floor. Grab its end and its base length shrinks
## at `speed` tiles/s down to `min_tiles`, taking you up toward the anchor; let go and it grows back. `k` is its firmness (200 stiff, 30 springy).
static func retract_rope(g: PolarGrid, s: int, h: float, k: float, speed := 7.5, min_tiles := 3.0, segments := 32, mass := 0.15, decay := 1.5) -> void:
	g.ropes.append({"anchor": _free_anchor(g, s, h), "length": (h - 1.5) * g.tile, "k": k, "segments": segments, "mass": mass, "decay": decay,
		"retract_speed": speed, "retract_min": min_tiles})


static func track_rope(g: PolarGrid, s: int, h: float, length_tiles: float, k := 60.0, track_time := 2.5, track_speed := 30.0, segments := 16, mass := 0.1, decay := 1.5) -> void:
	var q := stand(g, float(s), h, 0.0)
	var ring := clampi(int((g.outer_radius - q.length()) / g.tile), 0, g.ring_count - 1)
	var a := Vector2.from_angle(g.cell_center_angle(q)) * g.ring_mid_radius(ring)
	g.ropes.append({"anchor": a, "length": length_tiles * g.tile, "k": k, "segments": segments, "mass": mass, "decay": decay,
		"track_time": track_time, "track_speed": track_speed})


## The rope track: an otherwise empty level (flat floor) with a track circling the station 10 tiles up and a rope on it. Pull the rope and it carries you
## round and whip you: the trolley jerks off at 30 tiles/s (75 tiles in all) and stops dead; a second, springier rope runs 45 tiles/s for 2 s.
static func build_rope_track() -> PolarGrid:
	var g := small_grid()
	g.spawn = stand(g, 0, 0)
	g.checkpoints.append(g.spawn)
	track_rope(g, 20, 10.0, 7.0, 60.0, 2.5, 30.0)
	track_rope(g, 60, 10.5, 8.0, 25.0, 2.0, 45.0)
	retract_rope(g, 110, 32.0, 200.0)                              # the elevators: a firm one and a springy one side by side
	retract_rope(g, 116, 32.0, 30.0)
	return g


## A rope hanging from an anchor block (as `rope`) with a crate of mass `crate_mass` tied to its free end. The crate stands on a surface `crate_h` tiles up at route
## sector crate_s, and the rope lies slack between the anchor and it (it is taut if the rope is shorter than the distance). Spin the station so that the crate
## falls off its ledge and the rope comes down; pick the crate up and the rope comes with it. A high ledge gives a rope whose end is out of reach until then.
static func rope_crate(g: PolarGrid, s: int, h: float, length_tiles: float, k: float, crate_s: int, crate_h: float, crate_mass := 0.25, segments := 16, mass := 0.1, decay := 1.5) -> void:
	var half := 10.0 * clampf(sqrt(crate_mass / 0.25), 1.0, 2.0)
	g.ropes.append({"anchor": _anchor_at(g, s, h), "length": length_tiles * g.tile, "k": k, "segments": segments, "mass": mass, "decay": decay,
		"crate": stand(g, float(crate_s), crate_h, half), "crate_mass": crate_mass})


## A string between two anchor blocks at route sectors s0 and s1, `h` tiles up. Its base length is `ratio` times the distance between the anchors: more than 1
## it hangs slack (a parabola), less than 1 it is stretched tight (tension k (distance - length)).
static func string(g: PolarGrid, s0: int, s1: int, h: float, ratio: float, k: float, segments := 32, mass := 0.1, decay := 2.5, walkable := false) -> void:
	var a0 := _anchor_at(g, s0, h)
	var a1 := _anchor_at(g, s1, h)
	var o := {"anchor": a0, "anchor2": a1, "length": a0.distance_to(a1) * ratio, "k": k, "segments": segments, "mass": mass, "decay": decay}
	if walkable:
		o["walkable"] = true                                        # (you can stand on it: a soft bridge)
	g.ropes.append(o)


static func spikes(g: PolarGrid, s0: int, s1: int) -> void:
	var a := _dsec(g, s0, s1)
	g.paint_h(0.0, g.tile, a.x, a.y, PolarGrid.SPIKE)


static func block_both(g: PolarGrid, s0: int, s1: int, h: float) -> void:
	var m := mirror(g, s0, s1)
	block(g, s0, s1, h)
	block(g, m.x, m.y, h)


static func spikes_both(g: PolarGrid, s0: int, s1: int) -> void:
	var m := mirror(g, s0, s1)
	spikes(g, s0, s1)
	spikes(g, m.x, m.y)


## Length in px of one base sector at `h` tiles above the hull.
static func px_per_sector(g: PolarGrid, h: float) -> float:
	return (g.floor_radius - h * g.tile) * TAU / g.base_sectors


## Lay `n` platforms one after another in direction d (+1 = spinward / increasing route sector,
## -1 = antispinward), starting from the continuous sector edge `edge`. Platform i has its top at
## h0 + rise*(i+1) tiles, sits `gap_px` beyond the previous one and is `width_px` long (px are
## converted to sectors at that height, since sectors get shorter toward the hub).
## Returns {"edge": the new edge, "h": the last top, "plats": [Vector2i(lo, hi), ...]}.
static func chain(g: PolarGrid, edge: float, d: int, h0: float, rise: float, n: int,
		width_px: float, gap_px: float, thick := 2.0) -> Dictionary:
	var plats: Array[Vector2i] = []
	var h := h0
	for i in n:
		h = h0 + rise * (i + 1)
		var pps := px_per_sector(g, h)
		var gap_s := gap_px / pps
		var w := maxi(2, roundi(width_px / pps))
		var lo: int
		var hi: int
		if d > 0:
			lo = roundi(edge + gap_s)
			hi = lo + w - 1
			edge = hi + 1
		else:
			hi = roundi(edge - gap_s) - 1
			lo = hi - w + 1
			edge = lo
		var used := plat(g, h, lo, hi, thick)
		lo = used.x
		hi = used.y
		if d > 0:
			edge = hi + 1
		else:
			edge = lo
		plats.append(Vector2i(lo, hi))
	return {"edge": edge, "h": h, "plats": plats}


## Level 1, The Ring: the same obstacles on BOTH sides of the start (mirror images), so the first thing
## you feel is that jumping spinward and antispinward are different. Barriers and blocks to hop, then
## spike pits you have to clear, and the door up on the far side of the ring.
static func build_ring() -> PolarGrid:
	var g := small_grid()
	g.spawn = stand(g, 0, 0)
	g.checkpoints.append(g.spawn)
	block_both(g, 22, 23, 2)                      # low barriers
	block_both(g, 40, 41, 2)
	block_both(g, 62, 73, 3)                      # a big block to hop onto
	# The RUN power lies on a landing 4 tiles above that block (a pole from the block top leads up to it), with two floating platforms at the same
	# height just beyond a walking jump, one each way. Measured at this height (bots, a 10-sector platform): a walking jump from the landing's edge lands
	# on it for gaps up to 10 sectors spinward and 8 antispinward; a run-up jump for gaps 5-12 and 2-11. So 11 and 10 sectors need the run. Running
	# teaches that a run-up changes a jump differently each way (and the glide antispinward is long: tap the jump).
	plat(g, 7.0, 66, 73, 1.0)
	g.add_ladder(_dcenter(g, 65), g.floor_radius - 7.5 * g.tile, g.floor_radius - 3.0 * g.tile)
	g.pickups.append({"pos": stand(g, 70, 7, 30.0), "power": "run"})
	plat(g, 7.0, 85, 94, 1.0)                                       # spinward platform (larger sectors), 11 sectors beyond the landing
	plat(g, 7.0, 46, 55, 1.0)                                       # antispinward platform (smaller sectors), 10 sectors beyond it
	g.bonus_flags.append({"pos": stand(g, 90, 7), "power": "run"})
	g.bonus_flags.append({"pos": stand(g, 51, 7), "power": "run"})
	spikes_both(g, 96, 99)                        # the first spike pit: jump it
	block_both(g, 118, 119, 2)                    # a block, then spikes 7 sectors behind it (a plain jump lands 5-6 sectors out: walking back, spikes then the block, you need room)
	spikes_both(g, 127, 129)                      # (3 wide: antispinward a plain jump only just clears 4)
	g.checkpoints.append(stand(g, 150, 0))
	g.checkpoints.append(stand(g, g.base_sectors - 1 - 150, 0))
	block_both(g, 170, 171, 2)
	spikes_both(g, 185, 187)
	block_both(g, 196, 201, 2)                    # last block (2 high), then the last spikes before the door, 7 sectors apart both ways
	spikes_both(g, 209, 211)                      # (3 wide: antispinward a plain jump barely clears 4, and walking back there is a block right after)
	g.add_door("up", stand(g, 216, 0), 1, 1, "down")
	g.goal = stand(g, 213, 0)                       # the finish flag, beside the door
	g.has_goal = true
	# A pole from the hull right beside the start all the way up to the hub: a place to demonstrate the forces
	# (gravity falls away as you climb) and a way to reach a weightless spot.
	g.add_ladder(_dcenter(g, 6), g.core_radius, g.floor_radius)
	return g


## Level 2, The Scaffold. Rules learned from measuring (tools/reach.gd):
##  - plain jump reach: 190-280 px spinward but only 120-150 px antispinward; thrusters add ~40 px
##    spinward and 60-100 px antispinward (they are weak at the rim, 90 vs ~1300 px/s^2);
##  - a jump needs ~7 tiles of headroom (apex 5-7 tiles + the body), so layers that overlap
##    horizontally are 8+ tiles apart, joined by poles.
## Tower 1 climbs in two layers: spinward hops (plain) to a landing, a pole up to the pack landing; then
## antispinward hops whose gaps need thrust, a pole up to the top landing with a sentry. Tower 2 comes back
## down antispinward in 4-tile drops with gaps a plain jump can make (up here the jumps are huge and
## floaty, so thrust is for correcting), over a floor of spikes, to the goal.
static func build_scaffold() -> PolarGrid:
	var g := small_grid()
	g.spawn = stand(g, 6, 0)
	g.add_door("down", g.spawn, -1, 0, "up")                    
	g.checkpoints.append(g.spawn)
	# Layer 1: a 2-tile step and two 2-tile hops, spinward, plain; landing A at 8.
	var c := chain(g, 40.0, 1, 0.0, 2.0, 3, 300.0, 130.0, 2.0)
	var a := chain(g, c["edge"], 1, c["h"], 2.0, 1, 520.0, 130.0, 2.0)
	var A: Vector2i = a["plats"][0]
	# Pole 1 (on A's last sector) up to the landing A' (top 16), which starts right beside it. A' lies over A.
	var pole1 := A.y - 1
	if posmod(pole1, 2) != 0:                                 # the landing's edge must sit on an even sector so the
		pole1 -= 1                                            # coarser rings up here do not swallow the pole
	ladder(g, pole1, 8.0, 18.0)
	var A2 := Vector2i(pole1 - 24, pole1 - 1)
	plat(g, 16, A2.x, A2.y, 2.0)
	g.checkpoints.append(stand(g, A2.y - 3, 16))
	# Layer 2 (antispinward, going right): two plain 1-tile hops with 100 px gaps, to a wide landing with the
	# thruster pack in the middle (the player has done "a few left-to-right jumps" with no power by now); then the
	# hop that needs it: 190 px, too far for a plain jump (about 145 at most) but easy with thrusters; then landing B.
	c = chain(g, float(A2.x), -1, 16.0, 1.0, 1, 420.0, 100.0)
	var L2a: Vector2i = c["plats"][0]
	var pk: Dictionary = chain(g, c["edge"], -1, c["h"], 1.0, 1, 560.0, 100.0, 2.0)
	var P: Vector2i = pk["plats"][0]                           # the pack landing, top 18
	g.checkpoints.append(stand(g, P.y - 3, 18))
	g.pickups.append({"pos": stand(g, (P.x + P.y) / 2.0, 18, 30.0), "power": "thrusters"})
	c = chain(g, float(P.x), -1, 18.0, 1.0, 1, 420.0, 190.0)
	var L2c: Vector2i = c["plats"][0]
	a = chain(g, c["edge"], -1, c["h"], 1.0, 1, 520.0, 130.0, 2.0)
	var B: Vector2i = a["plats"][0]                            # landing B, top 20
	# Pole 2 (on B's first sector) up to the top landing B' (top 30), to its left, with a sentry.
	var pole2 := B.x + 1
	if posmod(pole2, 2) != 0:                                 # B2.y + 1 must be even (see above)
		pole2 += 1
	ladder(g, pole2, 20.0, 32.0)
	var B2 := Vector2i(pole2 - 25, pole2 - 1)
	plat(g, 30, B2.x, B2.y, 2.0)
	g.checkpoints.append(stand(g, B2.y - 3, 30))
	# Tower 2: seven 4-tile drops going antispinward over the spikes.
	c = chain(g, float(B2.x), -1, 30.0, -4.0, 2, 380.0, 190.0)
	# The drops are meant to be RUN, not jumped (up here, running antispinward Coriolis nearly cancels your weight: you glide straight across the gap).
	# Over each of the first two gaps float spikes 3-4 tiles above the platform you leave: a jump's arc goes up into them, a run underneath does not.
	# The rest are left plain: by then you know.
	var prev := Vector2i(B2.x, B2.y)
	for i in 2:
		var pp: Vector2i = c["plats"][i]
		spike_ceiling(g, 30.0 - 2.0 * i, pp.y - 3, prev.x + 2, 3.0)     # (the glide sinks about 2 tiles per drop, not 4: the rows follow it)
		prev = pp
	var D1p: Vector2i = c["plats"][0]
	var d1: Vector2i = c["plats"][1]
	g.checkpoints.append(stand(g, d1.y - 3, 22))
	var c2 := chain(g, c["edge"], -1, c["h"], -4.0, 5, 380.0, 220.0)
	var last: Vector2i = c2["plats"][4]
	var spike_hi := mini(B2.x - 8, 6 - 16)                   # the floor under tower 2 bites, but not at the start
	var spike_lo := last.x - 4
	spikes(g, spike_lo, spike_hi)
	var pad := Vector2i(spike_lo - 16, spike_lo - 1)         # ... and not at the exit
	g.checkpoints.append(stand(g, pad.x + 2, 0))               # (not at the finish flag: two flags on one spot hide each other)
	g.add_door("up", stand(g, pad.x + 6, 0), 1, 2, "down")    # on to level 3
	g.goal = stand(g, pad.x + 11, 0)                          # the finish flag, beside the door
	g.has_goal = true
	return g


## Level 6, The Rope Yard: a flat floor with puzzles in a row, spinward (increasing sectors) from the start. Directions: right = decreasing sectors = antispinward (a chamber
## with dir 1 throws you right); left = increasing sectors = spinward (dir -1).
##  1. The circle: the chamber is right under a stiff rope's anchor; the rope starts folded and falls to hang through the open chamber, with the flag platform beyond.
##  2. The recoil: the rope is tied to a crate on an ice ledge up high (so the rope is out of reach). At the low spin the station slows and the crate slides to the wall at
##     the ledge's far end; when the spin goes back up, the Euler force slides it the other way, off the ledge, and it drops onto the chamber's roof, where you can reach it.
##  3. The pull-back: a springy rope down almost to the floor, no chamber: grab it, run spinward (it pulls you down) until the spring all but pulls you back, then jump;
##     the flag floats where the recoil takes you.
static func build_ropes() -> PolarGrid:
	var g := small_grid()
	g.spawn = stand(g, 6, 0)
	g.add_door("down", g.spawn, -1, 4, "up")
	g.checkpoints.append(g.spawn)
	g.spin_buttons.append({"pos": stand(g, 14, 0, 4.0), "preset": 5})                # normal spin
	# --- 1. the circle: the chamber is right under the rope's anchor; the rope starts folded and falls onto the chamber's roof
	chamber(g, 64, 67, 0.0, 1, ROPE_CHAMBER_G)
	rope(g, 66, 7.5, 6.0, 400.0, 16, 0.1, 0.5, true)
	var p1 := plat(g, 9.0, 72, 88, 2.0)
	g.checkpoints.append(stand(g, p1.y - 3, 9))
	# --- 2. the recoil: the crate on the ice ledge holds the rope's end up high; when it slides off it drops onto the chamber's roof, where you can reach it
	g.spin_buttons.append({"pos": stand(g, 84, 0, 4.0), "omega": YARD_LOW_OMEGA, "label": "LOW spin"})
	g.spin_buttons.append({"pos": stand(g, 92, 0, 4.0), "preset": 5})
	chamber(g, 96, 106, 0.0, -1, 3.0)
	rope_crate(g, 101, 12.5, 11.0, 20.0, 114, 12.0, 0.25, 16, 0.1, 1.5)
	_ice_ledge(g, 12.0, 109, 114)
	plat(g, 15.0, 115, 116, 3.0)                                                       # the wall at the ledge's spinward end
	var p2 := plat(g, 7.0, 108, 120, 2.0)
	g.checkpoints.append(stand(g, p2.y - 3, 7))
	# --- 3. the pull-back: a springy rope, no chamber; the flag floats where the recoil takes you
	rope(g, 150, 9.5, 8.5, 15.0)
	g.checkpoints.append(stand(g, 162, 8.0))
	g.goal = stand(g, 196, 0)
	g.has_goal = true
	return g


const YARD_LOW_OMEGA := 0.35            # rad/s: the slow spin of the rope yard's crate puzzle (the normal spin is about 0.82)


## A ledge of ice (one tile thick) with its top `h_top` tiles up, over route sectors s0..s1: a crate on it slides when the spin changes.
static func _ice_ledge(g: PolarGrid, h_top: float, s0: int, s1: int) -> Vector2i:
	var sn := plat(g, h_top, s0, s1, 1.0)
	var a := _dsec(g, sn.x, sn.y)
	g.paint_h((h_top - 1.0) * g.tile, h_top * g.tile, a.x, a.y, PolarGrid.ICE)
	return sn


## The rope lab: only ropes, to play with and to test the rope physics. Left of the start (increasing sectors): a chamber that throws you at a hanging rope so that you
## can stretch it sideways and let go (the rope should settle); three hanging ropes cut into 8, 32 and 128 pieces (the same rope: more pieces, a finer string);
## then a row of strings between pairs of anchors, all 4 tiles up (jump to grab one, then let go): the first slack (a parabola), then tighter and tighter, then a stiff
## one, and the same tight string cut into 8 and 64 pieces. A tighter string carries waves faster and rings at a higher pitch; the slowest wave fades last.
static func build_rope_lab() -> PolarGrid:
	var g := small_grid()
	g.spawn = stand(g, 0, 0)
	g.checkpoints.append(g.spawn)
	chamber(g, 30, 33, 0.0, -1, 4.0)
	rope(g, 50, 8.0, 6.0, 60.0, 32)
	rope(g, 62, 8.0, 5.0, 100.0, 8)
	rope(g, 70, 8.0, 5.0, 100.0, 32)
	rope(g, 78, 8.0, 5.0, 100.0, 128)
	var s := 100
	for spec in [[1.06, 40.0, 32], [1.02, 40.0, 32], [0.995, 40.0, 32], [0.98, 40.0, 32], [0.95, 40.0, 32], [0.98, 200.0, 32], [0.98, 40.0, 8], [0.98, 40.0, 64]]:
		string(g, s, s + 16, 4.0, spec[0], spec[1], spec[2])
		s += 26
	return g


## The pendulum: a heavy crate hangs on a rope; changing the spin swings it (a spin that rises shoves it antispinward = right, one that falls shoves it left, and the
## lower the gravity the farther the same shove carries it). Knock the tower of light crates off its pedestal with it. Plates on the floor change the spin.
## Three variations: 1. the ball and a tower a few tiles to its right: low spin first (it swings left a little), then back to normal; 2. the same with a bigger
## gap, so one swing is not enough: pump it (change the spin again as it comes back); 3. a tower of two heavy crates, which only a heavy ball moves.
static func _pendulum_set(g: PolarGrid, b: int, rope_len: float, ball_mass: float, gap: float, ped_h: float, tower: int, tower_mass: float) -> void:
	g.spin_buttons.append({"pos": stand(g, b, 0, 4.0), "preset": 2})
	g.spin_buttons.append({"pos": stand(g, b + 4, 0, 4.0), "preset": 5})
	g.spin_buttons.append({"pos": stand(g, b + 8, 0, 4.0), "preset": 8})
	var sa := b + 16
	var half := 10.0 * clampf(sqrt(ball_mass / 0.25), 1.0, 2.0)
	var top := 16.0
	rope_crate(g, sa, top, rope_len, 60.0, sa, top - rope_len - half / g.tile, ball_mass, 24, 0.1, 1.5)
	var ts := sa - int(round(gap))
	block(g, ts - 1, ts + 1, ped_h)
	var chalf := 10.0 * clampf(sqrt(tower_mass / 0.25), 1.0, 2.0)
	for k in tower:
		g.crate_spawns.append(stand(g, ts, ped_h + k * (2.0 * chalf + 0.6) / g.tile, chalf))
		g.crate_masses.append(tower_mass)


static func build_pendulum() -> PolarGrid:
	var g := small_grid()
	g.spawn = stand(g, 2, 0)
	g.checkpoints.append(g.spawn)
	_pendulum_set(g, 20, 12.0, 1.0, 5.0, 3.0, 3, 0.25)
	_pendulum_set(g, 100, 12.0, 1.0, 13.0, 3.0, 3, 0.25)
	_pendulum_set(g, 180, 12.0, 1.0, 7.0, 3.0, 2, 1.0)
	return g


## The soft bridge: ropes you can walk on. Each span runs between two pillars (the rope is tied to the inner top corner of each, half a tile under the top); the rope sags
## under you, bounces, and is flatter at low spin and deeper at high spin (it hangs by the gravity there is). Three variations: 1. a slack rope (a deep sag);
## 2. a springy one, near taut: it bounces under your steps; 3. a long slack span over spikes, with a plate at each end to change the spin. Flags at the far pillars.
static func _bridge_span(g: PolarGrid, base: int, length: int, ratio: float, k: float, segments := 40, mass := 0.15) -> void:
	stairs(g, base, 5, 2)                                # up to the near pillar
	var s0 := base + 12
	var s1 := s0 + length
	block(g, s0 - 2, s0 - 1, 6.0)                        # the near pillar: its inner column (s0 - 1) holds the rope
	block(g, s1 + 1, s1 + 2, 6.0)
	string(g, s0 - 1, s1 + 1, 5.5, ratio, k, segments, mass, 1.5, true)
	g.checkpoints.append(stand(g, s1 + 2, 6.0))


static func build_soft_bridge() -> PolarGrid:
	var g := small_grid()
	g.spawn = stand(g, 2, 0)
	g.checkpoints.append(g.spawn)
	_bridge_span(g, 6, 26, 1.03, 60.0)                   # 1. slack
	_bridge_span(g, 70, 26, 0.99, 25.0)                 # 2. springy, near taut
	g.spin_buttons.append({"pos": stand(g, 126, 0, 4.0), "preset": 2})          # 3. long, over spikes: low spin lifts it, high spin sinks it onto them
	g.spin_buttons.append({"pos": stand(g, 130, 0, 4.0), "preset": 8})
	g.spin_buttons.append({"pos": stand(g, 134, 0, 4.0), "preset": 5})
	_bridge_span(g, 138, 40, 1.05, 40.0)
	spikes(g, 138 + 12 + 3, 138 + 12 + 37)
	return g


## The launchers: a box that pushes you along an angle you choose. Press F next to one to work it: left/right turn it, up/down set its power, F again lets go;
## stand in the launcher to be fired. Three variations, left (increasing sectors) to right, a flag at each target:
##  1. a platform you must land on;  2. a rope hanging in the way (grab it in flight with F, then swing to the platform);
##  3. a weak chamber floating in the path of a strong shot: it slows you down so that you land on the far platform instead of beyond it.
const LAUNCH_ANGLE := 45.0
const LAUNCH_G := 4.0

static func _launch_station(g: PolarGrid, s: int, ang: float, gn: float) -> int:
	var li := launcher(g, s, 0.0, ang, gn)
	return li


static func build_launchers() -> PolarGrid:
	var g := small_grid()
	g.spawn = stand(g, 2, 0)
	g.checkpoints.append(g.spawn)
	# 1. a platform
	_launch_station(g, 20, LAUNCH_ANGLE, LAUNCH_G)
	plat(g, 4.0, 38, 46, 3.0)
	g.checkpoints.append(stand(g, 42, 4.0))
	# 2. a rope in the way
	_launch_station(g, 90, LAUNCH_ANGLE, LAUNCH_G)
	rope(g, 120, 15.0, 9.0, 60.0)
	plat(g, 6.0, 140, 148, 3.0)
	g.checkpoints.append(stand(g, 144, 6.0))
	# 3. a chamber in the path
	_launch_station(g, 175, LAUNCH_ANGLE, LAUNCH_G)
	chamber(g, 196, 203, 1.0, 1, 3.0)
	plat(g, 3.0, 214, 222, 3.0)
	g.checkpoints.append(stand(g, 218, 3.0))
	return g


## A flying bullseye at route sector s, h tiles up, moving at `speed` px/s along `heading_deg` (0 = to the player's right, 90 = up).
static func target(g: PolarGrid, s: float, h: float, speed: float, heading_deg: float, radius := 16.0) -> void:
	var p := stand(g, s, h, 0.0)
	var up := -p.normalized()
	var right := Vector2(p.normalized().y, -p.normalized().x)
	var hd := deg_to_rad(heading_deg)
	g.targets.append({"pos": p, "vel": (right * cos(hd) + up * sin(hd)) * speed, "r": radius})


const DRIFT_RPM_MAX := 0.2

## The drift room: a room 24 tiles tall and 158 sectors long (closed at the far end only: from the start you can fly right round the whole ring), where the station turns at +-0.2 rpm at most (hold = and - for a fine control of the spin; 0 stops
## it): the gravity is about a thousandth of the normal, so you float. The first half is open, with flying bullseyes; the second half is a simple maze of baffles
## (gaps alternately at the top and the bottom) to float through, with the goal flag at the end. The blaster is lying at the start: its recoil moves you, and a
## MICRO-JUMP (hold Ctrl, aim with the direction keys, release) pushes off any surface with a chosen fraction of a full jump.
static func build_drift() -> PolarGrid:
	var g := small_grid()
	g.entry_omega = 0.0
	g.spin_fine = DRIFT_RPM_MAX * TAU / 60.0
	g.spawn = stand(g, 5, 0)
	g.checkpoints.append(g.spawn)
	var H := 24.0
	block(g, 158, 159, H)                               # the wall at the far (spinward) end; the near end is open: the room goes all the way round
	plat(g, H + 1.0, 0, 159, 1.0)                       # the ceiling
	g.pickups.append({"pos": stand(g, 9, 0, 30.0), "power": "blaster"})
	# the open half, with the bullseyes
	for spec in [[20, 6, 45, 30], [32, 12, 60, 200], [44, 18, 35, 100], [54, 9, 70, 330], [64, 15, 50, 160], [72, 20, 40, 250]]:
		target(g, spec[0], spec[1], spec[2], spec[3])
	# the maze: baffles every 10 sectors, the gap (7 tiles) at the top, then at the bottom, and so on
	g.checkpoints.append(stand(g, 82, 0))
	var s := 90
	var low := true
	while s <= 150:
		if low:
			block(g, s, s + 1, H - 7.0)                 # from the floor up: the gap is at the top
		else:
			plat(g, H, s, s + 1, H - 7.0)               # from the ceiling down: the gap is at the bottom
		low = not low
		s += 10
	g.goal = stand(g, 155, 0)
	g.has_goal = true
	return g


## Level 0, The Test Ring (only from the start menu): a ring whose floor is 50 m from the axis for a player 1.8 m tall (the player is 44 px: 24.4 px per metre,
## so the floor radius is 1222 px and a tile is 1 m). Two plates set the spin: one for 1/6 g at the floor (the Moon), one for 1 g (Earth). It starts at 1 g.
## The player walks and jumps at human scale here (walk_scale, jump_scale: the game's usual speeds would be 13 m/s and a 27 m jump), so the Coriolis effects
## are the real ones for such a ring. Blocks 1 to 4 m high on both sides to try jumps against.
const LAB_PX_PER_M := 44.0 / 1.8
const LAB_SECTORS := 340


static func lab_g_omega(g: PolarGrid, earth_g: float) -> float:
	return sqrt(earth_g * 9.81 * LAB_PX_PER_M / g.floor_radius)


static func _label(g: PolarGrid, s: int, h: float, text: String, size: int) -> void:
	g.labels.append({"pos": stand(g, float(s), h, 0.0), "text": text, "size": size})


static func build_lab() -> PolarGrid:
	var outer := 50.0 * LAB_PX_PER_M / (1.0 - HULL_RINGS * TAU / LAB_SECTORS)
	var g := PolarGrid.new(outer, LAB_SECTORS, INNER)
	g.floor_radius = outer - HULL_RINGS * g.tile
	g.core_radius = CORE
	g.paint(g.floor_radius, outer, -180.0, 180.0, PolarGrid.SOLID)
	g.walk_scale = 0.2
	g.jump_scale = 0.18
	g.entry_omega = lab_g_omega(g, 1.0)
	g.spawn = stand(g, 0, 0)
	g.checkpoints.append(g.spawn)
	var n := g.base_sectors
	var kk := roundi((g.outer_radius - g.floor_radius / 3.0) / g.tile)            # the ring surface sits on the cell boundary nearest a third of the radius
	var rb := g.outer_radius - kk * g.tile
	# the two plates, one each way from the start (blue: the Moon, 1/6 g; red: Earth, 1 g)
	g.spin_buttons.append({"pos": stand(g, 12, 0, 4.0), "omega": lab_g_omega(g, 1.0 / 6.0), "label": "1/6 g (the Moon)"})
	g.spin_buttons.append({"pos": stand(g, n - 1 - 12, 0, 4.0), "omega": lab_g_omega(g, 1.0), "label": "1 g (Earth)"})
	g.spin_buttons.append({"pos": stand(g, n - 1 - 24, 0, 4.0), "omega": lab_g_omega(g, 1.0) * sqrt(g.floor_radius / rb), "label": "~3 g (1 g up top)"})
	# the upper ring: a small station a third of the way out, one block thick (you walk on its inside face, like the main ring), reached by a pole from the start that
	# goes up through an opening in its shell and ends level with the ring's floor: climb up and you stand on its top, step off sideways onto the floor. Its gravity is the main ring's / 3
	# (1 g below: 1/3 up there, 1/6 g: 1/18, 3 g: 1).
	g.paint(rb + 0.1 * g.tile, rb + 0.9 * g.tile, -180.0, 180.0, PolarGrid.SOLID)
	var gap := _dsec(g, -3, 9)
	g.paint(rb + 0.1 * g.tile, rb + 0.9 * g.tile, gap.x, gap.y, PolarGrid.EMPTY)
	g.add_ladder(_dcenter(g, 3), rb - 1.5 * g.tile, g.floor_radius)
	var up := rb / g.floor_radius
	var up_name := func(base: float) -> String:
		var x: float = base * up
		return ("%.1f g" % x) if x >= 0.9 else ("1/%d g" % int(round(1.0 / x)))
	_label(g, 12, 3.0, "1/6 g   (up top %s)" % up_name.call(1.0 / 6.0), 22)
	_label(g, n - 1 - 12, 3.0, "1 g   (up top %s)" % up_name.call(1.0), 22)
	_label(g, n - 1 - 24, 3.0, "3 g   (up top 1 g)", 22)
	_label(g, 3, 3.0, "pole to the small ring", 22)
	block_both(g, 30, 31, 1)
	block_both(g, 50, 51, 2)
	block_both(g, 70, 71, 3)
	block_both(g, 90, 91, 4)
	return g


## Level 3, The Governor. A jump's height is about v^2 / 2g and gravity goes with the square of the spin: at gravity 2/5
## (preset 2) a jump rises 10 tiles instead of 4, at 8/5 only 2.6. The first changes of spin come from FLOOR PLATES,
## low (blue), normal (grey) and high (red); only then is the speed control found (three options: low, normal, high).
##   1. a low plate, a 7-tile block and a spike gap that only low gravity clears;
##   2. a high plate on the block, then a TUNNEL: a 4-sector spike pit under a ceiling of spikes. A FULL jump at normal
##      gravity reaches the ceiling spikes; at high gravity a full jump stays under them. (A short tapped jump clears
##      the pit at any gravity, so this gating is soft: jump height is analog.)
##   3. a normal plate, the speed control, some jumps at normal gravity;
##   4. the same 9-tile block and gap again, now with the control (low);
##   5. the goal is on the ground, below the last block. A pillar with the bonus flag stands where a running jump off
##      the edge lands only at HIGH gravity (the flight is short): at normal gravity you sail past it. (This is flight
##      time, not the Coriolis curve: a drop's sideways Coriolis drift hardly depends on the spin at all.)
static func build_governor() -> PolarGrid:
	var g := small_grid()
	g.spawn = stand(g, 6, 0)
	g.add_door("down", g.spawn, -1, 2, "up")
	g.checkpoints.append(g.spawn)
	g.spin_buttons.append({"pos": stand(g, 14, 0, 4.0), "preset": 5})           # dial back to normal
	g.spin_buttons.append({"pos": stand(g, 30, 0, 4.0), "preset": 2})           # low gravity
	g.checkpoints.append(stand(g, 38, 0))
	# 1. low gravity: a 9-tile block, then a spike gap (378 px wide at that height; preset 2 clears ~500, normal ~250). The first
	#    block is wide because a low-gravity jump flies a long way.
	block(g, 46, 89, 7)
	spikes(g, 90, 105)
	block(g, 106, 131, 7)
	g.checkpoints.append(stand(g, 118, 7))
	# 2. high gravity (a plate on the block, then a drop) and the tunnel
	g.spin_buttons.append({"pos": stand(g, 127, 7, 4.0), "preset": 8})
	g.checkpoints.append(stand(g, 142, 0))
	var a := _dsec(g, 152, 182)
	plat(g, 7, 152, 182, 2.0)                                                 # the ceiling slab (cells 5-7)
	g.paint_h(4.0 * g.tile, 5.0 * g.tile, a.x, a.y, PolarGrid.SPIKE)          # its spikes hang below it (cells 4-5)
	g.paint_h(7.0 * g.tile, 8.0 * g.tile, a.x, a.y, PolarGrid.SPIKE)          # and spikes cover its top too: no walking over the tunnel instead of through it
	spikes(g, 164, 167)                                                       # the pit on the floor: 4 sectors (about 110 px)
	# 3. normal gravity again, the control, practice jumps
	g.spin_buttons.append({"pos": stand(g, 190, 0, 4.0), "preset": 5})
	g.checkpoints.append(stand(g, 194, 0))
	g.pickups.append({"pos": stand(g, 206, 0, 30.0), "power": "spin_control"})
	g.checkpoints.append(stand(g, 210, 0))
	block(g, 224, 225, 2)
	spikes(g, 240, 244)
	block(g, 258, 259, 2)
	spikes(g, 282, 285)
	g.checkpoints.append(stand(g, 292, 0))
	# 4. with the control: the block and gap again, then the last block
	block(g, 298, 341, 7)
	spikes(g, 342, 357)
	block(g, 358, 385, 7)
	g.checkpoints.append(stand(g, 370, 7))
	# 5. the goal, on the ground. And the bonus: a launch block F (7 tiles: climbed at low gravity) and, far to its
	#    antispinward side, a floating island with the flag. Running antispinward at LOW gravity does not carry you far
	#    (Coriolis bends the jump back onto F), but if you SPEED THE STATION UP once you are in the air, the floor turns
	#    under your straight flight and you land about 25 sectors further: right on the island. Press 3 (high) within
	#    about a third of a second of taking off.
	block(g, 418, 429, 7)
	plat(g, 9, 402, 411, 2.0)                       # the island: top 9, a little higher than F so a plain jump does not reach it
	g.extra_flags.append(stand(g, 406.5, 9))        # the island flag: required (a regular flag)
	g.goal = stand(g, 408, 0)
	g.has_goal = true
	g.add_door("up", stand(g, 414, 0), 1, 4, "down")                              # on to level 5, the cargo dock
	return g


## Level 5, The Cargo Dock: a corridor you walk along to the RIGHT (antispinward), one puzzle per door. A pressure plate answers to the load on it (mass x
## the acceleration pressing it, in units of the player at the nominal spin: the player alone is about 0.95, a medium crate 0.48), a door retracts up into
## the ceiling while its plate is pressed (and never closes on anything). A crate that touches spikes is destroyed and comes back at its home after 2 s
## (and a pad on the floor brings a stuck one back), so a misthrown crate is never lost. Distances d are sectors to the right of the start.
##  1. SPIN: plate 0.6, the door at d=44 closes when you step off; the medium crate alone is 0.46 at the normal spin and 0.73 at the high one (key 3).
##  2. HOVER: at the low spin (key 1: speed 2 of 9) a walking player throws a crate at about the station's speed: it glides along at ground level for
##     100+ sectors instead of falling. A channel (2 tiles free, from 1 to 3 tiles up, spikes above and below it) runs through a block to a small room with a
##     latched plate; the player goes up a pole to a safe corridor on top of the block, to the door that the plate opens.
static func build_dock() -> PolarGrid:
	var g := small_grid()
	var T := g.tile
	var SP := 420                                     # the start sector: distance d to the right is sector SP - d
	g.spawn = stand(g, SP - 2, 0)
	g.add_door("down", g.spawn, -1, 3, "up")
	g.checkpoints.append(g.spawn)
	# the shell: a wall behind the start, a ceiling (5 tiles clear) over section 1. (The screen at the starting zoom shows about 23 sectors to either side
	# and 12 tiles up and down: each puzzle is laid out so that you can see the next thing from the last.)
	block(g, SP + 1, SP + 4, 12)
	plat(g, 7.0, SP - 72, SP + 4, 2.0)
	# 1. the spin puzzle
	g.crate_spawns.append(stand(g, SP - 14, 0, 14.0))
	g.crate_masses.append(0.5)
	crate_pad(g, 0, SP - 18, SP - 17, 0.0)
	plate(g, "g1", SP - 29, SP - 24, 0.0, 0.6)
	gate(g, "g1", SP - 45, SP - 44, 0.0, 5.0)
	g.checkpoints.append(stand(g, SP - 40, 0))
	# 2. the hover channel. The block (5 tiles) runs from d=76 to d=104; the channel (free from 1 to 3 tiles up, spikes in the rows above and below) from
	#    its left face to a small room (d 93-103) with the plate; a pole at d=75 up to the top of the block; the door on top of it at d=80 (you see it from the
	#    crate at d=62) and the plate room is under the corridor at d=93-103 (you see it from just before the door).
	g.crate_spawns.append(stand(g, SP - 62, 0, 14.0))
	g.crate_masses.append(0.25)
	g.checkpoints.append(stand(g, SP - 60, 0))
	crate_pad(g, 1, SP - 66, SP - 64, 0.0)
	block(g, SP - 104, SP - 76, 5.0)
	var ch := _dsec(g, SP - 92, SP - 76)
	g.paint_h(0.0, 4.0 * T, ch.x, ch.y, PolarGrid.EMPTY)
	g.paint_h(0.0, 1.0 * T, ch.x, ch.y, PolarGrid.SPIKE)
	g.paint_h(3.0 * T, 4.0 * T, ch.x, ch.y, PolarGrid.SPIKE)
	var room := _dsec(g, SP - 103, SP - 93)
	g.paint_h(0.0, 4.0 * T, room.x, room.y, PolarGrid.EMPTY)
	plate(g, "g2", SP - 103, SP - 93, 0.0, 0.06, true)         # (the light crate weighs 0.1 at the low spin: the threshold is small)
	g.add_ladder(_dcenter(g, SP - 75), g.floor_radius - 5.6 * T, g.floor_radius)
	plat(g, 12.0, SP - 106, SP - 73, 2.0)             # the ceiling over the pole and the safe corridor on top of the block
	gate(g, "g2", SP - 81, SP - 80, 5.0, 10.0)
	g.checkpoints.append(stand(g, SP - 78, 5))
	# 3. THE HIGH WINDOW (normal spin): a wall with a door at the floor and a window 11-15 tiles up; behind it a shelf at the sill with a latched plate. A light
	#    crate thrown at 45 degrees while walking AND jumping crosses it 12 sectors out at about 13 tiles; a walking throw without the jump peaks at 8 there and
	#    hits the wall under the window; so do a standing throw, a jump throw, a 30 degree throw and the medium crate.
	g.crate_spawns.append(stand(g, SP - 112, 0, 14.0))
	g.crate_masses.append(0.25)
	crate_pad(g, 2, SP - 109, SP - 108, 0.0)
	g.checkpoints.append(stand(g, SP - 110, 0))
	plat(g, 22.0, SP - 153, SP - 106, 2.0)
	_window_room(g, SP, "g3", 137, 19.0, 11.0, 15.0, 11.0, 137, 149, 150, 0.06)
	# 4. THE REALLY HIGH WINDOW (low spin, key 1): the window is 15-19 tiles up, 12 sectors out. At the low spin a standing jump with a 30 degree throw of the
	#    light crate crosses it at about 17 tiles; a standing 45 degree throw is at 14 there, and at the normal spin nothing gets that high.
	g.crate_spawns.append(stand(g, SP - 158, 0, 14.0))
	g.crate_masses.append(0.25)
	crate_pad(g, 3, SP - 155, SP - 154, 0.0)
	g.checkpoints.append(stand(g, SP - 156, 0))
	plat(g, 32.0, SP - 193, SP - 152, 2.0)
	_window_room(g, SP, "g4", 180, 30.0, 15.0, 19.0, 14.0, 183, 190, 191, 0.06)
	# 5. TWO CRATES (normal spin): the plate needs both (0.35 and 0.6: about 0.84 measured on the shelf against a threshold of 0.75, either alone 0.31 / 0.53),
	#    and a window 4-7 tiles up 8 sectors out. The light one passes with a standing 45 degree throw; the heavy one leaves the hand slower (472 against 562
	#    px/s) and needs a run-up.
	g.crate_spawns.append(stand(g, SP - 204, 0, 14.0))
	g.crate_masses.append(0.35)
	crate_pad(g, 4, SP - 201, SP - 200, 0.0)
	g.crate_spawns.append(stand(g, SP - 208, 0, 14.0))
	g.crate_masses.append(0.6)
	crate_pad(g, 5, SP - 211, SP - 210, 0.0)
	g.checkpoints.append(stand(g, SP - 206, 0))
	plat(g, 14.0, SP - 241, SP - 200, 2.0)
	_window_room(g, SP, "g5", 227, 12.0, 4.0, 7.0, 4.0, 227, 238, 239, 0.75, 3.0)
	g.goal = stand(g, SP - 247, 0)
	g.has_goal = true
	g.add_door("up", stand(g, SP - 251, 0), 1, 5, "down")                  # on to level 6, the rope yard
	return g


## A wall across the corridor at distance d_face (3 sectors thick, up to the ceiling at h_wall tiles): a door (gate `id`) at the floor, a window from
## `w_lo` to `w_hi` tiles up, and behind it a shelf (top `shelf_h`, from d_s0 to d_s1) with a latched plate of the given threshold, and a barrier hanging from
## the shelf to the ceiling at d_end that stops a crate. The crate that goes through the window falls onto the shelf; the player walks through the door.
static func _window_room(g: PolarGrid, SP: int, id: String, d_face: int, h_wall: float, w_lo: float, w_hi: float, shelf_h: float, d_s0: int, d_s1: int, d_end: int, threshold: float, door_h := 5.0) -> void:
	var T := g.tile
	var w := block(g, SP - (d_face + 2), SP - d_face, h_wall)                    # (snapped to the coarse cell edges if it crosses a ring boundary)
	var win_s := _snap(g, w.x, w.y, g.floor_radius - w_hi * T, g.floor_radius - w_lo * T)
	var win := _dsec(g, win_s.x, win_s.y)
	g.paint_h(w_lo * T, w_hi * T, win.x, win.y, PolarGrid.EMPTY)
	var door_s := _snap(g, w.x, w.y, g.floor_radius - door_h * T, g.floor_radius)               # (the whole thickness of the wall: no wall left after the door)
	var door := _dsec(g, door_s.x, door_s.y)
	g.paint_h(0.0, door_h * T, door.x, door.y, PolarGrid.EMPTY)
	gate(g, id, door_s.x, door_s.y, 0.0, door_h)
	var shelf := plat(g, shelf_h, SP - d_s1, SP - d_s0, 1.0)
	plate(g, id, shelf.x, shelf.y, shelf_h, threshold, true)
	var bar_s := _snap(g, SP - (d_end + 1), SP - d_end, g.floor_radius - h_wall * T, g.floor_radius - shelf_h * T)
	var barrier := _dsec(g, bar_s.x, bar_s.y)
	g.paint_h(shelf_h * T, h_wall * T, barrier.x, barrier.y, PolarGrid.SOLID)


# ================================================================================================
# Level 3, The Long Fall: two decks. The upper deck is at exactly the small ring's floor radius (so the doors line up); a lower hull
# lies far below it, at radius about 2640 (the same spin: about 1.4 times the gravity). `floor_radius` is the upper deck, `low_floor`
# the lower hull; `low()` runs a builder step with the lower hull as the reference floor.
# ================================================================================================

const DROP_SECTORS := 596
const DROP_DECK_RINGS := 30


static func drop_grid() -> PolarGrid:
	var small_floor := SMALL_OUTER - HULL_RINGS * (TAU * SMALL_OUTER / SMALL_SECTORS)
	var R := small_floor / (1.0 - TAU * DROP_DECK_RINGS / DROP_SECTORS)
	var g := PolarGrid.new(R, DROP_SECTORS, INNER)
	g.floor_radius = R - DROP_DECK_RINGS * g.tile                  # the upper deck's top: the small ring's floor radius
	g.low_floor = R - HULL_RINGS * g.tile
	g.core_radius = CORE
	g.paint(g.low_floor, R, -180.0, 180.0, PolarGrid.SOLID)         # the lower hull
	g.paint(g.floor_radius, g.floor_radius + HULL_RINGS * g.tile, -180.0, 180.0, PolarGrid.SOLID)     # the upper deck (a shell)
	return g


## Run `fn` with the lower hull as the reference floor (stand, plat, block... then work on the lower deck).
static func low(g: PolarGrid, fn: Callable) -> void:
	var f := g.floor_radius
	g.floor_radius = g.low_floor
	fn.call()
	g.floor_radius = f


## Level 3, The Long Fall. A climb of small hops on the upper deck (only spinward: a tall wall stands behind the start), then a
## jump that is just too far: you fall through a hole in the deck. Coriolis bends the fall back antispinward into an ICE wall
## (the antispinward end of the hole); you slide down it, a ramp at its foot turns you onto an ICE runway at more than a run;
## that speed bleeds off slowly. On the lower floor (about 1.4 times the gravity) there are spike pits, then a shaft with a pole up
## to a narrow chamber with a spring, a ramp and a tall wall on each side (a 1-sector shaft in its floor holds the pole). The spring on the right throws you at the left wall, where
## the spin presses you against it and you can run up to the deck; the one on the left throws you at the right wall, where the spin
## throws you off. Then a short walk to the door.
const ROPE_CHAMBER_G := 5.0           # the rope yard's first chamber: at the normal spin it takes you round the first rope's circle (and you let go over the platform)
const DROP_CHAMBER_G_LEFT := 14.0   # the acceleration chambers of level 3, in nominal gravities: enough to run up to the deck
const DROP_CHAMBER_G_RIGHT := 7.0   # ...and not enough to get far up the other wall

static func build_drop() -> PolarGrid:
	var g := drop_grid()
	var T := g.tile
	g.spawn = stand(g, 24, 0)
	g.add_door("down", g.spawn, -1, 1, "up")
	g.checkpoints.append(g.spawn)
	block(g, 10, 14, 34)                                      # a tall wall behind the start: the only way is spinward
	# the climb: six 2-tile hops of 140 px, all plain jumps
	var c := chain(g, 34.0, 1, 0.0, 2.0, 6, 280.0, 140.0, 14.0)
	var plats: Array = c["plats"]
	# a 2-tile-high tunnel at the floor through the towers from the second one on: a fall into a gap between towers is not a trap (walk back
	# through the tunnel to the start area; the first tower is only a 2-tile step you can jump)
	var tun := _dsec(g, (plats[1] as Vector2i).x, (plats[5] as Vector2i).y)
	g.paint_h(0.0, 2.0 * g.tile, tun.x, tun.y, PolarGrid.EMPTY)
	var P3: Vector2i = plats[2]
	g.checkpoints.append(stand(g, P3.x + 3, 6))
	var P6: Vector2i = plats[5]
	var E: int = P6.y + 1                                     # the first sector of the hole: just beyond the last platform...
	while not _aligned(g, E, 2):                              # ...on a coarse cell edge (every wall below is placed at even offsets from it)
		E += 1
	g.checkpoints.append(stand(g, P6.x + 3, 12))
	# the jump that is too far: a floating platform 330 px beyond (plain reach up here is about 250)
	var far := chain(g, float(E), 1, 17.0, 0.0, 1, 280.0, 330.0, 7.0)          # (a block 7 tiles tall, its top 5 above the deck: you hit its side)
	# the hole: no deck from E on, until the deck resumes at E + 152 (even offsets from E keep every edge on the coarse cell edges, see _aligned)
	var XL: int = E + 152
	var ah := _dsec(g, E, XL - 1)
	g.paint(g.floor_radius - 1.0, g.floor_radius + HULL_RINGS * T + 1.0, ah.x, ah.y, PolarGrid.EMPTY)
	# the ice wall: a pillar from the lower floor up to the deck, its spinward face at the hole's edge
	var ap := _dsec(g, E - 12, E - 1)
	g.paint(g.floor_radius + 1.0, g.low_floor, ap.x, ap.y, PolarGrid.ICE)
	# the left pillar (the deck's spinward end) comes down to the lower floor too: the left wall of the chamber
	var al := _dsec(g, XL, XL + 11)
	g.paint(g.floor_radius + 1.0, g.low_floor, al.x, al.y, PolarGrid.SOLID)
	low(g, func():
		# the foot of the ice wall: a smooth curve (radius 3 tiles, ice), then the ice runway
		fillet(g, E, true, 0.0)
		var ar := _dsec(g, E, E + 32)
		g.paint_h(-1.0 * T, 0.0, ar.x, ar.y, PolarGrid.ICE)
		g.checkpoints.append(stand(g, E + 46, 0))
		# the lower level: short jumps (gravity here is 1.4 times as strong)
		spikes(g, E + 88, E + 91)
		spikes(g, E + 102, E + 105)
		g.checkpoints.append(stand(g, E + 110, 0))
		# the chamber: raised on legs so a 3-tile tunnel runs under it to the shaft (one sector wide, with the pole). A tall block on the
		# right is the right wall; the slabs on both sides of the shaft (12 tiles up) are the chamber floor. Each side has an acceleration
		# chamber whose entrance is next to the shaft and an ice fillet at the foot of its wall.
		plat(g, 44, E + 120, E + 135, 41.0)
		plat(g, 12, E + 136, E + 143, 9.0)
		plat(g, 12, E + 145, E + 151, 9.0)
		ladder(g, E + 144, 0.0, 13.0)
		fillet(g, E + 136, true, 12.0)                       # the right wall's foot
		fillet(g, E + 152, false, 12.0)                      # the left wall's foot
		chamber(g, E + 140, E + 143, 12.0, 1, DROP_CHAMBER_G_RIGHT, true)    # pushes you right: at the right wall, the spin throws you off it
		chamber(g, E + 145, E + 148, 12.0, -1, DROP_CHAMBER_G_LEFT, true)   # pushes you left: at the left wall, the spin presses you into it
		# a stop at the far end of each roof so nobody walks off it into the pocket between the tunnel and the wall (the way in is against the
		# arrow, and the way out would be a 14-tile climb): 7 tiles is more than a jump. Two sectors wide, on the coarse cell edges (they reach
		# above the ring boundary).
		plat(g, 22, E + 140, E + 141, 7.0)
		plat(g, 22, E + 146, E + 147, 7.0)
		g.checkpoints.append(stand(g, E + 142, 0))
	)
	# back on the deck: the door up and its finish flag
	g.add_door("up", stand(g, XL + 30, 0), 1, 3, "down")
	g.goal = stand(g, XL + 24, 0)
	g.has_goal = true
	return g


## The old big walkers level. Not in the level stack any more; kept as a test fixture and as source
## material for later big-ring levels (stairs, ladder, floating chains).
static func build_level_walkers() -> PolarGrid:
	var g := PolarGrid.new(OUTER, BASE_SECTORS, INNER)
	g.floor_radius = OUTER - HULL_RINGS * g.tile
	g.core_radius = CORE
	g.paint(g.floor_radius, OUTER, -180.0, 180.0, PolarGrid.SOLID)
	g.spawn = stand(g, 0, 0)
	g.checkpoints.append(g.spawn)
	g.add_door("down", stand(g, -6, 0), -1, 0, "up")
	g.pickups.append({"pos": stand(g, 8, 0, 4.0), "power": "run"})
	g.crate_spawns.append(stand(g, 6, 0, 10.0))

	# Zone A - ground: a step, a wall to hop, two walkers, then a staircase up to the first platform.
	block(g, 14, 15, 1)
	block(g, 70, 71, 2)
	g.enemy_spawns.append(stand(g, 42, 0, 11.0))
	g.enemy_spawns.append(stand(g, 86, 0, 11.0))
	stairs(g, 100, 8)                                     # 8 steps: top at 8 tiles, sector 116
	plat(g, 8, 116, 146)                                  # P1
	g.checkpoints.append(stand(g, 120, 8))
	g.enemy_spawns.append(stand(g, 136, 8, 11.0))
	g.crate_spawns.append(stand(g, 126, 8, 10.0))

	# Zone B - floating chain climbing 2 tiles per hop (6-sector gaps), ending on a long deck.
	plat(g, 10, 153, 164)
	plat(g, 12, 171, 182)
	plat(g, 14, 189, 200)
	plat(g, 16, 207, 250)                                 # P5
	g.checkpoints.append(stand(g, 211, 16))
	g.enemy_spawns.append(stand(g, 232, 16, 11.0))
	g.crate_spawns.append(stand(g, 218, 16, 10.0))

	# Zone C - a ladder from the ground up past P5 to a high deck (it steps off onto P6).
	ladder(g, 251, 0, 28)
	plat(g, 26, 252, 290)                                 # P6
	g.checkpoints.append(stand(g, 256, 26))
	g.enemy_spawns.append(stand(g, 272, 26, 11.0))
	g.crate_spawns.append(stand(g, 262, 26, 10.0))

	# Zone D - a high chain of 14-wide platforms (jump reach up here is ~13 sectors), then the goal deck.
	plat(g, 26, 297, 310)
	plat(g, 24, 317, 330)
	plat(g, 26, 337, 350)
	plat(g, 24, 357, 370)
	plat(g, 22, 377, 390)
	plat(g, 20, 397, 444)                                 # goal deck
	g.checkpoints.append(stand(g, 401, 20))
	g.enemy_spawns.append(stand(g, 422, 20, 11.0))
	g.crate_spawns.append(stand(g, 405, 20, 10.0))
	g.goal = stand(g, 438, 20)
	g.has_goal = true

	# Optional: a spoke ladder behind the start, all the way to the hub.
	g.add_ladder(_dcenter(g, -12), g.core_radius, g.floor_radius)
	return g
