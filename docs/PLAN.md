# Antispinward — Development Plan

Goal: turn the proof of concept into a pretty, easy-to-control, easy-to-edit game, then design
levels and puzzles around rotating-frame physics together. The physics model is summarised in
`ARCHITECTURE.md`.

## Decisions so far
- Engine: Godot 4.7, run headless for tests: `godot --headless --path . -s res://tests/test_runner.gd` (see the README).
- Input: keyboard **and** gamepad, both always active, with no switching needed.
- One station per level.
- Art: no preference. Start with clean vector/flat art generated in shaders (cheap, resolution
  independent, easy to iterate), and keep the tile atlas swappable so pixel art can drop in later.

## Status

**Slice 1 (done, uncommitted): physics + block-graphics sandbox**
- `scripts/spin_body.gd`: box in the rotating frame; closed-form inertial flight per sub-step
  (centrifugal, Coriolis and Euler terms exact, also while the spin changes); collision against the
  polar grid in local axes; step-up over obstacles of one tile or less; traction-limited friction.
- `scripts/polar_grid.gd`, `scripts/level_builder.gd`: polar tile grid (640 sectors at the rim, halving
  inward), with a test station: obstacle course, 14-step staircase, two decks, a ladder between them,
  and a spoke ladder from the hull to the hub.
- `scripts/player_ctl.gd`: acceleration/friction, variable jump, coyote time, jump buffer, ladders.
- `World.gd`: spin presets 0-9 (rim gravity k/5 of nominal), hold =/- to change the spin (rate-limited so
  you feel the Euler shove), C toggles station-locked / inertial camera (1 s blend), starfield fixed in
  inertial space, HUD. Gamepad: stick, A, LB/RB (spin), Y (camera).
- Tests: `godot --headless -s res://tests/test_runner.gd` (33 checks: flight vs analytic, Coriolis drift,
  standing, no tunnelling, steps, stairs, ladders).
- Rendering is currently ONE mesh of beveled blocks (one draw call); the exact-curve shader renderer
  (milestone 3) is still to do.

**Slice 2 (done, uncommitted): level 1 + walkers**
- `LevelBuilder.build_level_walkers()`: ~440 sectors of route with a staircase, a 5-platform floating chain, a
  ladder to a high deck, a high chain and a goal deck; 5 checkpoints, 6 walkers, a goal flag.
  Authored in "route" coordinates (`plat`, `block`, `stairs`, `ladder`, `stand` helpers).
- The route runs SPINWARD (screen-left): measured jump reach is steady there (3-tile hop, ~8 tiles)
  but floaty antispinward (6+ tiles up, 500+ px at the rim, much worse near the hub). `ROUTE_LEFT`
  mirrors it.
- Walkers (`enemy_ctl.gd`): patrol, turn at walls/ledges; stomp = kill + bounce, side contact = respawn at
  the last checkpoint. `entities.gd` owns checkpoints, goal, stats.
- Collision box is now a polar rectangle (radial sides, arc top/bottom) so it matches the grid; this
  fixed being unable to jump while touching a wall.
- Tests: a bot plays every section of the level (walk pace, jumps at ledges/walls, climbs the ladder).
- Fixes found while playing: head bumps no longer wipe sideways speed (the floor-curvature tolerance now
  lifts only the bottom row); the camera rig lives in the STATION frame (`camera_rig.gd`), so toggling
  views keeps its motion; `view_blend.gd` keeps every blended angle continuous and, when going back to
  station-locked, drops whole turns so the camera swings back the shortest way (<= pi).

**Slice 3 (done, uncommitted): pixel-art graphics, carryable crates, blaster**
- `sprites.gd`: NES/SNES-style pixel art built from ASCII (astronaut with 4 leg frames + arm poses,
  walker with 2 frames, supply crate); drawn at SCALE 2 with nearest-neighbour filtering. Edit the
  strings to restyle; a test checks every frame is rectangular and uses known colours.
- Crates (`crate_ctl.gd`, mass 0.25): `F` picks up (inelastic merge conserves momentum) / throws, `Down+F`
  or `G` puts down. Carrying: jump and acceleration x0.8 (= 1/(1+0.25)). Throw: the crate's delta-v is
  1.1x the jump delta-v (616 px/s), 8 directions from the arrows (none held = forward, 30 deg up), the
  same magnitude in every direction. In mid-air the thrower gets the momentum-conserving recoil
  (crate dv x 0.25 = 154 px/s), on the ground or a ladder none. Thrown crates kill walkers.
- Blaster (`X`, hold): bolt delta-v 800, ammunition mass 0.025 counted ONLY while firing (no rocket
  equation, nothing depletes), 6 shots/s, aims like a throw. Recoil = 20 px/s per shot (airborne only)
  = 120 px/s^2 of thrust: flies you at zero spin or where gravity < 120, not at normal spin.
  Both use `PlayerCtl.push_off(mass, dir, dv)`.
- No steering in mid-air: pressing the arrows once airborne changes nothing (a jump keeps its takeoff
  velocity, bent only by the spin's fictitious forces). What remains: jump-press length (variable
  force: a tap is ~25% as high as a held press), and the blaster / thrown crates. Gaps are now crossed
  by choosing the takeoff moment and speed (walk / run / analog stick).
- If air control is ever wanted: it stays on the ARROW KEYS, in all 8 directions (not just left/right),
  but with real thruster physics instead of a velocity tweak: holding an arrow fires tiny mid-air
  thruster puffs through the same `PlayerCtl.push_off(mass, dir, dv)` momentum code as the blaster
  (ammunition mass counts only at the instant of firing; no thrust on the ground), with a small
  rocket-flare animation on the suit. Blaster-like numbers (~120 px/s^2) mean it steers at low gravity
  and only nudges at the rim. Not built unless playtesting shows it is needed.
- Not yet: crates are not solid for the player (no stacking), no blaster sprite, tiles still plain.

Next candidates: commit, play-test feel (tune `player_ctl.gd` constants), auto-reveal camera, editor mode.

**Slice 4 (done, uncommitted): levels, doors, powers, pause menu**
- Game is named **Antispinward** (it was Coriolis Station): the way you jump against the spin is the interesting one.
- Levels are parallel disks stacked along the axis (`levels.gd`: index 0 = bottom). Doors live on the
  grid (`grid.add_door(id, pos, dir, to_level, to_door)`), dir +1 = up / -1 = down; press Up/Down at a
  door to travel. Connected doors must be at the same radius (checked by `Levels.check_doors`, tested).
  Levels may differ in size. Level 1 = bare ring (3 barriers, a 3-tile block, door up); level 2 = the
  old walkers level, with a door down at its start.
- `Game` autoload holds the current level and reloads the World scene on change (`--level=N` dev arg).
- Esc / Start = pause menu (`pause_menu.gd`): resume, jump to any level, dev-mode and per-power toggles.
- `Powers` autoload: run, blaster, spin control, suit thrusters, grappling hook. `Powers.has(id)` gates
  each move; dev mode (default OFF; Esc-menu checkbox or `--dev`) unlocks all. Level pickups
  (`grid.pickups`) grant powers (a Run pickup sits in level 2). Thrusters and grapple are only
  registered; the moves do not exist yet. Powers are not saved between sessions yet.

