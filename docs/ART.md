# Look

How the game is drawn and what every new picture, figure and effect has to follow. What each move looks like: [MOVES.md](MOVES.md).

## Style (decided, DECISIONS #48, #51, #53, #55)
- Serious pixel art on real 3D figures. Not cute, not cartoonish, no oversized heads.
- Everything is ours. References are for the feeling only: no traced, copied or converted pictures, models or clips from other games.
- The game is drawn at 960 x 540 and scaled up, so one drawn pixel stays one clear square. Thin lines and small text disappear: check at real size.

## Figures
- Each material has **six flat tones** and no smooth shading. The light always comes from the **upper left of the screen**, whichever way the camera looks. Outline: one pixel.
- Two palettes per fighter, one per team. The blade streaks change with them.

| | your side | other side | streaks |
|---|---|---|---|
| Striker | black hat, pale coat, red scarf and belt | rust hat and coat, blue-grey scarf and belt | pale blue / orange |
| Vex | teal silk, white and gold arms and legs, copper hair | crimson silk, pale hair | amber / red |

- **Striker** is a killer without a face: wide black hat with one sword cut through it, two burning eyes in the dark, scarf over the mouth, long pale coat, and on its back one red stroke for every kill. Hard, angular plates, nothing round or cute.
- **Vex** is a combat robot with a human face: slim, cool, deadly. Narrow amber eyes, high cheekbones, full lips, a small chin and a short neck. Sleeveless teal tunic with two long panels and a sash, white and gold mechanical arms, hands and lower legs, long loose copper hair that stays loose. The feeling of Alita, not her design.
- What Striker wears has to work in every pose. The hat sits on its own joint: a pose can tip it with `hat=(degrees, ahead, up)`. On his back it slips over his face, in E, F and hold Q it nods so arms and sword pass over the brim.
- Plates that belong together overlap a little. A gap, however fine, shows as dark dots from the game's distance.
- About 2.2 m tall, feet on the origin. Today's size, as a guide: Striker has 13,000 triangles, 93 bones, 43 clips, 3.9 MB. Vex has 35,000 triangles, 156 bones, 45 clips, 10 MB. Ten Strikers dodging and attacking at once run at about 365 pictures a second on the owner's PC, ten Vexes at about 268 (`godot/tests/speed.gd`); the swinging cloth costs a good part of it. Weaker PCs are not tested.

## Movement
1. You see your fighter from behind and above. A swing has to leave the body's outline: to the side, over the head, or in a ring.
2. Each move of a string starts where the last one ended and goes another way.
3. Big moves look big before they hit. Quick ones have almost no wind-up.
4. Feet that stand don't slide.
5. The body goes hips first: hips about 1.5 ticks ahead of the sword hand, chest in between, free arm and head behind. The hand and the blade stay on their ticks.
6. Nothing stops dead: after a cut the weight sinks and blade and hips drift on. No body turns more than 50 degrees a tick, or the eye loses it; the blade may go round faster than the body.
7. One clip flows into the next: every bone carries on the way it was moving for a moment.
8. Coat, scarf, panels and long hair swing by themselves after the body and come back to where they are drawn. No leg goes through cloth: Striker's coat falls beside a leg that steps forward and lies over one that goes back (`coat_tails` in `striker_look.py`; how it swings: `SWING` there). What he wears on his belt lies on top of the coat, which passes under it (`under_the_sheath`). A lifted leg takes Vex's panels along; `drape=0` in a pose keeps the back one down when it would hide a kick. `fan` (0 to 1) lets her hair fly out from the crown instead of hanging, for a fall and lying on the floor.
9. Knees bend the way knees do, ahead of the hips or up, never towards the back (30 degrees at most). A hand that strikes is a fist long enough to be seen: closed before the hit, held for about 12 ticks, then opened slowly (`Lo`, `Ro`; `last` lets it finish in the stance).
10. Nobody hangs in the air: who isn't flying is held up by a hand, foot, knee or back on the floor under them, and who flies goes up and comes down in an arc.
11. A clip is exactly as long as its move, and the blow lands on the ticks that hit. Looks follow the rules, never the other way round. Being stunned or down lasts longer or shorter each time: the start and the end of such a clip (`FIT` in `striker_hurt.py` and `vex_hurt.py`) keep their speed, the middle stretches.

## Reading the fight
- Fighters and attacks are the brightest things on screen, the arena is dark and calm, hazards sit in between: brighter than the floor, dimmer than attacks.
- Your side is blue, the enemy red. Never colour alone: rings, arrows or shapes say it too.
- Each kind of hit has its own shape, so colour is never the only sign. They are drawn over the fighters, or your own back would hide them, and are thin or have a hole, so they never cover who is hit.

