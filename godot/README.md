# Godot client

**3D test (current work):** double-click `play_3d.bat`. You against bots (three at the start), raised camera behind the fighter. Tests: `godot --headless --fixed-fps 60 --path godot -s res://tests/camera_test.gd`. What each file does: `docs/ARCHITECTURE.md`.

Striker and Vex are real 3D figures in `figures/`, made by `tools/figures` (test: `godot --headless --path godot -s res://tests/figure_test.gd`). The menu (M) lets you choose the stage: Orbit, Foundry, or one of the grey ones, Practice Bay and Step Yard.

See a move in pictures: `godot --path godot --fixed-fps 60 -s res://tests/look.gd -- "lmb lmb q"`. All checks at once: `tools/check.ps1`. More: [docs/DEVELOPMENT.md](../docs/DEVELOPMENT.md).

Colours of a grey fighter: yellow = winding up, orange ball = the attack hits here, blue = can't be hit, blue plate = guarding. The ring shows where a fighter in the air is; the line on the floor is your aim.

Extra keys: P move list of your fighter (the fight waits; P or Esc closes it), mouse wheel distance, Up / Down tilt, - / + mouse speed, T combos follow the enemy (off at the start), N instant cooldowns (skills without waiting), K shock floor: panels and core (off at the start), hold V to see your fighter from the front, Esc frees the mouse, F2 bot behaviour, 0 to 9 how many bots (starts again), L lock your health, B lock the bots' health (hits land, bars stay full), F8 change your fighter.

Everything below is about the 2D version, which stays until the 3D one has caught up.

## 2D version

One fighter against a training dummy in the Practice Bay, drawn with pixel sprites. The rules are the same Rust code as the Bevy version (`crates/sim`), loaded through `rust/`. The Bevy version is not touched.

## Run it (Windows)
Quick way: double-click `play.bat`. It builds the Rust part and starts the game. If your Godot is in another folder, set the `GODOT` environment variable to its `.exe`.

By hand:
1. Install Godot 4.8 (standard version, not .NET) from godotengine.org.
2. In a terminal in `godot/rust`: `cargo build`. The first build takes several minutes.
3. In Godot: Import, choose `godot/project.godot`, then press F5.

After changing Rust code, run `cargo build` again. After changing a `.ron` file, press F8 twice (it reloads the data).

## Controls
WASD move, mouse aim, left button light, right button heavy (hold for the power attack), Space jump, Shift dodge, Ctrl or C guard, Q E R F skills. F2 dummy behaviour, F3 reset, F8 swap fighters, F11 fullscreen, H hide help.

## Test
```
godot --headless --path godot -s res://tests/practice_test.gd
```

## Where things are
- `scripts/main.gd`: input, one tick at a time, camera (its numbers are in the Inspector on `Main`).
- `scripts/view.gd`: metres to pixels for the 40 degree camera.
- `scripts/fighter_view.gd`, `marks.gd`, `effects.gd`, `hud.gd`: drawing only.
- `rust/src/lib.rs`: the bridge. It passes input in and fighter state out; no rules live there.
- `art/`: baked by `tools/sprites`.

## Not done yet
No gamepad, sound, rounds or menus. Practice tools from the Bevy version that are missing: hitbox view, dummy recording, combo trials.
