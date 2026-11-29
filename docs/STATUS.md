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

## Incomplete
- Vex: placeholder model (the library mannequin) and first-pick clips (heavy elbow, Arm Blade and Overdrive borrow sword clips without a sword); not playtested.
- All numbers provisional. Temporary model (licence to check); clip choices for skills are first picks; no strafe clips (strafing plays walk/jog); a few small mesh shards near the left hand in wide arm poses. No sound. Route 3 (Sonic conversion) untested.
- Practice hotkeys write sim data directly (fine locally; must become commands for netcode).

## Next three tasks
1. Playtest; tune feel (speeds, chain windows, stun).
2. Playtest Vex; 1v1 vs bot (rounds, AI).
3. Tune clip choices per move after playtest; strafe / backpedal clips (library Pro, or make them).
