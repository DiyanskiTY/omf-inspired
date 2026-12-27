# Status

## Works (proved by `cargo test`, 98 sim tests + 1 game test)
- Strafe movement facing the aim, backpedal, jump, arena bounds, body collision, 10 idle fighters.
- Light string L-L-L, launcher L-R with air juggle, sweep L-L-R knockdown, heavy, power attack (charge, guard break, super armour).
- Guard blocks from the front only and drains stamina; dodge invulnerability and stamina cost; no dodge without stamina.
- No infinite combos: mashing L, R or L/R at several rhythms for 10 s never locks the defender and no combo passes 35% of max health; juggles stop at 3 air hits with COMBO END; damage scales 100/75/50/40%.
- Air: no floating (never above a plain jump, at any mashing rhythm); on-time follow-ups hang, late ones fall.
- Practice refill, knockout and revive; seeded bot fights reproduce exactly.
- Hit stop, remembered presses (no mashing through a combo's end, either side), longer dodge, air reach, burst, tech roll, counter hits, parry, perfect dodge, dodge-cancel, wall and floor bounces (one test each); combo trial progress logic; record/replay direction maths.
- Vex kit: strings and branches, routes A-E, skill cancels only on hit, Phase Step dash (direction, invulnerability, SP), Pulse Palm through armour, Overdrive (faster recovery, cheaper dodge, finisher); every roster character loads with valid clips and trials.
- Striker kit (Katana-style redesign): 4-hit light string, rising cut, cross slash, Q tap/hold, E razor spin, R sonic blade projectile (blockable), F blade storm, aerial pursuit, Iaido perfect cancels; combo routes 1, 2 and 4 tested with damage targets.

## Works (playtest only)
- Centred chase camera, crosshair, ArcheBlade-style HUD (armor/health/stamina), skill slots with cooldowns, sonic blade projectile, notes (PERFECT, COUNTER, PARRY, PERFECT DODGE, BREAK OUT, TECH, bounces), input display, frame advantage, record/replay, combo trials, character switching (F8 / F9), animation clips for every state and move on the Striker model (Universal Animation Library, CC0; code poses / box robot as fallback), sparks (blue = blocked, yellow = guard break).

## Godot 2D test (`godot/`, proved by `godot/tests/practice_test.gd`, 23 checks on Linux)
- The Rust rules run inside Godot 4.8: running, L L L L with four hits and a knockdown, get-up, Q launch, E juggle, cooldowns.
- Both fighters have sprites for every state and move in eight directions. Seen in screenshots only: fixed 40 degree camera, floor marks, bars, combo counter, off-screen marker.
- Not checked: a Windows build, keyboard and mouse by hand, the warning line for shots from off screen.
- Moves drawn with another move's pose for now: Striker air1, air2, cross_slash, rising_spin, razor_spin_air, sonic_blade_charged / _air, blade_storm; Vex v_heavy, v_body, v_air1, v_air2, v_axe, v_blade_air, v_overdrive, v_od_finisher.
- Missing compared with Bevy: gamepad, hitbox view, dummy recording, combo trials.

## Incomplete
- Vex: placeholder model (the library mannequin) and first-pick clips (heavy elbow, Arm Blade and Overdrive borrow sword clips without a sword); not playtested.
- All numbers provisional. Temporary model (licence to check); clip choices for skills are first picks; no strafe clips (strafing plays walk/jog); a few small mesh shards near the left hand in wide arm poses. No sound. Route 3 (Sonic conversion) untested.
- Practice hotkeys write sim data directly (fine locally; must become commands for netcode).

## Next (2D Godot version; handover of 2026-12-26)
Two versions sit side by side: the old 3D Bevy client (`crates/game`) and the new 2D one (`godot/`). Both use the same rules (`crates/sim`). New work goes into the Godot version. Agreed with the owner: serious pixel style, eight directions, 40 degree camera, edge markers plus a faint floor line for shots from off screen.

1. **First run on Windows** (steps in `godot/README.md`): build, play by hand, fix what breaks. Ask the owner about camera distance and feel.
2. **Give every move its own animation:** the borrowed ones are listed above; poses go in `tools/sprites/poses.py`, then `bake.py`. Vex's elbow also needs a clearer pose.
3. **Real 1v1:** rounds, timer, knockout, a bot that fights back, character select. (Suggested order: after 2; the owner has not confirmed.)
4. **Own looks for opponents:** today both sides share the same two fighters.
5. **Sound**, then gamepad and the missing practice tools (hitbox view, dummy recording, combo trials).
6. **More fighters** from the other galaxies in `docs/SPEC.md`.
7. **Online:** choose again before starting. The plan named lightyear, which is made for Bevy clients.

Needs the owner's OK first: CLAUDE.md, ARCHITECTURE.md and COMPATIBILITY.md still describe the 3D Bevy game; retire `crates/game` and the old models once the Godot version has caught up.