| you see | it means |
|---|---|
| a line of light along the cut, yellow | a blade hit; a second line across it: heavy; longer and orange-red: counter hit; very long: knocked out |
| a star with a hole, yellow | a fist, elbow, knee or foot hit |
| a ring round the enemy, with rays and sparks flying away behind them | the second blow of Vex's glowing E: it went off inside them |
| SLOWED over somebody, and sparks from the knees, left and right by turns | the low cut of Vex's glowing R: they walk slower as long as you see it |
| JAMMED over somebody, and sparks from the shoulders, left and right by turns | Vex's glowing F: they can't use skills as long as you see it. On you, your four skill keys turn red and count down |
| somebody flying in a bundle of streaks, with dust below | thrown by Vex's F in Overdrive: the body knocks down their team. A star where it hits one |
| a blue hexagon | blocked |
| blue splinters | guard broken |
| steel splinters | the armour took it; many at once: the armour is gone |
| yellow hexagons that fill up from the inside | a panel in the floor: when they are full it shocks |
| the same in dark blue with a white rim and lightning | it shocks now |
| SHOCKED, somebody all pale blue with their arms wide, lightning over them | the wire or a panel has them; they can't act |
| cracks and dust on the floor | knocked down, or bounced off the floor |
| a ring on the floor, blue or orange | somebody breaks out; it is as wide as it pushes |
| a crescent with light on the floor below it | a flying blade; yours is blue, the enemy's orange. A charged one stands upright |

- Whether a move counts as fist or blade comes from its drawing: `export.py` writes `blunt` next to the streaks.
- **Bars:** yours are the large ones bottom left, and there is none above your head, because it covered the enemy in front of you. The enemy you fight has a large one top right. Small bars above the others push apart, and a thin line leads back to the owner; enemies' have red pointed ends, the one you fight a pale frame. What a combo takes stays as a thin pale line until it is over: only what is left fills the whole height. Below a quarter your own health blinks.
- **Words and numbers:** what you have to catch in a fight (COUNTER, hits, damage, seconds until a skill is ready) is at least 16 points high, 8 is for things you read in peace. Words stand above an enemy's bar, yours below your feet. Bars, words, arrows and the combo counter never cover each other, never leave the screen and never get under the panels in the corners. Text over the arena gets a dark panel.
- The blade leaves a bright streak and behind it a wide, faint arc that fades over 12 ticks.
- Vex's streaks start at whatever strikes: fist, elbow, knee, foot or the blade out of her arm. Straight blows leave a thin line (`bare` starts it behind the fist, so the fist itself shows), turning ones a wide arc, both palms a ring that opens in 12 ticks. While she holds R, gold light creeps up her right arm from the palm to the shoulder (`LIGHTS_UP` in `export.py`, `charge` in the shaders). While super armour holds, her lights and the line round her armour burn; cloth and hair keep their dark line. In F the light runs up both arms (`arms`). All through Overdrive the lights burn at 60%, and the lower half of her hair glows in four steps towards the tips (`power` in `figure.gdshader`, `STRAND` in `rig.py`). Every other skill lights the hair too, for as long as the rules say (`glow` from the bridge; `kindles` is the tick on which it starts to show), but not the lights: those mean armour or Overdrive.
- Spins, dashes, Q and F, and everything Vex does in Overdrive, leave see-through copies of the fighter in the team colour: up to three behind your own, one faint one behind the others. They are never drawn over a fighter.
- Flashing: no large flash more than three times a second. Shake stays small and gets a switch when there is a settings menu.
- HUD font: Silkscreen (free licence, see [ASSETS.md](ASSETS.md)).

## Arenas
Orbit (#72) is the first; what goes for it goes for the next ones.
- From our camera four fifths of the picture is floor, and over the far wall only a strip just below the horizon shows. So the floor gets most of the work, what is outside lies low or is very big, and holding V shows the sky.
- Flat tones like the fighters, six per material. The floor stays dark: about 39 of 255 on average, nothing on it brighter than 60%. Light blue, red and orange belong to the teams and the attacks; Orbit has dark bronze and a dim violet, its planet is green.
- Nothing stands inside, and nothing outside may come between the camera and the fight. The camera gets as far as 16 m behind a wall.
- What glows is one plain colour, without a halo.
- What hurts may be yellow and electric blue (#97), and says it by shape as well: hexagons that fill, jagged lines. It stays darker than a hit, only its rim is as bright, and its lightning crawls instead of jumping, so no large area flashes.
- See-through things on the floor need an order (`render_priority`): stars, glass, then what lies on it, or a panel vanishes over the panes.

```
tools/arenas/orbit.py          paints the floor, its lights and the wall into godot/arenas
godot/arenas/*.gdshader        sky, planet, glass
godot/scripts/orbit_arena.gd   builds the rest
```
The painter takes half a minute and reads the size from `assets/arenas/orbit.ron`. Another size: change it there, paint, then run the import as for a figure. The 3D test fails when the floor was painted for another size.

The floor has about 68 pixels a metre, one for each pixel on the screen where your fighter stands. It is packed for the graphics card and smoothed in the distance: with hard pixels the far floor flickered half as much again while you walk.

## How a figure is made
```
tools/sprites/striker_look.py     his shape and colours (joints: rig.py, angular plates: hulls.py)
tools/sprites/striker_moves.py    poses at ticks after the press
tools/sprites/striker_hurt.py     the same for guard, hits, falling down, getting up, rolling away
        | python tools/figures/export.py striker   (coat and scarf as one piece of cloth: sheets.py)
godot/figures/striker.glb, .json  model, clips, colours, blade trails, and how Godot has to import it
        | godot --headless --path godot --import
the game
```
One drawing, no hand-made models. The same input gives the same files. The same for Vex with `vex_look.py`, `vex_face.py`, `vex_moves.py`, `vex_skills.py` and `vex_hurt.py`.

Look at the result in the real game: `godot/tests/look.gd`, see [DEVELOPMENT.md](DEVELOPMENT.md).

## Temporary
Grey fighters and all models in `assets/models/` (old client only) are placeholders and no reference for anything.
