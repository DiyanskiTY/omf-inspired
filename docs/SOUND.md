# Sound

What you hear and what it means. The whole fight has its sounds: swings, hits, skills and the moments between them (#115), and so have bodies: a cry when they are hit, steps, dashes, what is broken or lit in them (#116, toned down on the owner's word in #117 to #119; the voice of it is yours to choose, #120), and the stage and the tournament: the floor before it goes off and what it does to somebody, the horn, the ring of zone mode, who watches, the menu (#121, #122, #124), and **a piece of music for each painted stage** (#125). Last, all of it was measured together in whole fights from 1v1 to 5v5 (#126). The hit itself is the one the owner chose, **tight** (#115), after four rounds (#111 to #114). Only the owner can say what is good, because Claude can't hear. How it got here step by step is at the end.

**The feeling:** brutal and close. Heavy and deadly: every blow could be the last. **Nothing lingers:** it strikes and is gone (the owner's word, for every sound). They are here to destroy each other. Nobody speaks.

## How a blow is built
A swing, and then up to three sounds on the same tick, so a new fighter brings a body and a weapon, not a sound for every pair of fighters.

| layer | what it says | today |
|---|---|---|
| swing | somebody strikes, and with what | `swing_blade` (hisses), `swing_blunt`: starts 6 ticks before the blow, 9 for a big one, and is loudest on the tick before it. Miss, and it is all you hear. Somebody hit before they strike stops swinging. |
| what strikes | a blade or not | `strike_blade`, `strike_blunt` (fist, elbow, knee, foot, thrown body) |
| what is struck | whose body, and whether they still have armor | `body_steel` (Striker: hard plates, a loose rattle), `body_shell` (Vex: brighter, fine cracks); each as `plates` while there is armor and as `bare` after it |
| weight | how hard | `punch_light`, `_medium`, `_heavy`, `_crushing`: a short deep fall in pitch |

The size belongs to the move, not to the damage, which gets less and less in a long combo: in `godot/sounds/fighters/<robot>.json`, 0 light to 3 crushing, for every move. `blows` there says how often a move strikes if not once (0: a dash, no swing), `last` how heavy the last of those blows is: that of Blade Storm is crushing, the ones before are not. What a size does to the layers is in `godot/sounds/sizes.json`.

## Never to be mixed up
| | you hear |
|---|---|
| hit | strike, body, punch |
| blocked | one short hard clack, no punch: `block_blade`, `block_blunt` |
| guard broken | the heaviest blow, splinters, and a tone that falls: strike now. `guard_broken` |
| the last of the armor | the plates break, once, 4 ticks after the blow that took it (`BREAKS_AFTER`), because on the same tick the blow covered it (#126): `armor_gone_steel`, `armor_gone_shell`. After that the body sounds bare. Only in your own fight |
| on the floor | `fall_stone` or `fall_steel` (the Foundry), `soft` when tripped, `hard` when thrown by more than 7 m/s |
| counter hit | the hit, with a sharp dry snap on top: `hit_counter` |
| super armour | a dull clang that stops dead, no punch and no body: you hit them, and they go on. `hit_armored` |
| knocked out | the heaviest blow there is, in one piece, and the body giving up right after it: `knockout_steel`, `knockout_shell`. In your own fight every other blow steps back to a third within 4 ticks, stays there for 10 and comes back over 20; nothing is cut off |

## What a skill sounds like
On top of its swings, and only skills have it. `skills` in `godot/sounds/fighters/<robot>.json` says for each one which sound and how high: `starts` (on its first tick), `lets_go` (on the first tick that can hit), `last` (on top of its last blow, in your own fight). Hit out of it, or gone on into something else, and it sinks within 5 ticks.

| sound | whose | what it says |
|---|---|---|
| `skill_rise` | Striker Q, held lower | steel drawn upwards, loudest as the first cut lands |
| `skill_whirl` | Striker E, also in the air | the blade goes round and round |
| `skill_wave_small`, `_big` | Striker R; held | a hard push of air as the blade flies off |
| `skill_storm` | Striker F | draws breath for a fifth of a second, then breaks loose |
| `skill_slip` | Vex Q; F in Overdrive, lower | she is gone from where she was |
| `skill_slide` | Vex R, Q again, glowing R | blades slide out of her arms and lock |
| `skill_pulse` | Vex E; lower in both F and in F again | a short deep push out of her hand |
| `skill_overdrive` | Vex F, both | current runs up until the first fist lands |
| `hit_inside` | the second blow of her glowing E | something bursts inside them, no edge at all |
| `hit_joint` | the last blow of her glowing R and F | a joint snaps |

## The moments between
| | you hear |
|---|---|
| perfect dodge | a thin edge drawn past your ear: `perfect_dodge` |
| breaking out | a wall of air, as heavy as a crushing blow: `break_out`. It is yours too when it throws you off |
| tech roll | palm and plates slap the floor: `tech` |
| thrown against a wall | a wide dull slam: `wall_bounce` |
| spiked into the floor | the hard fall of that floor |
| perfect cancel of Striker | a tick so small that you feel it rather than hear it, only for who plays: `perfect_cancel` |

## A cry, seldom
Only somebody who is **hit** cries out, and only you and whoever you fight (#119): not with a heavy blow or a skill, not breaking out, not dying.

In two ways, and you choose on the page "Sound" (M), for both fighters at once (#120). Machine is what the game starts with.

| | when | machine | throat |
|---|---|---|---|
| `<way>_<who>_pain` | 3 ticks after the **first** hit of a combo | Striker: a motor that strains. Vex: current that jumps | Striker: a short dry grunt with a little steel in it. Vex: a short breath with metal in it |
| `<way>_<who>_agony` | 4 ticks after the **10th**, 20th, 30th ... hit | longer, and it slips or nearly fails | longer and hoarse |

- **Not often:** after a cry the same fighter is silent at first hits for 5 seconds (`RESTS`). Most combos in a real fight are over after a hit or two, so without that it came 17 times in 30 seconds of a 1v1. Now it is 7. A tenth hit never waits.
- Both ways follow the same rules and are equally loud (`check.py` measures it), so neither wins just by being louder.
- Faint: `CRIES` is 4 dB below the files, and Striker's are 6 dB below Vex's. Turn that number if it is too much or too little.
- A few ticks late on purpose: on the same tick the blow would cover it.
- None behind a guard or in super armour, and none if that blow knocks them out: a knockout is one sound. One swing on three: only the first cries out. A shock or a burn counts as a hit, as it does in the rules.
- How it got here: a throat of steel was "too weird and deep" (#117), "machine is better than throat", but everything together "too much" (#118), and without any the owner wanted it back "only when getting hit, not on skills or anything else" (#119). Then they wanted the throat too, as a choice (#120). It is the one of #117, higher and plainer than the first.

## Feet and dashes
| | you hear |
|---|---|
| step | very faint, and only from somebody who really walks: on the ground, faster than 2 m/s, for 15 ticks already. Then each foot on the tick it comes down in the picture: `step_<floor>_<body>`, every 16 ticks at full speed. Turning with the mouse, a small step aside, and the feet of a strike, a dash or getting up are silent |
| jump, landing | a push off; both feet at once, louder the further you fell: `jump_<body>`, `stomp_<floor>_<body>` |
| dash | one rush of air: `dash_<body>`. Then the hands or the back that touch the floor in that movement (`roll_<floor>`) |
| leap after a launch, roll on the floor | the same dash, a little higher; lower and quieter |
| holding a blow back | **nothing**, for every attack you can hold, whoever holds it ("its too much", #117) |
| slowed legs | every second step gives way: `limp` |
| jammed arms | sparks about twice a second: `fizzle` |
| whole again | a short click as it locks back in, only for who plays: `works_again` |
| Overdrive | a heartbeat every 48 ticks, every 28 in the last two seconds: `overdrive_beats`; then the power runs down: `power_ends`, not if F has used it up |
| the glow goes out unused | `glow_ends`, only for who plays |
| the flying blade | `blade_flies` as long as it flies, from where it is; the held one lower |

## The stage
Short signs, nothing that hums or howls (#121). `stage_sounds.gd`.

| | you hear |
|---|---|
| somebody gets it | `shock` (panels, core), `burn` (fire), `wire` (longer: they hang in it). On its tick, with the blows. You or whoever you fight in full; if it gets you both, the second 4 dB quieter. However many others it gets at once: one, 12 dB quieter. If it knocks them out, only the knockout |
| **warning** | `panel_warns`, `core_warns`, `fire_warns`: what glows is **under you or less than 1 m away**. Once, then never again for that glow. None in the last 15 ticks, when it would be too late. It comes from the side where the danger is |
| it goes off | `panel_goes`, `core_goes`, `fire_goes`: once, faint, only within 3 m, and only if it gets neither you nor whoever you fight, because then you hear that |
| as long as it is live, and when it goes out | nothing |

Somebody else's danger is theirs: you are not warned for them. Molten metal, ladles, machines and the wire by itself are silent, and there is no sound in the background: nobody asked for one, and it would be there all the time. That place belongs to the music.

## The tournament
| | you hear |
|---|---|
| "Fight" | `horn_fight`, short |
| a round is over | no horn: the crowd says it |
| the match is over | `horn_over`, 75 ticks after the last blow, when they have cheered. Longer and lower |
| zone mode: your team has the ring | `ring_ours`, two notes up; theirs `ring_theirs`, two notes down. Only when it changed hands and they held it for a second, or it would go to and fro with every step. Nobody has it: nothing |
| where the ring goes next | `ring_moves`, the same note twice, 5 seconds before |
| who watches | `crowd_orbit`: many voices, no word, the same in both painted stages (#124). **After every knockout** (#122), 20 ticks later, when the blow itself is over; one of others 5 dB quieter. At the end of a round always, 3 dB louder. Whoever goes down while they still cheer (a second) has had it, unless it is in your own fight and that one was not. Nobody watches in the two grey stages |

Horn and ring come from no direction. Practice has none of them, only the crowd. Points, the clock and the seconds before "Fight" are silent.

## The music
One finished piece in the background of each painted stage, chosen by the owner (#125). `stage_music.gd`.

| stage | piece | goes round |
|---|---|---|
| Orbit | "Demonic Overture" by Tom Feldmann, 114 beats a minute | its quiet opening once, then every 72 seconds |
| Foundry | "GIGA METAL" by Loyalty Freak Music, 140 beats a minute | its opening once, then every 144 seconds |
| Practice Bay, Step Yard | none | |

- **It simply goes on** for as long as you are in that stage: countdown, rounds, zone mode, practice, M and P. F3, other bots, Again or a new match don't start it anew. Choose another stage, and it sinks in 0.6 seconds while the other one begins.
- **From its end it goes back to where it is loud**, on the beat, not to the opening, so there is no hole in the middle of a fight.
- **It makes way** in your own fight: 5 dB for a heavy blow, 8 for a crushing one, 12 for a knockout, back again within a second (`FOR_A_BLOW`, `FOR_A_KNOCKOUT`). Its bass lies where the punch of a blow is. Light blows, blocks and what others do leave it alone.
- The slider starts at 70%, so there is room in both directions. There your heavy blows stand about 13 dB above everything with the music in it, a warning of the floor 9 or more.

## The menu
A light click for a button (`menu_press`), a duller one for going back (`menu_back`), a bolt for everything that starts a fight or practice (`menu_fight`). Going from one button to the next is silent.

## Who goes first
- What you do and what is done to you: always, at full loudness. What others do to each other: 12 dB quieter, a little duller, without the punch, and it fades after 9 ticks, or a 5v5 turns to mud. Only one punch at a time.
- When a blow of yours lands, the tails of all older ones sink, so each cut of a string stands on its own.
- An enemy who swings at you from up to 4.5 m is only 3 dB quieter than you: you can hear it coming, also from behind.
- **Threats:** a blade that comes at you is as loud as it gets. One between others is 12 dB quieter.
- Steps, dashes and landings of others only within 6 m, 7 to 8 dB quieter than yours. They never take a voice from anything else and are the first to give up theirs.
- One swing that hits three is one strike and one punch with three bodies, the second and third 4 dB quieter.
- At most 32 sounds at once. Yours take a voice from the others, never the other way round.
- You hear from where the fighter you watch stands, turned the way the camera looks: left on the screen is left in the ear.

## How long, how loud
Everything strikes and is gone; `check.py` holds every file to that. Gone means 30 dB down.

| | gone after | loudness of the whole blow |
|---|---|---|
| light, medium, heavy, crushing hit | 0.2, 0.2, 0.3, 0.4 s | -20, -17, -14, -11 dB |
| knockout | 0.6 s | -10 dB |
| skills by themselves | 0.1 to 0.35 s | -14 to -21 dB |
| counter, super armour, perfect dodge, tech | 0.05 to 0.15 s | -16 to -20 dB |
| breaking out, wall | 0.2 to 0.25 s | -12, -14 dB |
| cry at the first hit, at the tenth | 0.15, 0.3 s | -24, -21.5 dB (Striker 6 less) |
| step, landing | 0.06, 0.11 s | -42, -23.5 dB |
| dash, jump | 0.15, 0.12 s | -23, -26 dB |
| shock, burn, wire | 0.2, 0.2, 0.4 s | -16, -16, -15 dB |
| warnings | 0.1 to 0.2 s | -24 dB |
| panel, fire, core going off | 0.07, 0.14, 0.2 s | -29, -24.5, -20 dB |
| horn: "Fight", match | 0.4, 0.7 s | -24, -23.5 dB |
| ring | 0.3 s | -27 dB |
| crowd | 0.8 s | -23 dB |
| menu: a button, a fight | 0.04, 0.13 s | -30, -22 dB |
| music | never | -21 LUFS, at the 70% it starts with -27 |

No broken glass in anything, and hardly any room.

**How loud is up to you:** the menu (M) has a page "Sound" with a slider for everything, one for the fight (the floor, the horn and the ring with it), one for the crowd and one for the music, remembered from one start to the next in `user://settings.cfg` (`loudness.gd`). You hear a blow as you move the first two, a cheer with the third. The music plays anyway; in a grey stage you hear four seconds of it. Below them is the voice, machine or throat, remembered too; choose, and you hear it. At the bottom stands whose music it is. 100% is as loud as it was made; half the way is a quarter of the power, which sounds about half as loud.

**What a blow needs.** The first ones sounded "like you get hit with a mop". The owner named three games with the right weight: Bleeding Edge, Naraka: Bladepoint and ArcheBlade. We measured in videos of them how loud a blow is, in which range and for how long. Only numbers were taken; no sound of theirs was saved, copied or used.

| in decibels against the blow itself | those three | the first ones | ours now |
|---|---|---|---|
| edge (above 3500 Hz) as it lands | -1 to -9 | -15 to -24 | -5 to -7 |
| what is left after 0.12 s | -3 to -5 | -11 to -34 | -9 to -19 |
| the swing just before it | -6 to -10 | nothing | -4 to -8 |
| what differs between left and right | -10 to -15 | nothing | -13 to -19 |

It fades sooner than in those games, because the owner wants it to.

## Where sounds come from
`tools/sounds` makes every `.wav` in `godot/sounds`, the same files each time. Don't edit those by hand. The music is the exception: two finished pieces by other people, see `music.py` below.

```
py -3.13 tools/sounds/make.py
py -3.13 tools/sounds/check.py
godot --headless --path godot --import
```

- `raw/`: 60 recordings of real blows, swords and falling pieces, all CC0; who made them: [SOURCES.md](../tools/sounds/raw/SOURCES.md). We cut them up, pitch, filter and overdrive them and lay our own waves and noise underneath. New ones only after asking the owner.
- `synth.py`: waves, noise, struck metal, punches, filters. `mould` gives a blow its shape: how loud low, middle and edge are, and how slowly each of them fades. `LEAD` is 12 ms of silence before every sound, see below.
- `blows.py`: swings, hits, blocks, falls, knockouts. **Chosen by the owner: not a byte of them changes** without their word. The numbers at the top are the ones to turn if they ask: `LASTS` too long, `SPLINTERS` too bright, `HALL` too echoey, `LOUD` too loud. What you hear after the blow are recordings of falling metal and stone, not noise.
- `moments.py`: skills and everything between the blows.
- `bodies.py`: cries, steps, dashes, what is broken or lit. `HIS` is how much fainter Striker's cry is, in both voices.
- `stage.py`: what hurts in a stage, warnings, horn, ring, crowd, menu.
- `music.py`: cuts the two pieces so that they go round, makes them equally loud (`LOUD`) and writes them to `godot/sounds/music/` as `.ogg`, 6 MB together. Only needed when a piece is changed: `py -3.13 tools/sounds/music.py <folder with the originals>`. The originals are not in the repository; where to get them and what their licences ask: [ASSETS.md](ASSETS.md). It prints the second to which a piece goes back, which `stage_music.gd` has to know.
- `check.py` measures each file and whole blows, in a few seconds: nothing cut off, silent or late; each size louder, deeper and longer than the one below; a block without depth; the knockout loudest; nothing that lingers; enough left on small speakers; and that the end of each piece of music runs into the moment it goes back to, sample for sample. Also that breaking armor and a broken guard are not covered by their own blow.
- `balance.py` records whole fights of the real game and says what you hear in them, see below.
- `draw.py`: a picture of a sound, and how loud it is. That is how Claude "listens".

Several files `name_1.wav`, `name_2.wav`, `name_3.wav` are takes of one sound: the same one never comes twice in a row.

## Hear what a fight sounds like
```
godot --headless --path godot -s res://tests/listen.gd -- "lmb lmb lmb lmb 90 rmb"
godot --headless --path godot -s res://tests/listen.gd -- --fight=5
godot --headless --path godot -s res://tests/listen.gd -- --fight=3 --arena=foundry --mode=zone
```
Saves the mixed sound of the real game as a `.wav` in `target/listen/`, without playing it aloud. Options are at the top of the file.

## What you hear of a whole fight
```
py -3.13 tools/sounds/balance.py
py -3.13 tools/sounds/balance.py orbit_5 zone_foundry_3
```
Nine fights between bots and you, 1v1 to 5v5, both painted stages, rounds and zone mode, in about four minutes; or only those you name. Every kind of sound is recorded by itself, and for each single one it counts how much of it lies at least 3 dB above everything else at that moment and in that range of pitch. Less than a fifth, and it is **covered**: played, but nobody will notice it. Run it after a new fighter, stage or piece of music. It needs the PC for itself, because sound runs by the clock.

How it stands (#126), 18 fights. The lines about swings at you, steps and the slider come from nine others, recorded just before the last change, which has nothing to do with them:

| | covered |
|---|---|
| your blows and the blows on you | 2 of 851 |
| your swings, your skills | 10 of 606, 4 of 136 |
| knockout, block, fall, warning, horn, ring, crowd | 4 of 446 |
| the last of the armor | 10 of 41; 17 of 24 before #126 |
| a cry | 16 of 155; Striker's more often than Vex's, because his is fainter on the owner's word |
| an enemy's swing at you | 12 of 100 |
| your own steps | 4 of 10 on stone, 6 of 10 on steel, by the music; 2 and 3 of 10 without it |
| what others do to each other | about two thirds of their blows: meant to give way |

A 5v5 is as loud as a 1v1: all fights lie between -21.7 and -19.6 LUFS. Together the sounds want to go over the limit of -1 dB for at most 0.2% of the time, so the limiter hardly ever works. **The music at 100%** covers no more of your blows than at 70, but every fifth swing at you (every eighth at 70) and most of your steps (6 of 10 on stone, 9 on steel). So 70% stays the start.

## In the game
- `godot/scripts/fight_sounds.gd`: what a swing, a blow, a skill, a fall or a knockout sounds like. `FLOORS` and `CROWDS` say what each stage is made of and who watches there. Decides nothing, like the effects.
- `godot/scripts/body_sounds.gd`: the part of it for cries, steps, dashes, what is broken or lit, and the flying blade. A step comes from the picture: `feet.gd` says when a foot comes down. `STEPS` there is how faint they are.
- `godot/scripts/stage_sounds.gd`: the floor, the horn, the ring, who watches. It is asked once a tick with what `SimHost` says of them. The numbers to turn are at its top: `WARNED_WITHIN`, `HEARD_WITHIN`, `CHEER_AFTER`, `CHEERS_FOR`, `HOLDS`.
- `godot/scripts/stage_music.gd`: which stage has which piece (`IN_STAGE`), to where it goes back, who made it, how it makes way.
- `godot/scripts/match_menu.gd`: the clicks (`CLICKS`).
- `godot/scripts/sound_desk.gd`: voices, who goes first, what fades, how the rest steps back for a knockout.
- `godot/scripts/loudness.gd`: the sliders, the voice, and the file that remembers them. Another voice is one more line in `VOICES` and its recipes.
- `godot/default_bus_layout.tres`: `Blows`, `Bodies`, `Stage` and `Knockout` go to `Fight`, and that, `Crowd`, `Music` and `Menu` to `Master`, which has a limiter at -1 dB. Each slider has a bus that nothing else touches (`Master`, `Fight`, `Crowd`, `Music`).
- `godot/tests/sound_test.gd` for blows, `body_sound_test.gd` for bodies, `stage_sound_test.gd` for stages, horn, crowd and menu, `music_test.gd` for the music: the right sound on the right tick, once; nothing left over from the last match.

Learned while building it: **Godot fades every sound in over its first 512 samples (12 ms)**, which took up to 7 dB off the very first instant of a hit; since #115 every file begins with 12 ms of silence, so nothing of the blow is lost, and that is less than one picture. Never cut a voice off, let it sink (`end` in `sound_desk.gd`). Godot puts a silent `AudioStreamPlayer3D` to sleep, and then it starts a tick late, so the layers of a blow came apart; the desk keeps them awake. `max_db` cuts loudness off after `volume_db`, so somebody close by is never quieter unless both are set. Sounds are imported without compression. **A sound can be covered as well as too faint** (#122): the cheer of the Foundry began on the tick of the knockout, was made of dull knocks like the knockout itself and over before that was. Nobody heard it, and every test was green. So `check.py` now measures it against what is left of the blow, and `listen.gd --without=crowd` records the same fight without it, to compare.

## A new fighter
Write `godot/sounds/fighters/<id>.json`: a body, the size of each move, which ones strike more than once, and what each skill sounds like by itself; also `voice`, whose cry they have (four recipes in `bodies.py`, two for each way; without it they are silent), and in `touches` what of them meets the floor in a dodge or a roll, as `[tick, "step" or "stomp" or "roll"]`. Steel or shell, if one fits; else a recipe of its own in `blows.py` (`body_...` in four files, `armor_gone_...`, `knockout_...`). Without a file they sound like steel, and `sound_test.gd` says what is missing. For later: humans cloth, flesh and bone; beasts thick hide and a deep chest; aliens shell or glass that rings wrong. A grappler who smashes somebody into the floor gets the largest size of a fall.

## A new stage
Is its floor not of stone? Add it to `FLOORS` in `fight_sounds.gd`, and a new floor to `fall` in `blows.py`. Does somebody watch? Then a line in `CROWDS` there with `crowd_orbit`, the cheer the owner likes; without it nobody cheers. A cheer of its own only if they ask for one: the two made for the Foundry were not heard (#122) and then sounded weird (#124). Music: a piece of its own, or silence. The owner chooses it from links they have heard; then a line each in `PIECES` of `music.py` and in `PIECES` and `IN_STAGE` of `stage_music.gd`, and one in [ASSETS.md](ASSETS.md). What glows before it hurts needs `<name>_warns` and `<name>_goes` there, and a place in `stage_sounds.gd` that says how far you are from it.

## Step by step
The owner plays each step before the next one starts.
1. Choose the hit: **done**, tight (#115).
2. **The whole fight in it:** skills, counter, perfect dodge, breaking out, bounces, super armour; a page "Sound" in the menu with sliders that are remembered (built, no word from the owner yet).
3. **Bodies and movement:** a cry when hit, steps, dashes, glow and Overdrive (built). Toned down after playing: no sound for charging, steps very faint and only when walking (#117), no voice but a faint cry at the first and every tenth hit (#118, #119), machine or throat as you choose (#120).
4. **Stages and warnings:** what the floor and the wire do, warnings, the horn, the ring, the crowd, the menu (built, #121). After playing: a cheer after every knockout, a calmer horn (#122), and the crowd of Orbit in the Foundry too (#124).
5. **Music:** a full piece in the background of each painted stage, two free ones the owner chose (built, #125, no word from the owner yet). It took the place of the war drums, which were built (#123) and taken out again (#124).
6. **Balance:** whole fights measured, 1v1 to 5v5 (done, #126). Only one thing had to change: the last of the armor breaks a moment later. What the numbers can't say, whether it is fun to listen to, is the owner's to hear.
