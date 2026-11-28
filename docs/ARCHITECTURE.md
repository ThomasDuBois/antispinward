# Antispinward: architecture and extension points

Short, current-state description of how the code is organised, how powers plug in, and which engine
gaps the ideas in `IDEAS.md` need closed. `PLAN.md` has the history and the physics derivations.

## Layers
```
Spin (autoload)        station angle, omega, target omega (+ later: translational acceleration)
SpinBody               a box in the rotating frame; exact flight; collision; floor contact (debounced)
  PlayerCtl            player movement rules on a SpinBody; runs abilities (below)
  CrateCtl / EnemyCtl / BulletCtl   other movers (each has its own friction copy today)
PolarGrid + LevelBuilder + Levels   the level data: cells, spawn, doors, pickups; the stack of levels
World / Entities / Player / views   scene glue: input -> Intent -> PlayerCtl; drawing; HUD; menu
Game, Powers (autoloads)  current level; the registry of abilities and their levels
```
Controllers (`*_ctl.gd`) have no scene dependencies and are tested headless.

## The physics model (the short version of how and why)
- **Everything lives in the station's rotating frame**, with polar structure: "up" is toward the hub, a floor is "r = R over this angle range", collision is a
  table lookup, not the engine's physics. Godot's own physics is not used for the game world: it has no rotating frames and no arc primitives.
- **Fictitious forces**, exact and with no tweaks: centrifugal `w^2 r` (so gravity weakens toward the hub), Coriolis `-2 w x v` (bends every jump; only radial
  motion curves: walking along the floor does not), and Euler `-dw/dt x r` while the spin changes (a steady sideways shove, stronger farther out).
- **Free flight is closed-form.** Convert to the inertial frame once at liftoff (`v_in = v + w x p`); a body then moves in a straight line there, so each
  frame is `pos = (p0 + v_in t).rotated(-theta)`, exact and drift-free (plain Euler integration would slowly add energy through the Coriolis term). While the spin
  changes, `theta` is the station angle accumulated since liftoff. `SpinBody.step` does this; bullets, crates, walkers and the player all use it, and
  `Trajectory` predicts paths the same way.
- **The level is a polar tile array**: `PolarGrid.cells[ring][sector]`, ring 0 outermost, each ring with its own sector count (halved whenever a ring's
  circumference would make cells narrower than 3/4 of a tile), so a cell is about a tile wide at any height. Lookup is `ring = (outer - r) / tile`,
  `sector = angle * n / TAU`. Ramps, fillets (smooth curves), gates, poles and chambers are extra shapes on top of the cells. Levels are written with route
  sectors (`LevelBuilder`: `block`, `plat`, `stand`, `rope`, `chamber`, ...), not raw cells.
- **Two cameras**: station-locked (the rotor stays put, "up" is always the hub) and inertial (the rotor turns with the station angle). Both draw the same
  physics; the switch only rotates a node, and blends over about a second.
- **Curved things are drawn as polygons with enough points**: cell edges, the hull and the chambers follow the arcs (chord error well under a pixel),
  while collision uses the grid.

## Powers: the ability framework
- `scripts/abilities/ability.gd` is the base class. Each power is a subclass with: `id`, `title`,
  `stats` (a Dictionary per level, missing keys inherit from the level below), a `level`, and
  optional hooks:

| Hook | Called | Use for |
|---|---|---|
| `modify_move(ctl, intent, mp)` | start of each player tick | change speed / accel / grip / jump (`MoveParams`) |
| `pre_move(ctl, intent, dt)` | before the player's physics step | forces, timers, charge, firing; ask for new objects via `ctl.spawns` |
| `on_event(ctl, name, data)` | "jump", "land" (add more) | hops, landing effects |
| `hud_line()`, `draw_on(canvas, ctl)` | presentation | charge bars, flames, ropes |
| `world_input(world, event)`, `world_tick(world, dt)` | world loop | powers that act on the station (spin control) |

- `Powers` (autoload) owns one instance of each ability, in menu order. `has(id)`, `level(id)`,
  `grant(id)` (own it, or +1 level), `set_level`, dev mode (`forced`). Pickups call `grant`.
- `PlayerCtl` knows nothing about particular powers: it builds `MoveParams`, loops over active
  abilities, and emits events. Input arrives as an `Intent` (`scripts/intent.gd`), never from `Input`
  directly, so tests, replays and AI can drive it.
- **Adding a power**: new file in `scripts/abilities/`, add it to `Powers._init`, override the hooks it
  needs, put its numbers in `stats`. Add a pickup in a level. No other file changes unless it needs a
  new hook, new `MoveParams` field, new `Intent` field or a new spawn kind.
- Ability state (charge, cooldown) lives in the ability instance, so it persists across level loads.
  Saving = writing `{id: level}`.
- Abilities that need an autoload (Spin) reach it through the world (`world.get_node("/root/Spin")`)
  so the scripts compile in the headless test runner.

