extends RefCounted
## Polar tile grid for a rotating station (all coordinates are in the station's rotating frame,
## origin at the hub).
##
## Rings are constant thickness (`tile`), ring 0 is the outermost. Each ring has its own sector count:
## it starts at `base_sectors` and halves whenever cells would get narrower than 0.75 tiles, so cells
## stay roughly square all the way to the hub.
##
## "Design angle" (degrees) is used by level code: 0 is the bottom of the screen (where the player
## spawns), and positive angles go to the player's right. Sector boundaries at the base ring fall on
## multiples of 360/base_sectors.

const EMPTY := 0
const SOLID := 1
const SPIKE := 3                 # a hazard: not solid, hurts on touch
const ICE := 4                   # solid, slippery: ICE_GRIP times the grip of a normal surface
const ICE_GRIP := 0.25           # (tunable) about 5 tiles to stop from a walk, and again to get up to a walk
## Wedge cells (a 45-degree-ish ramp, as steep as one tile of rise over the cell's width): solid below the diagonal.
## RAMP_R rises toward the player's right (it is low on the left), RAMP_L toward the left.
const RAMP_R := 5
const RAMP_L := 6
const ANCHOR := 7                # solid, drawn as a round block with a pin: a rope hangs from its centre

var outer_radius: float
var inner_radius: float          # radius of the innermost ring boundary
var core_radius := 0.0           # solid disc at the hub (below the grid)
var floor_radius := 0.0          # top surface of the outer hull (level-design reference)
var low_floor := 0.0             # top surface of a lower hull, if the level has two decks (see LevelBuilder.drop_grid)
var tile: float
var base_sectors: int
var ring_count: int
var sectors := PackedInt32Array()
var offsets := PackedInt32Array()
var cells := PackedByteArray()
var spawn := Vector2.ZERO
var checkpoints: Array[Vector2] = []     # respawn points (station frame)
var enemy_spawns: Array[Vector2] = []
## Fillets: smooth concave quarter-circle curves (radius R) in the corner between a floor and a radial wall (the cells stay empty; the curve
## is a shape). {ang: polar angle of the wall's face, dir: +1 if the open side is toward increasing polar angle, floor_r: radius of the floor
## surface, R: radius of the curve in px, ice: slippery}.
var fillets: Array[Dictionary] = []
## Acceleration chambers: tubes that push whatever is inside along an arrow while it is inside. {ang: polar angle of the centre, floor_r:
## radius of the floor in the tube, dir: +1 pushes the player's right, -1 left, length, height (px), accel (px/s^2), g (the number shown)}.
var chambers: Array[Dictionary] = []
## Painted labels (non-interactive background decoration): {pos: where the text starts (its baseline, on the surface), text, size: font size px}.
var labels: Array[Dictionary] = []
## Flying bullseye targets (the drift room): {pos, vel (px/s, station frame), r}.
var targets: Array[Dictionary] = []
var spin_buttons: Array[Dictionary] = []    # floor plates that set the station spin: {pos, preset 0-9} or {pos, omega (rad/s)}
## Wall-mounted spin control panels (use with F, then pick a setting): {pos (the floor in front of it), options: [{label, omega (rad/s), color}]}.
var spin_panels: Array[Dictionary] = []
var spin_fine := 0.0                      # > 0: the spin is under fine control in this level, within +-this many rad/s (the drift room)
var entry_omega := -1.0                    # >= 0: arriving in this level sets the station spin to this at once (the test ring)
var walk_scale := 1.0                      # the player's walking speed and jump speed in this level, as multiples of the game's (< 1: human scale)
var jump_scale := 1.0
var extra_flags: Array[Vector2] = []     # required flags that are not checkpoints (touch them all to open the door up)
var bonus_flags: Array[Dictionary] = []  # optional flags: {pos, power} (coloured by the power meant to find them)
var sentry_spawns: Array[Vector2] = []     # stationary enemies that cannot be stomped
## Ropes: {anchor (the pin, centre of a round ANCHOR block), length (base length, px), k (spring coefficient: acceleration per px of stretch for a mass of 1)}.
var ropes: Array[Dictionary] = []
var crate_masses: Array[float] = []        # optional mass of each crate spawn (default: the light crate)
## Pressure plates: {pos (centre on the floor), half_w (px), threshold, gate (id), latched}. A plate is pressed when the load on it reaches the threshold:
## the load is the sum, over what stands on it, of mass x the acceleration pressing it onto the plate, in units of (player mass x the nominal rim
## gravity): the player alone at the nominal spin is 1.0, twice as much at twice the weight (a high spin), a quarter-mass crate 0.25 ...
var plates: Array[Dictionary] = []
## Gates, opened by the plate with the same id. {id, ang (centre, polar), half_ang, r_in, r_out, open (the target), lift (0..1, animated), bridge}.
## A door is solid from r_in to r_out and retracts upward (toward the hub) as lift goes 0 to 1: the bottom edge rises; you can pass once it is
## 2 tiles up. A bridge (bridge = true) is the other way round: a slab that is there only while the plate is pressed (lift >= 0.5).
var gates: Array[Dictionary] = []
## Crate pads: stand on one and the crate with that index (in crate_spawns) comes back home, if you are not holding it: so a crate stuck anywhere is
## never lost. {pos (centre on the floor), half_w (px), crate (index), cd (cooldown, s)}.
var crate_pads: Array[Dictionary] = []
var crate_spawns: Array[Vector2] = []
var goal := Vector2.ZERO
var has_goal := false
## Doors to the levels above/below. Each: {id, pos (player-centre standing spot, station frame),
## dir (+1 = up a level, -1 = down), to_level, to_door}. A door and the door it leads to must sit at
## the same radius from the hub (levels are parallel disks; you arrive at the same radius).
## Poles (ladders): thin radial strips of constant width, independent of the tile grid: {ang (rad, the
## strip's centre line), r_lo, r_hi, half_w}.
var ladders: Array[Dictionary] = []
var doors: Array[Dictionary] = []
## Power-ups lying around: {pos, power}.
var pickups: Array[Dictionary] = []


