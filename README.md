# Antispinward

A platformer set on a spinning space station, where there is no gravity: only the station's rotation.
You feel centrifugal "gravity" at the rim, the Coriolis force bends every jump, and speeding the spin up
or down shoves everything sideways (the Euler force). The whole game is built on that physics, done
properly in the rotating frame, with no tweaks for convenience.

Made with [Godot](https://godotengine.org) 4.7 (GDScript), by one person together with Claude.
Public domain (CC0): see [LICENSE](LICENSE) and [NOTICE.md](NOTICE.md).

## Running it
Open the folder in Godot 4.7 and press Play (the main scene is `Shell.tscn`, which hosts `World.tscn`), or from a terminal:

    godot --path .

Command-line options (after `--`): `--level=<n>` start in level n (0-based), `--dev` unlock every power,
`--nomenu` skip the start menu.

## Controls
Keyboard and gamepad both work at all times.

| | keyboard | gamepad |
|---|---|---|
| move | A / D or arrows | left stick, d-pad |
| climb a pole, aim a throw | W / S or up / down | left stick up / down |
| jump | Space | A |
| run | Shift | X |
| interact: pick up / throw a crate, grab a rope, work a launcher | F | B |
| put a crate down | G | left stick click |
| fire the blaster | X | right trigger |
| micro-jump: hold Ctrl, left/right aim, up/down size, let go to jump | Ctrl | right stick click |
| spin: presets 0-9, nudge with = and - | 0-9, = / - | shoulders |
| camera: station-locked or inertial | C | Y |
| zoom | Q / E or mouse wheel | right stick |
| pause menu (jump to a level; Tab swaps in the bonus levels) | Esc | Start |
| explain-the-physics mode (scrub time, force arrows) | P | |
| level editor | F2 | |

## What is here
- Six levels in a stack, plus the test ring (a real-size 50 m ring, the first entry in the menu), each
  teaching one thing about the physics: running, the asymmetry of spinward and antispinward, gravity gates,
  momentum, ropes.
- **Bonus levels** (press Tab on the menu): the rope lab, a rope on a track, a pendulum that knocks
  crates down, ropes you can walk on, adjustable launchers, and a near-zero-gravity room with a blaster
  and flying targets.
- A level editor (F2) that saves changes as a list of edits in `edits/level_<n>.json`.
- Powers earned along the way: run, blaster, spin control and thrusters (more are sketched in `docs/IDEAS.md`).

## Layout
| | |
|---|---|
| `Shell.gd`, `Shell.tscn` | the main scene: hosts the World; on touch devices adds control strips (`scripts/touch_controls.gd`), try on desktop with `-- --touch` or `?touch=1` |
| `World.gd`, `World.tscn` | the main scene: builds the station, camera, HUD, menu |
| `scripts/` | the game: `spin_body.gd` (a box in the rotating frame), `player_ctl.gd`, `rope_ctl.gd`, `polar_grid.gd` (the level grid), `level_builder.gd` (every level), `entities.gd` and friends |
| `scripts/abilities/` | the powers |
| `tests/test_runner.gd` | the headless test suite |
| `tools/` | exploration, benchmark and screenshot scripts used while designing levels |
| `edits/` | saved level-editor changes applied on top of the built levels |
| `docs/` | `ARCHITECTURE.md` (how it fits together), `IDEAS.md` (what could come next), `PLAN.md` (history and the physics derivations) |

## For an AI assistant (or anyone) who wants to change it
Read `docs/ARCHITECTURE.md` first (the physics model, the layers, how powers plug in). Then:

**Conventions you need**
- Run the tests after every change and add one for new behaviour: `godot --headless --path . -s res://tests/test_runner.gd`. The runner is one big
  script of `test_*` functions using `check(name, ok, detail)`; physics is simulated headless, so tests drive `PlayerCtl`/`SpinBody` directly.
- Physics runs at 120 Hz in the station's rotating frame. "Up" is toward the hub (smaller radius). The player's **right is decreasing polar angle =
  antispinward**; route sectors increase spinward (to the left on screen). A tile is about 29 px in the small rings, the player is 44 px tall.
- Levels are code: `scripts/level_builder.gd` has one `build_*` function per level, written with route sectors and heights in tiles
  (`stand(g, sector, tiles_up, half_height)`, `block`, `plat`, `chamber`, `rope`, `string`, `launcher`, `ladder`, ...).
  `scripts/levels.gd` lists them (`NAMES`, `_build_raw`, `MAIN_LEVELS`, `BONUS_LEVELS`). The editor's saved edits (`edits/level_<n>.json`) are applied on top.
- Level data is a `PolarGrid` (`scripts/polar_grid.gd`): cells plus lists of ropes, chambers, gates, plates, spin buttons, pickups, labels, targets, ladders.
  `scripts/entities.gd` turns that data into running objects and draws them; `scripts/spin_body.gd` is the physics body everything moves with.
- GDScript gotchas met here: `var x := untyped_call()` fails to infer (write `var x: float = ...`); keep new scripts free of scene dependencies if tests need them.

**Recipes**
- *New level*: write `build_xxx()` in `level_builder.gd`, add its name to `Levels.NAMES` and a case to `_build_raw`, and list its index in `MAIN_LEVELS` or
  `BONUS_LEVELS`. The flag-count test in `test_runner.gd` (`counts == [...]`) lists every level; add yours. A level that sets the spin on arrival sets
  `g.entry_omega` and goes in `Levels.sets_spin`.
- *New power*: a file in `scripts/abilities/` (copy `blaster.gd`), registered in `Powers._init`, handing out a pickup with `g.pickups.append({"pos", "power"})`.
- *New kind of level object*: a list on `PolarGrid`, a builder function, creation and ticking in `Entities.restart` / `_physics_process`, drawing in
  `Entities._draw`, and (optionally) an entry in `edit_ops.gd` (`FN_ARGS`) and `editor.gd` (the palette) so the editor can place it.
- *Ropes*: `scripts/rope_ctl.gd` (a chain of springs in the inertial frame; options: tied to a crate, on a track, retracting, walkable as a bridge).
  Ropes are capped at 8 pieces in the web build (`RopeCtl.max_segments`).
- *Measuring a design*: the scripts in `tools/` simulate jumps, throws, launcher shots and pendulum swings to check a level is solvable before you play it.

## Tests
    godot --headless --path . -s res://tests/test_runner.gd

prints each check and ends with `ALL TESTS PASSED` (or the failures). It takes about a minute.

## License
The game's own code, levels and art are CC0 1.0: no permission or credit needed. Some distributed pieces are separately licensed: Godot Engine (MIT) is not part of this repository's source, but the web build contains it; its license and third-party notices are in `third_party/godot/` and are served with the web build.
