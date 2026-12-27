# omf-inspired

A from-scratch Rust + Bevy 0.19 rewrite inspired by One Must Fall: Battlegrounds. Current slice: **practice mode** — one placeholder robot, one arena, a training dummy.

## Run (Windows)
```
cargo run
```
The first build takes a while (Bevy compiles once). `rust-toolchain.toml` pins Rust 1.97.0; rustup installs it automatically.

The new 2D version is being tested in Godot: see [godot/README.md](godot/README.md).

## Controls
| action | mouse / keyboard | gamepad |
|---|---|---|
| move | WASD | left stick |
| aim | mouse (click to capture, Esc to release) | right stick |
| light attack | LMB | X |
| heavy attack | RMB (hold = power attack, free) | Y |
| guard | hold Ctrl | LB |
| dodge | Shift + direction (after a launch: pursuit dash) | B |
| jump | Space | A |
| skills | Q Rising Blade · E Razor Spin · R Sonic Blade · F Blade Storm (tap / hold) | D-pad |

Strings: L L L L · L R (launch) · L L R (sweep) · jump + L L L · jump + R (cross slash).
Routes: L L Q, Shift, air L, E, R · L L Q, Shift, air L, E, F.
F11 toggles fullscreen (set `OMF_WINDOWED=1` to start windowed).
Practice: F1 hitboxes · F2 dummy behaviour (Stand, Guard, Walk, Dodge, Fight back, Escape) · F3 reset · F4 refill · F5 record / F6 replay the dummy · F7 combo trials · H hide help.
Defence: guard just before a hit = parry · dodge just before a hit = perfect dodge · Ctrl while being comboed = break out · Shift as you land = tech roll.

## Develop
```
cargo test --workspace
cargo clippy --workspace --all-targets -- -D warnings
cargo fmt --all
```
Gameplay numbers are in `assets/robots/striker.ron` (edit and restart). See `docs/` and `CLAUDE.md`.
