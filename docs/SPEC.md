# Gameplay spec (working)

**Direction (2026-10-16):** our own combat, inspired by One Must Fall: Battlegrounds (robots, arenas) and ArcheBlade (mouse-aimed third-person melee with strings, guard and rage). Nothing proprietary is used: mechanics are rebuilt from play and public descriptions. Every number is provisional, TODO(tune).

## Setting
A tournament in the spirit of One Must Fall: champions from different galaxies fight in arenas ("battlegrounds"). Each galaxy is a faction with its own look and fighters, for example:
- a robot galaxy (the current placeholder Striker),
- a human galaxy,
- a galaxy of animal-like creatures,
- a galaxy of alien humanoids.
All fighters share the same combat rules and controls; they differ in moves, stats and skills (data files). Details still open.

## Controls (defaults, rebindable later)
| action | mouse / keyboard | gamepad |
|---|---|---|
| move | WASD (strafe; robot faces the aim) | left stick |
| aim / camera | mouse (raised camera behind the fighter); attacks go where you aim, with T on they stay on the enemy of your combo | right stick |
| light | LMB | X / RT |
| heavy | RMB tap; **hold** = power attack | Y |
| guard | hold Ctrl (or C, mouse back); press while being comboed = burst | LB / LT |
| dodge | Shift (+ direction): 4.3 m dash (Vex: roll), invulnerable frames 1-10; knocked down: roll away for free | B |
| jump | Space | A |
| skills 1–4 | Q E R F (tap; some have a hold version) | D-pad |
| menu: match or practice, which mode, and where | M, Esc closes it | — |

## Resources
- **Archetypes** (base HP / armor, in `assets/rules/combat.ron`): Tank/grappler 1950 / 1300 · Zoner/ranged 1650 / 850 · Rushdown/melee/assassin 1550 / 900. Striker = Rushdown.
- **HP** from archetype. **SP (stamina)** 100: dodge costs 25; blocking drains 0.05 per blocked damage (a blocked L L L L ≈ 33; back-to-back strings break guard on the 4th); regen 20/s after a 60-tick (1 s) delay (40% speed while guarding; practice refill never tops it up). Empty stamina while blocking = guard broken.
- **Armor** (from archetype): soaks damage before HP; does not regenerate. (Replaced rage.)

## Moves (Striker — high-mobility combo assassin)
How each move looks: [MOVES.md](MOVES.md).

Base damage before archetype (Rushdown ×1.05), back bonus and combo scaling. Frames at 60 Hz.

| input | move | startup/active/recovery | dmg | effect |
|---|---|---|---|---|
| L | slash1 | 7/3/16 (chain from 18) | 140 | stun 26; Iaido |
| L L | slash2 | 7/3/18 (chain from 18) | 140 | stun 26; Iaido |
| L L L | spinning_cut | 9/4/18 (chain from 20) | 160 | stun 30, push |
| L L L L | heavy_finisher | 12/4/24 | 220 | knockdown (safe ender, loses the launch) |
| R | heavy_slash | 14/4/22 | 170 | stun |
| L R | rising_cut | 10/4/16 | 180 | launch (alternative launcher) |
| L L R | sweep | 12/4/22 | 200 | knockdown |
| hold R | breaker | 14/4/24 | 300 | guard break, super armour, knockdown |
| air L L | air1/2 | 7/4/16 (chain from 20) | 140/140 | juggle (keeps them floating) |
| air R (or after air L / L L) | cross_slash | 8/5/18 | 200 | aerial cross-slash, spikes down |
| Q tap | rising_blade | 5/4/14 | 200 | launcher; 7 s cooldown |
| Q hold | rising_spin | 8/21/22, 3 hits | 80+80+140 | slower, carries them higher |
| E | razor_spin | 5/20/18, 4 hits | 70×3+150 | spinning dash, steer with WASD; on hit cancels into another skill; 9 s |
| air E | razor_spin_air | 5/15/16, 3 hits | 70×2+150 | diagonal spin down through the target |
| R tap | sonic_blade | 8/1/16 | 150 | projectile 24 m/s, brief stagger; 11 s |
| R hold | sonic_blade_charged | 10/1/20 | 200 | slower, bigger projectile, knockdown |
| air R skill | sonic_blade_air | 8/1/16 | 150 | fires 35° down |
| F | blade_storm | 12/32/40, 8 hits | 70×7+280 | ultimate: dash + slash storm + launch; 45 s cooldown (no meter) |
| Shift after a launch | pursuit | 18 m/s, ≤24 ticks | — | combat dash up to a launched target (15 stamina, 45 ticks after your hit) |

