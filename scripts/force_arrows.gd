extends RefCounted
## The forces on the player, per unit mass (accelerations, px/s^2), for the "explain the physics" mode. Which ones
## exist depends on the FRAME you look from.
##
## In the rotating STATION frame a body accelerates as if pushed by three fictitious forces
##   centrifugal   omega^2 * r                (straight out from the hub)
##   Coriolis      -2 omega x v = 2 omega (v.y, -v.x)   (sideways to its own motion)
##   Euler         -alpha x r = alpha (r.y, -r.x)       (against a change of spin)
## whose sum is the "apparent gravity" (where a loose object falls), plus the REAL forces: the floor (or ladder),
## the suit thrusters, and the recoil of the blaster / a throw. The white TOTAL is everything added up: the
## body's actual acceleration in that frame (zero for a player standing still: the floor cancels the apparent gravity).
##
## In the INERTIAL frame the fictitious ones do not exist. Only the real forces remain, and their total is the
## body's real acceleration in space: zero in free flight (a straight line), and when standing it is the floor's
## push toward the hub, omega^2 r, the centripetal force that bends the path into a circle.

const COLORS := {
	"centrifugal": Color(1.0, 0.35, 0.3),
	"coriolis": Color(0.35, 0.95, 0.45),
	"euler": Color(0.45, 0.65, 1.0),
	"gravity": Color(0.72, 0.72, 0.8),
	"floor": Color(1.0, 0.85, 0.3),
	"thrusters": Color(1.0, 0.55, 0.1),
	"recoil": Color(1.0, 0.45, 0.8),
	"total": Color(1.0, 1.0, 1.0),
}
const MIN_SHOWN := 2.0          # px/s^2: smaller arrows are noise (it was 15: in a gentle ring, or near the hub, every arrow was dropped)


## The arrows for one moment: [{key, name, vec, color}]. `contact`, `thrust` and `recoil` are real accelerations
## (smoothed by the caller); in the inertial frame only those count.
static func assemble(inertial: bool, pos: Vector2, vel: Vector2, omega: float, alpha: float,
		contact: Vector2, thrust: Vector2, recoil: Vector2) -> Array:
	var out: Array = []
	var real := contact + thrust + recoil
	var total := real
	if not inertial:
		var cf := pos * omega * omega
		var co := Vector2(vel.y, -vel.x) * (2.0 * omega)
		var eu := Vector2(pos.y, -pos.x) * alpha
		var grav := cf + co + eu
		total = real + grav
		out.append(_f("centrifugal", "Centrifugal", cf))
		out.append(_f("coriolis", "Coriolis", co))
		out.append(_f("euler", "Euler", eu))
		out.append(_f("gravity", "Apparent gravity", grav))
	out.append(_f("floor", "Floor push", contact))
	out.append(_f("thrusters", "Thrusters", thrust))
	out.append(_f("recoil", "Recoil", recoil))
	out.append(_f("total", "Total (this frame)" , total))
	return out.filter(func(f): return f["vec"].length() >= MIN_SHOWN)


static func _f(key: String, nm: String, v: Vector2) -> Dictionary:
	return {"key": key, "name": nm, "vec": v, "color": COLORS[key]}


## Plain-language explanation with the numbers for this moment. ctx: {pos, vel, omega, alpha, on_floor, inertial}.
static func explain(f: Dictionary, ctx: Dictionary) -> String:
	var mag: float = f["vec"].length()
	var pos: Vector2 = ctx["pos"]
	var vel: Vector2 = ctx["vel"]
	var omega: float = ctx["omega"]
	var alpha: float = ctx["alpha"]
	match f["key"]:
		"centrifugal":
			return "CENTRIFUGAL  %.0f px/s^2, straight away from the hub\n" % mag \
				+ "a = omega^2 x r = %.3f^2 x %.0f.\n" % [omega, pos.length()] \
				+ "A fictitious force: not a real push. In the turning frame everything seems flung outward. It is the " \
				+ "'gravity' you stand in, and it fades toward the hub (smaller r) and with a slower spin."
		"coriolis":
			return "CORIOLIS  %.0f px/s^2, sideways to your motion\n" % mag \
				+ "a = 2 x omega x v = 2 x %.3f x %.0f.\n" % [omega, vel.length()] \
				+ "Fictitious. Zero when you are still, bigger the faster you move through the station, and always at " \
				+ "right angles to your velocity, so it bends every path (a 'straight' shot curves, jumps drift). " \
				+ "Moving against the spin it points toward the hub, so you are lighter."
		"euler":
			return "EULER  %.0f px/s^2\n" % mag \
				+ "a = alpha x r = %.3f x %.0f   (alpha = how fast the spin is changing).\n" % [alpha, pos.length()] \
				+ "Fictitious. Zero while the spin is steady. When the station speeds up, things seem shoved backward " \
				+ "against the spin (and the other way when it slows): the shove you feel under the red light."
		"gravity":
			return "APPARENT GRAVITY  %.0f px/s^2\n" % mag \
				+ "Centrifugal + Coriolis + Euler added up: the direction a loose object falls in the station frame, " \
				+ "which is what 'down' feels like. It exists only in the rotating frame. It is NOT the total force on you: " \
				+ "the floor, thrusters and recoil (real forces) act on top of it."
		"floor":
			return "FLOOR PUSH  %.0f px/s^2   (a real force)\n" % mag \
				+ "What the floor (or a ladder) pushes you with, per unit mass: it holds you up, and it is what your legs " \
				+ "use to walk and jump. Standing still it points toward the hub with size omega^2 r. In the station frame " \
				+ "that cancels the apparent gravity. In the inertial frame it is the only force: the centripetal push " \
				+ "that bends your path into a circle."
		"thrusters":
			return "SUIT THRUSTERS  %.0f px/s^2   (a real force)\n" % mag \
				+ "A steady push in the direction you hold, in the air only, until the charge runs out. At the rim it is " \
				+ "small next to the apparent gravity, so it nudges a jump more than it carries it."
		"recoil":
			return "RECOIL  %.0f px/s^2 (smoothed over the last quarter second)   (a real force)\n" % mag \
				+ "Letting go of jump early cuts a rising jump short (a quick suit impulse). Each blaster shot or throw pushes you the other way: velocity change = (bolt mass x bolt speed) / your " \
				+ "mass, per shot. Shown as the average push, so six shots a second look like a steady thrust."
		_:
			if ctx["inertial"]:
				return "TOTAL REAL FORCE  %.0f px/s^2\n" % mag \
					+ "In the inertial frame only real forces exist, so this is your actual acceleration in space. " \
					+ ("Nothing pushes you: you move in a straight line at constant speed." if mag < MIN_SHOWN else \
						"Standing, it is the floor's push toward the hub (omega^2 r): the centripetal force that keeps you going round.")
			return "TOTAL IN THE STATION FRAME  %.0f px/s^2\n" % mag \
				+ "Apparent gravity plus every real force: your actual acceleration as seen from the turning station. " \
				+ ("Standing still it is zero: the floor cancels the apparent gravity." if ctx["on_floor"] and mag < 120.0 else \
					"In the air it is just the apparent gravity plus any thrust.")