func _init(outer_r: float, base_n: int, inner_r: float) -> void:
	outer_radius = outer_r
	base_sectors = base_n
	tile = TAU * outer_r / base_n
	ring_count = int(floor((outer_r - inner_r) / tile))
	inner_radius = outer_r - ring_count * tile
	var total := 0
	for ring in ring_count:
		var r_mid := outer_r - (ring + 0.5) * tile
		var n := base_n
		while n >= 16 and n % 2 == 0 and TAU * r_mid / n < 0.75 * tile:
			n >>= 1
		sectors.append(n)
		offsets.append(total)
		total += n
	cells.resize(total)


func add_door(id: String, pos: Vector2, dir: int, to_level: int, to_door: String) -> void:
	doors.append({"id": id, "pos": pos, "dir": dir, "to_level": to_level, "to_door": to_door})


func find_door(id: String) -> Dictionary:
	for d in doors:
		if d["id"] == id:
			return d
	return {}


func ring_mid_radius(ring: int) -> float:
	return outer_radius - (ring + 0.5) * tile


# ---- lookup ---------------------------------------------------------------------------------

func cell_at(q: Vector2) -> int:
	var r := q.length()
	if r >= outer_radius or r < core_radius:
		return SOLID
	var ring := int((outer_radius - r) / tile)
	if ring >= ring_count:
		return EMPTY
	var n := sectors[ring]
	var s := mini(int(fposmod(atan2(q.y, q.x), TAU) / TAU * n), n - 1)
	return cells[offsets[ring] + s]


## The index of the cell holding q in `cells`, or -1 outside the rings.
func cell_index_at(q: Vector2) -> int:
	var r := q.length()
	if r >= outer_radius or r < core_radius:
		return -1
	var ring := int((outer_radius - r) / tile)
	if ring >= ring_count:
		return -1
	var n := sectors[ring]
	return offsets[ring] + mini(int(fposmod(atan2(q.y, q.x), TAU) / TAU * n), n - 1)


## Is anything that is not empty air within a few cells of the cell holding q (about 1.5 tiles all round)? A cheap "nothing near, no need to test for collisions"
## answer for ropes. Worked out cell by cell the first time asked, then remembered (the blocks do not change once the level is built; call forget_near() if they do).
## With fillets or gates (curves and doors that are not whole cells) it is always true.
var _near := PackedByteArray()      # per cell: 0 = not asked yet, 1 = clear all round, 2 = something near


