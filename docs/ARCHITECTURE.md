# Architecture

## Crates
- `crates/sim` — gameplay rules as headless Bevy systems. Depends on `bevy` with default features off (ECS, app, math only). No rendering, audio, windows, devices or sockets. Tested with `cargo test -p sim`.
- `godot/` — the client (Godot 4.8). Rendering, camera, input devices, HUD, effects. No rules.
- `godot/rust` — the plugin between the two, its own small workspace. `SimHost` takes one input per fighter per tick, runs the tick, and hands back fighters, projectiles and events as plain dictionaries. Every call and value: [BRIDGE.md](BRIDGE.md).
- `crates/game` — the old 3D Bevy client. Kept as it was, gets no new work.
- Later: `net` + `server`, `tools` (validators, Track R readers).

## Godot client
- `main_3d.tscn` / `scripts/main_3d.gd` — the 3D game: devices in, one tick, results to the views.
- `chase_camera.gd` — the raised camera; also turns stick directions into arena directions and arena points into screen points.
- `surprise_count.gd` — counts attacks that came from off screen, to judge the camera.
- `figure_fighter.gd` + `figures/` — a fighter as a 3D figure: `<robot>.glb` (skeleton, one clip per state and move, timed in ticks), `<robot>.json` (colours, streaks, rings of light, ticks on which the lights burn, the arms that light up, when the glow of Overdrive goes out) and the shaders for the pixel look. It also blends from clip to clip, draws the blade's arcs and lets cloth and long hair swing (`SpringBoneSimulator3D`). Made by `tools/figures/export.py` from the shapes and poses in `tools/sprites`; run `godot --headless --path godot --import` after exporting.
- `feet.gd` — the last step for a figure: a foot that stands stays on its spot of the arena while the body moves on, then steps after it, whatever the clip is and in every direction. Looks only.
- `ghosts.gd` — the fading copies a spin or dash leaves behind. Decoration only.
- `orbit_arena.gd` + `arenas/` — the arena "Orbit": floor and wall painted by `tools/arenas/orbit.py`, shaders for sky, planet and glass, everything around it built from flat-coloured boxes when the match starts. Looks only; the size comes from the rules (`assets/arenas/orbit.ron`), which the painter reads too. Each wall hides while the camera is outside it. The electric wire on the walls and its strip on the floor are only there if the rules have one. Its light is in `main_3d.tscn`.
- `floor_panels.gd` — the panels in the floor that glow and shock, where `SimHost.panels` says.
- `fight_effects.gd` — cuts, stars, shields, sparks, splinters, dust, lightning, marks on the floor and the flying blades. Drawn from the events of `SimHost` and from the fighters before and after a tick; decides nothing.
- `grey_fighter.gd` — stand-in for robots without a figure yet.
- `hud.gd` — shared with the 2D version; `to_screen` tells it where an arena point is drawn. In a match it also shows rounds won, clock, how many are left and the large words, all from `SimHost.match_state`.
- `bars.gd` — how the HUD draws a health bar, what stays pale during a combo, and how bars, words and arrows make room for each other (`make_room` pushes apart, `clear_of` moves one thing straight up or down).
- `move_list.gd` — the move list on P. Built from `SimHost.move_list` each time it opens; it pauses the scene tree, so no tick runs until it closes.
- `match_menu.gd` — the menu on M: match or practice, how many, who fights as what, and how a match ended. It pauses the scene tree like the move list. `page_parts.gd` holds what the two pages share: colours, letters, boxes.
- `main.tscn`, `main.gd`, `view.gd`, `fighter_view.gd`, `sprite_set.gd`, `marks.gd`, `effects.gd`, `art/` — the 2D version, to be removed once the 3D one has caught up.

## One tick
The sim advances once per run of `SimSchedule`. The Godot client calls `SimHost.tick()` from its 60 Hz physics step (`sim::TICK_HZ`); tests and a future server call `sim::step(&mut app)`.

Inside a tick, sets run in this order (`SimSet`):
1. **Input** — producers write `ControlInput::current`: `SimHost.set_input` (local devices, through Godot), `sim::bot` (bots). Later: network, replay.
2. **Act** — outside of a fight (before "Fight", after a round) only the aim of every `ControlInput` is kept, whoever wrote it; snapshot previous positions, advance state timers, choose the enemy each combo is on (`ComboFocus`), start actions from buffered presses (evade > jump > limb attacks).
3. **Move** — velocities, gravity, landing, arena bounds, body-vs-body push.
4. **Combat** — active hit spheres (a wide swing brings its own round to each enemy) vs hurt capsules, damage, hitstun/launch, `HitLanded` messages, then what the arena does (`hazards.rs`: the wire before the strikes, the panels after them, `Shocked` messages). Does not run outside of a fight.
5. **Rules** — practice refill and revive, in a match the rounds (`rounds.rs`), tick counter.

## Data
- `Body` holds sim position/velocity/facing plus `prev_*` for render interpolation. The renderer never writes it.
- `FighterState` is the in-match state machine (Free, Attack, Evade, HitStun, Launched, Knockdown, FloorRoll, GetUp, KnockedOut).
- `ComboFocus` is the enemy a fighter is comboing: the leap after a launch goes to them. Only when it is switched on (`on`, off at the start, #78) do attacks turn to them instead of the aim (#76). It works the same for every control source.
- `MatchState` is where a match stands: round, phase (Countdown, Fight, Pause, Over), rounds won per `Team`. It is a resource of the sim, moved on by `match_flow`, and does nothing in practice. `back_to_start` puts every fighter back to its `StartPlace`, for a new round and for F3 alike.
- `Panels` are the shock panels that glow or shock now and when the next ones come. New places come from `SimRng`; bots read them like everybody sees them, a little late.
- `Robot(Arc<RobotDef>)` is the content; moves are frame data in `assets/robots/*.ron`.
- `Arena(ArenaDef)` from `assets/arenas/*.ron`.
- Every field of the data files: [DATA.md](DATA.md).
- `HitLanded` (a Bevy `Message`) and `Shocked` are the only things presentation listens to for sparks, flashes, shake and the combo counter.

## Conventions
- Units: metres, seconds, ticks at 60 Hz. Forward for yaw θ is `(sin θ, 0, cos θ)`; a robot model faces +Z, its left is +X.
- Move frames are 1-based: frame 1 is the press tick. A move is active on frames `startup+1 ..= startup+active`.
- Determinism: anything order-sensitive sorts by `PlayerSlot`; randomness goes through `SimRng`.