## How each idea fits
| Idea | Extension point | Gap to close first |
|---|---|---|
| Spin control levels (range, stop, reverse) | `world_tick` / `world_input` on `SpinControl`; stats per level | none |
| Translational station acceleration | same ability sets `Spin.translation`; the flight stays closed-form (a parabola in the translating frame) | `Spin` + `SpinBody.step` take a uniform acceleration |
| Thruster / blaster upgrades, new ammo | `stats` per level; ability code | none |
| Grapple | new ability: `pre_move` applies rope force, `draw_on` draws it, `spawns` for the hook | an extra button on `Intent` (add a field) |
| Kangaroo hops | `on_event("land")` adds forward dv; `modify_move` relaxes grip/speed cap during a chain | none |
| Grip / boots | `mp.traction_mult` | none |
| Power model (stairs, ramps, speed from energy) | `MoveParams` gains drag/power fields; ability `on_event("step_up")` | `SpinBody` must report step height and slope |
| Ramps, ice, conveyors, one-way | new cell types | `PolarGrid` cell info table (today: EMPTY/SOLID/LADDER only) |
| Real friction, sliding under spin changes, ground recoil | one shared contact routine | move floor friction out of `PlayerCtl`/`CrateCtl`/`EnemyCtl` into `SpinBody`; lift `push_off`'s airborne-only rule |
| Carts, lifts, loops | a moving support (floor with its own velocity) and rails | `SpinBody` support interface; `grid` + dynamic solids |
| Slipping enemies | enemies as movers with mass and grip, colliding with each other | a shared `Mover` base for crate/enemy |
| Overhead "walking on the face" levels | second contact mode, `Intent.move_z`, level flag | `SpinBody` contact mode; camera orientation |
| Inertial-frame platforms, force regions, spin-conditioned tiles | entities and tile properties | entity base with a "frame" and region support |
| Soft structures: springs, ropes, swinging tiles, rope lifts | a constraint solver in the rotating frame (fictitious forces on each node, damping, break limits), tiles as movable solids | dynamic solids in `SpinBody.overlaps`; a small `Soft` module |
| Liquids and swimming | per-column fill against the effective potential (net force direction, so the surface tilts when the spin changes); a swimming contact mode | `Spin` exposes the net effective force at a point; contact modes |
| Straight and self-leveling lifts | moving supports whose floor normal follows the net force | moving supports |
| Station-wide cause and effect (rooms destroyed, paths opened) | `WorldState` autoload: flags, per-level tile changes, watchers on spin history | level builders apply `WorldState` diffs; `Spin` records peaks |
| Sound | synthesized with `AudioStreamGenerator`, driven by spin and events | an `Audio` autoload and event hooks |
| Sideways / upside-down sections, net-force camera | contact axes from the net effective force at the body (centrifugal + Euler + translation), not the radial direction | `SpinBody.up_axis/down_axis` and the polar collision box assume radial "down"; camera orientation |
| Station thrusters (6 on the rim) | a view node reading `Spin` (alpha, translation): swivel and fire, with a small thrust-allocation function | none for the spin-change visuals; translation power for the rest |
| Springs, launchers, curved ramps, wall slides | shared contact/friction model valid at any orientation | shared contact model (step 1 of the engine order) |
| Saving, level pickups | `Powers` levels dictionary | none |

## Suggested order for the engine gaps
1. **Shared contact/friction + `Mover` base** (unblocks real friction, ground recoil, slipping enemies,
   and is a prerequisite for carts). Biggest payoff, moderate risk: touches player, crate, enemy.
2. **`step_up` / slope events + cell info table** (unblocks stairs cost, ramps, ice, conveyors).
3. **Moving supports and rails** (carts, lifts, loops, inertial platforms).
4. **Contact mode for face walking** (the third dimension).
5. **Spin translation** (last spin-control level).
Each step keeps the headless tests green before the next begins.

## Explain-the-physics mode
`History` (a rolling record of per-tick snapshots: spin, player, crates, walkers, bolts, with `capture`/`apply`),
`Trajectory` (pure maths: predict a body under a predicted spin, inertial-frame conversion), `PhysicsMode` (the
controller: time cursor, J/K/L playback, camera follow/fixed, drawing, HUD) and `World.update_camera` (the camera
update split out so the mode can drive it while the tree is paused). `Game.input_locked` turns the player's controls
off while the mode runs time forward live. Bolts carry a `uid` so they can be followed through the record.
`Spin.predict` returns the future spin (it includes the red-light delay) for the predictions.

## Physics policy
Everything that moves in the rotating frame feels the same fictitious forces (centrifugal, Coriolis,
Euler; later a uniform one for translation), and every push is momentum-conserving. No airflow or
air resistance. When a rule needs "resistance", it is a named material property (a liquid, a rope's
damping, a floor's grip), not a global drag.

## Conventions
- Constants that are "feel" live at the top of the owning file; per-level numbers in `stats`.
- Every behavior change gets a headless test (`tests/test_runner.gd`); `tools/smoke_menu.gd` plays the
  real scene (pause, door, level jump). Run both after refactors.
- Do not read `Input` outside `Player` (intent building), `World` (camera/spin keys) and menus.
