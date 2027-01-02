# Game overview

What the game is, for anyone who opens the project for the first time. Exact rules and numbers are in [SPEC.md](SPEC.md), looks in [ART.md](ART.md) and [MOVES.md](MOVES.md), the order of work in [ROADMAP.md](ROADMAP.md).

Marks: **decided** = the owner said so (number in [DECISIONS.md](DECISIONS.md)). **Built** = playable today. **Open** = not decided, listed at the bottom. Nothing here is a promise beyond that.

## In short
A 3D arena fighter for 1v1 up to 5v5, seen from a raised camera behind your fighter. You aim with the mouse and fight with strings, launchers, guard, dodge and four skills. Fighters from different galaxies meet in a tournament. The feel comes from two old games, One Must Fall: Battlegrounds (robots, arenas) and ArcheBlade (aimed melee with strings). All moves, names, art and code are our own.

## What it should feel like
Read from the owner's decisions so far. To be corrected by them, not by us.

1. **You decide where you hit.** The fighter faces your aim. No lock-on, and getting hit never turns you (#23, #53). A swing hits everyone it passes through in front of you, wide enough that a combo holds with an aim that is only roughly right, so it is about the buttons (#76, #78). Whoever wants more help can switch on that attacks stay on the enemy of the combo.
2. **Quick and readable.** Attacks come out fast, but a string has a rhythm you can see and answer (#33). Hit stop is short (#30).
3. **Everyone gets out.** No infinite combos, ever (tested). Mashing wins nothing, on either side (#30).
4. **Skill pays.** Varied routes beat loops (#35), a perfect dodge turns the fight, and good timing speeds up the next move (#24, #29).
5. **Fights are short.** About three full combos beat even a tank (#22).
6. **You see what comes at you.** Raised camera, arrows for enemies off screen, hazards dimmer than attacks (#53).

## Setting (decided, #11)
A tournament between galaxies. Each galaxy is a faction with its own look and fighters: robots, humans, animal-like creatures, alien humanoids. All share the same rules and controls and differ in moves, stats and skills. Story, names of galaxies and hosts are open.

## A fight
- **Moment to moment:** move and aim, open with a string or a skill, launch, follow with Shift, finish with a skill. Or wait, block, dodge, and punish.
- **Triangle:** guard beats normal attacks from the front but you can't walk while guarding or charging, the power attack beats guard, a timed dodge beats everything.
- **Resources:** health, armor in front of it (does not come back), stamina for dodge and guard, a cooldown per skill. No ultimate meter (#25).
- **Counterplay:** burst out of a combo and knock them down (#80), strike after the last cut of a blocked string or after a dodge, roll on landing or off the floor (#81), hit someone in their wind-up. No parry (#79).

## Fighters
| fighter | who | class | plays like | state |
|---|---|---|---|---|
| **Striker** | quick, agile robot with a katana | Rushdown | long strings, launchers, chasing in the air, a sword wave for range | playable, drawn in 3D |
| **Vex** | female combat robot, unarmed until her arm blade comes out | Rushdown | jabs and branches, a long palm that breaks guard, dashes through attacks and out of that into anything, a glow that makes the next skill stronger, short power-up | playable; all drawn in 3D |

Classes set health, armor and damage: **Tank** (1950 / 1300, 0.9x), **Zoner** (1650 / 850, 1.0x), **Rushdown** (1550 / 900, 1.05x) (#21). No tank or zoner exists yet, which makes them the natural next fighters.

## Modes
| mode | state |
|---|---|
| Practice: a dummy with six behaviours, bars refill in the 2D version | built |
| You against 0 to 9 bots that fight back with strings and skills; anybody's health can be locked | built, as a test |
| Match in rounds, 1v1 to 5v5, you and bots against bots: knocked out = out for the round, first to 3 rounds (#95) | built |
| Zone, 1v1 to 5v5: the team with more fighters in a ring scores, the ring moves, knocked out = back after 5 seconds (#108) | built, plain |
| Deathmatch | wanted by the owner, no rules yet |
| Online, one player per screen | wanted, later; the rules are built for it (same input = same fight) |

## Arenas
Always closed all round, with walls that a launched fighter bounces off. The 3D game is played in **Orbit**, flat, eight sides, 37 m across (#99, #107), the home of the aliens: dark stone and bronze round a ring of glass, a sign for each direction, spectators all round, stars below, a planet beside it (#72, #102). The second one is the **Foundry**, the home of the robots (#105, #106): small, round, 30 m across, with a pit 16 m wide and 0.9 m deep in the middle and four stairs, in a hall where metal is poured. Drawn as drafts, not built: a rooftop at night (humans), a moon temple (animal-like creatures). The owner wants arenas with hazards. Orbit has three: an electric wire on the walls that shocks whoever is thrown into it, panels in the floor that glow and then shock everybody on them (#97), and a core in the middle that does the same on a larger scale (#101). In the Foundry fire comes out of the ring between its two levels, one arc at a time; you get round it by the stairs, over it with a good jump, or through it with a dodge. Tall things inside block the camera, so floor and moving hazards fit best. The menu lets you choose where you fight (#103); besides these two there are two plain grey ones, the small Practice Bay and Step Yard, where steps, stairs, a platform and a pit are tried out (#104). **Next (#100):** the moon temple, large with a platform in the middle, and the rooftop, long with one half higher.

## Look and sound
Serious pixel art on real 3D figures, not cartoonish (#48, #53). See [ART.md](ART.md). Sound (#111): heavy, deadly and close, nothing lingers, nobody speaks. A full piece of industrial metal goes round in the background of each painted stage (#125). The fight itself: swings, hits, skills, blocks, falls, bounces and knockouts, sharp and short (#113 to #115), and bodies: a faint cry at the first and every tenth hit of a combo (machine or throat, chosen in the menu, #120), dashes, very faint steps, what is broken or lit in them (#116 to #119), and the stage: a short warning when the floor under you is about to go off, a short horn, a crowd that cheers after every knockout, clicks in the menu (#121, #122): [SOUND.md](SOUND.md).

## What it is not
- No copy: nothing from the original games, not their files, names, art, sounds or code (#9, clean-room rule).
- No forced lock-on, no split-screen (#53).
- Not a 2D game any more: that version stays only until 3D has caught up (#53).

## Open questions
Suggested answers in brackets. Nothing is built on them before the owner answers.

1. Hazards of the later arenas? (Moon temple: light from the guardians' eyes sweeps the floor; Rooftop: a train rushes past one long side)
2. The next fighter: tank or zoner first, from which galaxy? (a tank, animal-like, to be as different from both as possible)
3. Grabs or throws? Sprint? (a grab for the tank only, no sprint)
4. The game's real name. "omf-inspired" is only the folder (#6).

Answered with #108: who scores (more fighters in the ring, not only whoever is alone in it), how long you are out in zone mode (5 seconds), rounds there (none).

Answered with #95: rounds (first to 3, 90 seconds, the last team standing), friendly fire (off), what a knocked out player sees (a teammate who still fights).
