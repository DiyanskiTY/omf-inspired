# Architecture

## Crates
- `crates/sim` — gameplay rules as headless Bevy systems. Depends on `bevy` with default features off (ECS, app, math only). No rendering, audio, windows, devices or sockets. Tested with `cargo test -p sim`. `ground.rs` is the only place that knows where the walls are and how high the floor is; everything else asks it.
- `godot/` — the client (Godot 4.8). Rendering, camera, input devices, HUD, effects. No rules.
- `godot/rust` — the plugin between the two, its own small workspace. `SimHost` takes one input per fighter per tick, runs the tick, and hands back fighters, projectiles and events as plain dictionaries. Every call and value: [BRIDGE.md](BRIDGE.md).
- `crates/game` — the old 3D Bevy client. Kept as it was, gets no new work.
- Later: `net` + `server`, `tools` (validators, Track R readers).

## Godot client
- `main_3d.tscn` / `scripts/main_3d.gd` — the 3D game: devices in, one tick, results to the views.
- `chase_camera.gd` — the raised camera; also turns stick directions into arena directions and arena points into screen points. On another floor it goes up or down with you, softly.
- `surprise_count.gd` — counts attacks that came from off screen, to judge the camera.
- `figure_fighter.gd` + `figures/` — a fighter as a 3D figure: `<robot>.glb` (skeleton, one clip per state and move, timed in ticks), `<robot>.json` (colours, streaks, rings of light, ticks on which the lights burn, the arms that light up, when the glow of Overdrive goes out) and the shaders for the pixel look. It also blends from clip to clip, draws the blade's arcs and lets cloth and long hair swing (`SpringBoneSimulator3D`). Made by `tools/figures/export.py` from the shapes and poses in `tools/sprites`; run `godot --headless --path godot --import` after exporting.
- `feet.gd` — the last step for a figure: a foot that stands stays on its spot of the arena while the body moves on, then steps after it, whatever the clip is and in every direction. On stairs each foot stands on its own step. Says when a foot comes down (`came_down`), for the sound of it. Looks only.
- `ghosts.gd` — the fading copies a spin or dash leaves behind. Decoration only.
- `arena_base.gd` — what every arena is made of, whatever its shape: walls from `SimHost.arena_walls`, each of which hides while the camera is outside it, the electric wire with its strip on the floor (only if the rules have one), higher and lower floors with their sides, edge lines and stairs (`SimHost.arena_parts`), and tools for building out of flat-coloured boxes. Looks only. Which script draws which arena: `LOOKS` in `main_3d.gd`, which takes the old arena away and puts up the new one when another is chosen.
- `grey_arena.gd` — draws every arena that is not in `LOOKS`, in plain grey and by its walls alone: Practice Bay, Step Yard, and new ones before they are painted.
- `painted_arena.gd` — what the painted arenas share, on top of `arena_base.gd`: a sign above the wall of each direction, and somebody who watches and lights up (`cheer`).
- `orbit_arena.gd` + `arenas/` — the arena "Orbit": floor and wall painted by `tools/arenas/orbit.py`, shaders for sky, planet and glass, everything around it built from flat-coloured boxes when the match starts. `on_tick` gets the core from `main_3d.gd` and lets the light in the floor run by it, `cheer` lights up the spectators. The size comes from the rules (`assets/arenas/orbit.ron`), which the painter reads too. Every arena sets its own light (`light`).
- `foundry_arena.gd` — the arena "Foundry": floor and wall painted by `tools/arenas/foundry.py`, the hall around it built when the match starts. `on_tick` gets the fire too, and lets metal run through the channel that leads to the next arc and its ladle pour.
- `aim_line.gd` — the line on the floor along your aim; it goes up and down with the floor.
- `floor_panels.gd` — the panels in the floor that glow and shock, where `SimHost.panels` says.
- `live_core.gd` — the core, the disc in the middle that charges and shocks, as `SimHost.core` tells it.
- `zone_ring.gd` — the ring of zone mode and the place it goes to next, as `SimHost.zone` tells it. Plain so far.
- `floor_fire.gd` — the grate that burns one arc at a time, on both floors and the step between them, and its flames, as `SimHost.fire` tells it.
- `fight_effects.gd` — cuts, stars, shields, sparks, splinters, dust, lightning, marks on the floor and the flying blades. Drawn from the events of `SimHost` and from the fighters before and after a tick; decides nothing.
- `fight_sounds.gd` + `sound_desk.gd` — what a swing, a blow, a skill, a fall, a knockout or a bounce sounds like, from the same events as the effects; a swing starts so that it is loudest just before its blow. The desk has the voices, says who goes first and lets what is broken off sink. The files in `sounds/` come from `tools/sounds`, the music from two free pieces by other people that `music.py` there cuts. Decides nothing. Every sound: [SOUND.md](SOUND.md).
- `body_sounds.gd` — the part of `fight_sounds.gd` for what is no blow: the cry of somebody who is hit (first and every tenth hit of a combo), steps of somebody who walks, dashes, slowed legs, jammed arms, Overdrive, the flying blade. Decides nothing.
- `stage_sounds.gd` — the other part of it, for the stage and the tournament: a short warning if what glows is under you, the floor going off, what it does to somebody, the horn, the ring of zone mode, who watches. Asked once a tick by `main_3d.gd`. Decides nothing.
- `stage_music.gd` — the music: one piece for each painted stage that goes round for as long as you are there, menus included, and makes way for heavy blows and knockouts in your own fight. `fight_sounds.gd` tells it both. Decides nothing.
- `loudness.gd` — the sliders of the page "Sound", the voice chosen there, and the file they are remembered in (`user://settings.cfg`), the only thing the game saves so far.
- `grey_fighter.gd` — stand-in for robots without a figure yet.
- `hud.gd` — shared with the 2D version; `to_screen` tells it where an arena point is drawn. In a match it also shows rounds won, clock, how many are left and the large words, all from `SimHost.match_state`, in zone mode points, the place of the ring and an arrow to it (`SimHost.zone`).
- `bars.gd` — how the HUD draws a health bar, what stays pale during a combo, and how bars, words and arrows make room for each other (`make_room` pushes apart, `clear_of` moves one thing straight up or down).
- `move_list.gd` — the move list on P. Built from `SimHost.move_list` each time it opens; it pauses the scene tree, so no tick runs until it closes.
- `match_menu.gd` — the menu on M: match or practice, how many, in which mode, in which arena (`SimHost.arenas`, or Random), who fights as what, the page "Sound", and how a match ended. Its buttons click. It pauses the scene tree like the move list. `page_parts.gd` holds what the two pages share: colours, letters, boxes.
- `main.tscn`, `main.gd`, `view.gd`, `fighter_view.gd`, `sprite_set.gd`, `marks.gd`, `effects.gd`, `art/` — the 2D version, to be removed once the 3D one has caught up.

