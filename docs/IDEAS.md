# Antispinward: ideas

The one living list of things we might build. The hook of the game is **real physics in a rotating
frame** (centrifugal gravity, Coriolis drift, the Euler shove when the spin changes, momentum
conservation), so every idea should be either a new way to *feel* that physics or a new lever on it.
Status tags: **[built]**, **[ready]** (the framework already has the hook, see `ARCHITECTURE.md`),
**[engine]** (needs engine work first; the gap is named in `ARCHITECTURE.md`), **[design]** (a level or
content idea; no engine work).

Earlier lists: the puzzle/enemy backlog in `PLAN.md` is still valid, and the physics reasoning is in `ARCHITECTURE.md`; the items from them that matter most are repeated under "Puzzles and enemies".

## Design principles
1. **The physics is the point, and nearly everything is real.** No velocity tweaks for convenience.
   Anything that pushes something goes through momentum-conserving code (`PlayerCtl.push_off`, ability
   hooks), and everything in the rotating frame feels the same fictitious forces: centrifugal, Coriolis
   and Euler (from a changing spin), plus a uniform one if the station itself accelerates. The one
   deliberate exception is **air**: no airflow, drag or wind (a room's worth of air spinning up and
   down with the station is hard to model and miserable to play). Treat the rooms as having air you
   can breathe and nothing else. So: no wind or venting currents; resistance only where a rule says so
   (a liquid, a rope's damping).
2. **Powers are physics levers, not abilities from nowhere.** Each one should change which physical
   quantity you control (spin, grip, thrust, momentum, energy).
3. **Teach the asymmetry early.** Spinward and antispinward moves differ. The first platforming level
   has obstacles in both directions from the start so the player feels it. **[built]** (level 1)
4. **A rough power/energy model is allowed to be inconsistent**, as long as it is simple and readable.
5. **Dev mode unlocks everything**, so levels and powers can be tested without earning them.

## Powers (earned, one per level; see the campaign in `PLAN.md`)
Each is an `Ability` (`scripts/abilities/`) with levels. Pickups raise the level.

| Power | Levels / upgrades | Status |
|---|---|---|
| Running | faster; later: sprint that costs energy | **[built]** L1 |
| Blaster | heavier bolts (more recoil), faster fire, new ammunition (spread, slow heavy slug, explosive, bolts that curve in the station frame on purpose) | **[built]** L1, unlocked late in the game |
| Suit thrusters | force, capacity, recharge rate; later: finer direction (not just 8), a short burst/dash, thrust that works on the ground | **[built]** L1-3 (numbers are placeholders) |
| Station speed control | L1 presets + nudge **[built]**; L2 wider range; L3 full-stop; L4 reverse; L5 translational acceleration of the whole station | L1 built, rest **[ready]**/**[engine]** (L5) |
| Grappling hook | anchor to the station (swings feel Coriolis), pull to a crate, later anchor to inertial objects | **[ready]** (registered, not built) |
| Kangaroo hops | no top speed while hopping: each hop adds a little forward energy | **[ready]** (`on_event` land/jump + `modify_move`) |
| Magnetic boots / grip | more traction (hold on while the station accelerates) or less (skating) | **[ready]** (`traction_mult`) |
| Predictive visor | draws your trajectory ghost (closed form already exists); upgrade = longer | **[ready]** |
| Camera control | the C toggle (station-locked / inertial) as an unlock | **[ready]** |
| Heavy lifting | carry heavier crates (mass > 1/4) | **[engine]** (crate mass per crate) |

## Physics ideas
- **Real friction** with the floor, not just when touching it at speed: standing on a floor while the
  station accelerates slides you when the Euler force exceeds your grip (`mu` x normal force).
  **[engine]**: one shared contact/friction routine in `SpinBody` instead of each controller doing its
  own (today: player, crate, walker each have a copy).
- **Recoil on the ground**: blaster recoil and throws push you when standing too, and you slide until
  friction stops you. **[engine]** after the friction work; today `push_off` is airborne only.
- **Carts to ride**, to gain speed or to loop-the-loop. A cart on a rail is a one-dimensional body on
  a curve in the station frame; the track tangent picks up centrifugal and Coriolis force, so a loop is
  "pinned to the outside" physics. **[engine]**: moving supports (the floor under your feet has its
  own velocity) and rails.
- **Stairs cost energy; ramps give or take speed.** Climbing a step slows you as if you did work
  against gravity (`g_local x height`); a ramp trades speed for height. **[engine]**: step-up event
  from `SpinBody`, ramp cell shapes in the grid, and the power model below.
- **A rough power model**: the player has power output P (watts, arbitrary units). Ground acceleration
  is limited by P/(m v) as well as traction, climbing and thrusting draw on it, upgrades raise P.
  Replaces the hard "max run speed". **[ready]** to add as `MoveParams` fields + ability `on_event`.
- **Kangaroo hops**: see the table; the interesting part is that the speed cap is emergent (energy and
  drag), not a constant.
- **A third dimension of walking**: levels (or rooms) where you walk on the *face* of the disk, seen
  from above, "overhead game" style. Motion is then free in the disk plane; the spin gives centrifugal
  slip toward the rim and Coriolis curves your path; friction with the face is what holds you. The axial
  direction is unaffected by spin (it is the rotation axis), so a hop along it is a plain ballistic arc.
  Slipping toward the outside is the hazard. **[engine]**: a second contact mode in `SpinBody`
  (friction in all in-plane directions, no "floor"), `Intent.move_z`, a level flag for the mode.
- **Differential rotation**: disks that counter-rotate or spin at different rates. Doors would need to
  match velocities (arriving at the same radius is already required); a mismatch throws you.
  **[engine]**, a stretch.
- **Lifts that move radially.** Moving toward the hub, a lift keeps its angular momentum only if
  nothing holds it sideways, so riders get shoved sideways (Coriolis). Three versions, each its own
  puzzle: (a) a **lift on a rope** that swings and lags the way a pendulum does; (b) a **straight "up"
  lift** whose floor has grip, so you slip across it if the grip is too low; (c) a **self-leveling
  lift** whose floor tilts so "up" stays normal to the floor (the net-force direction, which is not
  radial while the spin changes). **[engine]** (moving supports, soft constraints).
- **Soft structures on springs.** Tiles, bridges and platforms hung from anchor points by ropes or
  springs (with a spring constant and damping). They swing when the spin speeds up or slows down
  (Euler force) and sag more as gravity grows (centrifugal), so the same bridge is flat at low spin and
  deep and wobbly at high spin. Replaces the "tiles that react to spin" idea with real physics; the
  spin condition falls out of the springs, no special rule. A rope that breaks past a tension limit
  gives "collapses if the station spins too fast" for free. **[engine]**: a small constraint solver in
  the rotating frame and tiles as movable solids.
- **Swimming and liquids.** Water in a rotating frame sits in a shell at the rim; its **surface is an
  equipotential** of the effective gravity (a circle around the hub at steady spin, tilted toward
  the rim side when the spin changes, because the Euler force then tips "down"), so the surface
  visibly tilts and sloshes when you change the spin, and a pool drains toward its low side. Swimming:
  buoyancy, a different set of controls (thrusters as strokes?), momentum kept. A tank breached by a
  spin-up floods the level below. **[engine]**: a fluid model (per-column fill against the effective
  potential, not a full simulation), swimming contact mode.
- **Ropes and pendulums as puzzles**: the hanging direction shows the apparent gravity direction.
  **[engine]** (same solver as soft structures).
- **Hub zero-g rooms**: near the axis gravity vanishes; thrusters become the main way to move and
  inertial objects drift past. **[ready]** (just levels near the hub).

## Station thrusters and sideways rooms
- **Station thrusters.** Six thrusters spaced around the outer ring, each on a swivel. Until the player
  controls the spin they look like static decoration (and fire for the scripted changes in the story).
  - **Spin up / down:** all six swing to point along the tangent and fire in unison (same direction
    around the ring), which is exactly the torque that changes the spin.
  - **Translation (later power):** only the two or three whose nozzles face *away* from the direction
    you want to go fire; each swivels so its exhaust points the opposite way to the push. Their thrust
    levels are chosen so the net torque is zero (an allocation of non-negative thrusts: with six at 60
    degrees apart an axis through a thruster uses three, an axis between two uses two plus one for
    balance), unless the spin is also changing, in which case the leftover torque is the spin change.
  - It is also the physical reason the spin cannot change instantly (the rate limit), and it ties the
    red warning light to something you can see. **[built]**: the six rim thrusters swing into position
    during the red-light warning and fire in unison while the spin changes; the translation allocation (zero
    net torque, 2-3 firing) is built and tested (`thruster_alloc.gd`) and can be shown with `--translate=<deg>`;
    it just waits for the translation power.
- **Sideways and upside-down sections.** Once the station can accelerate as a whole, "down" is wherever
  a body at rest would be pulled: the sum of centrifugal, Euler and translation forces at that spot.
  Early levels can contain platforms that only make sense for a different "down" (they look broken
  under radial gravity). When the player gets translation, the first task is to stop the spin, add a
  sideways acceleration, and walk on what used to be a wall, then jump. The **non-inertial camera**
  (station-locked toggle) should then orient "down" along that net force, not toward the rim.
  **[engine]**: SpinBody's contact axes (up/right/floor) follow the net force direction instead of the
  radial one, level geometry built for a second gravity direction, camera orientation from the net force.
- **Springs and launchers** (Sonic style): a spring pad that returns the energy you put into it (a
  real spring: it compresses under your weight and under centrifugal load, then launches), a launcher
  that fires you along a fixed direction in the station frame (so Coriolis bends the path). Curved
  ramps that redirect momentum, and walls you slide down because the Coriolis push presses you
  against them, with friction slowing the slide (the same friction and normal-force model at any
  orientation). **[engine]** (shared contact model).

## Explain-the-physics mode: next steps (it exists; see physics_mode.gd)
For the videos about the game and the physics behind it:
- **Split screen inside the physics mode**: the same moment, station-locked and inertial side by side, scrubbing together. (The live debug split screen, F3, exists: see below.)
- **Force arrows on other objects** (built for the player: F in the physics mode, hover for an explanation); and drawing the real forces too (floor, thrusters) next to the fictitious ones.
- **Event markers** on the timeline: jump, thruster burn, blaster shot, landing, so scrubbing can snap to them.
- **On-screen drawing and captions**: freehand lines and text in the mode itself (or leave it to post-processing).
- **Ghost images** every 0.25 s along a path, like a stroboscopic photo.
- **Predicted path with thrust held**: preview the effect of a burn before it happens.
- **Pinning**: keep an object's trajectory after it hits something; compare two jumps.
- **A clean "video" mode**: no HUD, fixed frame rate, slow-motion presets, a repeatable camera path.
- Today's limits: the record covers positions and velocities of the player, crates, walkers and bolts and the spin (not
  stats such as deaths); the prediction ahead assumes no further pushes; walkers killed while recording come back
  when you scrub before their death.

## Long falls and mid-air spin changes (measured)
- **Falls from the hub** (the pole on level 1 goes all the way up). Dropped from REST at the top, you land in the same place at every spin (about half a
  ring away, after 10-20 s of falling): in the inertial frame you just fly off in a straight line from where you let go, and the landing point does not depend on
  the spin. But the moment you have ANY speed relative to the station (stepping off the pole at 160 px/s, a jump off it), the landing depends strongly on the
  spin: from the same pole, stepping off lands at sectors 275 / 192 / 149 at low / normal / high spin, because near the hub your release speed dominates your
  tiny inertial speed (omega r is small there). That is what was seen in play: low spin landed much closer to the pole than high. The falls take 10-20 s and
  carry you half way round, so they are probably far too long for a puzzle; shorter drops (10-25 tiles) are good for gravity-dependent landings but the
  spin barely matters for a fall from rest. Keep for a "weird physics" set piece, not a gate. **[design]**
- **Mid-air spin change = rotating the landing point.** Whatever the spin does during a flight, an unpushed body keeps flying in a straight line in space, and
  the radius it comes back down at does not change. Only WHERE the floor is when you arrive changes, by the extra turn the station made: delta theta =
  integral of (omega - omega_before) dt, so speeding up shifts the landing antispinward (against the spin), slowing down spinward. At 0.12 rad/s^2 with the one
  second warning it takes flights of 2.5 s or more to matter: only low-gravity jumps are long enough (a 3 s flight shifts you about 15-20 sectors). Level 3's
  bonus uses it. Upgrades that make it stronger: a faster spin ramp, no warning delay, more notches. **[built, level 3]**
- Gravity gates are soft in one direction: a gate that needs a HIGH jump (needs low gravity) is strict; a gate that needs a LOW jump can be bypassed by a short
  tapped jump, so it needs a fresh idea (a floor with a load limit).
- **Bonuses that feel like bonuses**: a visible but unreachable-looking prize (a glowing beacon on a floating island); the route to it taught by earlier levels
  (low gravity climbs; mid-air changes); a burst and message on collecting it; a tally at the level's end. Later: points, stars, time bonuses, hidden rooms. **[built: beacon, burst, tally]**

## Physics decisions made while building level 3 (tunables are constants; play with them)
- The player's ground and wall movement is "a force toward the speed the keys ask for, limited by (normal force / natural normal force) x the surface's
  grip"; everything else (gravity down a slope, Coriolis, springs) adds, and there is never a speed cap. More surfaces to try: sticky (grip 2), rubber that
  bounces, conveyor floors that add a speed, magnetic (grip that ignores gravity).
- Fall damage is displayed (flash, "OUCH -N") but there is no health. Later: health, a threshold per power, a thruster/blaster burst before landing, a
  landing roll.
- Wall-running makes every wall climbable by a jump plus the up key unless the wall's grip is small; keep `WALL_GRIP` low enough that only a spring or a
  long slide gives the speed to make it (a jump up a wall at 560 px/s does not).

## Hazards
- **Spikes**: a static hazard in the floor or on walls; touching one respawns you at the last checkpoint. Jump
  over, thrust over, or (near the hub) float over. Not stompable. **[engine]** (a hazard cell or entity).
- **Sentry**: a stationary enemy that cannot be stomped; later versions shoot (bolts that curve in the
  station frame). **[engine]**.
- **Fall damage**: impact speed above a limit hurts, below it does not, and a burst before landing saves you.
  Real physics, and it makes thrusters/blaster matter on the way down. **[engine]**.
- **High gravity** by place: gravity grows with radius, so the rim of a big ring hits hard; or a level with
  a higher rim gravity. **[ready]** (per-level rim gravity as data).

## Puzzles and enemies
- **Slip the enemy**: enemies with mass and a grip. A walker blocking a path cannot be pushed, but
  spinning the station up or down slides it off a ledge, or into another enemy. Needs enemies to be
  real movers with mass/friction and to collide with each other. **[engine]** (shared `Mover`).
- Spin switches as a difficulty dial; hub drop; antispinward sprint to weightlessness; a parked object
  as a once-per-lap delivery; boomerang throws; bank shots that are easy in the inertial view;
  turret shadow zones; chargers that lift off antispinward; naive vs smart aimers; spin-up collapses
  weak floors under heavy enemies but not under you; inertial drones that hold position. (From
  `PLAN.md`.)

## New ideas to consider
- **Swinging things as tools: change the spin to make a pendulum hit something.** A weight on a rope or a chain hangs along the effective gravity
  (toward the rim); change the spin and it swings to a new equilibrium (and overshoots, as the Euler force kicks it sideways first). Use it to
  press a button, break a cracked door or wall (a hit above some impulse), knock a crate or an enemy off a ledge, ring a bell that opens
  something, or swing a hook into reach. Variations: a heavy ball that needs a fast spin change (a big Euler kick) against one that needs a high
  steady spin (a big radial pull); a rope with a tension limit that snaps if you overdo it (the same rope as the bridge level); a pendulum
  whose swing you time by pulsing the spin (pumping a swing); a button that only a hit from the spinward side registers. Needs the soft-structure
  solver planned for the rope level (springs, ropes, dynamic solids), plus buttons and breakable cells that respond to an impulse. **[engine]** then **[design]**.
- **Lighthouse platforms**: platforms fixed in *inertial* space (not the station) that sweep past; you
  must catch one with thrusters from a station platform. Teaches the two frames. **[engine]** (a mover
  that ignores the station).
- **Momentum puzzles with crate masses**: crates of different mass; throw a heavy one for a big recoil,
  a light one to reach a button. **[engine]** (crate mass per crate) then **[design]**.
- **Spin as a clock**: things that happen at a certain spin or acceleration. Prefer real causes over
  special rules: springs and ropes with strength limits (see soft structures), floors with a load
  limit that heavy enemies exceed, a latch that only a high enough g can trip. **[engine]**.
- **The station is one connected thing.** Actions in one place change another: a room is destroyed, a
  path opens, a rope snaps, if the station spins too fast (or stops, or accelerates). Spin is shared by
  all the disks, so a level you left still "felt" it. Needs persistent world state: flags and tile
  changes per level, plus watchers on the spin history (peak omega, peak acceleration, time at
  zero) evaluated on each level. The player should see the consequences later (a shortcut now open,
  an earlier room wrecked). **[engine]** (a `WorldState` autoload; level builders apply its changes).
- **Rings you can only reach by going around.** Part of a ring is reachable only by going up to the next
  ring and coming back down through a door at a different angle (doors already allow different angles
  at the two ends, only the radius must match). **[built]** (the door system); needs level design.
- **(Later, not for now: the campaign is linear.) Powers that reopen earlier levels** (barriers only a stronger blaster recoil clears, gaps only
  thrusters cross, doors that need a spin you could not reach, a rope only the grapple can use).
- **Stronger and weaker gravity on purpose**: places near the hub, where a jump is huge, and places
  where only a high spin holds a door shut.
- **Light and shadow**: a fixed lamp (inertial) sweeps the station; stealth sections, or solar panels
  that only charge when lit. **[design]**/**[engine]**.
- **Time-trial ghosts and trajectory replays**: the physics is deterministic, so replays are cheap.
- **Assist options**: trajectory preview on/off, slower spin for practice; keeps the hard physics
  accessible.
- **Sound** (needed at some point). Generate it in code with Godot's `AudioStreamGenerator` (hum
  whose pitch follows the spin rate, thruster hiss, blaster, footsteps, rope creak, water), which
  keeps the game free of third-party licenses; use CC0 sounds only if something cannot be synthesized,
  and record the source in `NOTICE.md`. Sound as information: pitch rises with spin, a wobble in the
  Coriolis-heavy region near the hub, rope tension audible. **[engine]**.
