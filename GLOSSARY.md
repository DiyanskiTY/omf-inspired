# Arena fighter

The words this project uses for its fights. One word per thing, in talk, docs, code and tests.

## Language

### Who fights

**Fighter**:
One participant in a match, whoever controls it.
_Avoid_: player, character, player1

**Robot**:
The kit a fighter plays with: stats and moves. The word stays even for fighters that are not robots.
_Avoid_: class, hero, champion

**Slot**:
A fighter's fixed number in the match, 0 to 9. It settles every "who goes first".
_Avoid_: player number, id

**Team**:
The side a fighter is on. Everyone not on yours is an enemy.
_Avoid_: faction

**Galaxy**:
The people a fighter comes from in the story: look and theme, no rules.
_Avoid_: race, team

**Archetype**:
Tank, Zoner or Rushdown. Sets health, armor and damage.
_Avoid_: class, role

**Bot**:
A fighter steered by the computer. A **dummy** is a bot in practice.
_Avoid_: AI, NPC, CPU

### A match

**Match**:
A fight between teams that somebody can win: in rounds, over when a team has won 3, or in zone mode, over at 60 points. Practice is not a match.
_Avoid_: game, battle

**Round**:
From "Round 1" on the screen until only one team is standing or the time is up.
_Avoid_: set, stage

**Out**:
Knocked out in a match: no part in it until the next round, in zone mode for 5 seconds.
_Avoid_: dead, eliminated

**Arena**:
Where a fight takes place. On the screen it is called "Stage", because that is what players say.
_Avoid_: map, level

**Outline**:
The shape of an arena seen from above: a square, or an even shape with a number of sides.
_Avoid_: footprint, layout

**Part**:
A piece of an arena's floor that is higher or lower than the rest, such as a platform or a pit.
_Avoid_: level, layer, zone

**Step**:
The side of a part, too high to walk up. From below it stops you like a wall, from above you go over its edge.
_Avoid_: ledge, cliff

**Stairs**:
The way up to a part on foot. Even slopes in the rules, drawn as steps.
_Avoid_: ramp, slope

**Wire**:
The live one on the walls of an arena. Whoever bounces off a wall that has it hangs there for a moment and takes more damage.
_Avoid_: fence, rope

**Panel**:
Seven hexagons of the floor that glow and then shock whoever stands on them.
_Avoid_: trap, tile (that is one hexagon)

**Core**:
The disc in the middle of an arena that charges and then shocks whoever is on it.
_Avoid_: middle, centre, inner ring

**Fire**:
The ring in the floor of the Foundry that burns one arc at a time. It glows first, and the stairs never burn.
_Avoid_: lava, flames (that is only what you see)

**Arc**:
One of the four pieces of the fire, between two stairs.
_Avoid_: quarter, segment

**Ladle**:
What hangs behind the wall of the Foundry and pours when the arc in front of it is next. Looks only.
_Avoid_: bucket, pot

**Shocked**:
Hit by the wire, a panel or the core.
_Avoid_: electrocuted, stunned (that comes from strikes too)

**Burned**:
Hit by the fire.
_Avoid_: shocked, on fire

**Draw**:
A round nobody won, so both teams get it, or a match both teams end with the same number of rounds or points.
_Avoid_: tie, double KO

**Mode**:
How a match is won: Rounds or Zone.
_Avoid_: game type, rule set

**Zone**:
The mode in which a place on the floor counts.
_Avoid_: capture the point, king of the hill

**Ring**:
The place that counts in zone mode. To **hold** it is to have more fighters in it than any other team.
_Avoid_: zone (that is the mode), point, circle

**Place**:
One of the five spots of an arena where the ring can be, each with a name you can say: "Moon".
_Avoid_: point, location

**Point**:
One second of holding the ring.
_Avoid_: score (that is all of them), tick

**Safe**:
Just back in zone mode: nothing can hit you until you strike, step into the ring, or 2 seconds are over.
_Avoid_: invulnerable (that is a dodge or getting up), spawn protection

### Time

**Tick**:
One step of the rules, 1/60 of a second. All timing is counted in ticks.
_Avoid_: frame (a frame is one picture on screen, or a position inside a move: "frame 7 of slash1")

**Startup, active, recovery**:
The three parts of a move: before it can hit, while it can hit, and until the fighter is free again.
_Avoid_: windup, hit frames, cooldown

**Chain window**:
From when on a move can flow into the next one of its string.
_Avoid_: combo window

**Hit stop**:
The short freeze of both fighters when a hit lands.
_Avoid_: lag, slow motion

### Attacks

**Move**:
Anything with startup, active and recovery, from a jab to an ultimate.
_Avoid_: ability, animation

**String**:
Moves that follow each other by pressing on, such as L L R. It exists whether or not it hits.
_Avoid_: combo, chain

