# Bridge between Godot and the rules

`godot/rust/src/lib.rs` is the only place where the two meet. Godot gets one class, `SimHost`, and plain values: numbers, texts, dictionaries. No rule lives in it.

## One tick
```gdscript
var host = ClassDB.instantiate("SimHost")
add_child(host)
var problem: String = host.start(assets_folder, ["striker", "vex"])   # "" when all is well

# 60 times a second, in _physics_process:
host.set_input(0, direction, aim_yaw, buttons)
host.tick()
var fighters = host.fighters()       # draw these
var events = host.take_events()      # sparks, sounds, notes
```

| call | does |
|---|---|
| `arenas(assets_dir)` | every arena there is a file for, in order of the id: `id`, `name`, `about` (a line for the menu), `size` (metres in x and z), `zones` (zone mode can be played there). A file that is not right is reported and left out |
| `start(assets_dir, robots, arena, teams, seed, mode)` | loads the data and starts a match, one robot id per slot, in `assets/arenas/<arena>.ron` (`practice_bay` when left out). `teams`: one number per slot starts a match; left out it is practice, you against all others. `mode`: how a match is won, "rounds" (also when left out) or "zone"; practice does not look at it. `seed` decides what bots leave to chance (0 when left out), so the same seed and inputs give the same fight. Returns "" or what went wrong |
| `match_state()` | where the match stands, see below |
| `set_input(slot, direction, aim_yaw, buttons)` | input for the next tick only |
| `tick()` | one step of the rules |
| `fighters()` | everyone, in slot order |
| `projectiles()` | everything in flight |
| `take_events()` | what happened since the last call, oldest first. Hits come first, then notes, then shocks |
| `set_dummy_mode(label)`, `next_dummy_mode()` | behaviour of all bots: Stand, Guard, Walk, Dodge, Fight back, Escape (burst / tech) |
| `set_instant_cooldowns(on)` | practice: skills are ready again at once, for everyone. Survives `reset()`, not `start()` |
| `set_combo_follow(slot, on)` | whether this fighter's attacks turn to the enemy they are comboing. Off at the start; survives `reset()`, not `start()` |
| `set_bars_locked(slot, on)` | practice: hits land as always, but health and armor of this fighter stay full. Survives `reset()`, not `start()` |
| `set_refill(on)` | practice: bars come back whenever a fighter is idle. On at the start; the 3D game switches it off. Survives `reset()`, not `start()` |
| `reset()` | practice: everyone back to the start with full bars, ready skills and nothing in the air. The rules do the same for every new round |
| `set_panels(on)` | practice: whether the floor shocks and burns: panels, core and fire. Off at the start; survives `reset()`, not `start()`. In a match it always does, if the arena has any |
| `panels()` | the ones that glow or shock now: `lit` (their middles, x and z), `left` (ticks until they shock, 0 while they do), `warn`, `live` (ticks they glow and shock), `tile` (from side to side of one of the seven hexagons). Empty `lit` if none |
| `core()` | the disc in the middle that charges and shocks: `lit` (it does one of the two now), `left` (ticks until it shocks, 0 while it does), `warn`, `live` (ticks it charges and shocks), `next` (ticks until it charges, 0 while it is lit; it stands still at the full time while the floor is switched off or no fight runs), `radius` (metres). Empty if the arena has none |
| `fire()` | the ring that burns one arc at a time: `lit` (an arc glows or burns now), `arc` (which one; while none is lit, the one that comes next), `left` (ticks until it burns, 0 while it does), `warn`, `live` (ticks it glows and burns), `next` (ticks until the next one glows, 0 while one is lit; stands still at the full time while the floor is switched off or no fight runs) · `from`, `to` (metres from the middle), `high` (metres, feet above this pass over it), `wide` (radians of an arc), `middles` (direction of the middle of each arc, as a yaw). Empty if the arena has none |
| `zone()` | the ring of zone mode, empty in every other: `at` (its middle, x and z), `name`, `radius` · `holds` (the team that scores now, -1 = nobody), `inside` (how many of each team are in it, in the order of `teams`) · `left` (ticks until it moves), and from the moment it is announced `next_at`, `next_name`. On the tick on which it moves `holds` and `inside` are still those of the old place |
| `arena_wired()` | whether there is a live wire on the walls |
| `arena_half_extents()` | half the arena's size |
| `arena_walls()` | every wall, in order round the arena: `out` (which way it faces away from the middle, x and z), `from_middle` and `length` in metres. Draw the walls from this, don't work them out from the size |
| `arena_parts()` | what is higher or lower than the rest of the floor, the uppermost last: `corners` going round (x, z), `height`, and `stairs`, each with `corners` (left and right of the upper end, then right and left of the lower one), `high` and `low`. Empty where all is flat |
| `floor_at(at)` | how high the floor is at this spot (x, z). Stairs are an even slope in the rules; the client draws steps of about 17 cm into it |
| `move_list(robot)` | for the list on P: `name`, `pursuit` (has the leap after a launch) and `moves`, in the order of the data file. Empty for an unknown robot |