Combo routes (tested): L L Q, Shift, air L, R · L L Q, Shift, air L, E, R (≈940, ~3.5 per tank) · R(Sonic) hit, Shift, L L Q, air L, E · L L Q, Shift, air L, E, F (≈1090, ~3 per tank).

## Moves (Vex — female combat robot, technical rushdown, unarmed)
Rushdown archetype. SP 100 (regen 25/s after 0.8 s); a perfect dodge refunds 10. Her skills cost none, Q neither (#109). Frames at 60 Hz, base damage.

| input | move | startup/active/recovery | dmg | effect |
|---|---|---|---|---|
| L | v_jab | 5/3/14 (chain from 15) | 95 | stun 24; skill cancel on hit |
| L L | v_elbow | 6/3/16 (chain from 16) | 105 | stun 28; skill cancel on hit |
| L L L | v_kick | 9/4/20 (chain from 16) | 150 | stun 30, push 3.5; no skill cancel |
| R | v_heavy | 12/4/20 (chain from 20) | 180 | turning elbow, super armour |
| R R | v_heavy2 | 16/4/28 | 220 | double palm, blockstun 26 (guard pressure) |
| hold R (30 ticks) | v_reach | 14/4/26 | 280 | long palm lunge (hits from 4.9 m away): guard break, knockdown; no armour. Let go early = v_heavy |
| L R | v_body | 8/3/18 | 150 | body blow, stun 36; skill cancel on hit |
| L L R | v_knee | 9/4/16 | 170 | rising knee, floaty launch; skill cancel on hit |
| L L L R | v_heel | 10/5/24 | 200 | spinning heel kick, knockdown away |
| air L L | v_air1/2 | 6/4/14 | 95/105 | juggle |
| air R / air L R | v_axe(_a) | 9/4/18 | 160 | swinging kick, floor bounce |
| Q | v_phase | 1/12/8 | — | dash toward WASD, invulnerable 1-9, flows into L, R and every skill, hit or not; 5 s |
| Q again while Q's glow lasts | v_stab | 9/4/24 | 220 | Twin Blades: both arm blades into the stomach, stun 36, flows into L/R on hit; starts Q's 5 s anew |
| E | v_palm | 7/3/16 | 130 | Pulse Palm: hits through super armour, stun 36; 8 s |
| E while she glows | v_inner | 7/12/14, 2 hits | 60+90 | Inner Pulse: health and armor both lose the full damage; through super armour, stun 44, flows into L/R on hit; same cooldown |
| R | v_blade | 8/5/22 | 170 | Arm Blade: advancing slash, cancels into a skill on hit; 10 s |
| R while she glows | v_cross | 8/16/20, 2 hits | 110+150 | Crossing Cuts: the same cut, then one back through the knees; the second slows their legs for 2 s; cancels into a skill on hit; same cooldown |
| air R skill | v_blade_air | 7/5/18 | 170 | Arm Blade in the air: quicker, hangs for a moment; same cooldown |
| F | v_overdrive | 10/6/22 | 200 | armoured strike + 8 s Overdrive (recovery x1.5 speed, dodge x1.3 speed at half cost); 45 s |
| F while she glows | v_jam | 10/14/20, 2 hits | 80+120 | Dead Arms: left fist into one shoulder, right fist into the other, armoured; the second jams their arms: no skills for 3 s; Overdrive lasts 10 s; same cooldown |
| F in Overdrive | v_od_finisher | 8/5/26 | 320 | knockdown, throws them about 7 m, and their body knocks down each of their team it hits (120); ends Overdrive |

Reach of her strikes (#110), the step forward included: L 2.5 m, L L 2.6, L L L 3.1, L L L R 4.0, L R 2.75, L L R 2.8, R 3.25, R R 3.75; in the air L 2.5, R 3.0. Striker's L reaches 2.8 and his R 3.15. He is the one for groups, she is the one for a single enemy. TODO(tune)

Routes (tested): A. L L L · B. L L R, R(skill) · C. perfect dodge, L, E, R · D. L L, Q + direction, R · E. L L R, R(skill), F · F. L R, Q, Q, L L R, R(skill) · L R, Q, Q, L L L R (#87) · G. L R, Q, E, L L L R (#88) · R(skill), E, L · L R, Q, Q, L L R, R(skill), E · H. L R, Q, R(skill), L L R (#90) · I. L R, Q, F, L L L R (#91) · L R, Q, R(skill), L L L R · E, L L R, R(skill), L L L R.

## Rules
- Air: one air string per jump — L L, L R (cross slash), a single L or a single R. Air attacks follow the jump arc (normal gravity, no floating); hits ~22 frames apart. After it ends, no more air attacks until landing; you fall and continue the combo from the ground (or with skills). Never lifts the fighter.
- Strings: a press during a move starts the next move in the string when its chain window opens; hits of a string land ~17-22 frames apart however fast you press (skill cancels and pursuit also wait for the chain window). Chain windows open whether or not the move hit, but after a swing that touched nobody the next attack comes 4 ticks later (`whiff_delay`, #80); a hit and a block keep the rhythm. Strings end; enders have long recovery.
- **A skill goes before a strike that still waits (#89):** a skill cancels a normal attack as soon as the move allows it, and it wins over a light or heavy pressed before it. L L, heavy and at once R (skill) gives the blade without the third strike; wait until that strike has begun, then press, and you get both. That timing is meant, for every fighter.
- Rock-paper-scissors: **guard** beats normal attacks from the front (±70°) but roots you to the spot: you can turn, not walk; **guard break** (power attack) beats guard and staggers 50 ticks; **dodge** (invulnerable frames 1–10, Vex 1–9) beats everything if timed.
- Holding heavy (or a skill with a hold version) roots you to the spot, like guarding: you can turn, not walk. In the air you go on along your jump. A power attack comes out by itself at full charge: Striker 18 ticks, Vex 30.
- Super armour (Striker's power attack, Vex's R) ignores stun hits but not launches/knockdowns.
- Juggles (values in `assets/rules/combat.ron`): every hit on an airborne fighter counts as an air hit. Air hits lift 5 → 3.5 → 2.5 m/s, and launchers on an airborne fighter are capped to that lift. Each air hit adds 10% gravity. The 4th air hit ends the combo: forced hard knockdown, "COMBO END" on the HUD, no hits until they land and get up (invulnerable). The count resets only after they recover.
- Skills: never count toward the air-hit limit, reset it when they hit an airborne fighter (so a full L L L L fits after a skill), can hit after COMBO END, and can cancel the recovery of any normal attack. A skill that hit can flow into a normal attack, and skills marked `cancel_into_skills` (Razor Spin) into another skill; a blocked one can do neither (#80). Cooldowns keep each skill to once per combo. A skill costs its cooldown and no stamina (#109); stamina is for dodge, guard and breaking out. No ultimate meter: F is a long cooldown.
- **Glow (Vex, #83):** Q, E, R and F light her hair for 4 seconds, hit or miss. While it glows her next skill is the empowered one, and that puts the glow out; L and R leave it alone. Built so far: Q again after Q is Twin Blades, once for each dash. After E or R, Q is still the dash. E while it glows is Inner Pulse (#88), R is Crossing Cuts (#90), F is Dead Arms (#91). R in the air has no empowered version: it lights the glow again. F in Overdrive is always the finisher and puts the glow out, so Dead Arms comes only when Q, E or R lit it and F is ready. In Overdrive every skill that has an empowered version is empowered.
- **Hitting the inside (Vex's glowing E, #88):** the armor bar does not protect the health behind it. Armor loses what it would lose anyway, and health loses the full damage as well. The combo counter shows both together, so on a full armor bar it is about 300 damage from two blows. Without armor left it is a hit like any other. Her two blows count as one for how fast the stun of a combo shortens (`one_blow`), so L L L R after them holds. A guard blocks both.
- **Slowed legs (Vex's glowing R, #90):** whoever her second, low cut hits walks at 60% (`slowed_walk`) for 2 seconds (`slows`), counted from when they can act again; being hit or thrown again stops the count, another low cut starts it anew. Dodge, jump, guard, attacks and moving in the air stay as they are. A guard, a dodge or a miss of the second cut keeps your legs whole, and a knockout heals them. SLOWED stands over them as long as it lasts, and sparks come from their knees.
- **Jammed arms (Vex's glowing F, #91):** whoever her second fist hits can't use a skill for 3 seconds (`jams`), not on the ground, not in the air, neither tapped nor held, counted from when they can act again; being hit or thrown again stops the count. Strikes, guard, dodge, jump and breaking out stay as they are, cooldowns go on running, and a skill pressed meanwhile does nothing and holds nothing up. A guard, a dodge or a miss of the second fist keeps your arms whole, and a knockout heals them. JAMMED stands over them as long as it lasts, sparks come from their shoulders, and your own four skill keys turn red.
- **A thrown body (Vex's F in Overdrive, #92):** she throws them so hard (15 m/s, before 8) that until they land their body is a projectile: everybody of their team it touches takes 120 damage and goes down, once each, as a hit of hers. A guard towards the body blocks it, a dodge goes through it, and whoever the kick itself hits is not hit by a body too. Her own team is safe. Only this kick does it (`hurls`), also when it knocks them out.
- **The first cut of the glowing R pulls down (#90):** somebody in the air comes down into the low cut instead of floating over it, to 0.25 m (`pulled_to`), never onto the floor.
- **Q goes into anything (Vex, #83):** from its 14th tick into L, R or any skill, hit or not; pressed earlier it waits. Pushed towards the enemy of her combo (up to 60 degrees to their side, `dash_stops`) the dash ends in front of them instead of sliding round, with T on or off. Further to the side, or outside a combo, she slips past as before.
- Tap/hold skills: a skill with a `held` variant waits up to `skill_hold_ticks` (12) — release = tap version, keep holding = hold version.
- Iaido Rhythm (passive): on moves marked `iaido`, pressing the next attack within 6 ticks after the hit lands = PERFECT cancel, the next move skips 3 startup frames. No meter, no damage bonus.
- Aerial pursuit: Shift after a move that launched someone (within 45 ticks, 9 m) dashes up next to them; you arrive with a fresh air string and a small hop (5 m/s up) whose arc the air string follows.
- Floaty juggles (only after moves marked `floaty`: Q, E): launched fighters rise normally, hang at the top (gravity x 0.175 until falling at 2.5 m/s), then fall at half gravity (`juggle_float`, `juggle_apex_float`, `juggle_apex_speed` in combat.ron). L R and knockdowns fall normally.
- Projectiles: one hit then gone; guard blocks them from the front.
- Getting hit never turns the defender; you choose who to face.
- **Combo follow (#76, an option, off at the start since #78; T):** off, every attack goes where you aim, and Shift after a launch goes to the enemy of your combo who is closest to that aim. On, the first hit is aimed by you. After a clean hit your attacks, standing, walking and charging turn to that enemy, wherever they are around you, while they are in hit stun, launched or guard-broken and within 5 m (a flying blade: as far as it flies). A swing already on its way goes on to them if they merely recover, and Vex's Q hands them on to the attack after it; a dodge or a burst shakes it off. It never adds distance. One swing on several enemies: the combo is on the one closest to your aim. You pick somebody else between two attacks by turning the aim at least 30 degrees since your last hit, to within 20 degrees of another enemy at most 4 m away. Guard keeps your real aim, dodge and Vex's Q the movement keys; Shift after a launch goes to the enemy of the combo. The camera never turns by itself. Values in `combat.ron`, TODO(tune).
- **Swings are as wide as they are drawn (#76):** a hit also reaches to each side by the `arc` of the move, no further than ahead, and hits everyone there with full damage. Degrees to each side: Striker E, air E and F 180 (all around); L, L L, L L L, R, L L R and his strikes in the air 45; L R, L L L L, Q and hold Q 30; hold R 10. Vex R skill 40; round kicks 35; elbows and air hooks 25; straight fists, palms, knee and front kick 15. On top of that comes the width of the hit itself, so 45 means about 90 at 1.5 m. All TODO(tune).
- Damage = move base × archetype multiplier (Tank 0.9 / Zoner 1.0 / Rushdown 1.05) × 1.5 for a back hit that opens a combo × combo scaling (100/95/90/85/80/75/70%, then 62/54/46/38/32/27/23/20%). Striker's main route (L L Q, Shift, air L, E, R) ≈ 940: ~3.5 combos to kill a tank; with F as the ender ≈ 1090: ~3. The hardest he can do in ten presses is 45% of a tank (#93).
- Combo stun decay: each extra hit shortens stun by 8%, down to 40%.
- Repeat penalty: the same move used again in one combo does 70% / 50% / 35% damage on its 2nd / 3rd / 4th+ use, with 90% / 80% stun and air lift (a multi-hit move is one use, and each enemy hit by one swing counts their own). Varied routes beat looping the string. Vex's elbow keeps its full stun the second time (`second_stun`, #94), so her light string can come twice in one combo.
- Jump-cancel: Space during a ground attack that hit or was blocked jumps out of it, from the move's chain window (or recovery); not on whiff; a string press made first goes first. L R, Space, air L L, then a ground L on landing is one combo.
- Air attacks: follow the jump arc (the jump's momentum is kept); you can steer only a little (up to 20% of walk speed), only the first way you push that jump.
- Each move instance hits each defender once; no friendly fire by default.
- Practice: refill (F4 in the old client, always on in 2D, off in 3D) restores HP and armor whenever a fighter is idle; KO revives after 2 s with full bars.
- Practice, 3D game (#77): L locks your health and armor, B the bots'; hits land as always, but the bars stay full. 0 to 9 sets the number of bots and starts again.
- Bots that fight back use their skills: to open, also from further away; to end a string that hits; and after a skill that flows into another one. Vex slips past attacks with Q. Knocked down they roll away half of the time (#81), at a moment you can't know. How often: `bots` in `combat.ron`, TODO(tune). They jump only onto a step (#104), and hold heavy only in zone mode (#108).
- Practice: instant cooldowns (N in the 3D game, off at the start) make every skill ready again at once, for everyone in the match. Stamina costs stay. Only for trying skills out: a skill that cancels into skills (Razor Spin) can then follow itself, so combos have no limit.

## Match (#95)
- 1v1 to 5v5 in rounds, you and bots against bots. The last team standing wins the round, the first to 3 rounds the match. Values: `rounds` in `combat.ron`, starting rows: `line_up` of the arena, all TODO(tune).
- A round: 2 seconds in which you can turn but not act ("Round 1"), then "Fight", at most 90 seconds, then 3 seconds until the next one.
- Every round starts at the ends of the arena: two rows facing each other, 4 m from the walls (29 m apart in Orbit), 2.5 m from one fighter to the next. Health, armor and stamina are full, all four skills are ready, and nothing is left of the round before: no blades in the air, no glow, no slowed legs or jammed arms.
- **Out:** no health left means out until the next round. Those who are out don't block the way (in practice too). You see yourself lie there for a second and a half, then you watch a teammate who still fights; a click changes to the next one.
- **Time up:** the team with more fighters left wins, if that is equal the one with more health and armor left.
- **Draw:** both teams out on the same tick, or still equal when the time is up. Both get the round, so there are at most five, and 3 : 3 is a drawn match.
- From the tick on which a round is decided nobody can act and nothing hurts anybody, a flying blade neither.
- No friendly fire. The rules count teams, not "yours and theirs", so more than two teams work too; the menu offers two.
- The practice keys (0 to 9, L, B, N, K, F2, F3, F8) do nothing in a match, and what they switched on does not count there. Bots always fight back.

## Zone (#108)
The other way to fight a match: the button "Mode" in the menu. A ring on the floor counts, it moves, and whoever is knocked out comes back. 1v1 to 5v5, in every stage. Values: `zone` in `combat.ron`, places and size: `zones` of each arena, all TODO(tune).
- **Points:** every second the team with more fighters in the ring gets one. As many of both: nobody. Height does not matter, whoever is out does not count, being hit or thrown around in there does. No points for knockouts.
- **Winning:** 60 points, in 1v1 40. After 5 minutes more points win, as many is a draw. One fight, no rounds.
- **The ring** is 4 m from its middle to its edge in Orbit, 3 m in the Foundry, 3.5 m in the two grey stages. Each stage has five places for it: the middle, and one before each of its four signs. It starts in the middle, moves every 30 seconds to another one, left to chance, and 5 seconds before you see where. The old place counts until then.
- **Out** means 5 seconds: you see yourself lie there, then a teammate, and then you stand at the edge of the stage, away from enemies and looking at the ring, with everything full and ready. Nobody and nothing can hit you for 2 seconds, or until you strike or step into the ring. SAFE stands over you as long as it lasts.
- **Hazards** are as in every match. The core of Orbit covers the ring in the middle, so after 17 seconds everybody has to leave it once.
- **Bots** go to the ring, and early to the next one, stay well inside, fight whoever is in it or close to it, and don't run after anybody far away. Against somebody who only stands there and guards they hold heavy half of the time (`break_chance`), which they do in no other mode. They leave alone whoever can't be hit.
- From the last point on nobody can act and nothing hurts anybody, as at the end of a round. The practice keys do nothing.

## Shape of an arena (#99)
- An arena is closed all round by straight walls: a square, or an even shape with 4 or more sides (`outline` in its file). Orbit has eight: 37 m across (#107), each wall 15.3 m long, the wire on all of them. Practice Bay is a square.
- Every wall works the same, whichever way it stands: it stops you, throws you back, ends a flying blade, and the floor roll goes along it. In Orbit's blunt corners somebody thrown in comes off along the other wall instead of getting stuck.

## Choosing a stage (#103)
- The menu has a button for it, for matches and practice: Orbit at first, Practice Bay, Step Yard (#104), Foundry (#105), or Random, which leaves it to chance each time you press Fight, Practice or Again. A line below says how large it is and what it is like.
- In practice everything else stays in the stage you are in (F3, F8, 0 to 9). K does nothing where nothing in the floor shocks.

## Steps and stairs (#104)
A stage can have parts of its floor up to 1.2 m higher or lower than the rest, a platform or a pit for example. The Foundry has a pit (#105). Step Yard, a grey stage for trying them out, has a pit in the middle (0.9 m deep), a platform (1.2 m), and a terrace along one wall (0.6 m) with a block on it (1.2 m). Orbit stays flat.
- **Up** you go by stairs, just by walking, or with a jump. The side of a step stops you like a wall. Every part has stairs, or its file is refused.
- **Down** you go over any edge by running, dodging or rolling, and by being hit or thrown. You land lower and go on; falling costs nothing and nobody falls out of the arena.
- **Your own attacks, skills, guard and charging stop at an edge**, so a string never takes you off a platform, also when somebody pushes you. Two moves are leaps and go over it: Vex's Q and Striker's held Q.
- **Thrown against the side of a step** you bounce off it as off a wall, once per combo, together with the wall bounce. There is no wire on it.
- A flying blade ends at a step in its way, and flies on over a pit and over whoever stands in it. Up stairs it flies on over the platform.
- **Strikes reach a little further up and down** when the floor is not flat (`step_reach`, 0.3 m), so L and R (heavy) hit from one floor to the next, up and down, as far as 1.2 m.
- The leap after a launch (Shift) goes up a step. With your back to a step the floor roll goes along it, as at a wall.
- **Combos across an edge:** struck over an edge they are still stunned, and your next hit still lands. But you stay up there, so a combo that needs you to go with them ends sooner. Out of 31 routes, tried on six heights and at twelve distances from the edge, 96% of all hits land.
- **Bots** walk up stairs if they are not far round and jump otherwise, throw no blades or dashes at a step in between, and break out and roll as anywhere. On a flat floor they never jump.
- Shock panels and the core need a flat floor for now; a file with both is refused.

## Foundry (#105, #106)
Small and round: 30 m across, 24 short walls, no wire. In the middle a pit, 16 m wide and 0.9 m deep, with four stairs 3 m wide, one in each direction. Both teams start on the upper floor, 21.5 m apart, and run into it. What hurts is **fire**; values: `fire` in `assets/arenas/foundry.ron`, all TODO(tune).
- It comes out of a grate along the edge of the pit, 0.8 m wide on both floors, in four arcs between the stairs. **The stairs never burn.**
- One arc at a time. 5 seconds after "Fight" the first one glows, left to chance which, and every 5 seconds from then on the next one going round. It glows for 75 ticks, then it burns for 150 (2.5 seconds).
- Whoever is in it takes 90 damage and is stunned for 40 ticks, once each time, both teams alike. Armor takes it first, it counts as a hit of the combo you are in, and it can knock you out, as with the panels. A guard does not help.
- **Over it with a good jump:** it reaches 1 m above the upper floor. Running from above, press jump 1.0 to 1.7 m before it as Striker, 1.1 to 2.0 m as Vex. Out of the pit no jump goes over it.
- **Through it with a dodge**, pressed 0.1 to 1.3 m before it (Vex 0.1 to 0.9 m).
- Knocked into it, thrown or lying there you take the damage and nothing else: it never cuts a launch short. While you get up it does nothing. That makes the edge of the pit a good place to throw somebody.
- Bots see it as late as a panel, step off it to the nearer side, go round it by the stairs and don't dash or strike through it. They don't jump over it.
- Practice: K switches it on and off like panels and core (off at the start); in a match it always comes.

## What hurts in the arena (#97)
Orbit has all three, Practice Bay none, and the Foundry has fire instead (see above). Values: `wire`, `panels` and `core` in `assets/arenas/orbit.ron`, all TODO(tune).
- **Electric wire** runs along every wall. Whoever is thrown against it so hard that they bounce off (4 m/s, see Wall bounce) hangs in it for 24 ticks, loses 90 more, and then bounces off as always, so the combo can go on. That works from any distance, also when they stand right at it (#107). Walking, dodging, rolling or being pushed into it does nothing.
- **Shock panels:** every 6 seconds one lights up near every fighter who is still in, a flower of seven hexagons, at most 5 m away, in a random place each time. It glows yellow for 75 ticks, then it shocks for 30. Whoever stands on it takes 120 damage and is stunned for 40 ticks, once each. In a crowd there are a few less, because panels never touch each other.
- **The core (#101)** is the disc in the middle, up to the painted ring (6.7 m from the middle). 15 seconds after "Fight", and every 20 seconds from then on, it charges: hexagon after hexagon fills yellow from the middle to the rim, for 2 seconds. Then it shocks for 3 seconds: 90 damage and 40 ticks of stun, once each. Coming onto it while it shocks hurts too. Walking out from the very middle takes 1.2 seconds.
- Panels keep off the core while it is lit, and nobody is shocked by both at once.
- Panels and core hit everybody, both teams alike. A guard does not help. In the air, in the safe ticks of a dodge or while getting up you are not hit; lying on one you take the damage and nothing else. Super armour takes the damage and goes on.
- A shock is a hit of the combo you are in: it counts, its damage is scaled like any other hit, armor takes it first, and it can knock you out. It never makes a stun shorter. The wire comes once per combo, like the wall bounce.
- Between rounds nothing glows, and every round starts its times anew, for the panels and the core.
- Bots see a panel 25 ticks after it lights up (`panel_notice` in `combat.ron`), step off it or dodge, walk round it, and wait beside it for an enemy who stands on one.
- Bots leave the core when it charges, walk round it, and wait outside for an enemy who stands on it.
- Practice: K switches panels and core, and the fire of the Foundry, on and off (off at the start). The wire is always live.

## Feel and depth (values in combat.ron)
- **Hit stop:** both fighters freeze 2 ticks on a light hit, 3 on a heavy (launch / knockdown / heavy button), 1 per non-final hit of a multi-hit skill, 2 when blocked; counter hits +2. The defender shakes.
- **Presses:** while attacking (or charging, pursuing, frozen) presses wait until the move allows the next action; when a move ends, only presses from its last 8 ticks carry over. While being hit, knocked down or getting up, presses are dropped (except guard for burst, and dodge for the tech roll and the floor roll) and nothing carries into the first free tick, so neither side can mash through the end of a combo. Otherwise the buffer is 8 ticks.
- **Air reach:** ground attacks also hit an airborne target 0.7 m higher than their hitbox.
- **Burst:** Ctrl while being comboed (3+ hits taken, 50 stamina, once per combo): invulnerable 20 ticks, enemies within 3 m are thrown away (12 m/s, ending ~4.3 m apart) and knocked down (#80). You can act about a second before they are up again. They can tech roll before they land, and a wall behind them does not throw them back.
- **Tech roll:** Shift within the buffer before landing from a launch: a dodge instead of the knockdown; 10 stamina. Not possible on a floor bounce.
- **Floor roll (#81):** Shift while you lie on the floor, from 12 ticks after you hit it (pressed earlier it comes then): 4 m in 20 ticks where you push, or without a direction straight away from the closest enemy, and you come up facing your aim. If a wall would cut that short, a roll without a direction goes along the wall instead, to the side that ends further from everybody (#82); whoever pushes into a wall stays there. Costs nothing. Nothing can hit you until the last 6 ticks, in which you stand but can't act yet. It gives no perfect dodge, does not go through bodies, and is not possible once you are getting up. `floor_roll` of each robot, TODO(tune).
- **Counter hit:** hitting a fighter in their attack's startup (or charging): +15% damage, +50% stun, "COUNTER".
- **No parry (#79):** a guard blocks the same whenever it goes up. It always costs stamina and never stuns the attacker; what you get is the first move after a blocked string ender.
- **Perfect dodge:** an attack overlaps you in dodge frames 1-6: the attacker freezes 12 ticks and that swing can't hit you; your next attack within 40 ticks starts 3 frames in and is a counter hit.
- **Dodge-cancel:** Shift after one of your attacks connects (grounded) cancels into a dodge for dodge cost + 10 stamina (pursuit takes priority after a launch).
- **Wall bounce:** a launched fighter hitting a wall faster than 4 m/s bounces back (40% speed, 5 m/s up), once per combo, and can be juggled again (unless the juggle limit was reached). In Orbit the wall has a live wire (#97).
- **Floor bounce:** moves marked `ground_bounce` (air R cross slash) spike an airborne target into a bounce (6 m/s up, drift damped), once per combo, instead of a knockdown.

## Training (practice)
- Input display and frame advantage (who can act first after the last exchange, + = you) above your health bars.
- F5 record your inputs (relative to the dummy, up to 10 s); F5 again hands it to the dummy, which replays it in a loop; F6 toggles the replay.
- F7 combo trials for your character (`assets/trials/<robot>.ron`; done steps turn green; CLEAR when finished).
- P (3D game): move list of your fighter; the fight waits while it is open.
- F8 / F9 change your / the dummy's character (roster in `assets/robots/roster.ron`).
- F2 dummy modes now include "Escape": it bursts out after 3 hits, tech-rolls, and rolls away on the floor.

## Open questions
- Further characters' kits.
- Sprint? Grabs/throws? Wall bounces? Robot vs pilot characters?
