# How each move looks

Striker and Vex are both drawn. Buttons, timing, damage and effects are in [SPEC.md](SPEC.md); this page only says what you see.

Left and right are the fighter's own, which is also yours when you stand behind them.

**Five rules for every move**
1. You see your fighter from behind and above, so a swing has to leave the body's outline: to the side, over the head, or in a ring.
2. Each move of a string starts where the last one ended, and goes a different way.
3. Big moves look big before they hit: a clear wind-up you can react to. Quick moves have almost none.
4. Once the last cut is done, the sword goes the short way down into the stance: no flick, no twirl, no detour. The elbow stays low and the hand hardly travels. (Owner's rule, tested for every move.) His arms never look broken either: no elbow flips to the other side of its arm in one tick. (Tested through whole moves, for every move.)
5. Nobody slides over the floor in a fixed pose. A foot that stands stays on its spot while the body goes on, then it steps after it. A move too fast for steps is a leap: draw both feet off the floor. (Owner's rule for everything a fighter does, DECISIONS #65. `godot/scripts/feet.gd` holds the feet, `figure_test.gd` measures it.)

## Striker: quick, agile robot with a katana
The owner's reference is Katana from One Must Fall: Battlegrounds, for the feel only: fast, spinning, leaping, somersaulting. The moves are our own. **All of these are drawn** (2026-12-28). The new, more flowing style (DECISIONS #59) is done for every strike on the ground (L to L L L L, R, L R, L L R, hold R), the strikes in the air (air L, air L L, air R, air L R), all skills (Q, E, R, F, held and in the air too), the dashes, the leap after a launch, the jump with its landing, the way he stands, and everything that happens to him: guard, hits, falling down and getting up (DECISIONS #62).

He stands low and side-on on springy legs, both arms hanging loose, the katana held back to the right in one hand. Blade streaks are pale blue (orange for the other team).

| button | move | how it looks |
|---|---|---|
| L | `slash1` | A long step in, leaning deep to the left with the back foot dragging out to the side: one cut from high right to low left. The blade stays low by his left hip, wound up for the next. |
| L L | `slash2` | Steps through and rips the blade back up, low left to high right, until he stands on his toes: one long line from the blade down to the foot stretched out behind. Sinks and twists to load the leap. |
| L L L | `spinning_cut` | A high leap with one turn to the left, his legs scissoring wide, while the blade goes round twice in a flat ring. Lands low. |
| L L L L | `heavy_finisher` | A forward somersault, first tucked, then opened up long, the blade drawing one big wheel of light. Both hands bring it down, and he slides out low with its tip near the floor. |
| R | `heavy_slash` | He sinks and winds up over the sheathed sword, almost still. Then a flat draw-cut with a long step in, and it carries him right round on his front foot, the arm stretched out and the coat flying, back into his stance. |
| L R | `rising_cut` | Dives under, almost flat to the floor, then his whole right side drives up: blade from low left to high right, right knee high, standing on the toes of his left foot. |
| L L R | `sweep` | Drops low on his left foot and sweeps his right leg and the blade round together at shin height, one full turn. The blade stays low and trails behind him while he rises, straight into the way he holds it in his stance. |
| hold R | `breaker` | Holding: side-on, the blade level beside his head, pointing at the enemy. He stands on the spot and only turns. Release: one long one-handed thrust from a deep lunge, the back foot on the floor (no kick); he leans left so the blade shows on his right. Then he steps back with the arm sweeping down. |
| air L | `air1` | One flat cut from high right to low left that takes his whole body with it: he tips over to the left until he nearly lies in the air, one leg long behind him, coat and scarf streaming. |
| air L L | `air2` | From there he rolls through to the other side in one full turn to the right, the blade a wide ring that dips on both sides of him. Both legs are under him again before he lands, the blade low on his right. |
| air R | `cross_slash` | He arches back, then two crossing cuts straight after each other: a big X. Each cut throws his body to its own side while his knees swing the other way (no kick). He sinks out of it leaning over the blade, low on his right. |
| air L R | `cross_slash_a` | The same X; out of the first air cut the blade comes up in front of him. |
| Q | `rising_blade` | One full turn to the right out of a crouch, and the blade rises across the enemy like a "/": from low left to high right. It meets the enemy as his turn brings it to the front. He ends stretched out long in the air with the blade high on his right, then it sinks straight into his stance (no backflip, no kick). |
| Q hold | `rising_spin` | Three slashes, one for each hit. Two upper slashes while he climbs: "\", from low right to high left, then "/", from low left to high right. Then both hands take the sword over his head, he slips to his left, and cuts forward and straight down through the middle of the enemy, without a turn. The slip is for the camera: from behind, his own back would hide the cut. The blade runs on low into his stance. |
| E | `razor_spin` | A dance of two turns while the blade goes round four times: low with one leg swept out, then tall on the toes of one foot, and out of it a rip up to the left. Comes down with both arms thrown wide. |
| air E | `razor_spin_air` | Two forward somersaults, tucked and then opening up, while the straight sword arm mills round beside him three times. |
| R | `sonic_blade` | One low turn to the right on his front foot. The blade hangs back, whips round and lets the wave go in front of him, and runs straight on into his stance: one flat ring. A thin, flat crescent of light flies off. |
| R hold | `sonic_blade_charged` | A turning hop with the blade going up over his head, then a huge cut from high left to low right that lands in a wide, low lunge. The crescent flies upright, as tall as he is. |
| air R skill | `sonic_blade_air` | The same turn as on the ground, knees drawn up, but the ring is steep: high on his left, low on his right. The crescent flies down at a slant. |
| F | `blade_storm` | Shoots in, low, with the sword in its sheath. Then one unbroken dance: draw-cut, a full low turn, up with a kick, a jumping turn the other way, a cut from over his head, and the big X that throws the enemy away. He slides to rest low with the blade trailing behind him, and rises into his stance: that is when a miss gets punished. |
| Shift | dash | Not a roll: a hard push-off and a long, low dash the way he goes, one leg stretched out behind while the front knee drives up and then reaches for the landing. The sword elbow goes up behind him and the forearm comes down to the hip, the sword turned round in the hand, so the blade stands up across his back, from the right hip past the left shoulder; the free hand trails by the other hip. Both arms bend only as far as real ones can. A short skid at the end; only then the blade comes down and the free hand round, low past his hip. |
| Shift, away from the enemy | back dash | Glides back low on one leg, eyes still on the enemy, both hands behind him, the blade up across his back as in the dash. |
| Shift after a launch | pursuit | The leap: he shoots up at the enemy like an arrow, legs together and stretched out below him, free arm and katana trailing low. Often over in five ticks, so there is no turn in it: it would be cut off. |
| Space | jump | Off the back foot with the other knee up, loosely gathered at the top. On the way down both legs reach for the floor, the knees still a little bent. Drawn against his speed up or down, so the legs are out in time however he got into the air. |
| landing | land | The knees give deep and soft, the feet stay where they touched, and he comes up into his stance. Only after a jump or fall: a strike that the floor cuts short goes straight into the stance. |
| nothing | idle | Alive but calm: his weight goes slowly from one foot to the other and back while he breathes. Feet planted, eyes on the enemy, both arms hanging low. |
| hold Ctrl | guard | Low and braced, the blade slanting up across the front of him with his free palm behind it. He breathes, his feet stay put. Letting go, the blade sinks through the front into his stance. |
| a blocked blow | `block_stun` | The blade is knocked to the side the blow goes, he is pushed back and down behind it, and brings it up again. |
| guard broken | `guard_broken` | Sword arm thrown wide, two staggering steps back, then down on one knee, leaning on his sword. He pushes himself up just as he can act again. |
| being hit | `hit_stun` | The blow whips head and chest the way the enemy's blade goes, to his right or left; hit from behind, his hips are knocked forward. Then he doubles over and comes up into his stance. |
| launched | `launched` | Goes up limp, arms and legs trailing, slowly tipping over backwards. Each hit in the air jolts him upright again. |
| falling | `falling` | On his back in the air, legs up, the sword arm flung out, the hat sliding forward. |
| shocked by a panel | `shocked` | Stiff where he stands, both arms thrown up and wide, head back, trembling; then his knees give and he catches himself. |
| in the electric wire | `wired` | Hangs with his back to the wall, off the floor, arms and legs wide, trembling, until it throws him off. |
| knocked down | `knockdown` | Hits the floor with his back and the hat slips over his face. He bounces once, lies limp, stirs, and draws his knees up to his chest. |
| getting up | `get_up` | Out of that he springs off his shoulders straight onto his feet, the hat falling back into place, and rises into his stance. |
| Shift while lying | `floor_roll` | Away from where his feet point, or to the side: his knees whip up over his head, he pushes off with both fists, flies feet first and lands low with his eyes on the enemy, the sword trailing. His head never touches the floor, so the hat stays on. |
| Shift while lying, on ahead | `floor_roll_front` | The way his feet point: he rocks up onto them and goes on in one long low leap, as in his dash. |
| knocked out | `knocked_out` | Falls the same way, then goes limp and stays flat on his back, the hat over his face. |
| Ctrl while being hit | burst | Throws both arms wide and stands up tall out of the blows, then sinks back into his stance. |

## Vex: quick close-range fighter
A flowing martial artist: low stances, the whole body in every hit, long kicks, full turns. No weapon until the arm blade comes out. Her long hair shows the turn. Lights and streaks are amber (red for the other team), with wide arcs for kicks and the blade and a ring of light on her palms. The five rules above count for her too, with hand or foot in place of the sword. (Owner's choices, DECISIONS #64.)

**Drawn for 3D** (`tools/sprites/vex_moves.py`, skills in `vex_skills.py`, guard and getting hit in `vex_hurt.py`)

| | how it looks |
|---|---|
| standing | Side-on and low on wide legs, the open left hand waiting ahead of her, out to the side where you see it from behind, the right one loose by her hip. Her weight shifts, her feet don't. |
| running | A low sprint with long steps, flat hands cutting past her sides, hair and panels flying. Backwards it plays in reverse. |
| jump, landing | Off the back foot, the front knee drawn up high, arms open; then both legs reach for the floor. She lands deep and soft with her palms towards the floor and rises without moving her feet. |
| Shift | Dives low, rolls over one shoulder and comes up out of it still going. |
| Shift, away from the enemy | A back handspring: over both hands with her legs in a split, and she lands facing the enemy. The same when no direction is held. |

She has no leap after a launch: in the rules only Striker has it.

| button | move | how it looks |
|---|---|---|
| L | `v_jab` | A gliding step and the left fist snaps out to the middle, above her head as the camera sees it. The fist closes before it arrives, stays closed until the arm is on its way back and opens slowly, also when she goes on into L L or L R. |
| L L | `v_elbow` | Steps through and turns with it: the right elbow sweeps in flat from outside, her head leaning away from it. |
| L L L | `v_kick` | Turns side-on, leans out to the left and pushes the enemy away with a long right thrust kick beside her: knee up first, then the leg nearly straight. The silk behind her stays down, so the whole leg shows. |
| L R | `v_body` | Dips low to the left, then a short right hook up into the ribs. The fist stays there for a moment. |
| L L R | `v_knee` | Sinks, then jumps with the right knee first, left arm thrown up. |
| L L L R | `v_heel` | Turns her back, and the right heel comes round at head height in a wide arc of light. Hair whips after it. |
| R | `v_heavy` | One full turn to the right with the feet close together, right elbow out, coming round with all her weight. Her lights and the line round her armour burn for exactly as long as the armour holds. |
| hold R | `v_reach` | Holding: she coils up low and draws the open right palm back beside her, standing on the spot. Gold light creeps from her palm up the arm, brighter the longer she holds. When the whole arm burns she strikes: off the back foot, a long flat leap, and the palm lands far ahead in a ring of light just as her front foot stamps down. The light goes out as she draws the arm back. Let go early and it is the turning elbow of R. |
| R R | `v_heavy2` | Sinks back, then a very deep lunge with both palms above her head line, where you see them from behind. A wide ring of light opens where they land. |
| air L | `v_air1` | Knees drawn up, and the left fist comes round from outside in a flat arc to the middle, her whole body leaning in behind it. The right fist waits far back. |
| air L L | `v_air2` | The answer from the other side: the right fist swings round the other way and her whole body twists with it, right leg stretched out behind her, silk and hair flying. |
| air R | `v_axe` | A kick swung like a bat, with her whole body in it. The right leg waits low on her right while hips and shoulders wind up; then it swipes flat across through the enemy, from right to left, and one thick line of light follows it. She falls back away from the leg, turns on with it, and comes down deep in her knees. |
| air L R | `v_axe_a` | The same kick, wound up straight out of the left hook. |
| Q | `v_phase` | A spinning slip: low under the attack and once round, one leg swept out, hair and sash streaming, while she flies past it and leaves copies of herself behind. She comes up facing where she was looking. |
| Q again | `v_stab` | Twin Blades. Out of the slip she drops into a deep lunge, both elbows at her ribs, while gold light runs up both arms and a blade slides out of each. Then both fists drive straight ahead at the height of a stomach, palms to the sky, a shoulder's width apart, so from behind you see an arm on each side of her hair. Where they hit, two lines of light run side by side. The blades slide in as she draws her arms back, and her hair goes dark. |
| E | `v_palm` | Sinks, steps in deep and turns everything from the back foot up into one short, hard right palm above her head line. A small ring of light opens where it lands. |
| glowing E | `v_inner` | Inner Pulse. The same step and the same palm, but the palm stays on them. Her left hand comes round and lies down on it while light runs up both arms, and a beat later, without a new swing, her back pushes once more. That second blow does not flash in front: it bursts out of the enemy's back, a ring that opens round them, with rays and sparks flying on away from her. Her hair goes dark. |
| R skill | `v_blade` | A straight, level swipe. She coils to her right with the blade slid out, takes one long low step with her left foot, and cuts flat at chest height from right to left, a wide streak of gold light behind it. No leap and no turn: her hips stay low and the left foot stays in front. As it hits, the blade already points to her left. Then the back foot has come in and the left one makes one small step, and she stands. |
| glowing R | `v_cross` | Crossing Cuts. The same level swipe from her right to her left, at the chest. Then she does not stand up: she sinks over her front leg, and the blade comes back the way it went, low from left to right through the knees, a second streak of gold under the first. Her feet stay where the step put them, the left one in front. She rises with one small step, and her hair goes dark. The enemy's legs are cut: sparks jump from his knees, left and right by turns, and SLOWED stands over him for as long as it lasts. Somebody in the air is pulled down into the second cut. |
| air R skill | `v_blade_air` | The same level swipe: she hangs for a moment, coiled with her knees drawn up, then her body whips round and the blade cuts flat across from right to left. |
| F | `v_overdrive` | A long low leap behind crossed forearms, light running up both arms. Then she tears them open and the right fist goes through the middle, in a wide ring of light. |
| glowing F | `v_jam` | Dead Arms. The same long leap behind crossed forearms, but her hair goes dark as the light runs down both arms. Her left foot comes down together with the left fist, into one shoulder; that foot stays where it is while hips, back and right foot turn the right fist into the other shoulder. A ring of light opens at each fist, the second one larger. She rises as from the normal F. The enemy's arms are jammed: sparks jump from his shoulders, left and right by turns, and JAMMED stands over him as long as it lasts. |
| F again | `v_od_finisher` | Takes off and turns once round in the air, level, no somersault. The right leg starts low behind her and the heel cuts flat across with her whole body in it. She lands on one knee, and there her lights go out. Whoever she hits shoots away with streaks of light behind them and dust below, and takes their own team along (#92). |

**Overdrive:** as long as it lasts (8 seconds) her lights and the line round her armour burn, the lower half of her hair glows, brightest at the tips, and every attack leaves a fading copy, so everyone can see it. In the last two thirds of a second it dies down.

**After every other skill** (Q, E, R, R in the air) her hair glows the same way for 4 seconds. That is the glow of the rules (#83): as long as you see it, her next skill is the empowered one, and that one puts it out. On your screen a key that would give one now has a thick gold frame. Her lights and the copies stay the sign of Overdrive, and F again still puts everything out.

At the end of each strike in the air both legs reach for the floor again, and when she lands in the middle of a punch she goes straight into her stance; after the kick her knees take the weight first.

**Guard and getting hit** (DECISIONS #68). What the enemy does shows on her as it does on Striker, and her hair and silk show it twice.

| | state | how it looks |
|---|---|---|
| hold Ctrl | guard | Low and braced, both forearms crossed in a steep X before her face, open hands. From behind you see the hands above her head. She breathes, her feet stay put. Letting go, the arms open and sink into her stance. |
| a blocked blow | `block_stun` | The arms give and carry the blow off to its side, her weight goes onto the back leg, then they come up again. |
| guard broken | `guard_broken` | Both arms are knocked apart, she staggers back and sinks onto one knee, sitting on her heel, one palm on the floor, hair hanging down. She pushes herself up just as she can act again. |
| being hit | `hit_stun` | The blow whips her head and chest round the way the enemy's blade goes, hair flying after; hit from behind, her hips are thrown forward. She folds over it and flows back up. |
| thrown up | `launched` | A long arch with arms, legs, silk and hair trailing, tipping over backwards. |
| coming down | `falling` | On her back, limbs loose above her, her hair fanned out. |
| shocked by a panel | `shocked` | Stiff where she stands, arms up and wide, fingers spread, hair standing out; then her knees give and she catches herself. |
| in the electric wire | `wired` | Hangs with her back to the wall, off the floor, arms and legs wide, hair standing out, until it throws her off. |
| knocked down | `knockdown` | Her legs fly up and drop, she bounces once and lies with her hair spread over the floor. Then she stirs, draws both knees up and rolls back onto her shoulders, palms beside her head. |
| getting up | `get_up` | One spring: both legs whip up, her palms push the floor away, she flies for a moment with her back arched, hair and silk streaming, and lands low with each foot where it stands in her stance. Then she rises; no foot moves again. (Striker springs up too, but lands on both feet at once and steps back.) |
| Shift while lying | `floor_roll` | Like Striker's, but she really rolls over her shoulders before her palms push off, hair and silk after her. |
| Shift while lying, on ahead | `floor_roll_front` | She sits up, dives over her hands into a forward roll and comes up out of it in one long step. |
| knocked out | `knocked_out` | Falls the same way, goes limp and stays flat on her back. |
| Ctrl while being hit | burst | Gathers herself, then one full turn with both palms thrown wide, hair and silk flying. |
