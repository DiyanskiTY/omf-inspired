# Data files

All gameplay numbers live in `assets/` as `.ron` files. They are read when a match starts: in the 3D game press F8 twice after saving. A mistake stops the start with a message: the file and the move, or the line and column for a typing mistake (for `combat.ron` without the file name).

Units: metres, m/s, ticks (60 per second), degrees where the name says so. New numbers are guesses until played: tag them `TODO(tune)`. The code behind this page is `crates/sim/src/data.rs` and `MatchRules` in `crates/sim/src/lib.rs`; if they disagree, the code is right and this page needs fixing.

| file | holds |
|---|---|
| `rules/combat.ron` | rules for everyone: combos, juggles, hit stop, burst, missed swings (`whiff_delay`), rounds, zone mode, archetypes |
| `robots/roster.ron` | who can be played, their trials and help text |
| `robots/<id>.ron` | one fighter: stats and moves |
| `arenas/<id>.ron` | size, shape, starting places, what hurts in it |
| `trials/<id>.ron` | combo exercises |
| `robots/<id>_anims.ron` | clips for the old Bevy client only; tests still need a line per move |

## A move (`MoveDef`)
Needed: `id`, `input`, `startup`, `active`, `recovery`, `damage`, `reaction`, `knockback`, `hitbox`, `limb`. Everything else can be left out.

**When it comes out**

| field | meaning | if left out |
|---|---|---|
| `input` | `Light`, `Heavy`, `Power` (heavy held), `Skill1` to `Skill4` (Q E R F) | |
| `after` | the move it follows in a string | starts a string |
| `air` | only in the air | ground |
| `held` | this version fires when the skill key is held | tap |
| `empowered` | a version of a skill for while the fighter glows (`glow_ticks`): `Glowing` takes the place of the normal one, `Again` comes when the same key that lit the glow is pressed again, also while it is on cooldown. Both put the glow out | `No` |
| `cooldown` | ticks until its key can be used again. A move that works while the key is on cooldown starts it anew, but never shortens it | 0 |
| `stamina_cost` | can't start without it. No move uses it since #109 | 0 |

**Timing.** Tick 1 is the press. It can hit on ticks `startup + 1` to `startup + active`.

| field | meaning | if left out |
|---|---|---|
| `startup`, `active`, `recovery` | length of the three parts | |
| `chain_from` | from this frame the next move of the string can start | 0 = ends the string |
| `skill_cancel` | recovery into a skill: `Always`, `OnHit`, `Never` | `Always` |
| `cancel_into_skills` | a skill that hit can go into another skill | no |
| `flow_normals` | recovery into a light or heavy, hit or not | no |
| `flow_skills` | recovery into any skill, hit or not | no |
| `iaido` | pressing right after it hits speeds up the next move | no |

**What a hit does**

