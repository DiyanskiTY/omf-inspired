# Architecture

## Crates
- `crates/sim` — gameplay rules as headless Bevy systems. Depends on `bevy` with default features off (ECS, app, math only). No rendering, audio, windows, devices or sockets. Tested with `cargo test -p sim`.
- `crates/game` — the client binary. Rendering, camera, input devices, HUD, effects. Feeds the sim through `PlayerInput` and draws its state.
- Later: `net` + `server` (M4), `tools` (validators, Track R readers).

## One tick
The sim advances once per run of `SimSchedule`. The game runs it from `FixedUpdate` at 60 Hz (`sim::TICK_HZ`); tests and a future server call `sim::step(&mut app)`.

Inside a tick, sets run in this order (`SimSet`):
1. **Input** — producers write `ControlInput::current`: `game::controls` (local devices), `sim::bot` (bots). Later: network, replay.
2. **Act** — snapshot previous positions, advance state timers, start actions from buffered presses (evade > jump > limb attacks).
3. **Move** — velocities, gravity, landing, arena bounds, body-vs-body push.
4. **Combat** — active hit spheres vs hurt capsules, damage, hitstun/launch, `HitLanded` messages.
5. **Rules** — practice refill and revive, tick counter.

## Data
- `Body` holds sim position/velocity/facing plus `prev_*` for render interpolation. The renderer never writes it.
- `FighterState` is the in-match state machine (Free, Attack, Evade, HitStun, Launched, Knockdown, GetUp, KnockedOut).
- `Robot(Arc<RobotDef>)` is the content; moves are frame data in `assets/robots/*.ron`.
- `Arena(ArenaDef)` from `assets/arenas/*.ron`.
- `HitLanded` (a Bevy `Message`) is the only thing presentation listens to for sparks, flashes, shake and the combo counter.

## Conventions
- Units: metres, seconds, ticks at 60 Hz. Forward for yaw θ is `(sin θ, 0, cos θ)`; a robot model faces +Z, its left is +X.
- Move frames are 1-based: frame 1 is the press tick. A move is active on frames `startup+1 ..= startup+active`.
- Determinism: anything order-sensitive sorts by `PlayerSlot`; randomness goes through `SimRng`.