**Input.** `direction` is in the arena (x, z), not on the screen: the camera script turns it. `aim_yaw` in radians, forward = (sin, cos). `buttons` adds up: light 1, heavy 2, jump 4, dodge 8, guard 16, Q 32, E 64, R 128, F 256. Send a button as held for as long as it is held.

**Fighter:** `slot`, `team`, `robot`, `name` · `position`, `prev_position`, `velocity`, `facing`, `grounded` · `state`, `ticks`, `move`, `frame`, `startup`, `active`, `recovery` · `hit_at`, `hit_radius` (0 when it can't hit now) · `invulnerable`, `frozen` (hit stop) · `radius`, `height` · `health`, `armor`, `stamina` (0 to 1), `locked` (health and armor stay full), `cooldowns` (ticks), `overdrive` (ticks it still lasts, 0 without), `glow` (ticks the hair still glows after a skill, 0 without), `slowed` (ticks the legs are still slowed, 0 without; stands still while they can't act), `jammed` (the same for arms that can't use skills), `hurled` (thrown so hard that the body hits their team), `empowered` (one 0 or 1 for each skill key: pressed now it gives the empowered version) · `combo_hits`, `combo_damage` (the combo they are *taking*), `combo_target` (slot of the enemy their *own* combo is on, -1 = nobody).

**Projectile:** `owner` (slot), `team`, `position`, `prev_position`, `velocity`, `radius`, `ticks_left`.

**Match state:** `mode`: practice, rounds or zone · `phase`: practice, countdown (turn but not act), fight, pause (the round is decided), over · `left` (ticks until the phase ends), `clock` (ticks left on the clock of the round, 0 once it is decided) · `round` (from 1, 0 in practice), `to_win` (rounds, in zone mode points) · `teams` (the team numbers in order), `wins` (rounds of each, same order), `points` (the same for zone mode, empty otherwise) · `round_won_by` (teams that got the last round, two after a draw), `time_up` (it ended by the clock), `winners` (once it is over; two = a drawn match).

**State:** free, guard, charging, attack, skill_charging, pursuit, dodge, floor_roll, block_stun, guard_broken, hit_stun, launched, knockdown, get_up, burst, knocked_out.

**Hit event:** `kind` "hit", `attacker`, `defender`, `move`, `damage`, `position`, `blocked`, `heavy`, `counter`, `armored` (super armour took it: no stun, they go on), `combo_end`, `guard_broken`, `knocked_out`, `inside` (the last blow of a move that works on the inside: it comes out of their back), `body` (slot of the thrown fighter whose body hit them, -1 = the attacker did). `damage` is what health and armor lost together.
**Shock event:** `kind` "shock", `slot`, `damage`, `position`, `wall` (which one of `arena_walls()` had the wire, -1 = the floor: a panel, the core or the fire), `burns` (it was the fire), `holds` (ticks they hang in the wire or are stunned, 0 = not at all), `knocked_out`. The damage is already in `combo_damage`.
**Note event:** `kind` "note", `slot`, `position`, `note`: Perfect dodge, Break out, Tech, Wall bounce, Floor bounce, Perfect cancel (for the sound only, the HUD shows no word). Break out also has `reach`, how far it pushes in metres.

**Move in the move list:** `id`, `name`, `about` · `presses` (from the start of its string: light, heavy, power, skill1 to skill4), `skill`, `air`, `held`, `again` (the same key a second time: during overdrive, or while the glow from that key lasts), `glowing` (takes the place of the normal one while the fighter glows) · `damage` (all hits together, with the archetype, before combo scaling), `cooldown` (ticks).

## Rules for the bridge
- Draw between `prev_position` and `position` with `Engine.get_physics_interpolation_fraction()`. Never write anything back.
- Ticks, not seconds: a clip is shown by `frame`, so hit stop and recordings look right by themselves.
- A new thing to draw needs a value from the rules. Add it in `crates/sim`, pass it on here, and keep GDScript from working it out by itself.
- After a change: `cargo build` in `godot/rust`, with the game closed.

## Limits today
- Slot 0 is the only fighter steered from Godot; all others are bots.
- `set_dummy_mode`, `set_instant_cooldowns`, `set_combo_follow`, `set_bars_locked`, `set_panels`, `set_refill` and `reset` write into the rules directly. Fine on one computer, wrong for online play: they must become inputs or messages first.