## One tick
The sim advances once per run of `SimSchedule`. The Godot client calls `SimHost.tick()` from its 60 Hz physics step (`sim::TICK_HZ`); tests and a future server call `sim::step(&mut app)`.

Inside a tick, sets run in this order (`SimSet`):
1. **Input** — producers write `ControlInput::current`: `sim::bot` (bots), then `SimHost.set_input` (local devices, through Godot), which counts if both write for the same fighter. Later: network, replay.
2. **Act** — outside of a fight (before "Fight", after a round) only the aim of every `ControlInput` is kept, whoever wrote it; snapshot previous positions, advance state timers, choose the enemy each combo is on (`ComboFocus`), start actions from buffered presses (evade > jump > limb attacks).
3. **Move** — velocities, gravity, landing, arena bounds, body-vs-body push.
4. **Combat** — active hit spheres (a wide swing brings its own round to each enemy) vs hurt capsules, damage, hitstun/launch, `HitLanded` messages, then what the arena does (`hazards.rs`: the wire before the strikes, core, panels and fire after them, `Shocked` messages). Does not run outside of a fight.
5. **Rules** — practice refill and revive, in a match the rounds (`rounds.rs`), in zone mode the ring, its points and coming back (`zone.rs`), tick counter.

## Data
- `Body` holds sim position/velocity/facing plus `prev_*` for render interpolation. The renderer never writes it.
- `FighterState` is the in-match state machine (Free, Attack, Evade, HitStun, Launched, Knockdown, FloorRoll, GetUp, KnockedOut).
- `ComboFocus` is the enemy a fighter is comboing: the leap after a launch goes to them. Only when it is switched on (`on`, off at the start, #78) do attacks turn to them instead of the aim (#76). It works the same for every control source.
- `MatchState` is where a match stands: round, phase (Countdown, Fight, Pause, Over), rounds won per `Team`. It is a resource of the sim, moved on by `match_flow`, and does nothing in practice. `back_to_start` puts every fighter back to its `StartPlace`, for a new round and for F3 alike. Zone mode uses the same: countdown, one fight, over.
- `Zone` is where the ring is and will be next, who holds it and what each team has. `Meters.safe` are the ticks for which nobody can hit somebody who just came back.
- `Panels` are the shock panels that glow or shock now and when the next ones come. New places come from `SimRng`; bots read them like everybody sees them, a little late. `Core` is the same for the disc in the middle, which always lights up at the same times, and `Fire` for the ring that burns one arc after the other.
- `Robot(Arc<RobotDef>)` is the content; moves are frame data in `assets/robots/*.ron`.
- `Arena(ArenaDef)` from `assets/arenas/*.ron`. `Ground` is made from it whenever it changes: the walls as a list, each with the way it faces and how far it is from the middle, and the raised and sunken parts with their edges and stairs. `floor_at` says how high it is anywhere, 0 where an arena has no parts.
- Every field of the data files: [DATA.md](DATA.md).
- `HitLanded` (a Bevy `Message`) and `Shocked` are the only things presentation listens to for sparks, flashes, shake and the combo counter.

## Conventions
- Units: metres, seconds, ticks at 60 Hz. Forward for yaw θ is `(sin θ, 0, cos θ)`; a robot model faces +Z, its left is +X.
- Move frames are 1-based: frame 1 is the press tick. A move is active on frames `startup+1 ..= startup+active`.
- Determinism: anything order-sensitive sorts by `PlayerSlot`; randomness goes through `SimRng`.
