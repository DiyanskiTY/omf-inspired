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
| `start(assets_dir, robots)` | loads the data and starts a match, one robot id per slot. Returns "" or what went wrong |
| `set_input(slot, direction, aim_yaw, buttons)` | input for the next tick only |
| `tick()` | one step of the rules |
| `fighters()` | everyone, in slot order |
| `projectiles()` | everything in flight |
| `take_events()` | what happened since the last call, oldest first. Hits come before notes |
| `set_dummy_mode(label)`, `next_dummy_mode()` | behaviour of all bots: Stand, Guard, Walk, Dodge, Fight back, Escape (burst / tech) |
| `set_instant_cooldowns(on)` | practice: skills are ready again at once, for everyone. Survives `reset()`, not `start()` |
| `reset()` | everyone back to the start with full bars |
| `arena_half_extents()` | half the arena's size |
| `move_list(robot)` | for the list on P: `name`, `pursuit` (has the leap after a launch) and `moves`, in the order of the data file. Empty for an unknown robot |

**Input.** `direction` is in the arena (x, z), not on the screen: the camera script turns it. `aim_yaw` in radians, forward = (sin, cos). `buttons` adds up: light 1, heavy 2, jump 4, dodge 8, guard 16, Q 32, E 64, R 128, F 256. Send a button as held for as long as it is held.

**Fighter:** `slot`, `team`, `robot`, `name` · `position`, `prev_position`, `velocity`, `facing`, `grounded` · `state`, `ticks`, `move`, `frame`, `startup`, `active`, `recovery` · `hit_at`, `hit_radius` (0 when it can't hit now) · `invulnerable`, `frozen` (hit stop) · `radius`, `height` · `health`, `armor`, `stamina` (0 to 1), `cooldowns` (ticks), `overdrive` (ticks it still lasts, 0 without) · `combo_hits`, `combo_damage` (the combo they are *taking*).

**Projectile:** `owner` (slot), `team`, `position`, `prev_position`, `velocity`, `radius`, `ticks_left`.

**State:** free, guard, charging, attack, skill_charging, pursuit, dodge, block_stun, guard_broken, hit_stun, launched, knockdown, get_up, burst, knocked_out.

**Hit event:** `kind` "hit", `attacker`, `defender`, `move`, `damage`, `position`, `blocked`, `heavy`, `counter`, `parried`, `combo_end`.
**Note event:** `kind` "note", `slot`, `position`, `note`: Parry, Perfect dodge, Break out, Tech, Wall bounce, Floor bounce.

**Move in the move list:** `id`, `name`, `about` · `presses` (from the start of its string: light, heavy, power, skill1 to skill4), `skill`, `air`, `held`, `again` (only during overdrive) · `damage` (all hits together, with the archetype, before combo scaling), `cooldown` (ticks).

## Rules for the bridge
- Draw between `prev_position` and `position` with `Engine.get_physics_interpolation_fraction()`. Never write anything back.
- Ticks, not seconds: a clip is shown by `frame`, so hit stop and recordings look right by themselves.
- A new thing to draw needs a value from the rules. Add it in `crates/sim`, pass it on here, and keep GDScript from working it out by itself.
- After a change: `cargo build` in `godot/rust`, with the game closed.

## Limits today
- Slot 0 is the only fighter steered from Godot; all others are bots, all on team 1.
- One arena, always practice rules (bars refill, knocked out fighters come back).
- A perfect cancel (PERFECT) is not passed on.
- `set_dummy_mode`, `set_instant_cooldowns` and `reset` write into the rules directly. Fine on one computer, wrong for online play: they must become inputs or messages first.