func forget_near() -> void:
	_near = PackedByteArray()


func near_solid(q: Vector2) -> bool:
	if not fillets.is_empty() or not gates.is_empty():
		return true
	var idx := cell_index_at(q)
	if idx < 0:
		return true
	if _near.is_empty():
		_near.resize(cells.size())
	var v := _near[idx]
	if v == 0:
		v = 2 if _compute_near(q) else 1
		_near[idx] = v
	return v == 2


func _compute_near(q: Vector2) -> bool:
	var ring := int((outer_radius - q.length()) / tile)
	var n := sectors[ring]
	var s := mini(int(fposmod(atan2(q.y, q.x), TAU) / TAU * n), n - 1)
	var lo := float(s - 3) / n
	var hi := float(s + 4) / n
	for rr in range(ring - 2, ring + 3):
		if rr < 0 or rr >= ring_count:
			return true
		var n2 := sectors[rr]
		var a := int(floor(lo * n2))
		var b := int(ceil(hi * n2))
		for k in range(a, b):
			var c := cells[offsets[rr] + posmod(k, n2)]
			if c != EMPTY and c != SPIKE:
				return true
	return false


func is_solid_at(q: Vector2) -> bool:
	var c := cell_at(q)
	if c == SOLID or c == ICE or c == ANCHOR:
		return true
	if c == RAMP_R or c == RAMP_L:
		var xh := _cell_xh(q)
		return xh.y <= (xh.x if c == RAMP_R else 1.0 - xh.x)
	if not fillets.is_empty() and fillet_at(q) >= 0:
		return true
	return not gates.is_empty() and gate_at(q)


## Is q inside a closed gate?
## The gates' fixed numbers in arrays (the dictionaries are slow to read: gate_at runs for every air point any body asks about). Rebuilt when the number of gates
## changes, or on forget_gate_cache() (a gate's size or place was edited).
var _gc_n := -1
var _gc_r_in := PackedFloat64Array()
var _gc_r_out := PackedFloat64Array()
var _gc_ang := PackedFloat64Array()
var _gc_half := PackedFloat64Array()
var _gc_min := 0.0
var _gc_max := 0.0


func forget_gate_cache() -> void:
	_gc_n = -1


func _rebuild_gate_cache() -> void:
	_gc_n = gates.size()
	_gc_r_in.resize(_gc_n)
	_gc_r_out.resize(_gc_n)
	_gc_ang.resize(_gc_n)
	_gc_half.resize(_gc_n)
	_gc_min = INF
	_gc_max = -INF
	for i in _gc_n:
		var gt: Dictionary = gates[i]
		_gc_r_in[i] = gt["r_in"]
		_gc_r_out[i] = gt["r_out"]
		_gc_ang[i] = gt["ang"]
		_gc_half[i] = gt["half_ang"]
		_gc_min = minf(_gc_min, _gc_r_in[i])
		_gc_max = maxf(_gc_max, _gc_r_out[i])


func gate_at(q: Vector2) -> bool:
	if _gc_n != gates.size():
		_rebuild_gate_cache()
	var r := q.length()
	if r < _gc_min or r > _gc_max:
		return false
	var a := NAN
	for i in _gc_n:
		if r < _gc_r_in[i] or r > _gc_r_out[i]:
			continue
		if is_nan(a):
			a = atan2(q.y, q.x)
		if absf(wrapf(a - _gc_ang[i], -PI, PI)) > _gc_half[i]:
			continue
		var gt: Dictionary = gates[i]                # (only now, in a gate's own place: is it closed here?)
		if gt["bridge"]:
			if float(gt["lift"]) < 0.5:
				continue
		elif r < _gc_r_in[i] or r > float(_gc_r_out[i]) - float(gt["lift"]) * (_gc_r_out[i] - _gc_r_in[i]):
			continue                                 # (the bottom edge rises as the door retracts)
		return true
	return false


func add_fillet(ang: float, dir: int, floor_r: float, radius: float, ice := true) -> void:
	fillets.append({"ang": ang, "dir": dir, "floor_r": floor_r, "R": radius, "ice": ice})