- **Bosses.** Each should be a physics lesson you pass by using the physics:
  - an **orbiter** in the inertial frame (it appears to circle the station; shots must lead it)
  - a **pendulum** on a rope whose swing you drive by changing the spin
  - a **centrifuge** that controls the spin itself and you must take over the controls
  - a **hub spider** in zero-g that you can only fight with thrusters and recoil
  - a **flood** that rises against the spin, forcing you toward the hub
  - a **gyroscope** whose weak point faces a fixed inertial direction as the station turns
  - a **crusher** floor that only collapses when the spin is high, with you hanging from a rope
  - a **twin** that mirrors you in the other direction (spinward vs antispinward asymmetry)
- **(Later) Backtracking rewards**: each new power should re-open an earlier level (a barrier only the blaster
  recoil clears, a gap only thrusters cross, a spin range you could not reach). The level stack makes
  this natural: doors up and down let a level be revisited from a different direction.
- **Nested layers that spin at different rates (not planned yet).** In one rigid rotation the inner half of a station is
  under half a g (g = w^2 r), so it only suits docking, storage and microgravity. Layers could spin independently:
  - Spin the inner layers SLOWER, not faster. A smaller radius at the same g needs a higher spin, which is worse for
    dizziness (r = 25 m at 1 g is 6 rpm). A floor at 45 m at 1/6 g is only 0.19 rad/s (1.8 rpm), so a big, gentle
    Moon-g room can sit inside a 1 g ring, and a Mars layer between. The price is a larger walking Coriolis fraction
    (2v / rim speed: about 0.33 against about 0.13 for the 50 m ring at 1 g).
  - A **transfer elevator** has to change sideways speed. With a 50 m, 0.443 rad/s outer floor (22 m/s) and a 45 m,
    0.19 rad/s inner floor (8.6 m/s) that is about 13 m/s: letting someone drift inward conserves angular momentum and
    throws them sideways, so the car must be driven. At about 1 m/s^2 (0.1 g) that takes about 13 s and about 80 m of
    track (a quarter of the 300 m ring): a linear-motor rail round the ring that ramps the car to the inner layer's
    speed, then a gentle radial hop across the gap when the speeds match, like a docking.
  - **Safety**: the inner layer has a groove all the way round its rim (its sides are two parallel plates), so there is
    no wall for a parked or failed car to be hit by; the relative sliding happens in the groove. The fail-safe default
    locks the car to the outer layer. Counter-rotating layers also cancel total angular momentum (what real designs
    want); the car's exchange of angular momentum is small against the layers' mass.
  - **For the game**: a per-level spin (today one spin is shared by all levels) and a transfer door where you ride the
    car, holding on while it accelerates, then walk out into a different g. Entering a car at a mismatched speed would be
    a natural puzzle failure. See the test ring (level 0, slice 18) for the real-size numbers.