**Slice 5 (done, uncommitted): stronger blaster + suit thrusters**
- Blaster ammunition mass 0.025 -> 0.05 (same 6 shots/s): 40 px/s recoil per shot = 240 px/s^2.
- Suit thrusters (`Powers.THRUSTERS`, `PlayerCtl._thrusters`): hold a direction (8 ways) while off the
  ground and not on a ladder -> 90 px/s^2 (= 75% of the ORIGINAL blaster's 120, a fixed constant).
  3 s of charge; emptying it locks the thrusters until fully recharged; recharge is 1/4 s per s
  (12 s for 3 s of charge), also from partial use. Upgrades: `Powers.thruster_force_mult` and
  `Powers.thruster_capacity`. HUD shows a charge bar; the suit draws a flame.
- Because thrusting reads the same arrows, holding a direction during any jump now spends charge.

**Slice 6 (done, uncommitted): floor debounce, thruster dev override**
- `SpinBody.on_floor` is debounced like a switch: within `FLOOR_ON` (0.5 px) of the floor = on it,
  beyond `FLOOR_OFF` (2 px) = airborne, in between = unchanged (an upward speed over 30 px/s still
  leaves instantly). Running on the open ring flipped contact 10x in 1.5 s with a single threshold; now 0.
- Dev override "thrusters always charged" (`Powers.infinite_thrusters`, default ON, only effective in
  dev mode), a checkbox in the Esc menu (there is no start screen yet). Thruster flame drawn smaller.

**Slice 20: the level editor (F2)**
- Levels stay built by code; edits are a list of changes on top (`scripts/edit_ops.gd`, saved as `edits/level_<n>.json`, applied by `Levels.build`; `Levels.build_code` is the plain
  builder level and is what the tests use). Operations: `cells` (runs of ring/sector set to a type), `add` (a builder call by name with named arguments, e.g. `rope`,
  `string`, `plate`, `gate`, `chamber`, `crate_pad`, `ladder`, `fillet`, or a marker: `crate`, `flag`, `extra`, `bonus`, `pickup`, `spin`, `door`, `enemy`, `sentry`),
  `move`/`copy`/`delete`/`set` (an object found by its (route sector, tiles up) key point as it is when the operation runs). Ropes take their anchor blocks along.
- `scripts/editor.gd`: F2 toggles it (the game pauses, the camera is free and keeps the hull at the bottom). Click selects, Ctrl+click adds or removes, dragging on empty
  space selects a box (cells and objects); dragging a selection moves it snapped to the grid (Alt+drag or Ctrl+D then drag: a copy); Delete; Shift+arrows nudge; arrows/WASD/middle
  drag pan; wheel zooms. With one object selected the right panel lists its properties (rope length/k/segments/mass/decay or ratio, plate threshold/gate/latched/width, gate
  id/bridge/heights/width, chamber strength/direction/length, crate mass, ...). The palette above it (blocks, ice, spikes, ramps, anchor, rope, string, plate, door, chamber, crate,
  pad, pole, spin plate, flags, pickup, level door, curved corner, enemies) is dragged onto the level. Ctrl+S or the Save button writes the file.
- Not yet: undo; ice/blocks have no properties (by design); moving cells across a ring boundary where the sector count halves is approximate.
- To keep an edit in the code: ask, and the list is turned into builder calls (the "add" operations already are).

**Slice 19: ropes as chains, the rope lab (level 7, after the rope yard)**
- Why: the point-mass rope misbehaved: its tip was nudged out of walls by `SpinBody._unstick` (the ghost body still ran it), and the first-order kicks with a capped
  number of micro steps let a stiff or flung rope gain energy. Now a rope is a chain of `segments` nodes (mass M / N) joined by springs of stiffness k N that pull only
  when stretched (so a slack rope sags and carries waves), drawn through its nodes. Nodes do not collide with anything (still).
- Integration: in the INERTIAL frame (no centrifugal, Coriolis or Euler terms to get wrong; the anchors go round their circles), kick-drift-kick leapfrog (second
  order, symplectic: no energy drift), micro steps no longer than 1.2 / the highest natural frequency (the cost grows as N squared: N = 32 is about 8 micro steps a
  frame and 0.3 ms; 64 is 1.2 ms; 128 is about 6.5 ms, so it is used once). Ropes more than 1400 px from the player sleep.
- Damping: a viscosity between neighbouring nodes (the fundamental wave fades with time constant `decay`, higher waves faster by the square of their number, as in a
  real string; independent of N) and a light drag against the air that turns with the station. Held: the node in the hand is the player (it carries the player's mass),
  so the two pieces on either side pull on the player; letting go frees the node.
- Tests: energy kept without damping; a flung stiff or soft rope settles; test 1 (stretched 12% at 65 degrees, let go: settles in seconds); test 2 (a string between
  fixed ends rings at the frequency its tension gives, 4 times the tension = twice the speed, the fundamental fades slowest); a slack string settles as the parabola.
- The rope lab (level 7): a chamber that throws you at a hanging rope; the same rope cut into 8, 32 and 128 pieces; eight strings 4 tiles up between anchor pairs, from
  slack to tight (1.06 to 0.95 of the distance), a stiff one, and the same one in 8 and 64 pieces. The rope yard's up door leads to it. Level 0 (the test ring) is now index 7.
- Also: the suit thrusters are off while the blaster fires; physics-mode arrows below 15 px/s^2 are no longer dropped (the threshold is 2) and the longest arrow is at
  least 60 screen px, so a gentle ring (1/6 g) still shows them.

**Slice 18: level 0, The Test Ring (start menu only)**
- A real-size ring: the floor is 50 m from the axis for a 1.8 m player (44 px = 1.8 m, so 24.4 px per metre, a tile is 1 m, floor radius 1222 px). No doors lead to
  or from it (`Levels.LAB` = index 6, listed first in the menu as 0). Two plates set the spin with `omega` (not a preset): blue 1/6 g at the floor, red 1 g;
  it starts at 1 g (`grid.entry_omega`, set at once on arrival), and the spin goes back to nominal when you leave it for another level.
- The player walks and jumps at human scale here (`grid.walk_scale` 0.2, `jump_scale` 0.18: about 2.6 m/s and a 0.9 m jump at 1 g, so the Coriolis effects are the
  real ones for a ring this size). The HUD shows the gravity in Earth g. Blocks 1 to 4 m high on both sides.
- Not modelled: standing up from lying down (the player has no such motion), see the discussion of the torque of rising in a spinning station.

**Slice 17 (started): level 6, The Rope Yard: ropes**
- `scripts/rope_ctl.gd`: a rope has an anchor (the pin at the centre of a solid round ANCHOR block), a base length L and a spring coefficient k (acceleration per
  px of stretch for a mass of 1). All its mass is a point at the tip (a ghost SpinBody: it moves in the rotating frame, no collisions), drawn with straight lines
  only. Slack (tip within L of the anchor): just the tip moving inertially. Taut: force k (distance - L) along the rope plus a little damping (2% of critical).
  Grab anywhere (F, the existing grab key, when no crate is in reach; F again lets go; jumping does not): the rope splits into two pieces that meet at the hand,
  anchor to hand (base length s L, coefficient k / s) and hand to tip ((1 - s) L, k / (1 - s)); either pulls on the player when taut and the tip hangs from the
  hand; releasing joins them again. The ropes are sub-stepped for stiffness. While hanging, left and right pump the swing (0.18 g sideways, weaker on a longer
  rope: the length reference is 150 px). Tests: hanging stretch s M g / k, the bob period 2 pi / sqrt(k / s), a slack tip moves straight, grabbing, jumping does
  not let go, pumping builds a swing and a long rope is pumped less.
- Level 6 is the scaffold with no spikes, no sentry, no thruster pack, a door down to level 5 (which has a new up door), and 7 ropes of different lengths (2.4 to
  14 tiles) and springiness (k 15 to 180) under the platforms: most hang to about a standing player's reach above a platform, some beside one so that you have
  to jump for them, a long soft bungee at the end of the top landing; and near the start a lone anchor block with a stiff 5-tile rope and an acceleration chamber
  (5 g) that throws you through it: at the high spin (8) you swing round to the top of its circle.
- Notes: a rope under a platform can only be swung up to the platform's level (the player collides with it, the rope does not). Ropes ignore objects; the next step
  is bending ropes around objects with shared tension and a linear mass density (waves, curl), attaching crates to a rope's end, and climbing (sliding the hand).

**Slice 16 (built; being tuned by playing): level 5, The Cargo Dock: a corridor to the right, one puzzle per door**
- Engine: per-crate mass; pressure plates whose load is mass x the acceleration pressing them (`scripts/plates.gd`), in units of player x nominal rim gravity
  (the player alone about 0.95); gates are DOORS that retract up into the ceiling (1.2 s) and never come down on the player or a crate, or BRIDGES (not used
  now); crates that touch spikes are destroyed and return to their home after 2 s, and a floor pad brings a stuck crate home; the throw gives the object and an
  arm of mass 1/4 the same energy (1/8 crate 711 px/s, 1/4 616, 1/2 503, 1 390; recoil m v).
- The level (distances d in sectors to the right of the start; the screen at the starting zoom shows about 23 sectors each side and 12 tiles up and down):
  1. SPIN (d 14-45): plate 0.6, the door closes when you step off; the medium crate alone is 0.46 at the normal spin and 0.73 at the high one (key 3).
  2. HOVER (d 62-104): at the low spin (key 1) a walking throw of the light crate glides at ground level down a 17-sector channel (2 tiles free, from 1 to 3
     tiles up, spikes above and below) to a latched plate in a small room; the door is on top of the block (d 80, you see it from the crate at d 62) and the
     plate (d 93-103) is in view from just before it; a pole at d 75 leads up to the safe corridor. Shortened from 82 sectors: at the normal spin a walking throw
     is destroyed after 9 sectors, but a RUNNING throw at the normal spin (weight about 5%) and a walking one at spin 4 also get through.
  3. HIGH WINDOW (normal spin, d 137): a window 11-15 tiles up: walk AND jump and throw at 45 degrees at the top of the jump (it crosses at about 13 tiles;
     release anywhere from d 114 to 120 works); walking without the jump peaks at 8 and hits the wall under the window.
  4. REALLY HIGH (low spin, d 180): a window 15-19 tiles up: a standing jump and a 30 degree throw at the low spin.
  5. TWO CRATES (normal spin, d 227): the plate (0.75) needs both the 0.35 and the 0.6 crate (0.31 + 0.53 on the shelf); a standing 45 degree throw for the
     light one, a walking one for the heavy one, through a window 4-7 tiles up.
  Each window wall now has its door across its whole thickness (a wall sector used to be left after the door), and every window room has a shelf at the sill.
  Bot tests cover each (what works and what does not), the pads, door safety, the walk-through of each door and the sight lines of puzzle 2.
- To do: play it (thresholds, door timing, throw ranges at other spins), decide whether a running throw at the normal spin should also pass puzzle 2, enemies with
  mass, a power, screenshots. Two requests from the designer, for later: (a) one more puzzle where the crate has to CURVE BACKWARD (the true backwards loop,
  which a high throw under Coriolis allows), and (b) make the last one (the two crates of different mass) HARDER.

**Slice 15c (done): level 4's tunnel roof is spiked on top**
- The tunnel's ceiling slab is level with the 7-tile block before it, so you could walk over the tunnel instead of through it. A row of spikes now covers
  the slab's top (a bot test checks walking on over it at spins 2/5 and 5/5 hits them; at 8/5 you fall into the tunnel).

**Slice 15b (done): level 1 run platforms raised, spike pits and blocks given room, level 2 sentry removed**
- The run power and its two platforms (and their yellow flags) are now on a landing 4 tiles above the big block (top 7), reached by a pole from the block
  top; the platforms were recalibrated at that height by bots (a walking jump lands on a 10-sector platform for gaps up to 10 sectors spinward and 8
  antispinward; a run-up for 5-12 and 2-11), so the gaps are 11 and 10 sectors. The low platforms were reachable by a plain jump from the 2-high barrier.
- Level 1's two "block then spikes" pairs: the pits are 3 wide (a plain jump antispinward only just clears 4) and the blocks are 7 sectors from the pits
  (stepping off a block carries you 4-5 sectors, and a jump over a pit lands 5-6 sectors out: with less room, walking back from the door you hit the
  block's face). Tested walking back from the door both ways. The last block is 2 high.
- Level 2: the sentry (the spike ball after the top landing's flag) is removed.

**Slice 15 (done): level 1 teaches running; level 2's tower is run, not jumped**
- Level 1: the RUN power lies on top of the spinward big block (sectors 62-73, 3 tiles). Two floating platforms (top 3) sit just beyond a walking jump,
  one each way, each with a yellow bonus flag (run): spinward 260 px out (a walking jump reaches ~220, a run ~400), antispinward ~205 px out (walking ~140;
  a run-up jump lands about 400 px out, a long glide). Bots check that walking fails and running works on both.
- Level 2, tower 2: up there antispinward Coriolis nearly cancels your weight when you run (a run glides straight: the whole tower in about 7 s), so the
  drops are meant to be run. Over the first two gaps float rows of spikes 3-4 tiles above the platform you leave (they follow the glide, which sinks about
  2 tiles a drop): a jump's arc goes up into them (tested: it touches them), a flat run passes under. The rest are left plain.

**Slice 14d (done): the legs settle to a balance point (no separate "steady load")**
- The ripple came from two things: the transmitted force included the damper term (c x', spiky because the contact hits come every few steps) and the
  spring was light. Now the transmitted force is the spring force k x only, the damping is critical (ZETA 1.0: no bounce, one balance point) and the legs
  carry an effective mass (LEG_MASS 4) that averages the impulses. Standing at 1 g the force stays within about 2% (was 50%); nudged or driven by
  impulses the compression moves about 5%. The slip decision uses the legs' force again; the extra smoothed-load argument is gone.

**Slice 14c (done): the ice curve is ice, sliding is debounced, the body sits on slopes**
- The grip of a curve or ramp contact is read where the curve was found (inside it), not 2 px beyond the body along its normal (that missed the
  curve at a corner contact and read normal ground: you could stand on the ice curve). Tested: the curve is ice, you slip on it and slide to the flat.
- Slipping is decided on the steady load (the smoothed normal acceleration), not the spring's ripple, and once you slip you stay down at least
  MIN_SLIDE (0.35 s) before standing again, so the sprite no longer flickers between sliding and standing.
- The sprite is drawn down onto a slope by hx sin(tilt) (the upright box rests on its low corner, so its middle was that far off the surface). The
  collision box itself is still upright.

**Slice 14b (done): chambers discharge fully, wall edges on coarse cell edges**
- Once triggered a chamber always discharges FULLY (what it pushes leaves, or stops moving in it for 1.5 s: the rest is dumped), then refills over
  6 s and starts again only when full. Wrong-end entry or the pocket by the wall only costs the time to walk back while it recharges.
- Where the sector count halves (a ring boundary) a wall made of fine cells below and coarse cells above must have its edges on the coarse cell edges,
  or the fine cells stick out one sector. `LevelBuilder.plat` now widens its edges when it crosses such a boundary, and level 3's hole, walls and
  chamber are placed at even offsets from an aligned E (every edge aligned: tested).

**Slice 14 (done): leg spring, character-relative keys, glancing vs sustained contacts**
- `scripts/legs.gd`: the legs are a damped spring (compression 0..3% of the body height, loaded by the per-step normal acceleration, saturating at
  full compression: the fall-damage cheat). The push along the surface is limited by friction (MU_S 1.2 / MU_K 0.9 x grip x the spring's normal force)
  and by physiology (F0 x a share that grows with compression; when speeding up it falls to zero at the stumble speed). The legs feel the tangential load
  (gravity down a slope, the spin) and counter it, then push toward the wanted speed. You slip when full friction cannot hold the load for 0.08 s, or
  above the stumble speed: you slide on your back, keys off, kinetic friction only, until slow and shallow enough to stand. Tested on a plain 1-D slope
  in a uniform 1 g field (faster down, slower up, slower top speed up, hold to atan MU = 50 degrees, slip beyond, a wall cannot be held with no press).
- Keys are the character's: left/right run along the surface in the direction the character's own right hand points; up/down are for poles, thrusters
  and aiming only. The frame is the support's normal once it has turned you (floors at once, walls after 0.05 s).
- Contacts: a contact is sustained unless a station-stationary object at that spot would be pushed away from the surface (roofs, anything facing away
  from the hub: glancing blows only stop the motion into them). Only sustained contacts support, give friction, turn the sprite or count for jumps. A
  floor-like contact wins over a wall-like one; a wall counts only when pressed on with at least WALL_PRESS_MIN (1100 px/s^2).
- Wall-running is now honest: the only normal force on a radial wall is Coriolis (2 w v), so a wall holds you only at about g / (2 w MU_S) = 570 px/s
  up it or faster; a plain jump never sticks, a chamber launch rides the wall for a while (kinetic friction, no key control above the stumble speed).
- Ice grip is back to 1/4 (MU 1.2 x 0.25 = 0.3: about 5 tiles to stop or start a walk).
- Bobbing: the sprite is lowered by the leg compression.

**Slice 13 (done): one surface model (muscles + friction), stumbling, real wall-running, no magic constants, capacitors**
- Every surface (floor, slope, curve, wall) is the same: the player pushes along it with muscle acceleration (a linear force-velocity curve: GROUND_ACCEL
  falling to nothing at the stumble speed 1.5 x a full run; full strength when slowing), limited by friction = FRICTION_MU x grip x the MEASURED normal
  acceleration pressing into the surface (gravity, Coriolis, thrusters: whatever presses; `SpinBody.fl_accel` / `wl_accel`, averaged over CONTACT_TAU).
  No magnetic boots: no normal force, no push (zero g: thrust into the floor and walk, tested). Keys are mapped onto the surface tangent (horizontal key
  on floors and shallow slopes, vertical on walls).
- A wall is only gripped while a key along it is held (leaning on it, or jumping past it, does not grab it). Coriolis does the rest: a jump at a spinward
  wall with the up key runs up any height (the spin presses you into it); at an antispinward wall the spin throws you off. Tested.
- Faster than 1.5 x a full run you stumble: sliding on the back feet first (drawn so), keys and jumps do nothing, friction as if standing with no keys,
  standing again below a full run. There is no speed cap anywhere and no overspeed bleed any more.
- Curves and ramps have no tuning constants: in sustained contact the velocity turns with the surface (a normal force does no work, so a curve keeps
  your speed), a new contact or a sudden change of direction is an impact that loses the part into the surface. SLOPE_KEEP, CURVE_*, the foot memory
  are gone. Jumps push along the surface normal and can start from a wall you are pressed into.
- Chambers have a capacitor (full to start, drained by the energy they give, refilled over CHARGE_TIME 3 s, gauge drawn), so entering from the wrong end
  throws you out and drains it: no soft-lock. Level 3's roofs still have end blocks.

**Slice 12d (done): true weight in the friction, a way back at the start of level 3, "Return to last flag"**
- Friction now uses the TRUE effective weight, `SpinBody.weight()` = (inertial tangential speed)^2 / r = (omega r + v)^2 / r: running spinward you are
  heavier (more traction, you stop faster), antispinward lighter (a long stop on ice; near omega r you would hardly touch the floor). Ice is just a low
  grip on that. Measured: a walk stops in 3.5 tiles spinward and 6.8 antispinward on ice. Overspeed bleeds at OVERSPEED_MU x weight x grip. (The old measured
  contact acceleration was noisy and capped; it is no longer used for friction.)
- Level 3 start: a 2-tile tunnel at the floor through the towers (from the second on) so a fall between towers can be walked back from.
- The menu (start and pause) has "Return to last flag" (no death counted).

**Slice 12c (done): free orientation, jumps along the normal, chamber roofs**
- The body is turned to any surface it feels a normal force from for more than ORIENT_DELAY (0.05 s): a floor, a curve (followed exactly, no steps),
  a wall. Contacts come from the collision response (`SpinBody.note_contact`, held for CONTACT_HOLD 0.03 s), so the debounced on_floor is untouched.
  Without a normal force you turn back to "down" in a few frames (ORIENT_RELEASE). It is drawn about the feet (the camera does not turn).
- A jump is an impulse along the floor normal (`PlayerCtl.contact_n`), and the jump-height cut works along the same direction.
- Level 3: the chambers were too weak to feel fast (left 14 g, right 7 g now), and walking off a roof's far end dropped you into a pocket between the
  tunnel and the wall that could not be left (the tunnel pushes you back out). The roofs now end in 7-tile blocks. R still restarts the level.

**Slice 12b (done): ice, curves and acceleration chambers reworked after the first playtest**
- Ice grip is 0.12 (`PolarGrid.ICE_GRIP`), and stopping on a slippery floor is limited by `BRAKE_ACCEL * grip` too: on ice it takes about 4.8 tiles to
  get up to a walk and 4.6 to stop from one (measured, `test_ice_and_overspeed`). The left/right asymmetry on a normal floor is real: Coriolis changes
  the weight (and so the traction) depending on which way you run; on ice the drive limit binds instead, so it is nearly symmetric.
- Ramps are now FILLETS: a smooth concave quarter circle of radius 3 tiles in the corner between a floor and a radial wall (`grid.fillets`,
  `LevelBuilder.fillet`), ice by default. A hit onto a curve only turns the velocity if its normal part per step is small (`CURVE_TURN`), so the speed
  is kept; a hard hit loses the normal part like any landing. (The old wedge cells still exist, with tests, but no level uses them.)
- Fall damage (the display) depends only on the speed INTO the surface along its normal, per step: a curve costs almost nothing, flat landings the same.
- Springs are gone. ACCELERATION CHAMBERS (`grid.chambers`, `LevelBuilder.chamber`): a tunnel 2 tiles tall under a solid roof you can stand on, with
  chevrons running along its arrow and a number in nominal gravities. Anything inside it (player, crates, bullets) is pushed along the arrow by that
  acceleration; walk in at the entrance end. Level 3: left tunnel 10 g (enough to run up the left wall to the deck), right tunnel 7 g (thrown off the
  right wall, you land on the left tunnel's roof).
- The body's probes for ramps/curves go down to foot level and slightly past the leading edge, and use the box's actual (angular) width.

**Slice 12 (done, committed): level 3 "The Long Fall", ice, ramps, wall mode, springs, overspeed**
- Levels are now: 1 The Ring, 2 The Scaffold, 3 The Long Fall (new), 4 The Governor (the old level 3, unchanged). The speed control and its plates are
  level 4; level 3 has no spin change.
- Level 3 has TWO decks in one grid (`drop_grid`, 596 sectors): the upper deck at exactly the small ring's floor radius (doors line up) and a lower hull
  at radius 2639 (1.4 x the gravity; `g.low_floor`; `low()` runs a build step with it as the reference floor). Route: six 2-tile hops spinward (a tall wall
  behind the start), a last hop that is too far, a hole in the deck; you fall (38 tiles, about 1.5 s), Coriolis bends the fall back antispinward into an ICE
  wall (the hole's antispinward end), wall mode slides you down it, a 2-tile chamfer at its foot turns you onto an ICE runway at about 1250 px/s (a run is 576),
  the speed bleeds off slowly, then two spike pits, then a 3-tile tunnel under a raised chamber to a 1-sector shaft with a pole up to the chamber floor
  (12 tiles up). The chamber has a spring, a ramp and a tall wall on each side; the right spring throws you at the left (spinward) wall where the spin presses
  you into it and you run up to the deck (spring speed 2300; 1700 only reaches 17 of the 26 tiles); the left spring also gets up, in the sim. Then the door.
- Physics added (all tunable constants):
  * ICE cells (grip 1/4: `PolarGrid.ICE_GRIP`): starting and stopping on ice take about 4x longer; crates slide on it too.
  * OVERSPEED: there is no speed cap. Above a full run (+5%) the floor only bleeds speed off at 500 px/s^2 x grip (less on ice); below it the old pull toward
    your keys. A pull toward the speed you ask for is a force with a limit proportional to the normal force and the surface's grip.
  * RAMP cells (wedges, `PolarGrid.RAMP_R/RAMP_L`, `LevelBuilder.ramp`): a hit turns the velocity along the surface and keeps `SLOPE_KEEP` (0.35) of the
    speed that went into it, so a chamfer of two ramps keeps ~90%; faster than 500 px/s into a ramp you hit it instead of stepping onto it.
  * WALL MODE: pushed against a wall in the air (Coriolis, a spring, leaning) the player lies on it (sprite turned, camera not) and up/down run along it:
    the pull toward your speed is limited by (push into the wall / 1271) x `WALL_GRIP` (0.8) x the wall's grip (ice 1/4); no cap, gravity and springs win.
  * SPRINGS (`grid.springs`, `Springs.try_fire`): touch one moving toward it and your speed along the floor becomes dir x speed at once.
  * The body keeps its angular width while airborne or sliding a wall (a body that widens toward the hub wedged into tall radial walls); floor probes are 5%
    narrower so rubbing a wall is not read as floor. Flying past a pole faster than 450 px/s does not grab it.
  * LANDING IMPACT is measured (the hardest surface hit since the last landing): a dust puff above 700 px/s, above 1000 a red flash, a ring and "OUCH -N"
    (no health yet, so no effect; `Game.fall_damage` would make it cost a respawn).

**Slice 11 (done): flags, locked doors, rename**
- The game is **Antispinward**. Every level has NORMAL flags that must all be touched to open its door up: each checkpoint (the spawn is not a flag), any extra
  required flags, and the finish flag beside the door (`g.goal`). Bonus flags are optional and coloured by the power meant to find them (`g.bonus_flags`,
  `Flags.BONUS_COLORS`). Touched flags are remembered per level for the session (`Game.flags_got`); the start/pause menu shows a hollow flag per available flag
  next to each level's name, filled as you touch them; the doors up show a padlock and the number of flags missing. Level 3's island flag is now a regular flag
  (`g.extra_flags`); there are no bonus flags yet. Flag ids: `cp<k>`, `x<i>`, `fin`, `b<i>` (`Levels.flag_layout`).

**Slice 10 (done, committed): start menu, tutorial pop-ups, level 3 first pass**
- The game starts paused on its menu ("Start game"; Esc later shows the same menu with "Resume"). Tutorial pop-ups are an option on that menu
  (default on): picking up a power pauses the game and shows what it does (`Ability.tutorial` text), one button continues. `Powers.acquired` is the signal.
- Level 2: two plain hops, then the pack, then the hop that needs it. Level 3: see above.
- Bug fixed on the way: `SpinBody._unstick` lifted a body that was a sliver into a wall straight up the wall, so a tall wall could be climbed
  by hopping against it. It now steps sideways first (regression test: a 9-tile wall stays unclimbed).

**Slice 9 (done, committed in steps): rim thrusters, explain-the-physics mode**
- Six rim thrusters (`rim_thrusters.gd`): swivel into position during the red-light warning, fire in unison while the
  spin changes; translation allocation with zero net torque (`thruster_alloc.gd`), shown with `--translate=<deg>`.
- Physics mode (P): see `physics_mode.gd`. The game pauses; `History` records 40 s of state (one snapshot per tick),
  so J/K/L, comma/period, Home/End scrub time backward and forward (past the recording it runs live with controls off).
  Every object in flight gets a recorded path (dashed) and a predicted path (solid, via `Trajectory.predict`, an actual
  SpinBody simulation under the predicted spin). C toggles STATION-LOCKED / INERTIAL and the paths change frame with it: a
  free-flight path is a straight line, off by under 0.001 px, in the inertial frame (tested) and a curve in the station frame.
  Tab cycles what the camera follows: the player, each object in flight, or a fixed point (fixed in the inertial frame it never moves).
  Arrow keys pan, wheel/Q/E zoom, Enter resumes from the moment on screen. A time line along the bottom marks where you
  entered, with a draggable playhead and transport buttons. J/L change the speed ONE notch per press (1/4 .. 4x, either
  direction); the speed never changes otherwise, except that playback stops at the start or end of the recording.
- Force arrows (F in the physics mode) depend on the camera frame. STATION-LOCKED: the three fictitious forces (centrifugal,
  Coriolis, Euler), their sum ("apparent gravity"), and the REAL forces: floor push, suit thrusters, blaster/throw recoil
  (smoothed over a quarter second); the white TOTAL is the body's actual acceleration in that frame (zero when standing: the floor
  cancels the apparent gravity). INERTIAL: only the real forces (nothing at all in free flight: a straight line; the centripetal
  floor push when standing). Hover an arrow for a plain-language explanation with numbers. The floor push is not measured
  directly: it is the measured change of velocity minus the fictitious forces, thrust and recoil; tests check that standing
  gives floor = -centrifugal, free flight gives ~0, held thrusters give 90 px/s^2 and held fire averages ~240 px/s^2.
  Level 1 has a pole from the hull beside the start up to the hub, to demonstrate them.
- Debug split screen (F3 or `--split`, not available inside the physics mode): the live game through two cameras at once, STATION-LOCKED
  on the left and INERTIAL on the right (one world; the station stays put and the cameras do the turning).

**Slice 8 (done, committed): levels 1 and 2 rebuilt, spin shared, warning light**
- Levels 1 and 2 are small rings (see the campaign). The old big walkers level is out of the stack (kept in
  `level_builder.gd` as a test fixture). New: spikes (a hazard cell), sentries (stationary, cannot be stomped), poles,
  spin buttons (floor plates; none placed yet), `chain()`/`mirror()` level-authoring helpers.
- One spin for every level (carried across level loads); the first level sets it (rim gravity 1350 at radius 2000).
  Any spin change now waits one second under a pulsing red light and keeps it on until the station settles (`Spin.alert()`).
- Dev mode off by default. Tests: 163 checks, including bots that play both levels.

**Slice 7 (done, uncommitted): ability framework**
- Powers are now `Ability` objects with levels (`scripts/abilities/`): run, blaster, thrusters,
  spin control (world-side), grapple (stub). `PlayerCtl` takes an `Intent` and loops over abilities
  (`modify_move`, `pre_move`, `on_event`); `Powers` is the registry. Details: `ARCHITECTURE.md`.
- Level 1 now has barriers and a block on both sides of the start (teaches the left/right asymmetry).
- Ideas live in `IDEAS.md`.

## Campaign (a linear game; planned, not built)

**Shape.** The game is linear: level N leads to level N+1 through a door; the player can walk back but nothing
requires it (no metroidvania gating for now; see IDEAS.md for that later). Think of it as **each level
introduces 1-4 new kinds of thing** (a mechanic, a hazard, a power, a physics effect). A level may introduce a
power or an upgrade, or none. Whatever is new, the level lets you **play with it** before it asks for mastery:
a short playground near the exit, checkpoints every few platforms. Dev mode and "thrusters always charged"
are OFF by default (Esc-menu checkboxes, or `--dev`), so the real progression is what you get when you play.

**Level size.** Levels 1-3 are **small rings** (about half the radius of the big one, so a lap is short and the
whole space gets used: blocks, spikes and towers fill it, and the exit door is on the far side from the start).
Running does not arrive until level 4, which is the first big ring. Doors between levels of different size sit
at the same radius (so the small level's floor radius becomes a mid-air platform in the big one: arriving at
level 4 you are high above its rim, which is how level 4 introduces high gravity: a long fall or an elevator
toward the outside). Spacing note: a gap of fixed length in px needs more sectors higher up the station (the
circumference shrinks with radius), so tower platforms are authored in px and converted to sectors by radius.

**Open questions (to settle before building).**
- Rim gravity per level: one shared spin makes small rings weaker-gravity (jumps twice as high at half the
  radius), while a per-level rim gravity (a level parameter, e.g. 1000 for the small rings, 1350 later, 2000
  for the "high gravity" levels) keeps jump tuning stable. Recommendation: per-level rim gravity as data.
- Falls: with real physics, a drop from mid-radius to the rim in the big ring lands at ~1600 px/s. We need
  fall damage (impact speed over a limit hurts; a thruster or blaster burst before landing saves you) or an
  elevator/net. Fall damage teaches thrusters and is real physics; recommendation: add it.
- Ladders (see below).

| # | Name | Size | New kinds of thing | Power | Engine work needed |
|---|---|---|---|---|---|
| 1 | The Ring | small | blocks and barriers on both sides; **spikes** (a hazard you can only jump over); the exit door far from the start | none | spikes (a hazard cell/entity) |
| 2 | The Scaffold | small | platform chains both ways (a wedge tower up, a second tower down); **thrusters** with charge/lock-out; a **sentry** (stationary enemy, cannot be stomped) | Suit thrusters (mid first tower) | sentry; tower authoring in px |
| 3 | The Governor | small | the spin is adjustable; jump height depends on the spin; the Euler shove (crates slide); a **zero-spin chamber** (the first open-area flying, short thruster bursts) | Station speed control L1 | none |
| 4 | The Long Fall | big | **high gravity** (g grows toward the rim); fall damage and braking with thrusters; a long straight run | Running | fall damage; per-level rim gravity |
| 5 | The Cargo Dock | big | real friction and slipping; enemies with mass; crates of different masses | none (or a grip upgrade) | shared friction + `Mover` base |
| 6 | The Rope Bridges | big | structures on springs and ropes; swinging and sagging; a rope that snaps at too high a spin | Thruster capacitor (thrusters L2) | soft-structure solver, dynamic solids |
| 7 | The Hub | big | weightless rooms near the axis (**real flying in open space**); recoil as propulsion; momentum conservation | Blaster | none (a level near the hub) |
| 8 | The Lift Shafts | big | lifts that move radially (the Coriolis shove); a rope lift; swinging on a hook | Grappling hook | moving supports, an `Intent` button, grapple |
| 9 | The Cistern | big | liquids with an equipotential surface; swimming; draining by stopping the spin | Speed control L2 (full stop, wider range) | fluid model, swimming contact mode |

(Beyond 9: carts and loops, overhead face-walking rooms, reverse spin, translational acceleration, then
bosses. Ordering will follow what we build.)

**Where real flying starts.** Level 3 is the first place you can fly in an open area: stopping the spin
(preset 0) removes gravity, and thrusters (90 px/s^2, 3 s of charge) turn the whole ring interior into a
short-range flying room, in bursts limited by the charge. The first level built around sustained open-air flying is
**level 7, The Hub**, where the blaster's recoil (240 px/s^2, not charge limited) lets you fly and steer. Level 7
needs no new engine work, so it can be moved earlier at no cost if we want flying sooner.

### Level stories

**1. The Ring** (built). A small ring (radius 2000, 432 base sectors, so the tile stays about 29 px). Barriers, a big block,
spike pits and a block-then-spikes pair, identical (mirror images) on BOTH sides of the start, so the first thing you feel
is that jumping one way is not like jumping the other. The door up is on the far side of the ring.

**2. The Scaffold** (built). Four spinward hops, a pole, then three antispinward hops, a pole, a top landing with a sentry,
then tower 2 back down. Built from measured jump reach (tools/reach.gd): a plain jump clears about 190-280 px spinward but
only 120-150 px antispinward, and a jump needs about 7 tiles of headroom, so layers that overlap are 8+ tiles apart and
joined by poles. In order: layer 1 spinward 2-tile hops (130 px gaps, plain) to landing A; pole 1 up to the **thruster pack**
landing (top 16, over A); layer 2 antispinward: two 2-tile hops with 155 px gaps (a plain jump falls short, thrusters make it), then a closer 1-tile hop and a 1-tile landing,
to landing B (top 24); pole 2 up to the top landing (top 32) with a **sentry** (cannot be stomped); tower 2: seven 4-tile
drops antispinward over a floor of spikes, to the goal. The bots that test it rest on landings to recharge, as a player would
(each hop uses about a second of the 3 s charge).
Notes from building it: thrusters are weak at the rim (90 vs about 1300 px/s^2), so they extend a jump by only
~40-100 px; higher up (lower gravity) the same thrust matters more. The pack is at about 40% of the climb, not exactly
halfway. There is no up door yet (level 3 does not exist), so the goal flag ends it.

**2 (revised).** Layer 2 now starts with two plain left-to-right hops (1 tile up, 100 px gaps) onto a wide landing that holds the thruster
pack; only then comes the hop that needs it (190 px, plain reach is about 145; with thrusters the bots manage up to ~230-260), then landing B.
The level ends in an up door to level 3.

**3 (built, second pass).** Four floor plates (blue = low, grey = normal, red = high; each warns with the red light, then the spin builds
up over several seconds) bring in the spin changes: normal at the start, LOW before a 7-tile block and a spike gap (only low gravity clears them), HIGH on the block
then a tunnel (a 4-sector spike pit under a ceiling of spikes: a full jump at high gravity stays under them, at normal gravity it hits them), normal again.
Only then is the speed control found, with THREE options at level 1 (keys 1/2/3 = low/normal/high; the 0-9 presets and +/- are level 2, and dev mode). More jumps at
normal gravity, then the 7-tile block and gap again, now chosen with the control; then the goal on the ground below the last block, with a bonus pillar and flag
where a running jump off the block's edge lands at HIGH gravity (the flight is short) and sails past at normal. Bots check each stage at each spin.

**The bonus (revised).** It now needs the spin changed IN THE AIR: climb the launch block F at low gravity (7 tiles), run antispinward off its edge and
jump; at low gravity that jump just curves back onto F, but if you press 3 (high) within about 0.45 s of taking off, the station speeds up under your straight
flight and you land on a floating island 8-17 sectors to the side with the flag (a glowing beacon, a burst when collected, a tally at the end). Bots check it:
presses 0.1 / 0.25 / 0.4 s after takeoff land on the island; no press, a press 1.2 s late, and normal or high gravity without thrusters do not. Normal
gravity plus thrusters can reach it too (another route, left in).

**Measured facts that shaped it (use them for later levels).** A jump's feet-apex in tiles (jump held, running at walking pace), by direction of travel:
low 2/5: spinward 5.3, standing 8.6, antispinward 15.6; normal: 2.75 / 3.9 / 5.9; high 8/5: 1.9 / 2.5 / 3.5. So Coriolis changes jump height by a factor of 2 depending on
direction. The landing distance off a ledge is short at high gravity and long at low, but in the antispinward direction normal and high land almost together
(14 sectors) because Coriolis counteracts. And: the sideways Coriolis curve of a DROP from rest depends only on the height and radius (about (2h)^1.5 / (3 sqrt(r)) px),
not on the spin rate, so a fall cannot be "curved onto a platform only at high spin"; the bonus works through flight time instead. Jump height is analog (the jump cut),
so a gravity gate that needs a LOW jump can always be bypassed by a short tapped jump; gates that need a HIGH jump are strict. (A strict high-gravity gate would be a
floor that gives way above a load limit: see IDEAS.)

**3. The Governor (original plan, kept for reference).** A control room at the hull with a console: the **speed-control** pickup (presets 0-9, hold =/-). Small
puzzles that change with the spin: a ledge out of reach at normal spin but a gentle hop at 20% gravity; a crate on a
ledge that slides off when you change the spin quickly (the Euler shove) onto a pressure plate; a gap crossed by raising the spin. The
**zero-spin chamber**: a big open room where gravity is off, with a switch across it; you push off, coast and use
thrusters to steer and stop. A "return the dial to 5" lock at the exit keeps the spin sane.

**4. The Long Fall.** The first big ring. You arrive on a platform far up (the door sits at the small ring's floor radius,
about halfway to the hub), in a calm, low-gravity zone, and fall or ride down to the rim: gravity builds as you drop, and the
sideways drift (Coriolis) grows with it. You will not survive hitting the rim at full speed (fall damage), so you learn to
brake with a thruster burst or catch a ledge. At the rim is the **running** pickup and a long straight stretch to use it
on: blocks and gaps sized for a run-up.

**5. The Cargo Dock.** Crates in rows on a loading floor. Real friction (anything on the floor holds until the Euler
force or an impact exceeds its grip, then slides until friction stops it) and enemies as bodies with mass: a walker in a corridor
cannot be pushed, but changing the spin slides it off a ledge or into the next walker. Crates of different masses throw
and recoil differently.

**6. The Rope Bridges.** Platforms and bridges hung from anchors by springs and ropes (spring constant and damping). The
**thruster capacitor** raises thrusters to level 2. Bridges swing when you change the spin and sag more under higher spin,
so crossing is easy at low spin, slow at high spin. A final rope bridge has a tension limit and snaps if you push the
spin too high: the first "go too fast and something breaks".

**7. The Hub.** Climb the spoke ladders toward the axis where gravity fades: rooms with almost no weight, where thrusters are
the main way to move. The **blaster** is found here and doubles as a propellant (fire down to rise, sideways to turn). Targets and sealed windows to
shoot at, a free-floating crate to push (momentum). This is the baseline for every later "fly" room.

**8. The Lift Shafts.** Radial shafts with lifts moving toward and away from the hub. Moving inward shoves riders
sideways (Coriolis): the first lift slips you off its edge unless you hold on; the second hangs on a rope and swings; the third
is self-leveling. The **grappling hook** is at the bottom: hang from a cable, swing across a shaft, pull a crate.

**9. The Cistern.** A tank room: water forms a shell at the rim with its surface following the effective gravity (tilted when
the spin changes, sloshing when you stop). Swim a flooded corridor to a valve room; the **speed-control upgrade** (full stop,
wider range) lets you stop the station, which tips the water away and drains the corridor.

### Also decided (2026-11-22)
- Fall damage goes in the plan but is not modeled yet. Level 4 (The Long Fall) will have a wall that the
  Coriolis push slides you down, its friction slowing the fall, and a curve at the bottom that redirects
  your momentum: all from the general contact/friction model at any orientation, no special case.
- The station has ONE spin shared by every level: it carries over when you change level, and the small
  rings simply have lower rim gravity than the big ones. A level that needs a different spin gets a spin
  button (a floor plate). Any spin change shows a pulsing red light, starting one second before the
  change and lasting until the station settles (a mild warning siren once there is sound).
- Poles replace ladders: thin radial strips of constant width, not tiles.
- Station thrusters (6 on the rim) and sideways sections: see IDEAS.md. Candidate to build next.

### Ladders (poles): done
Ladders are no longer tiles: they are thin radial strips of constant pixel width (`grid.ladders`, `add_ladder`), drawn and
collided independently of the grid, so a pole is 28 px wide at every radius. (A landing must still have its edge on an even sector
above the ring where the grid halves, or the coarser cells swallow the pole's neighbour.)

### Order of work implied by the table
The small rings and their hazards (1-3) need little engine: spikes, a sentry, tower authoring in px,
the ladder fix. Level 4 needs fall damage and per-level rim gravity. 5 needs the shared friction and mover
work, 6 the soft-structure solver, 7 nothing, 8 moving supports and the grapple, 9 the fluid model. The build
order that avoids rework is: ladder fix, spikes and sentry, then 1, 2, 3, 4, 7 (cheap), then 5, 6, 8, 9.

## Licence
Public domain: CC0 1.0 Universal (`LICENSE`, `NOTICE.md`). Keep all added assets CC0 or self-made.

## Core architecture

### 1. Physics in the rotating frame, with no Godot physics bodies for movers
The station geometry never moves. All movers (player, enemies, crates, projectiles) use our own
`SpinBody` code driven by a `Spin` autoload (θ, ω, dω/dt).

- **Airborne (exact, closed form):** at liftoff, convert to inertial once
  (`v_in = v + ω × r`, `p0 = r`, `θ0 = θ`). Each frame after that:
  `pos = (p0 + v_in·t).rotated(-(θ_now − θ0))`.
  This never drifts, handles a changing ω automatically, and lets us compute a whole jump or
  bullet path ahead of time (for previews, AI aiming and puzzle checks).
- **Grounded / climbing:** integrate the tangential motion with centrifugal + Coriolis + Euler
  (`−dω/dt × r`) terms. Running antispinward makes you lighter, and you lift off at `v ≈ ωr`.
- **Collision:** a polar tile lookup. `ring = floor((R_outer − r)/band)`,
  `sector = floor(θ/slice)`, then check whether that cell is solid. Sample several points along
  each frame's motion so fast bodies can't pass through walls. It costs the same no matter how big
  the station is.

### 2. The level is a polar tile array
`tiles[ring][sector]`. Unrolled, it is a classic platformer array: the bottom row is the hull, and
it wraps left to right. Each ring has its own sector count, **halving whenever the circumference
halves**, so tiles stay roughly square all the way to the hub (needed for the big-station idea
below).

Text format (`levels/*.lvl`), editable by hand or in-game:
```
# name: Tutorial 1   omega: 0.35   tile: 48   outer_radius: 6000
........................................................................
...........====.............^^^.........................................
....P...............C...........E.......................................
########################################################################   <- hull
[links]
S1 -> D1
```
Legend: `#` solid, `=` one-way, `^` spikes, `H` ladder/spoke, `P` spawn, `C` crate, `E` enemy,
`S` switch, `D` door, `G` goal, …

### 3. Rendering: a polar tilemap shader
- The tile array is uploaded as a small data texture (one texel per cell). A shader on a quad
  converts each pixel to (r, θ), finds its cell, and samples a tile atlas. **Curves are exact at any
  zoom, and there are no segments or seams.** Editing a tile changes one texel.
- Draw the band in chunks (tight quads per angular range) so off-screen pixels aren't shaded and
  Godot culls the off-screen chunks.
- Inertial view = rotate the station root by θ (or counter-rotate the camera). This is purely
  presentation.

## Big station vs small stations, and why one huge station works well

How strange the physics feels is set by one ratio:
**Coriolis / gravity ≈ 2·v_jump / (ω·r)**, which is jump speed compared to the local spin speed.

- On a **huge** station at the rim, ω·r is large, so the game feels like a normal platformer with
  strong gravity. The curve is barely visible, exactly as you described.
- **As you climb toward the hub**, r shrinks, gravity weakens (ω²r), *and* the ratio grows, so the
  physics gets steadily weirder. The difficulty and strangeness curve is built into the geometry.
- Then the **camera reveal** from the discussion happens: when the axis comes into view, ease over
  about one second from rotation-locked to inertial (with hysteresis). The player realises they're
  on a rotating station, and the camera toggle unlocks after that.

So: **one huge station as the campaign spine**, entered at the rim, with the hub as the late game.
Smaller stations (a high ω·r ratio, weird from the start) can be bonus or challenge levels, or rings
"docked" to the main one. The engine handles both the same way, since only the level header
changes.

## Milestones (each one is small, testable, and committed separately)

| # | Milestone | Contents | How we test | Model |
|---|-----------|----------|-------------|-------|
| 0 | **Cleanup + test harness** | Remove the `.tmp` files and per-frame prints. Input map (WASD/arrows/space plus gamepad). `tests/run_tests.gd` run headless from WSL. | Test runner prints PASS. | Haiku/Sonnet |
| 1 | **Spin core** | `Spin` autoload, closed-form flight, grounded integrator with Euler term. | Tests: a released body matches the inertial straight line; a drop lands antispinward by the analytic amount; liftoff at v=ωr when running antispinward; energy doesn't drift. | **Opus** |
| 2 | **Polar tilemap** | Data model with per-ring sector halving, `.lvl` load/save, tile lookup, swept collision. Port the current sandbox. | Tests: round-trip load/save, coordinate↔cell conversion, no tunnelling at high speed. | **Opus** |
| 3 | **Shader renderer** | Data texture, atlas, chunked quads, inertial starfield. | Visual check at extreme zoom (no facets); draw calls and FPS in Monitors. | Opus → Sonnet |
| 4 | **Player feel** | Acceleration/friction, variable jump height, coyote time, jump buffer, air control (tunable). | Playtest checklist. | Sonnet |
| 5 | **Cameras** | Rotation-locked, inertial, overview; manual toggle `C`; automatic reveal when the axis is visible (eased, with hysteresis). | Manual: the same jump looks curved in one view and straight in the other. | Sonnet |
| 6 | **Editor mode v1** | `Tab` toggles play/edit and pauses the sim. Paint/erase, place entities, tags and links, save/load. `[` / `]` change ω live, `0` stops the spin, zoom. | Edit → save → reload → diff the file. | Sonnet |
| 7 | **Trajectory preview** | Ghost arc from the closed form (editor tool and assist option). | Ghost matches the actual jump. | Sonnet |
| 8 | **Graphics pass** | Atlas art, hull and windows showing the spinning stars, glow/lighting, player sprite and animation, particles. | Screenshots, FPS. | Sonnet |
| 9 | **More moves** | Wall jump, ladders/spokes, throw/drop objects, jetpack bursts, ground pound. | Test level per move. | Sonnet |
| 10 | **Enemies + hazards** | Walkers, chargers, turrets (curved bullets), naive vs smart aimers, thruster drones that hold an inertial position, brutes. | Test levels plus behaviour tests. | Sonnet; Opus for aiming |
| 11 | **Puzzle mechanics** | Spin switches (with the Euler shove), parked objects, boomerang throws, spin-down rearrangement, doors and switches. | Design sessions → one level per mechanic. | **Opus** for design |
| 12 | **Game shell** | Title, level select, saving, settings, pause. | Manual. | Sonnet/Haiku |

Order: **0 → 1 → 2 → 3** gives a correct, efficient sandbox; **5 → 6** makes it explorable and
editable; **4 + 7** make it feel good; then art, moves, enemies and puzzles.

## Puzzle mechanic backlog (from the discussion, to expand)
- Traversal: antispin sprint to weightlessness; one-way gaps; hub drop; dropped objects lag;
  spin switch as a difficulty dial; spin-down chaos (loose objects rearrange).
- Objects: parked object as a once-per-lap delivery; boomerang throws; bank shots that are easy in
  the inertial view.
- Enemies: turret shadow zones; lure brutes to the hub; chargers lift off antispinward; naive vs
  smart grenadiers; spin-up shoves enemies off ledges or collapses floors; inertial drones.
- Big-station specific: reach the "impossible" platform by jumping from across the station
  (through the hub zone).

## Model usage
- **Opus**: physics core, collision/tilemap, the shader architecture, hard bugs, puzzle design.
- **Sonnet**: most feature work (editor, cameras, art, moves, enemies, UI).
- **Haiku**: cleanup, renames, typing up level files, boilerplate tests.
- Switch with `/model`, or ask me to send a scoped sub-task to a Sonnet or Haiku sub-agent.