## Coordinates in fillet f: x along the floor away from the wall, y up from the floor (px).
func _fillet_xy(f: Dictionary, q: Vector2) -> Vector2:
	var fr: float = f["floor_r"]
	return Vector2(float(f["dir"]) * wrapf(atan2(q.y, q.x) - float(f["ang"]), -PI, PI) * fr, fr - q.length())


## Index of the fillet whose solid part (the corner outside its circle) contains q, or -1.
func fillet_at(q: Vector2) -> int:
	var r := q.length()
	for i in fillets.size():
		var f: Dictionary = fillets[i]
		var rad: float = f["R"]
		var y: float = float(f["floor_r"]) - r
		if y < -3.0 or y > rad:          # (a little below the floor counts too, like the wall side: lets probes find the curve's start)
			continue
		var x: float = _fillet_xy(f, q).x
		if x < -8.0 or x > rad:          # (a little inside the wall counts too, so a probe pressed into the wall still finds the curve's normal)
			continue
		if (x - rad) * (x - rad) + (y - rad) * (y - rad) > rad * rad:
			return i
	return -1


func add_chamber(ang: float, floor_r: float, dir: int, length: float, height: float, g_number: float) -> void:
	var accel := g_number * NOMINAL_G
	# a capacitor: charge 1 = full. The chamber only starts when full, drains by the energy it gives (capacity = accel x length: a full pass
	# from rest), and refills in CHARGE_TIME seconds once nothing is drawing on it.
	chambers.append({"ang": ang, "floor_r": floor_r, "dir": dir, "length": length, "height": height, "g": g_number,
		"accel": accel, "capacity": accel * length, "charge": 1.0, "active": false, "drew": false, "age": 0.0})


const NOMINAL_G := 1350.0       # the rim gravity the "g" numbers on acceleration chambers refer to (px/s^2)
const CHARGE_TIME := 6.0
const MAX_ACTIVE := 1.5          # s: a chamber that was triggered gives up its charge after this long even if nothing is moving in it


## Refill the chambers' capacitors (call once per frame with the frame time). Once triggered a chamber always discharges FULLY: if whatever it
## was pushing leaves it (or stops moving in it) the rest of the charge is dumped at once. Then it refills over CHARGE_TIME and starts again
## only when full. So being in the wrong end, or stuck, only costs the time to walk back while it recharges.
func tick_chambers(dt: float) -> void:
	for c in chambers:
		if c["active"]:
			c["age"] = float(c["age"]) + dt
			if not c["drew"] or float(c["age"]) > MAX_ACTIVE:
				c["charge"] = 0.0
				c["active"] = false
		else:
			c["age"] = 0.0
			c["charge"] = minf(float(c["charge"]) + dt / CHARGE_TIME, 1.0)
		c["drew"] = false


## Index of the acceleration chamber containing the point q, or -1.
func chamber_at(q: Vector2) -> int:
	if chambers.is_empty():
		return -1
	var r := q.length()
	for i in chambers.size():
		var c: Dictionary = chambers[i]
		var y: float = float(c["floor_r"]) - r
		if y < 0.0 or y > float(c["height"]):
			continue
		var x: float = wrapf(atan2(q.y, q.x) - float(c["ang"]), -PI, PI) * float(c["floor_r"])
		if absf(x) <= 0.5 * float(c["length"]):
			return i
	return -1


## Position inside a cell: x = fraction from the cell's LEFT edge toward its right (the player's right is the direction of
## decreasing polar angle), y = height above the cell's bottom (outer) edge as a fraction of a tile.
func _cell_xh(q: Vector2) -> Vector2:
	var r := q.length()
	var ring := clampi(int((outer_radius - r) / tile), 0, ring_count - 1)
	var n := sectors[ring]
	var u := fposmod(fposmod(atan2(q.y, q.x), TAU) / TAU * n, 1.0)      # from the right edge toward the left
	return Vector2(1.0 - u, (outer_radius - ring * tile - r) / tile)