**Combo**:
Hits the enemy could not escape between.
_Avoid_: string

**Route**:
A planned combo with a name, such as L L Q, Shift, air L.
_Avoid_: bnb, sequence

**Skill**:
One of the four moves on Q E R F, with a cooldown.
_Avoid_: ability, spell

**Glow**:
The seconds after one of Vex's skills in which her hair burns and her next skill is empowered.
_Avoid_: charge, buff, Overdrive (that is F)

**Empowered**:
The version of a skill that comes out while she glows, and puts the glow out.
_Avoid_: enhanced, EX, charged

**Inside**:
What Vex's glowing E hits: the armor bar does not protect the health behind it, both lose the full damage.
_Avoid_: true damage, penetration, armour break (super armour is something else)

**Slowed legs**:
What the second, low cut of Vex's glowing R does: they walk slower for 2 seconds, everything else stays as fast.
_Avoid_: slow (as a noun), root, cripple, debuff

**Jammed arms**:
What the second fist of Vex's glowing F does: no skills for 3 seconds, everything else works.
_Avoid_: silence, disarm, debuff

**Thrown body**:
Somebody kicked away by Vex's F in Overdrive: until they land, their body knocks down everybody of their team it touches.
_Avoid_: projectile (that is a flying blade), ragdoll

**Ultimate**:
The skill on F: strongest, longest cooldown, no meter.
_Avoid_: super

**Power attack**:
Holding the heavy button until it is full. Breaks guard. Striker's has super armour, Vex's reaching palm has not.
_Avoid_: charge attack

**Super armour**:
Taking damage without being interrupted.
_Avoid_: armor

**Armor**:
The blue bar that takes damage before health and does not come back.
_Avoid_: shield, super armour

**Stamina (SP)**:
The yellow bar, spent on dodging, blocking and a few moves.
_Avoid_: energy, mana, rage (removed)

### Being hit

**Stun**:
Unable to act after a hit, on the feet.
_Avoid_: stagger

**Launch**:
Sent into the air, where more hits can follow.
_Avoid_: knock-up

**Juggle**:
Hitting an enemy who is in the air.
_Avoid_: air combo

**Floaty**:
A launch after which the enemy hangs in the air for longer.
_Avoid_: hang (that is the attacker staying up)

**Knockdown**:
Flat on the floor. Getting up can't be hit.
_Avoid_: knockout

**Knocked out**:
No health left.
_Avoid_: dead, killed

### Defending and answering

**Perfect dodge**:
Dodging just before the hit.
_Avoid_: witch time

**Burst**:
Breaking out of a combo you are caught in. On screen: "Break out".
_Avoid_: escape

**Tech roll**:
Dodging away on landing instead of lying down. Vex rolls, Striker dashes.
_Avoid_: recovery

**Floor roll**:
Rolling away while knocked down, for free; along the wall if one is right behind you.
_Avoid_: tech roll (that is on landing), wake-up roll

**Counter hit**:
Hitting an enemy in the startup of their own attack.
_Avoid_: punish

**Pursuit**:
The dash after an enemy you just launched.
_Avoid_: chase, homing dash

**Combo follow**:
An option (T, off at the start): in a combo your attacks turn to the enemy you are hitting, wherever you look.
_Avoid_: aim help (the old, smaller one), lock-on, magnetism (removed)

**Arc**:
How far a swing also hits to each side, in degrees.
_Avoid_: cone

### Sound

**Swing**:
What you hear of a strike before it lands, or when it misses.
_Avoid_: whoosh, swoosh

**Strike, body, punch**:
The three layers of a blow you hear: what strikes, what is struck, how heavy it is.
_Avoid_: impact, thump

**Moment**:
What you hear that is no blow: a perfect dodge, breaking out, a tech roll, a bounce.
_Avoid_: event (that is what the rules report)

**Cry**:
The short sound a fighter makes when hit, at the first and every tenth hit of a combo. Never a word. There are two **voices** to choose from, machine and throat.
_Avoid_: voice line, grunt, shout

**Footfall**:
A foot that comes down, and the sound of it.
_Avoid_: footstep sound

**Warning**:
The short sign you hear once when something that glows is under you or a step away, before it hurts.
_Avoid_: alarm, siren

**Horn**:
The signal of the tournament: "Fight" and the end of a match.
_Avoid_: announcer, bell

**Cheer**:
What those who watch let out after every knockout and at the end of a round.
_Avoid_: applause

**Music**:
The piece that goes round in the background of a stage.
_Avoid_: theme, soundtrack, loop

**Covered**:
Played, but not noticed, because something else is louder at that moment and in that range of pitch.
_Avoid_: masked, drowned

**Take**:
One of several recordings or files of the same sound.
_Avoid_: variant, variation