| field | meaning | if left out |
|---|---|---|
| `damage` | before archetype, back bonus and combo scaling | |
| `reaction` | `Stun`, `Launch`, `Knockdown` | |
| `hitstun`, `blockstun` | ticks the enemy can't act | 0 |
| `knockback` | `forward` and `up` speed. A `Stun` with `up` below 0 pulls somebody in the air down for the next hit of the move, not lower than `pulled_to` in `combat.ron` | |
| `hitbox` | a ball: `forward` and `up` from the feet, `radius`. `arc`: a swing also hits this many degrees to each side; the ball comes round to each enemy, but never reaches further than ahead (180 = all around) | `arc` 0 |
| `hits` | number of hits spread over `active` | 1 |
| `finisher` | `damage`, `reaction`, `knockback` of the last hit, and a `hitbox` of its own if it hits somewhere else | like the others |
| `carry` | the hits before the last take the enemy along | no |
| `hitstop` | own freeze time | from combat.ron |
| `guard_break` | breaks guard | no |
| `pierce_armor` | hits through super armour | no |
| `inside` | the armor bar does not protect the health behind it: both lose the full damage, and both count for the combo | no |
| `slows` | ticks for which the last hit slows their legs (`slowed_walk` in `combat.ron`), counted from when they can act again; not through a guard | 0 |
| `jams` | ticks for which the last hit jams their arms: no skills, counted from when they can act again; not through a guard | 0 |
| `hurls` | until they land, the body of whoever the last hit throws hits everybody of their team it touches, once each, and knocks them down: `damage`, `knockback`, `radius` of the ball round the middle of the body | none |
| `one_blow` | all hits of the move together shorten the stun of the combo once, not each of them | no |
| `second_stun` | how much of its stun is left the second time it is used in one combo, 1.0 is all of it (Vex's elbow) | `repeat_hitstun` in `combat.ron` |
| `floaty` | launched enemies hang longer | no |
| `ground_bounce` | spikes an airborne enemy into a bounce, once per combo | no |
| `projectile` | fires instead of hitting: `speed`, `radius`, `lifetime`, `forward`, `up`, `pitch_degrees` | melee |
| `no_hit` | no hitbox at all, such as a dash | no |

**What the attacker does**

| field | meaning | if left out |
|---|---|---|
| `lunge` | forward speed in startup and active | 0 |
| `active_lunge` | another speed while active | like `lunge` |
| `vertical` | upward speed when it becomes active | none |
| `armor` | super armour until the end of active | no |
| `invuln` | can't be hit on frames 1 to this | 0 |
| `track_aim` | turns to the aim during startup | yes |
| `steer` | can be steered while active | no |
| `dash` | goes where the movement keys point | no |
| `hang`, `hang_always` | gravity while attacking in the air; not used today (#38) | 1.0, no |
| `overdrive` | starts the power-up for this many ticks | 0 |
| `overdrive_finisher` | only during overdrive, ends it | no |

**In the move list (P).** The buttons, damage and cooldown come from the fields above.

| field | meaning | if left out |
|---|---|---|
| `name` | what the move is called on screen | empty; a test fails for fighters in the roster |
| `about` | one line on what it does, without numbers or key names; up to about 60 letters | the same |

`limb` and `swing` only told the old client which arm to move. Any value works.

**Refused when loading:** zero `active`; an `arc` below 0 or above 180; a last hit whose own `hitbox` has no radius; `hurls` without a radius; `hits` more than `active`; `chain_from` past the end; `after` naming a missing move or one without `chain_from`; the same `id` twice; two moves with the same `input`, `after`, `air`, `held`, `empowered` and `overdrive_finisher`; no ground light attack; overdrive moves on a fighter without `overdrive`; an `empowered` move on a fighter without `glow_ticks`, or on a key without a normal skill.

## A fighter (`RobotDef`)

| field | meaning |
|---|---|
| `id`, `name`, `archetype` | `Tank`, `Zoner` or `Rushdown` |
| `max_health`, `max_armor` | leave out to use the archetype's |
| `max_stamina`, `stamina_regen` (per second), `stamina_delay` (ticks) | |
| `radius`, `height` | body, for hits and collisions; height at least twice the radius |
| `walk_speed`, `backpedal`, `turn_rate`, `friction` | `backpedal` multiplies the speed when walking backwards |
| `jump_velocity`, `gravity`, `air_control`, `air_attack_steer` | |
| `charge_ticks` | how long heavy is held for the power attack |
| `charge_walk_speed` | how fast you can walk while holding a power attack or a skill (0 = it holds you on the spot) |
| `glow_ticks` | how long the fighter glows after a skill, and the next one is empowered; 0 or left out = never |
| `skill_hold_ticks` | the same for skills with a `held` version (12) |
| `dodge` | `speed`, `ticks`, `invuln_until`, `recovery`, `stamina_cost`, `perfect_refund` |
| `floor_roll` | rolling away when knocked down: `after` (ticks on the floor before it can start), `speed`, `ticks`, `invuln_until`, `recovery`. `ROLL_SPEED` and the ticks next to it in `tools/sprites/striker_hurt.py` have to say the same, a test checks it |
| `guard` | `walk_speed` (0 = guarding holds you on the spot), `arc_degrees`, `stamina_per_damage`, `broken_ticks` |
| `pursuit` | `speed`, `max_ticks`, `stamina_cost`, `range`, `arrive_hop`, `hover_ticks`, `hover_gravity`; leave out for a fighter without one |
| `overdrive` | `fast_recovery_every` (2 = recovery 1.5x as fast), `dodge_speed`, `dodge_cost` |
| `knockdown_ticks`, `launch_knockdown_ticks`, `getup_ticks` | |
| `moves` | the list of moves |
| `model`, `animations` | old client only |

## Rules for everyone (`MatchRules`)
Each value is explained by a comment in `assets/rules/combat.ron`, and the behaviour in [SPEC.md](SPEC.md). Lists such as `damage_scaling` go hit by hit, and the last value repeats. `bots` says how often bots that fight back use skills and roll away on the floor (chances in percent), and how many ticks they need to see that a panel glows (`panel_notice`). `step_reach` is how many metres higher or lower a strike also reaches to somebody on another floor (#104). `dash_stops` is how far to their side (degrees) a dash still ends at the enemy of the combo. `rounds` is a match: `to_win` (rounds), `countdown_ticks` (you can turn but not act), `fight_ticks` (the longest a round lasts) and `pause_ticks` (from the end of a round to the next). `zone` is the same for zone mode (#108): `to_win` and `to_win_alone` (points, the second one when no team has more than one fighter), `fight_ticks` · `stay_ticks` (how long the ring stays in a place) and `announce_ticks` (how long before that the next one is shown) · `back_ticks` (knocked out until you are back), `safe_ticks` (then nobody can hit you), `back_from_enemies` and `back_from_zone` (metres, as far as there is room). `break_chance` of `bots` is for this mode only.

The code has the same numbers as defaults, used only where a match starts without the file (some tests). They are meant to be equal, but one is not: `repeat_damage` is 1.0 / 0.8 / 0.65 / 0.5 in the code and 1.0 / 0.7 / 0.5 / 0.35 in the file. The game uses the file.

## Arena and trials
- `ArenaDef`: `id` (the name of the file), `name` and `about` (one line of at most 90 letters) for the menu, which adds the size itself. Every file in `assets/arenas` can be chosen there. `half_extents` (half the size in x and z), `outline` (optional: `Square` when left out, or `Sides(n)` for an even shape with n walls, all as far from the middle as `half_extents` says; n is at least 4 and both halves must be equal, or the file is refused), `spawns` with `position` and `yaw` for practice, `line_up` for a match in rounds: `apart` (metres between the two rows) and `beside` (from one fighter of a row to the next). The first of a team stands in the middle of its row. The 3D game starts with `orbit.ron` (37 x 37 m), everything else always loads `practice_bay.ron` (30 x 30 m). Every arena needs ten starting places, for nine bots; place 0 is yours. After changing the size or shape of Orbit or the Foundry its floor has to be painted again, see [ART.md](ART.md).
- `parts` of an arena (optional): what is higher or lower than the rest of the floor, which is at 0 (#104). One further down in the list lies on top of those before it. Each has `at` (its middle, x and z), `half_extents` and `outline` (as for the arena itself), `height` (metres, -1.2 to 1.2) and `stairs`, a list with at least one: `side` (in which direction from the middle of the part, degrees, 0 = +Z, 90 = +X), `wide` and `long` (metres). Stairs lie on the lower floor, so they begin at the edge of a raised part and go outwards, and in a sunken one they go inwards. Refused: no stairs, stairs steeper than half a metre for each metre, wider than the part or not on one of its sides, a step of less than 0.35 m (you would walk over it), and parts together with `panels` or `core` (a `fire` is fine). A part may go on beyond a wall. The height in `spawns` is not used, everybody starts on the floor that is there.
- `wire` of an arena (optional): `damage`, and `hold`, the ticks somebody hangs in it before they bounce off.
- `panels` of an arena (optional): `tile` (metres from side to side of a hexagon) and `border` (metres of plain floor along the walls), both as `tools/arenas/orbit.py` paints the floor · `every` (ticks from one wave to the next), `warn` and `live` (ticks they glow and shock; together shorter than `every`) · `near` (metres from a fighter at most) · `damage`, `stun` (ticks).
- `core` of an arena (optional), the disc in the middle that charges and shocks: `radius` (metres from the middle; for Orbit the inner edge of the ring `orbit.py` paints) · `first` (ticks into the fight until it charges), `every` (ticks from one time to the next) · `warn`, `live` (ticks it charges and shocks; together at most `every`, and `warn` at least as long as a panel glows and shocks, or the file is refused) · `damage`, `stun` (ticks).
- `fire` of an arena (optional), a ring in the floor that burns one arc at a time (#105): `from` and `to` (metres from the middle to its two edges) · `arcs` (how many there are, spread evenly), `wide` (degrees of each; what is between them never burns), `at` (direction of the middle of the first one, degrees, 0 = +Z, 90 = +X) · `high` (metres above the upper floor that your feet have to be to pass over it) · `first` (ticks into the fight until the first arc glows; which one that is, is left to chance), `every` (ticks until the next one, going round) · `warn`, `live` (ticks it glows and burns; together shorter than `every`, or the file is refused) · `damage`, `stun` (ticks). Foundry has it round the edge of its pit, with the stairs between the arcs.
- `zones` of an arena (optional), where the ring of zone mode can be (#108): `radius` (metres from its middle to its edge) and `places`, each with `name` (what you see on the screen) and `at` (x and z). The first one is where every match starts, so put it in the middle. Refused: fewer than two places, a radius under 1 m, a ring that reaches into a wall, and two that overlap. An arena without it has no zone mode.
- `TrialDef`: a `name` and `steps`, each with a `label` and the `moves` that count for it.