## The outward surface normal, in the player's local axes (x right, y up), of the ramp cell containing q; ZERO if it is not a ramp.
func ramp_normal_at(q: Vector2) -> Vector2:
	var c := cell_at(q)
	if c != RAMP_R and c != RAMP_L:
		return fillet_normal_at(q)
	var r := q.length()
	var ring := clampi(int((outer_radius - r) / tile), 0, ring_count - 1)
	var width := r * TAU / sectors[ring]
	var n := Vector2(-tile if c == RAMP_R else tile, width)
	return n.normalized()


## The outward normal (local right, up) of the fillet curve at q (q inside its solid part); ZERO if q is not in one.
func fillet_normal_at(q: Vector2) -> Vector2:
	if fillets.is_empty():
		return Vector2.ZERO
	var i := fillet_at(q)
	if i < 0:
		return Vector2.ZERO
	var f: Dictionary = fillets[i]
	var xy := _fillet_xy(f, q)
	var rad: float = f["R"]
	var n := Vector2(rad - xy.x, rad - xy.y).normalized()       # toward the curve's centre, in (x away from the wall, y up)
	return Vector2(-float(f["dir"]) * n.x, n.y)                 # the player's right is the direction of decreasing polar angle


## Grip of the surface at q (1 = normal, ICE_GRIP on ice): friction scales with it.
func grip_at(q: Vector2) -> float:
	if cell_at(q) == ICE:
		return ICE_GRIP
	if not fillets.is_empty():
		var i := fillet_at(q)
		if i >= 0 and fillets[i]["ice"]:
			return ICE_GRIP
	return 1.0


## Is q on a spike? A spike cell hurts only inside the triangle that is drawn (base on the hull or ceiling, point out
## into the room), not in its empty corners.
func is_spike_at(q: Vector2) -> bool:
	if cell_at(q) != SPIKE:
		return false
	var r := q.length()
	var ring := clampi(int((outer_radius - r) / tile), 0, ring_count - 1)
	var r1 := outer_radius - ring * tile
	var r0 := r1 - tile
	var n := sectors[ring]
	var u := fposmod(fposmod(atan2(q.y, q.x), TAU) / TAU * n, 1.0)
	var hangs := is_solid_at(q.normalized() * (r0 - 2.0))          # a ceiling spike points away from the hub
	var w := (r - r0) / tile if hangs else (r1 - r) / tile               # 0 at the base, 1 at the point
	return w <= 0.95 and absf(u - 0.5) <= 0.45 * (1.0 - w) + 0.05


func is_ladder_at(q: Vector2) -> bool:
	return ladder_at(q) >= 0


## Index of the pole containing q, or -1.
func ladder_at(q: Vector2) -> int:
	_ensure_ladders()
	var r := q.length()
	for i in ladders.size():
		var l: Dictionary = ladders[i]
		if r < l["r_lo"] or r > l["r_hi"]:
			continue
		var dir := Vector2.from_angle(l["ang"])
		if q.dot(dir) > 0.0 and absf(dir.cross(q)) <= l["half_w"]:
			return i
	return -1


## Add a pole along the radial line at design angle `deg`, from radius r_lo to r_hi.
func add_ladder(deg: float, r_lo: float, r_hi: float, half_w := 14.0) -> void:
	ladders.append({"ang": design_to_angle(deg), "r_lo": r_lo, "r_hi": r_hi, "half_w": half_w})
	_ladders_ready = false


## The top of a pole is a platform you can climb up through and stand on (its cap, CAP_T thick), level with the platform next to it when there is one
## (within a tile and a half of where the builder put the top): see finalize_ladders. The cap is solid for a body that is not climbing (SpinBody.caps_solid).
const CAP_T := 3.0
const SNAP_REACH := 1.5          # tiles: how far a pole's top moves to be level with the platform beside it
var _ladders_ready := false


func _ensure_ladders() -> void:
	if not _ladders_ready:
		finalize_ladders()


