extends RefCounted
## A rolling record of the state of motion, one snapshot per physics tick (the last CAPACITY ticks), so the
## "explain the physics" mode can scrub time backward and forward. A snapshot holds the station spin and the
## player, crates, walkers and bullets. (It is a record of what happened, not a re-simulation, so thrusters,
## blasters, collisions and everything else are shown exactly as they were.)

const BulletCtl = preload("res://scripts/bullet_ctl.gd")

const CAPACITY := 120 * 40      # 40 seconds at 120 ticks per second
const TICKS_PER_SECOND := 120.0

var _buf: Array = []
var total := 0                  # snapshots ever recorded; the newest is index total-1


func _init() -> void:
	_buf.resize(CAPACITY)


func first_index() -> int:
	return maxi(0, total - CAPACITY)


func last_index() -> int:
	return total - 1


func size() -> int:
	return total - first_index()


func push(snap: Dictionary) -> void:
	_buf[total % CAPACITY] = snap
	total += 1


func get_snap(i: int) -> Dictionary:
	return _buf[clampi(i, first_index(), last_index()) % CAPACITY]


## Forget everything after index i (resume from there).
func truncate_after(i: int) -> void:
	total = clampi(i, first_index(), last_index()) + 1


## Record the world as it is now. `spin` is the Spin autoload (passed in so this script needs no globals).
static func capture(world: Node, spin: Node, forces := {}) -> Dictionary:
	var pb = world.player.ctl.body
	var ent = world.entities
	var crates: Array = []
	for c in ent.crates:
		crates.append({"pos": c.body.pos, "vel": c.body.vel, "held": c.held, "on_floor": c.body.on_floor})
	var enemies: Array = []
	for e in ent.enemies:
		enemies.append({"pos": e.body.pos, "vel": e.body.vel, "alive": e.alive, "dir": e.dir, "on_floor": e.body.on_floor})
	var bullets: Array = []
	for b in ent.bullets:
		bullets.append({"uid": b.uid, "pos": b.body.pos, "vel": b.body.vel, "age": b.age, "alive": b.alive})
	return {
		"theta": spin.theta, "omega": spin.omega, "omega_prev": spin.omega_prev, "target": spin.target_omega,
		"warn": spin.warn, "pending": spin._pending, "alpha": spin.alpha,
		"player": {"pos": pb.pos, "vel": pb.vel, "on_floor": pb.on_floor, "facing": world.player.ctl.facing,
			"climbing": world.player.ctl.climbing},
		"crates": crates, "enemies": enemies, "bullets": bullets,
		"forces": forces,       # the real forces on the player this tick: {contact, thrust, recoil_dv} (see PhysicsMode)
	}


## Put the world back into a recorded state (positions and velocities; stats like deaths are left alone).
static func apply(world: Node, spin: Node, snap: Dictionary) -> void:
	spin.theta = snap["theta"]
	spin.omega = snap["omega"]
	spin.omega_prev = snap["omega_prev"]
	spin.target_omega = snap["target"]
	spin.warn = snap["warn"]
	spin._pending = snap["pending"]
	spin.alpha = snap["alpha"]
	var ctl = world.player.ctl
	var p: Dictionary = snap["player"]
	ctl.body.pos = p["pos"]
	ctl.body.vel = p["vel"]
	ctl.body.on_floor = p["on_floor"]
	ctl.facing = p["facing"]
	ctl.climbing = p["climbing"]
	var ent = world.entities
	for i in mini(ent.crates.size(), snap["crates"].size()):
		var s: Dictionary = snap["crates"][i]
		ent.crates[i].body.pos = s["pos"]
		ent.crates[i].body.vel = s["vel"]
		ent.crates[i].body.on_floor = s["on_floor"]
	for i in mini(ent.enemies.size(), snap["enemies"].size()):
		var s: Dictionary = snap["enemies"][i]
		var e = ent.enemies[i]
		e.body.pos = s["pos"]
		e.body.vel = s["vel"]
		e.dir = s["dir"]
		e.body.on_floor = s["on_floor"]
		if s["alive"] and not e.alive:
			e.alive = true
			ent.revive_enemy_view(i)
		elif not s["alive"]:
			e.alive = false
	ent.bullets.clear()
	for s in snap["bullets"]:
		var b := BulletCtl.new(world.grid, s["pos"], s["vel"])
		b.uid = s["uid"]
		b.age = s["age"]
		b.alive = s["alive"]
		ent.bullets.append(b)
	world.player._sync()
	for ch in ent.get_children():
		if ch.has_method("_sync"):
			ch._sync()
	ent.queue_redraw()
