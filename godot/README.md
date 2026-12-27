# 2D test in Godot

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