func finalize_ladders() -> void:
	_ladders_ready = true
	for l in ladders:
		var r0: float = l["r_lo"]
		var best := INF
		for probe in [-8.0, 8.0, -24.0, 24.0, -40.0, 40.0]:                 # (px beyond the pole's edge, on both sides)
			var a: float = float(l["ang"]) + signf(probe) * (float(l["half_w"]) + absf(probe)) / maxf(r0, 1.0)
			var dir := Vector2.from_angle(a)
			var r := maxf(r0 - SNAP_REACH * tile, core_radius + 1.0)
			var prev := is_solid_at(dir * r)
			while r < r0 + SNAP_REACH * tile and r < outer_radius - 1.0:
				r += tile * 0.125
				var sol := is_solid_at(dir * r)
				if sol and not prev:
					# air above, solid here: the top of a platform; its edge is on the cell boundary just above this sample
					var edge := outer_radius - (floorf((outer_radius - r) / tile) + 1.0) * tile
					if absf(edge - r0) < absf(best - r0):
						best = edge
					break
				prev = sol
		if best < INF and absf(best - r0) <= SNAP_REACH * tile + 0.5 and best < float(l["r_hi"]) - tile:
			l["r_lo"] = best


## Is q in the cap of a pole (a thin slab at its top that you stand on)?
func ladder_cap_at(q: Vector2) -> bool:
	if ladders.is_empty():
		return false
	_ensure_ladders()
	var r := q.length()
	for l in ladders:
		if r < l["r_lo"] or r > float(l["r_lo"]) + CAP_T:
			continue
		var dir := Vector2.from_angle(l["ang"])
		if q.dot(dir) > 0.0 and absf(dir.cross(q)) <= l["half_w"] + 1.0:
			return true
	return false


## Angle (radians, 0..TAU) of the centre of the cell containing q.
func cell_center_angle(q: Vector2) -> float:
	var ring := clampi(int((outer_radius - q.length()) / tile), 0, ring_count - 1)
	var n := sectors[ring]
	var s := mini(int(fposmod(atan2(q.y, q.x), TAU) / TAU * n), n - 1)
	return (s + 0.5) * TAU / n


## Design angle (degrees, 0 = spawn, + = player's right) -> position angle in radians.
static func design_to_angle(deg: float) -> float:
	return PI / 2.0 - deg_to_rad(deg)


## Position -> design angle in degrees, wrapped to (-180, 180].
static func angle_to_design(q: Vector2) -> float:
	return wrapf(rad_to_deg(PI / 2.0 - q.angle()), -180.0, 180.0)


# ---- painting (level construction) -----------------------------------------------------------

## Fill every cell whose centre lies in radius [r_lo, r_hi] and design angle [ang_lo, ang_hi].
func paint(r_lo: float, r_hi: float, ang_lo: float, ang_hi: float, type: int) -> void:
	var a_lo := design_to_angle(ang_hi)
	var a_hi := design_to_angle(ang_lo)
	for ring in ring_count:
		var rc := ring_mid_radius(ring)
		if rc < r_lo or rc > r_hi:
			continue
		var n := sectors[ring]
		var s0 := ceili(a_lo / TAU * n - 0.5)
		var s1 := floori(a_hi / TAU * n - 0.5)
		for s in range(s0, s1 + 1):
			cells[offsets[ring] + posmod(s, n)] = type


## Set the one cell that contains the point q.
func set_cell_at(q: Vector2, type: int) -> void:
	var r := q.length()
	var ring := int((outer_radius - r) / tile)
	if ring < 0 or ring >= ring_count:
		return
	var n := sectors[ring]
	var s := mini(int(fposmod(atan2(q.y, q.x), TAU) / TAU * n), n - 1)
	cells[offsets[ring] + s] = type


## Like paint(), with heights measured up from the hull surface (`floor_radius`).
func paint_h(h_lo: float, h_hi: float, ang_lo: float, ang_hi: float, type: int) -> void:
	paint(floor_radius - h_hi, floor_radius - h_lo, ang_lo, ang_hi, type)


## A single-cell-wide column (e.g. a ladder spoke), one cell per ring, nested inside one base sector
## so it never breaks where the sector count halves.
func paint_column(ang: float, r_lo: float, r_hi: float, type: int) -> void:
	var a := fposmod(design_to_angle(ang), TAU)
	var fine := int(a / TAU * base_sectors)
	var a_c := (fine + 0.5) * TAU / base_sectors
	for ring in ring_count:
		var rc := ring_mid_radius(ring)
		if rc < r_lo or rc > r_hi:
			continue
		var n := sectors[ring]
		cells[offsets[ring] + mini(int(a_c / TAU * n), n - 1)] = type
