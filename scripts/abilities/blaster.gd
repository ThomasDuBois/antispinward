extends "res://scripts/abilities/ability.gd"
## The blaster. Each shot's ammunition has mass only for the instant of firing (no rocket equation),
## so the shooter's recoil is mass/PLAYER_MASS * dv per shot, applied through PlayerCtl.push_off
## (airborne only for now). Continuous fire = thrust of recoil x rate: 240 px/s^2 at mass 0.05.
## Bolts are requested through ctl.spawns; Entities turns them into BulletCtl objects.

var cooldown := 0.0
var flash := 0.0


func _init() -> void:
	id = "blaster"
	title = "Blaster"
	desc = "Hold X / right trigger to fire"
	tutorial = "You found the BLASTER.\n\nHold X (or the right trigger) to fire bolts, aimed with the arrow keys like a throw (no arrow: straight ahead). " \
		+ "Every shot pushes you back: in mid-air that recoil is real thrust (240 px/s^2 held down), enough to fly where gravity is weak. " \
		+ "Bolts fly in straight lines in space, so in the turning station they curve: press P and see."
	stats = [{"mass": 0.05, "dv": 800.0, "rate": 6.0}]


func pre_move(ctl, intent, dt: float) -> void:
	cooldown = maxf(cooldown - dt, 0.0)
	flash = maxf(flash - dt, 0.0)
	if intent.fire:
		var shot := try_fire(ctl, intent.dir8())
		if not shot.is_empty():
			shot["kind"] = "bullet"
			ctl.spawns.append(shot)


## Fire once if ready. dir_in as for throwing; with no direction held it fires straight ahead. Returns
## {"pos", "vel"} for the new bolt, or {} if it is cooling down (or your hands are full).
func try_fire(ctl, dir_in: Vector2) -> Dictionary:
	if cooldown > 0.0 or ctl.carried != null:
		return {}
	var body = ctl.body
	var d: Vector2
	if dir_in.length() < 0.5:
		d = body.right_axis() * ctl.facing
	else:
		d = ctl.aim(dir_in)
	cooldown = 1.0 / stat("rate", 6.0)
	flash = 0.12
	var muzzle: Vector2 = body.pos + d * (body.half.x + 6.0)
	if body.overlaps(muzzle):
		muzzle = body.pos
	var dv: float = stat("dv", 800.0)
	var v: Vector2 = body.vel + d * dv
	ctl.push_off(stat("mass", 0.05), d, dv)
	if dir_in.x != 0.0:
		ctl.facing = signf(dir_in.x)
	return {"pos": muzzle, "vel": v}
