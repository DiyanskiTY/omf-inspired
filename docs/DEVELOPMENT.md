# Working on the project

## What you need
| | version | for |
|---|---|---|
| Rust | 1.97.0, installed by `rust-toolchain.toml` | rules and bridge |
| Godot | 4.8 stable, standard version (not .NET) | the game |
| Python | 3.13 with `numpy`, `pillow` and `soundfile` | drawing figures, making sounds (`soundfile` reads the recordings) |

Godot is looked for in `D:\Downloads\Godot_v4.8-stable_win64.exe\`. Somewhere else: set the environment variable `GODOT` to its `.exe`. In the commands below, `godot` means `Godot_v4.8-stable_win64_console.exe` from that folder, which waits and prints what happens.

## Play
Double-click `godot/play_3d.bat`. It builds the Rust part, prepares the models and starts the game. The first time takes several minutes. Keys: H in the game, or [godot/README.md](../godot/README.md).

## Check
```powershell
powershell -ExecutionPolicy Bypass -File tools\check.ps1
```
Runs format, lint, all rule tests, the bridge build, the sound files and the Godot tests side by side, about two minutes when little changed. `-Only rules` or `-Only godot` for half. The output of each is in `target/check/`. Close the game first.

GitHub runs the same checks on every push (`.github/workflows/ci.yml`), without the old Bevy client.

## Look at a move
```powershell
& "D:\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe" --path godot --fixed-fps 60 -s res://tests/look.gd -- "lmb lmb q"
```
Plays the presses in the real game and saves a sheet of pictures in `target/look/`. Options are at the top of `godot/tests/look.gd`.

## Measure the speed
```powershell
& "D:\Downloads\Godot_v4.8-stable_win64.exe\Godot_v4.8-stable_win64_console.exe" --path godot -s res://tests/speed.gd
```
Prints how many pictures a second ten fighters get, the figures alone and in the real game. Takes about 50 seconds; with `-- foundry` (or another stage) at the end only the game, in that stage. Close other games first. It is not part of `check.ps1`, because the numbers depend on the PC. The last ones are in [STATUS.md](STATUS.md).

## Where things are
| folder | what |
|---|---|
| `crates/sim` | the rules, in Rust; `tests/` has theirs: `sim.rs`, `defence.rs`, `rounds.rs`, `hazards.rs`, `arenas.rs`, `heights.rs`, `zone.rs` |
| `assets` | all gameplay numbers ([DATA.md](DATA.md)) |
| `godot` | the game: `main_3d.tscn` is current, `main.tscn` the 2D version |
| `godot/rust` | the bridge between them ([BRIDGE.md](BRIDGE.md)) |
| `godot/sounds`, `tools/sounds` | every sound, and what makes them ([SOUND.md](SOUND.md)). Don't edit the first by hand. `balance.py` in the second says what you hear of a whole fight; it takes four minutes and is not part of `check.ps1` |
| `godot/figures` | 3D figures, made by `tools/figures`. Don't edit by hand |
| `tools/sprites`, `tools/figures` | shapes and poses, and the way into 3D ([ART.md](ART.md)) |
| `tools/blender` | tools for the old models, no longer used |
| `crates/game` | the old Bevy client: no new work |
| `docs` | all documents; the list is in the [README](../README.md) |
| `.claude/skills` | what Claude knows about the engine and this project ([SKILLS.md](SKILLS.md)) |
| `target` | build output, check logs, pictures. Safe to delete |

## A change, start to finish
1. Say what changes and why. Rules, architecture or a new dependency: ask first.
2. A test that fails, then the change, then the test passes.
3. `tools\check.ps1`. Anything visible: look at it in real game pictures too.
4. Update the document that describes it, and [STATUS.md](STATUS.md) with what is proved and what is not.
5. Commit when the owner says so.

## When something is wrong
| you see | do |
|---|---|
| "The Rust part is not built yet" | `cargo build` in `godot/rust`, then start again |
| `cargo build` says access denied | close the game and the Godot editor: they hold the file |
| a changed number does nothing | press F8 twice, or restart |
| a changed figure looks the same | `godot --headless --path godot --import` |
| "no robot called ..." | the id is missing in `assets/robots/roster.ron` |
| the match does not start | the message names the file and the move, see [DATA.md](DATA.md) |
| a test says ok but the log has SCRIPT ERROR | it counts as failed; `check.ps1` looks for that |

Harder ones: the skill `diagnosing-bugs`. A fight that goes wrong at some point: `localizing-game-state-divergence`, since the same inputs always give the same fight.
