# Roadmap

The order of work, from [DECISIONS](DECISIONS.md) #53 and #55. What works today is in [STATUS.md](STATUS.md). No dates: a step is finished when its "done" is true. **Owner** marks what only the owner can do or decide.

## Now: the 3D version
| | step | done when | skills |
|---|---|---|---|
| 1 | **Owner plays the 3D test**: camera distance, tilt, mouse speed (shown on screen), wider swings (#76), combos with your own aim or following the enemy (T, #78), attacks from off screen, Striker's moves | the numbers they like are in `chase_camera.gd` | `game-feel` |
| 2 | **Vex in 3D**, in steps, and the owner plays each one before the next: body and basics, strings on the ground, strings in the air, skills with the Overdrive look, guard and being hit, then checks and speed. **All six steps are done**; what was drawn again and not played since is in [STATUS.md](STATUS.md). What each move should look like: [MOVES.md](MOVES.md). | `figure_test.gd` passes for her too, and the owner likes her | `omf-new-fighter` |
| 2b | **Vex's empowered skills** (#83), in steps, and the owner plays each one before the next: 1. Q into anything, the glow as a rule, Q again = Twin Blades (**built**); 2. a glowing E that hits the inside: a second hit from within, taking health and armor both (**built**, #88, not played yet); 3. a glowing R: a second cut back from left to right, low, that slows their legs (**built**, #90, not played yet); 4. a glowing F that jams their arms, and F in Overdrive throws them into their own team (**built**, #91 and #92, not played yet) | every step has its tests, its drawing and its documents, no order of her skills is endless | `omf-new-move` |
| 3 | **Arena in 3D**: floor, walls, skyline. **Built**: Orbit (#72), 37 x 37 m (#107; 30 was too small, 60 and 45 too big) | the wall behind the camera never blocks the view, ten fighters still run smoothly | `godot-3d-essentials`, `camera-systems` |
| 4 | **Bars, arrows, effects**: health bars that push apart, sparks, Sonic Blade. **Built** (#74), the owner has not played it yet | hazards and floor are dimmer than attacks, a fight of ten stays readable in pictures | `particles-vfx`, `godot-shaders`, `auditing-game-screen-readability` |
| 5 | **Remove the 2D version** | 3D has everything it had; owner says yes | |

## Then: a real match
| | step | done when | skills |
|---|---|---|---|
| 6 | **Teams and rounds** (#95): a menu, 1v1 to 5v5, first to 3 rounds, watching a teammate once you are out. **Built**, the owner has not played it yet | a 1v1 and a 3v3 can be won and lost, tested in `crates/sim`; the owner has played both | `tdd`, `game-ui-ux` |
| 7 | **Hazards** (#97): shock panels in the floor of Orbit and an electric wire on its walls, both the owner's choice. **Built**, the owner has not played them yet | each can be seen coming and is tested; the owner has played both | |
| 8 | **Better Orbit, and stages with their own shape, size and heights** (#99, #100), in steps, and the owner plays each one before the next: 1. Orbit with eight sides (**built**, not played yet); 2. its middle charges and shocks (**built**, #101, not played yet); 3. new looks for it, chosen from three (**built**, #102, not played yet); 4. a stage button in the menu (**built**, #103, not played yet); 5. steps up to 1.2 m, tried on the grey stage Step Yard (**built**, #104, not played yet); 6. the Foundry: round, 30 m, a pit, fire at its edge (**built**, #105, not played yet); 7. Foundry drawn (**built**, #106, not played yet); 8. later Moon temple (54 m, a platform in the middle) and Rooftop (60 x 24 m, one half higher) | you choose the stage in the menu; no stage makes the hardest combos harder; each can be played in grey before it is painted | `omf-new-arena`, `level-design` |
| 8b | **Zone mode** (#108), in steps: 1. playable and plain: rules, bots, menu, ring, arrow, score, in all four stages (**built**, not played yet); 2. the numbers the owner wants to change, measured again; 3. drawn: the ring in the style of each stage, its sign on the screen as it moves, coming back, spectators | the owner has played a 1v1, a 3v3 and a 5v5 and likes it better than, or as much as, rounds | `omf-new-mode` |
| 8c | **Sound** (#111), in steps, and the owner plays each one before the next: 1. choose the hit (**tight**, the owner's choice, #111 to #115, **done**); 2. the whole fight in that version, with sliders in the menu (**built**, #115, no word from the owner yet); 3. bodies and movement: steps, dashes, what is broken or lit (**built**, #116, toned down after playing, #117; voices only as a faint cry at the first and every tenth hit, #118, #119, machine or throat as you choose, #120); 4. stages and warnings: wire, floor and fire, horn, ring, crowd, menu (**built**, #121, horn and crowd changed after playing, #122, #124); 5. music, a full piece in the background of each painted stage (**built**, two free ones the owner chose, #125; the war drums of #123 are out again, #124); 6. balance: whole fights measured from 1v1 to 5v5 (**done**, #126). What each step has in it: [SOUND.md](SOUND.md) | the owner has chosen and likes it; you can tell a hit from a block with your eyes shut | `omf-sound`, `audio-feel`, `audio-design`, `godot-audio` |
| 9 | **A tank**, the first fighter who is not a rushdown | see `omf-new-fighter` | `omf-new-fighter` |

## After that, order open
- **Own looks for opponents:** both sides share the same two fighters.
- **Gamepad and key binding** (`input-systems`), and the practice tools only the old client has: hitbox view, dummy recording, combo trials.
- **Balance report:** let bots fight many matches without a picture and list who wins with what. The start of it is there: `cargo test --release -p sim --test rounds -- --ignored --nocapture` lists how long matches take and which side wins (#95).
- **More fighters** after the tank, a zoner first.
- **More modes:** deathmatch (`omf-new-mode`, `ai-behavior-trees-utility-ai`, `evaluating-gameplay-balance`).
- **Online.** Choose the technique again before starting: the plan named lightyear, which is made for Bevy clients. The practice keys must become inputs first ([BRIDGE.md](BRIDGE.md)).
- **A build others can play** (`godot-export`). Before it: a real name, licences checked ([ASSETS.md](ASSETS.md)), old models out.

## Needs the owner's OK
- Retire `crates/game` and the old models once the Godot version has caught up.

## Closed
- **Dropped:** measuring the original's frame data (M1) and reading its data files (Track R). The combat is our own (#8, #9).
- **Replaced:** the milestones M0 to M7 of the first plan, by the list above.
